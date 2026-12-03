extends Node
## Ядро «Кузни»: деньги, улучшения, ритм, перегрев, заказы, сохранение.
## Все временные величины считаются по часам now() — в тестах часы подменяются.

signal changed                      # изменилось сохраняемое состояние
signal hit_done(info: Dictionary)   # результат удара
signal order_done(id: String, reward: int)
signal letter_unlocked(id: String)
signal rhythm_changed(active: bool)
signal overheat_changed(active: bool)
signal dog_event(kind: String)      # "hungry" | "left" | "returned" | "fed" | "arrived"

const SAVE_VERSION := 2

var save_path := "user://kuznya_save.json"
var autosave := true
var fake_now := -1

# --- сохраняемое ---
var coins := 0
var lv := {"hammer": 0, "anvil": 0, "mastery": 0}
var home := {"light": 0, "plant": 0, "dog": 0}   # уровни веток дома (0 — пусто)
var muted := false   # звук выключен (сохраняется)
var dog_t := 0.0      # секунд АКТИВНОЙ игры с последнего кормления (в фоне не идёт)
var orders := {}      # id -> {"status": "active"|"done", "hits": int, "rhythm": int, "legacy": bool}
var seen := {}        # id -> true (письмо открывали)

# --- временное (не сохраняется) ---
var streak_start := -1
var last_hit := -1
var rhythm := false
var heat := 0.0
var heat_t := -1
var overheat_until := -1


func now() -> int:
	return fake_now if fake_now >= 0 else Time.get_ticks_msec()


# ---------------------------------------------------------------- характеристики
func base_pay() -> int:
	return Cfg.BASE_HIT + _bonus("hammer") + _bonus("mastery")


func base_pay_at(hammer_lv: int, mastery_lv: int) -> int:
	return Cfg.BASE_HIT + _bonus_at("hammer", hammer_lv) + _bonus_at("mastery", mastery_lv)


func capacity() -> int:
	return capacity_at(lv["anvil"])


func capacity_at(anvil_lv: int) -> int:
	return Cfg.HEAT_BASE_CAPACITY + _bonus_at("anvil", anvil_lv)


func _bonus(kind: String) -> int:
	return _bonus_at(kind, lv[kind])


func _bonus_at(kind: String, level: int) -> int:
	var total := 0
	var levels: Array = Cfg.UPGRADES[kind]["levels"]
	for i in range(mini(level, levels.size())):
		total += int(levels[i]["add"])
	return total


func is_overheated() -> bool:
	return overheat_until >= 0


func heat_ratio() -> float:
	return clampf(heat / float(capacity()), 0.0, 1.0)


# ---------------------------------------------------------------- время
func update() -> void:
	var t := now()
	if heat_t < 0:
		heat_t = t
	# конец перегрева: наковальня остыла, новая серия разрешена
	if overheat_until >= 0 and t >= overheat_until:
		overheat_until = -1
		heat = 0.0
		heat_t = t
		overheat_changed.emit(false)
	# остывание: во время серии медленно, после паузы быстрее
	if overheat_until < 0 and heat > 0.0 and t > heat_t:
		var a := heat_t
		var split := a
		if last_hit >= 0:
			split = clampi(last_hit + Cfg.HEAT_FAST_COOL_AFTER_MS, a, t)
		var slow := float(split - a) / 1000.0
		var fast := float(t - split) / 1000.0
		heat = maxf(0.0, heat - slow * Cfg.HEAT_COOL_PER_SEC - fast * Cfg.HEAT_FAST_COOL_PER_SEC)
	heat_t = t
	# пауза дольше порога завершает серию
	if last_hit >= 0 and t - last_hit > Cfg.RHYTHM_PAUSE_RESET_MS:
		_reset_series()
	# ритм включается по времени серии
	if not rhythm and streak_start >= 0 and overheat_until < 0 \
			and t - streak_start >= Cfg.RHYTHM_WINDOW_MS:
		rhythm = true
		rhythm_changed.emit(true)


func _reset_series() -> void:
	streak_start = -1
	last_hit = -1
	if rhythm:
		rhythm = false
		rhythm_changed.emit(false)


## Уход со сцены кузни завершает серию (перегрев и остывание продолжают считаться по времени).
func end_series() -> void:
	update()
	_reset_series()


# ---------------------------------------------------------------- удар
func hit() -> Dictionary:
	update()
	var t := now()
	var info := {"gain": 0, "rhythm": false, "overheated": false, "overheat_started": false,
			"part_done": false, "order_done": "", "reward": 0}
	var pay := base_pay()
	if overheat_until >= 0:
		# перегрев: только базовая выплата, серия и нагрев не растут
		info["gain"] = pay
		info["overheated"] = true
	else:
		if last_hit < 0:
			streak_start = t
		last_hit = t
		if not rhythm and t - streak_start >= Cfg.RHYTHM_WINDOW_MS:
			rhythm = true
			rhythm_changed.emit(true)
		var mult := Cfg.RHYTHM_MULT if rhythm else 1
		info["gain"] = pay * mult
		info["rhythm"] = rhythm
		heat += Cfg.HEAT_PER_HIT
		if heat >= float(capacity()):
			heat = float(capacity())
			overheat_until = t + Cfg.OVERHEAT_MS
			_reset_series()
			info["overheat_started"] = true
			overheat_changed.emit(true)
	coins += int(info["gain"])
	_progress_order(info)
	if autosave:
		save_game()
	changed.emit()
	hit_done.emit(info)
	return info


func _progress_order(info: Dictionary) -> void:
	var id := active_order_id()
	if id == "":
		return
	var o: Dictionary = orders[id]
	var sp := Cfg.order_spec(id, bool(o.get("legacy", false)))
	var before: int = int(o["hits"])
	if before < int(sp["total"]):
		o["hits"] = before + 1
		if int(o["hits"]) % int(sp["hits_each"]) == 0:
			info["part_done"] = true
	# удары в ритме ×2 считаются по всему заказу, в том числе после изготовления деталей
	if info["rhythm"] and int(o.get("rhythm", 0)) < int(sp["rhythm_need"]):
		o["rhythm"] = int(o.get("rhythm", 0)) + 1
	if int(o["hits"]) >= int(sp["total"]) and int(o.get("rhythm", 0)) >= int(sp["rhythm_need"]) \
			and o["status"] == "active":
		o["status"] = "done"           # награда выдаётся ровно один раз — в момент смены статуса
		coins += int(sp["reward"])
		info["order_done"] = id
		info["reward"] = int(sp["reward"])
		order_done.emit(id, int(sp["reward"]))


# ---------------------------------------------------------------- заказы
func active_order_id() -> String:
	for id in orders:
		if orders[id]["status"] == "active":
			return id
	return ""


func letter_available(id: String) -> bool:
	return lv["mastery"] >= int(Cfg.letter(id)["need_mastery"])


## "locked" | "new" | "active" | "done"
func letter_status(id: String) -> String:
	if orders.has(id):
		return orders[id]["status"]
	return "new" if letter_available(id) else "locked"


func unseen_count() -> int:
	var n := 0
	for l in Cfg.LETTERS:
		if letter_status(l["id"]) == "new" and not seen.has(l["id"]):
			n += 1
	return n


func mark_seen(id: String) -> void:
	if not seen.has(id) and letter_status(id) != "locked":
		seen[id] = true
		_commit()


func take_order(id: String) -> Dictionary:
	var st := letter_status(id)
	if st == "locked":
		return {"ok": false, "reason": "locked"}
	if st == "done":
		return {"ok": false, "reason": "done"}
	if st == "active":
		return {"ok": false, "reason": "already_active"}
	if active_order_id() != "":
		return {"ok": false, "reason": "busy"}
	orders[id] = {"status": "active", "hits": 0, "rhythm": 0, "legacy": false}
	seen[id] = true
	_commit()
	return {"ok": true}


## Состояние активного заказа: {id, part, count, done, hits, total, rhythm, rhythm_need, reward, title}
func order_progress() -> Dictionary:
	var id := active_order_id()
	if id == "":
		return {}
	var l := Cfg.letter(id)
	var o: Dictionary = orders[id]
	var sp := Cfg.order_spec(id, bool(o.get("legacy", false)))
	var hits: int = int(o["hits"])
	return {"id": id, "part": l["part"], "count": int(sp["count"]),
			"done": mini(int(sp["count"]), hits / int(sp["hits_each"])), "hits": hits,
			"total": int(sp["total"]), "rhythm": int(o.get("rhythm", 0)), "rhythm_need": int(sp["rhythm_need"]),
			"reward": int(sp["reward"]), "title": l["title"], "hits_each": int(sp["hits_each"])}


# ---------------------------------------------------------------- покупки
func upgrade_cost(kind: String) -> int:
	var levels: Array = Cfg.UPGRADES[kind]["levels"]
	var level: int = lv[kind]
	return int(levels[level]["cost"]) if level < levels.size() else -1


func upgrade_maxed(kind: String) -> bool:
	return lv[kind] >= Cfg.UPGRADES[kind]["levels"].size()


## Текущая и будущая характеристика для карточки мастерской.
func upgrade_preview(kind: String) -> Dictionary:
	var cur := 0
	var nxt := 0
	match kind:
		"hammer":
			cur = base_pay()
			nxt = base_pay_at(lv["hammer"] + 1, lv["mastery"])
		"anvil":
			cur = capacity()
			nxt = capacity_at(lv["anvil"] + 1)
		"mastery":
			cur = base_pay()
			nxt = base_pay_at(lv["hammer"], lv["mastery"] + 1)
	return {"current": cur, "next": nxt, "cost": upgrade_cost(kind), "maxed": upgrade_maxed(kind),
			"level": lv[kind], "levels": Cfg.UPGRADES[kind]["levels"].size()}


func buy_upgrade(kind: String) -> Dictionary:
	if upgrade_maxed(kind):
		return {"ok": false, "reason": "max"}
	var cost := upgrade_cost(kind)
	if coins < cost:
		return {"ok": false, "reason": "funds", "missing": cost - coins}
	coins -= cost
	lv[kind] += 1
	if kind == "mastery":
		for l in Cfg.LETTERS:
			if int(l["need_mastery"]) == lv["mastery"]:
				letter_unlocked.emit(l["id"])
	_commit()
	return {"ok": true}


func home_level(branch: String) -> int:
	return int(home[branch])


func home_maxed(branch: String) -> bool:
	return home_level(branch) >= Cfg.HOME_BRANCHES[branch]["levels"].size()


func home_cost(branch: String) -> int:
	return -1 if home_maxed(branch) else int(Cfg.HOME_BRANCHES[branch]["levels"][home_level(branch)]["cost"])


## Данные следующей ступени для окна покупки.
func home_preview(branch: String) -> Dictionary:
	var lvl := home_level(branch)
	var d := {"level": lvl, "levels": Cfg.HOME_BRANCHES[branch]["levels"].size(), "maxed": home_maxed(branch),
			"cost": home_cost(branch), "effect": ""}
	if not d["maxed"]:
		d["effect"] = str(Cfg.HOME_BRANCHES[branch]["levels"][lvl]["effect"])
	return d


func buy_home(branch: String) -> Dictionary:
	if home_maxed(branch):
		return {"ok": false, "reason": "max"}
	var cost := home_cost(branch)
	if coins < cost:
		return {"ok": false, "reason": "funds", "missing": cost - coins}
	coins -= cost
	home[branch] = home_level(branch) + 1
	if branch == "dog" and home[branch] == 1:
		dog_t = 0.0                    # пёс приходит сытым
		dog_event.emit("arrived")
	_commit()
	return {"ok": true}


# ---------------------------------------------------------------- собака
## "none" (миски нет) | "fed" | "hungry" | "gone"
func dog_state() -> String:
	if home_level("dog") < 1:
		return "none"
	if dog_t >= Cfg.DOG_LEAVE_AT:
		return "gone"
	if dog_t >= Cfg.DOG_HUNGER_AT:
		return "hungry"
	return "fed"


func bowl_full() -> bool:
	return home_level("dog") >= 1 and dog_t < Cfg.DOG_BOWL_FULL_UNTIL


## Через сколько активных секунд пёс проголодается (0 — уже).
func dog_feed_in() -> int:
	return int(ceil(maxf(0.0, Cfg.DOG_HUNGER_AT - dog_t)))


## Секунд до ухода голодного пса (-1, если ещё не голоден или уже ушёл).
func dog_leave_in() -> int:
	if dog_state() != "hungry":
		return -1
	return int(ceil(Cfg.DOG_LEAVE_AT - dog_t))


## Время активной игры: вызывается каждый кадр из сцены (dt ограничен, паузы/фон не считаются).
func tick(dt: float) -> void:
	if home_level("dog") < 1:
		return
	var before := dog_state()
	dog_t += clampf(dt, 0.0, 1.0)
	var after := dog_state()
	if after != before:
		if after == "hungry":
			dog_event.emit("hungry")
		elif after == "gone":
			dog_event.emit("left")
		changed.emit()


func feed_dog() -> Dictionary:
	if home_level("dog") < 1:
		return {"ok": false, "reason": "nobowl"}
	if coins < Cfg.DOG_FEED_COST:
		return {"ok": false, "reason": "funds", "missing": Cfg.DOG_FEED_COST - coins}
	var was_gone := dog_state() == "gone"
	coins -= Cfg.DOG_FEED_COST
	dog_t = 0.0
	dog_event.emit("returned" if was_gone else "fed")
	_commit()
	return {"ok": true, "returned": was_gone}


# ---------------------------------------------------------------- сохранение
func _commit() -> void:
	if autosave:
		save_game()
	changed.emit()


func save_game() -> void:
	var data := {"v": SAVE_VERSION, "coins": coins, "lv": lv, "home": home, "dog_t": dog_t, "muted": muted,
			"orders": orders, "seen": seen}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	apply_data(parsed)
	return true


## Принимает сохранение любой версии. Повторное применение к уже новому формату безопасно.
func apply_data(parsed: Dictionary) -> void:
	var ver := int(parsed.get("v", 1))
	coins = maxi(0, int(parsed.get("coins", 0)))
	for k in lv:
		lv[k] = clampi(int(parsed.get("lv", {}).get(k, 0)), 0, Cfg.UPGRADES[k]["levels"].size())
	var ph: Dictionary = parsed.get("home", {})
	home = {"light": 0, "plant": 0, "dog": 0}
	if ver < 2 or ph.has("lamp") or ph.has("bowl"):
		# v1: булевы покупки lamp/plant/bowl → первый уровень ветки без повторной оплаты
		if bool(ph.get("lamp", false)): home["light"] = 1
		if bool(ph.get("plant", false)): home["plant"] = 1
		if bool(ph.get("bowl", false)): home["dog"] = 1
	for k in home:
		if ph.has(k) and typeof(ph[k]) != TYPE_BOOL:
			home[k] = maxi(int(home[k]), clampi(int(ph[k]), 0, Cfg.HOME_BRANCHES[k]["levels"].size()))
	# старый владелец миски получает сытого пса; иначе — сохранённое время кормления
	if ver < 2:
		dog_t = 0.0
	else:
		dog_t = clampf(float(parsed.get("dog_t", 0.0)), 0.0, 100000.0)
	muted = bool(parsed.get("muted", false))
	orders = {}
	var po: Dictionary = parsed.get("orders", {})
	for id in po:
		if Cfg.letter(id).is_empty():
			continue
		var st := str(po[id].get("status", "active"))
		st = st if st in ["active", "done"] else "active"
		var o := {"status": st, "hits": maxi(0, int(po[id].get("hits", 0))),
				"rhythm": maxi(0, int(po[id].get("rhythm", 0))),
				# заказ, начатый до обновления, заканчиваем на старых условиях
				"legacy": bool(po[id].get("legacy", ver < 2 and st == "active"))}
		orders[id] = o
	# одновременно выполняется один заказ — лишние активные закрываем как незавершённые
	var found := false
	for id in orders.keys():
		if orders[id]["status"] == "active":
			if found:
				orders.erase(id)
			found = true
	seen = {}
	for id in parsed.get("seen", {}):
		seen[id] = true
	# временное начинаем заново; пропущенное реальное время не засчитывается
	streak_start = -1
	last_hit = -1
	rhythm = false
	heat = 0.0
	heat_t = -1
	overheat_until = -1


func reset_all() -> void:
	coins = 0
	lv = {"hammer": 0, "anvil": 0, "mastery": 0}
	home = {"light": 0, "plant": 0, "dog": 0}
	dog_t = 0.0
	orders = {}
	seen = {}
	streak_start = -1
	last_hit = -1
	rhythm = false
	heat = 0.0
	heat_t = -1
	overheat_until = -1
	_commit()
