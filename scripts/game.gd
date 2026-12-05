extends Node
## Ядро «Кузни»: деньги, улучшения, ритм, перегрев, заказы, сохранение.
## Все временные величины считаются по часам now() — в тестах часы подменяются.

signal changed                      # изменилось сохраняемое состояние
signal hit_done(info: Dictionary)   # результат удара
signal order_done(id: String, reward: int)
signal letter_unlocked(id: String)
signal rhythm_changed(active: bool)
signal overheat_changed(active: bool)
signal dog_event(kind: String)      # "hungry" | "left" | "returned" | "fed" | "arrived" | "grew"

const SAVE_VERSION := 3

var save_path := "user://kuznya_save.json"
var autosave := true
var fake_now := -1

# --- сохраняемое ---
var coins := 0
var lv := {"hammer": 0, "anvil": 0, "mastery": 0}
var home := Cfg.HOME_DEFAULT.duplicate()   # уровни покупок дома (0 — нет)
var dog_age_t := 0.0  # суммарные секунды активной игры с приютом (возраст пса, не сбрасывается кормлением и уходом)
var puppy_seen := false   # щенок уже показывался в проходе калитки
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
## Жар измеряется в секундах непрерывной ковки: наковальня перегревается после HEAT_BASE_CAPACITY (60 с)
## плюс бонус улучшений наковальни; «Ритм ×2» включается после RHYTHM_WINDOW_MS (20 с) серии.
func update() -> void:
	var t := now()
	if heat_t < 0:
		heat_t = t
	var dt := float(t - heat_t) / 1000.0
	if overheat_until >= 0:
		# перегрев: ничего не засчитывается, наковальня остывает
		var total := float(Cfg.OVERHEAT_MS)
		heat = float(capacity()) * clampf(float(overheat_until - t) / total, 0.0, 1.0)
		if t >= overheat_until:
			overheat_until = -1
			heat = 0.0
			overheat_changed.emit(false)
	elif dt > 0.0:
		# металл греется, пока удары идут подряд (пауза до HEAT_HOT_MS), и остывает в паузе — даже короткой
		var hot := 0.0
		if last_hit >= 0:
			hot = clampf(float(last_hit + Cfg.HEAT_HOT_MS - heat_t) / 1000.0, 0.0, dt)
		heat = maxf(0.0, heat + hot - (dt - hot) * Cfg.HEAT_COOL_PER_SEC)
	heat_t = t
	# пауза дольше порога завершает серию
	if last_hit >= 0 and t - last_hit > Cfg.RHYTHM_PAUSE_RESET_MS:
		_reset_series()
	# ритм включается по времени серии
	if not rhythm and streak_start >= 0 and overheat_until < 0 \
			and t - streak_start >= Cfg.RHYTHM_WINDOW_MS:
		rhythm = true
		rhythm_changed.emit(true)
	if overheat_until < 0 and heat >= float(capacity()) and streak_start >= 0:
		_start_overheat(t)


func _start_overheat(t: int) -> void:
	heat = float(capacity())
	overheat_until = t + Cfg.OVERHEAT_MS
	_reset_series()
	overheat_changed.emit(true)


func _reset_series() -> void:
	streak_start = -1
	last_hit = -1
	if rhythm:
		rhythm = false
		rhythm_changed.emit(false)


## Уход со сцены кузни завершает серию (остывание продолжает считаться по времени).
func end_series() -> void:
	update()
	_reset_series()


# ---------------------------------------------------------------- удар
func hit() -> Dictionary:
	var was_over := overheat_until >= 0
	update()
	var t := now()
	var info := {"gain": 0, "rhythm": false, "overheated": false, "overheat_started": false,
			"part_done": false, "order_done": "", "reward": 0, "new_series": false, "flash": false, "bonus": 0, "ignored": false}
	if overheat_until >= 0:
		info["overheat_started"] = not was_over
		# перегрев: наковальня остывает, удар ничего не даёт — ни монет, ни прогресса заказа
		info["overheated"] = true
		hit_done.emit(info)
		return info
	if last_hit >= 0 and t - last_hit < Cfg.STRIKE_MIN_INTERVAL_MS:
		info["ignored"] = true            # молот ещё в замахе: касание не даёт второго удара
		return info
	if last_hit < 0:
		streak_start = t
		info["new_series"] = true
	last_hit = t
	if not rhythm and t - streak_start >= Cfg.RHYTHM_WINDOW_MS:
		rhythm = true
		rhythm_changed.emit(true)
	var mult := Cfg.RHYTHM_MULT if rhythm else 1
	info["gain"] = base_pay() * mult
	info["rhythm"] = rhythm
	coins += int(info["gain"])
	_progress_order(info)
	if heat >= float(capacity()):
		_start_overheat(t)
		info["overheat_started"] = true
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
	var step := 1
	if sp["flash"]:
		if flash_active():
			step = Cfg.FLASH_BOOST
			info["flash"] = true
		else:
			info["flash_miss"] = true
	if before < int(sp["total"]):
		o["hits"] = mini(int(sp["total"]), before + step)
		if int(o["hits"]) / int(sp["hits_each"]) > before / int(sp["hits_each"]):
			info["part_done"] = true
	if o.get("clean", true) and info.get("new_series", false) and before > 0:
		o["clean"] = false
	# удары в ритме ×2 считаются по всему заказу, в том числе после изготовления деталей
	if info["rhythm"] and int(o.get("rhythm", 0)) < int(sp["rhythm_need"]):
		o["rhythm"] = int(o.get("rhythm", 0)) + 1
	if int(o["hits"]) >= int(sp["total"]) and int(o.get("rhythm", 0)) >= int(sp["rhythm_need"]) \
			and o["status"] == "active":
		o["status"] = "done"           # награда выдаётся ровно один раз — в момент смены статуса
		var bonus := int(sp["clean_bonus"]) if o.get("clean", true) else 0
		coins += int(sp["reward"]) + bonus
		info["order_done"] = id
		info["reward"] = int(sp["reward"]) + bonus
		info["bonus"] = bonus
		order_done.emit(id, int(sp["reward"]) + bonus)


# ---------------------------------------------------------------- заказы
func active_order_id() -> String:
	for id in orders:
		if orders[id]["status"] == "active":
			return id
	return ""


func letter_available(id: String) -> bool:
	var l := Cfg.letter(id)
	if lv["mastery"] < int(l["need_mastery"]):
		return false
	var after := str(l.get("after", ""))
	return after == "" or story_done(after)


## Сколько сюжетных заказов завершено (по ним на полке появляются подарки соседей).
func story_count() -> int:
	var n := 0
	for l in Cfg.LETTERS:
		if int(l.get("story", 0)) > 0 and story_done(l["id"]):
			n += 1
	return n


func mark_puppy_seen() -> void:
	if not puppy_seen:
		puppy_seen = true
		_commit()


func story_done(id: String) -> bool:
	return orders.has(id) and orders[id]["status"] == "done"


## Признаки двора выводятся из завершённых заказов: восстанавливаются после загрузки без повторной награды.
func yard_has(feature: String) -> bool:
	for l in Cfg.LETTERS:
		if str(l.get("yard", "")) == feature:
			return story_done(l["id"])
	return false


## Окно вспышки заказа «Имя мастерской» (по часам заказа: детерминировано).
func flash_active() -> bool:
	var id := active_order_id()
	if id == "" or not Cfg.letter(id).get("flash", false):
		return false
	var o: Dictionary = orders[id]
	var t0: int = int(o.get("t0", -1))
	if t0 < 0:
		return false
	var ph := (now() - t0) % Cfg.FLASH_PERIOD_MS
	return ph >= Cfg.FLASH_PERIOD_MS - Cfg.FLASH_LEN_MS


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
	orders[id] = {"status": "active", "hits": 0, "rhythm": 0, "legacy": false, "clean": true, "t0": now()}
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
			"reward": int(sp["reward"]), "title": l["title"], "hits_each": int(sp["hits_each"]),
			"flash": bool(sp["flash"]), "clean_bonus": int(sp["clean_bonus"]), "clean": bool(o.get("clean", true))}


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
	return int(home.get(branch, 0))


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
		dog_t = 0.0                    # пёс приходит сытым (щенок)
		puppy_seen = true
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
	var d := clampf(dt, 0.0, 1.0)
	dog_t += d
	if before != "gone":                # возраст растёт, пока пёс живёт у кузнеца; кормления на него не влияют
		var a0 := dog_age()
		dog_age_t += d
		if dog_age() != a0:
			dog_event.emit("grew")
			changed.emit()
	var after := dog_state()
	if after != before:
		if after == "hungry":
			dog_event.emit("hungry")
		elif after == "gone":
			dog_event.emit("left")
		changed.emit()


func dog_age() -> int:
	return Cfg.dog_age(dog_age_t)


## Текущая цена корма: растёт вместе с доходом за удар.
func feed_cost() -> int:
	return Cfg.feed_cost(base_pay())


func feed_dog() -> Dictionary:
	if home_level("dog") < 1:
		return {"ok": false, "reason": "nobowl"}
	var cost := feed_cost()
	if coins < cost:
		return {"ok": false, "reason": "funds", "missing": cost - coins}
	var was_gone := dog_state() == "gone"
	coins -= cost
	dog_t = 0.0
	dog_event.emit("returned" if was_gone else "fed")
	_commit()
	return {"ok": true, "returned": was_gone, "cost": cost}


# ---------------------------------------------------------------- сохранение
func _commit() -> void:
	if autosave:
		save_game()
	changed.emit()


func save_game() -> void:
	var data := {"v": SAVE_VERSION, "coins": coins, "lv": lv, "home": home, "dog_t": dog_t, "dog_age_t": dog_age_t, "puppy_seen": puppy_seen,
			"muted": muted, "orders": orders, "seen": seen}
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
	home = Cfg.HOME_DEFAULT.duplicate()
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
	# возраст пса: у владельцев прежнего (взрослого) пса он сохраняется взрослым
	if parsed.has("dog_age_t"):
		dog_age_t = clampf(float(parsed["dog_age_t"]), 0.0, 10000000.0)
	else:
		dog_age_t = Cfg.DOG_ADULT_AT if int(home["dog"]) >= 1 else 0.0
	puppy_seen = bool(parsed.get("puppy_seen", false)) or int(home["dog"]) >= 1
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
				"legacy": bool(po[id].get("legacy", ver < 2 and st == "active")),
				"clean": bool(po[id].get("clean", true)), "t0": now()}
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
	home = Cfg.HOME_DEFAULT.duplicate()
	dog_t = 0.0
	dog_age_t = 0.0
	puppy_seen = false
	orders = {}
	seen = {}
	streak_start = -1
	last_hit = -1
	rhythm = false
	heat = 0.0
	heat_t = -1
	overheat_until = -1
	_commit()
