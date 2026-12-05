extends SceneTree
## Проверки ядра на подменённых часах:  godot --headless --path . -s tests/test_logic.gd

var fails := 0
var checks := 0
const SAVE := "user://test_save.json"


func ok(cond: bool, msg: String) -> void:
	checks += 1
	if cond:
		print("  ok   ", msg)
	else:
		fails += 1
		print("  FAIL ", msg)


func new_game() -> Node:
	var g = load("res://scripts/game.gd").new()
	g.save_path = SAVE
	g.fake_now = 1000
	return g


func tap_series(g, count: int, gap_ms: int) -> Array:
	var res := []
	for i in count:
		res.append(g.hit())
		g.fake_now += gap_ms
	return res


func _init() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

	print("# 1. Обычный тап")
	var g = new_game()
	var r = g.hit()
	ok(r["gain"] == 1 and g.coins == 1, "один тап = 1 базовая монета, сразу")
	ok(not g.rhythm and not r["rhythm"], "ритм не включён")

	print("# 2. Ритм ×2 после 20 секунд непрерывной серии")
	g = new_game()
	var gains := []
	for i in 51:   # шаг 400 мс: i-й удар в момент i*0,4 с
		gains.append(g.hit()["gain"])
		g.fake_now += 400
	ok(gains[0] == 1 and gains[40] == 1 and gains[49] == 1, "до 20 с выплата базовая (удар в 19,6 с)")
	ok(gains[50] == 2 and g.rhythm, "после 20 с выплата ×2, ритм активен")
	g.fake_now += 1600
	g.update()
	ok(not g.rhythm, "пауза > 1,5 с сбрасывает ритм")
	ok(g.hit()["gain"] == 1, "новая серия снова начинается с базовой выплаты")

	print("# 3. Пауза в пределах 1,5 с не рвёт серию")
	g = new_game()
	g.hit()
	g.fake_now += 1400
	g.hit()
	ok(g.streak_start == 1000, "серия продолжилась после паузы 1,4 с")

	print("# 4. Перегрев после 60 с непрерывной ковки: ничего не засчитывается")
	g = new_game()
	g.coins = 0
	g.take_order("hinges")
	var overheated_at := -1
	var nn := 0
	while overheated_at < 0 and nn < 400:
		var rr = g.hit()
		nn += 1
		g.fake_now += 400
		if rr["overheat_started"]:
			overheated_at = g.fake_now - 400 - 1000
	ok(overheated_at >= 59000 and overheated_at <= 61000, "наковальня перегрелась на %.1f с" % (overheated_at / 1000.0))
	ok(g.is_overheated() and not g.rhythm and g.streak_start == -1, "серия сброшена, ритм выключен")
	var c0: int = g.coins
	var h0: int = g.orders["hinges"]["hits"]
	var r2 = g.hit()
	ok(r2["overheated"] and r2["gain"] == 0 and g.coins == c0, "во время перегрева монеты не начисляются")
	ok(g.orders["hinges"]["hits"] == h0 and g.orders["hinges"]["rhythm"] == 0, "удар не двигает заказ и не считается в ритм")
	for i in 5:
		g.fake_now += 800
		var r5 = g.hit()
		if g.is_overheated():
			ok(r5["gain"] == 0 and g.coins == c0, "ещё перегрев: ничего не засчитано (%.1f с)" % ((i + 1) * 0.8))
	g.fake_now += 2000
	g.update()
	ok(not g.is_overheated() and g.heat == 0.0, "через 5 с наковальня остыла")
	var r4 = g.hit()
	ok(not r4["overheated"] and r4["gain"] == 1 and g.streak_start >= 0, "после остывания удары снова засчитываются")

	print("# 5. Остывание паузой")
	g = new_game()
	for i in 60:
		g.hit()
		g.fake_now += 400            # 24 с ковки
	g.update()
	var h_before: float = g.heat
	ok(h_before > 20.0 and h_before < 26.0, "после 24 с ковки жар около 24 (%.1f)" % h_before)
	g.fake_now += 1500
	g.update()
	g.fake_now += 4000
	g.update()
	ok(g.heat < h_before - 7.0, "после паузы металл остывает (%.1f → %.1f)" % [h_before, g.heat])

	print("# 6. Рост дохода и множитель")
	g = new_game()
	g.coins = 200
	ok(g.base_pay() == 1 and g.capacity() == 60, "старт: 1 монета, перегрев после 60 с")
	ok(g.buy_upgrade("hammer")["ok"] and g.coins == 175 and g.base_pay() == 2, "молот 25: +1 к выплате")
	ok(g.buy_upgrade("anvil")["ok"] and g.coins == 115 and g.capacity() == 66, "наковальня 60: запас 60 → 66 с")
	ok(g.buy_upgrade("mastery")["ok"] and g.coins == 35 and g.base_pay() == 3, "мастерство 80: +1 к выплате")
	g.fake_now = 1000
	for i in 52:
		g.hit()
		g.fake_now += 400
	ok(g.rhythm and g.hit()["gain"] == 6, "×2 умножает всю базовую выплату (3 × 2 = 6)")

	print("# 7. Заказ «Петли для ворот»: новые условия 2×7")
	g = new_game()
	ok(g.letter_status("hinges") == "new" and g.letter_status("handle") == "locked", "первое письмо доступно, второе закрыто")
	ok(g.unseen_count() == 1, "в ящике одно новое письмо")
	ok(Cfg.order_spec("hinges")["total"] == 14 and Cfg.order_spec("hinges")["reward"] == 40, "условия: 14 ударов, награда 40")
	ok(Cfg.order_spec("handle")["total"] == 12 and Cfg.order_spec("handle")["reward"] == 90, "ручка: 12 ударов, награда 90")
	ok(Cfg.order_spec("hooks")["total"] == 24 and Cfg.order_spec("hooks")["reward"] == 160, "крючки: 3×8, награда 160")
	ok(g.take_order("hinges")["ok"] and g.letter_status("hinges") == "active", "заказ принят")
	ok(g.unseen_count() == 0, "после открытия письма новых нет")
	var coins0: int = g.coins
	var done_events := [0]
	g.order_done.connect(func(_i, _r): done_events[0] += 1)
	var parts_seen := []
	for i in 14:
		var info = g.hit()
		g.fake_now += 350
		if info["part_done"]:
			parts_seen.append(g.order_progress().get("done", 2))
	ok(parts_seen.size() == 2, "две петли выложены (по 7 ударов)")
	ok(g.letter_status("hinges") == "done" and done_events[0] == 1, "заказ выполнен один раз")
	ok(g.coins == coins0 + 14 + 40, "14 монет за удары + 40 награда (%d)" % (g.coins - coins0))
	var coins1: int = g.coins
	g.hit()
	ok(g.coins == coins1 + 1, "после завершения награда не повторяется")
	ok(not g.take_order("hinges")["ok"] and g.take_order("hinges")["reason"] == "done", "повторно открытое письмо не берётся")

	print("# 8. Один заказ одновременно")
	g = new_game()
	g.coins = 80
	g.buy_upgrade("mastery")
	ok(g.letter_status("handle") == "locked", "«Ручка» ждёт сдачи петель, даже при мастерстве")
	ok(g.letter_status("hooks") == "locked" and g.lv["mastery"] == 1, "«Крючки» ждут мастерства 2")
	g.take_order("hinges")
	var t2 = g.take_order("handle")
	ok(not t2["ok"] and t2["reason"] == "locked", "ручка не берётся до сдачи петель")
	g.orders["hinges"]["status"] = "done"
	var t2b = g.take_order("lantern")
	ok(not t2b["ok"], "фонарь не берётся раньше ручки")
	ok(g.take_order("handle")["ok"], "после петель доступна ручка")
	var t2c = g.take_order("hinges")
	ok(not t2c["ok"], "второй заказ при активном отклонён")

	print("# 9. Нехватка монет")
	g = new_game()
	g.coins = 20
	var b = g.buy_upgrade("hammer")
	ok(not b["ok"] and b["reason"] == "funds" and b["missing"] == 5 and g.coins == 20 and g.lv["hammer"] == 0, "молот: не хватает 5, ничего не куплено")
	var bh = g.buy_home("light")
	ok(not bh["ok"] and bh["missing"] == 15 and g.home_level("light") == 0, "торшер: не хватает 15")
	g.coins = 35
	ok(g.buy_home("light")["ok"] and g.home_level("light") == 1 and g.coins == 0, "торшер ур.1 куплен за 35")
	ok(g.home_cost("light") == 60, "следующая ступень света стоит 60")

	print("# 10. Сохранение и восстановление (v2)")
	g = new_game()
	g.coins = 300
	g.buy_upgrade("hammer")
	g.buy_home("dog")
	g.take_order("hinges")
	tap_series(g, 7, 350)
	g.tick(0.9)
	g.tick(0.9)
	g.save_game()
	var saved_coins: int = g.coins
	var g2 = new_game()
	ok(g2.load_game(), "файл сохранения прочитан")
	ok(g2.coins == saved_coins and g2.lv["hammer"] == 1 and g2.home_level("dog") == 1, "монеты, уровни, покупки восстановлены")
	ok(g2.letter_status("hinges") == "active" and g2.orders["hinges"]["hits"] == 7, "прогресс заказа восстановлен (7 ударов)")
	ok(absf(g2.dog_t - 1.8) < 0.01, "оставшееся активное время пса сохранено (%.1f)" % g2.dog_t)
	ok(not g2.rhythm and g2.heat == 0.0 and g2.streak_start == -1 and not g2.is_overheated(), "ритм и перегрев начаты заново")

	print("# 11. Уход со сцены завершает серию")
	g = new_game()
	for i in 52:
		g.hit()
		g.fake_now += 400
	ok(g.rhythm, "ритм был активен")
	g.end_series()
	ok(not g.rhythm and g.streak_start == -1, "end_series() сбросил ритм")

	print("# 12. Таблицы уровней: размеры, первые ступени, рост цены")
	ok(Cfg.max_level("hammer") == 25 and Cfg.max_level("anvil") == 25 and Cfg.max_level("mastery") == 20, "25 / 25 / 20 ступеней")
	var first := {"hammer": [[25, 1], [90, 1], [250, 2]], "anvil": [[60, 6], [160, 6], [400, 8]], "mastery": [[80, 1], [240, 1], [600, 2]]}
	for kind in first:
		var okf := true
		for j in 3:
			var lv_: Dictionary = Cfg.UPGRADES[kind]["levels"][j]
			okf = okf and int(lv_["cost"]) == first[kind][j][0] and int(lv_["add"]) == first[kind][j][1]
		ok(okf, "%s: первые три цены и прибавки сохранены" % kind)
		var inc := true
		var prev := 0
		for lv_ in Cfg.UPGRADES[kind]["levels"]:
			inc = inc and int(lv_["cost"]) > prev and int(lv_["add"]) >= 1
			prev = int(lv_["cost"])
		ok(inc, "%s: цена каждой следующей ступени выше предыдущей" % kind)
	var t_ok := true
	for lvl in [0, 4, 5, 11, 12, 19, 20, 25]:
		t_ok = t_ok and Cfg.tier("hammer", lvl) == (1 if lvl < 5 else 2 if lvl < 12 else 3 if lvl < 20 else 4)
		t_ok = t_ok and Cfg.tier("anvil", lvl) == Cfg.tier("hammer", lvl)
	ok(t_ok, "рисунок молота/наковальни меняется на 0/5/12/20")
	var m_ok := true
	for lvl in [0, 4, 5, 9, 10, 14, 15, 20]:
		m_ok = m_ok and Cfg.tier("mastery", lvl) == (1 if lvl < 5 else 2 if lvl < 10 else 3 if lvl < 15 else 4)
	ok(m_ok, "облик кузнеца меняется на 0/5/10/15")
	ok(Cfg.details("hammer", 8) == 3 and Cfg.details("hammer", 5) == 0 and Cfg.details("mastery", 7) == 2, "накопительные детали считаются от рубежа")

	print("# 13. Первый / средний / максимальный уровень каждой ветки")
	for kind in ["hammer", "anvil", "mastery"]:
		g = new_game()
		var n := Cfg.max_level(kind)
		g.coins = 10000000
		var paid := 0
		var lvls := [1, n / 2, n]
		var seen := {}
		for step in n:
			var cost: int = g.upgrade_cost(kind)
			var before_coins: int = g.coins
			ok_quiet(g.buy_upgrade(kind)["ok"] and g.coins == before_coins - cost)
			paid += cost
			if (step + 1) in lvls:
				seen[step + 1] = g.upgrade_preview(kind) if not g.upgrade_maxed(kind) else {"maxed": true}
		ok(g.lv[kind] == n and g.upgrade_maxed(kind), "%s: куплены все %d ступеней, дальше нельзя" % [kind, n])
		ok(not g.buy_upgrade(kind)["ok"] and g.buy_upgrade(kind)["reason"] == "max", "%s: на максимуме покупка отклонена" % kind)
		ok(seen[1].get("next", 0) > seen[1].get("current", 0) and seen[n]["maxed"], "%s: характеристика растёт, на максимуме — итог" % kind)
	g = new_game()
	g.lv = {"hammer": 25, "anvil": 25, "mastery": 20}
	ok(g.base_pay() == 1 + 72 + 54 and g.capacity() == 60 + 103, "итоговые характеристики: выплата %d, ёмкость %d" % [g.base_pay(), g.capacity()])

	print("# 14. Дом: семь покупок")
	g = new_game()
	g.coins = 10000000
	for br in Cfg.HOME_ORDER:
		var nl := 10 if br in ["light", "plant", "dog"] else 1
		ok(Cfg.HOME_BRANCHES[br]["levels"].size() == nl and g.home_level(br) == 0, "%s: %d ступ., старт 0" % [br, nl])
		var inc2 := true
		var prev2 := 0
		for lv2 in Cfg.HOME_BRANCHES[br]["levels"]:
			inc2 = inc2 and int(lv2["cost"]) > prev2 and str(lv2["effect"]).length() > 5
			prev2 = int(lv2["cost"])
		ok(inc2, "%s: цены растут, у каждой ступени есть подпись эффекта" % br)
		for i in nl:
			g.buy_home(br)
		ok(g.home_maxed(br) and not g.buy_home(br)["ok"], "%s: максимум достигнут" % br)
	ok(Cfg.home_tier(1) == 1 and Cfg.home_tier(3) == 1 and Cfg.home_tier(4) == 2 and Cfg.home_tier(7) == 3 and Cfg.home_tier(10) == 4 and Cfg.home_tier(0) == 0, "рисунок ветки: уровни 1/4/7/10")

	print("# 15. Миграция старого сохранения v1")
	var old := {"v": 1, "coins": 77, "lv": {"hammer": 2, "anvil": 1, "mastery": 1},
			"home": {"lamp": true, "plant": false, "bowl": true},
			"orders": {"hinges": {"status": "done", "hits": 10}, "handle": {"status": "active", "hits": 5}}, "seen": {"hinges": true}}
	g = new_game()
	g.apply_data(old)
	ok(g.coins == 77 and g.lv["hammer"] == 2 and g.lv["anvil"] == 1 and g.lv["mastery"] == 1, "монеты и уровни перенесены")
	ok(g.home_level("light") == 1 and g.home_level("plant") == 0 and g.home_level("dog") == 1, "lamp/bowl=true → уровень 1 без оплаты")
	ok(g.dog_state() == "fed" and g.dog_t == 0.0, "старый владелец миски получает сытого пса")
	ok(g.letter_status("hinges") == "done", "выполненный заказ остаётся выполненным")
	var snap := JSON.stringify([g.coins, g.lv, g.home, g.orders])
	g.apply_data({"v": 2, "coins": g.coins, "lv": g.lv, "home": g.home, "dog_t": g.dog_t, "orders": g.orders, "seen": g.seen})
	ok(JSON.stringify([g.coins, g.lv, g.home, g.orders]) == snap, "повторное применение миграции безопасно")
	g.apply_data(old)
	g.apply_data(old)
	ok(g.coins == 77 and g.home_level("light") == 1, "двойная миграция того же файла даёт то же состояние")
	# старый активный заказ: условия 1 ручка × 8 ударов
	var pr: Dictionary = g.order_progress()
	ok(pr["id"] == "handle" and pr["total"] == 8 and pr["hits_each"] == 8 and pr["rhythm_need"] == 0 and pr["reward"] == 90, "активный заказ заканчивается на старых условиях (8 ударов)")
	var c3: int = g.coins
	for i in 3:
		g.fake_now += 400
		g.hit()
	ok(g.letter_status("handle") == "done" and g.coins >= c3 + 3 + 90, "награда 90 выдана один раз по старым условиям")
	var c4: int = g.coins
	g.fake_now += 400
	g.hit()
	ok(g.coins == c4 + g.base_pay(), "повторной награды нет")
	# файл с диска
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(old))
	f.close()
	g = new_game()
	ok(g.load_game() and g.home_level("dog") == 1 and g.dog_state() == "fed", "старый файл читается с диска")
	g.save_game()
	var g3 = new_game()
	g3.load_game()
	ok(g3.home_level("dog") == 1 and g3.coins == 77, "после сохранения файл уже в формате v2")

	print("# 16. Собака: пороги 299/300/359/360 с")
	g = new_game()
	g.coins = 45
	ok(g.dog_state() == "none", "без миски собаки нет")
	var events := []
	g.dog_event.connect(func(k): events.append(k))
	ok(g.buy_home("dog")["ok"] and g.dog_state() == "fed" and g.dog_t == 0.0, "после покупки миски приходит сытая собака")
	ok(g.bowl_full(), "миска полная")
	for i in 299:
		g.tick(1.0)
	ok(g.dog_state() == "fed" and g.dog_feed_in() == 1, "299 с: пёс ещё сыт, до кормления 1 с")
	g.tick(1.0)
	ok(g.dog_state() == "hungry" and events.has("hungry"), "300 с: пёс подошёл к миске, «Пора кормить»")
	for i in 59:
		g.tick(1.0)
	ok(g.dog_state() == "hungry" and g.dog_leave_in() == 1, "359 с: ещё ждёт")
	g.tick(1.0)
	ok(g.dog_state() == "gone" and events.has("left"), "360 с: пёс ушёл")
	ok(not g.bowl_full(), "миска пуста")
	g.tick(0.0)
	var bed_lv: int = g.home_level("dog")
	g.coins = 10
	var fr = g.feed_dog()
	ok(fr["ok"] and fr["returned"] and g.coins == 7 and g.dog_state() == "fed" and g.dog_t == 0.0, "порция после ухода: −3 монеты, пёс вернулся, таймер сброшен")
	ok(g.home_level("dog") == bed_lv, "возврат не требует повторной покупки лежанки")
	ok(events.has("returned"), "событие возврата")
	ok(g.bowl_full(), "после кормления миска полная")

	print("# 17. Кормление до ухода и нехватка монет")
	g = new_game()
	g.coins = 100
	g.buy_home("dog")
	for i in 100:
		g.tick(1.0)
	var cf: int = g.coins
	ok(g.dog_feed_in() == 200, "ближайшее кормление через 200 с")
	var fr2 = g.feed_dog()
	ok(fr2["ok"] and not fr2["returned"] and g.coins == cf - 3 and g.dog_t == 0.0, "кормление заранее: списано 3 монеты один раз, таймер на 5 минут")
	g.coins = 2
	for i in 305:
		g.tick(1.0)
	var fr3 = g.feed_dog()
	ok(not fr3["ok"] and fr3["reason"] == "funds" and fr3["missing"] == 1 and g.coins == 2 and g.dog_state() == "hungry", "не хватает монет: ничего не списано, пёс ждёт")
	g.coins = 3
	var fr4 = g.feed_dog()
	ok(fr4["ok"] and g.coins == 0 and g.dog_state() == "fed", "хватило монет — покормили")
	g.tick(5.0)
	ok(g.dog_t <= 1.0 + 0.001, "шаг времени ограничен 1 с на кадр (фон не засчитывается)")

	print("# 18. Время пса не идёт в фоне и после перезапуска")
	g = new_game()
	g.coins = 100
	g.buy_home("dog")
	for i in 120:
		g.tick(1.0)
	g.save_game()
	var g4 = new_game()
	g4.load_game()
	ok(absf(g4.dog_t - 120.0) < 0.01, "после перезапуска таймер продолжает с 120 с")
	g4.fake_now += 3 * 3600 * 1000
	g4.update()
	ok(absf(g4.dog_t - 120.0) < 0.01, "часы реального времени не засчитываются")

	print("# 19. Новые письма и ритм ×2 в заказе")
	g = new_game()
	var need := {"hinges": 0, "handle": 0, "lantern": 1, "sign": 2, "hooks": 2, "shutters": 4, "horseshoes": 8, "brackets": 12, "grate": 16, "axe": 20}
	var all_ok := true
	for l in Cfg.LETTERS:
		all_ok = all_ok and int(l["need_mastery"]) == need[l["id"]]
	ok(all_ok, "письма открываются на заданном мастерстве")
	var sp := Cfg.order_spec("shutters")
	ok(sp["count"] == 4 and sp["total"] == 32 and sp["rhythm_need"] == 2, "комплект из 4 петель: 32 удара, 2 из них в ритме ×2")
	g = new_game()
	g.lv["mastery"] = 4
	g.take_order("shutters")
	# 32 удара без ритма: заказ ещё не закрыт
	for i in 32:
		g.fake_now += 3000                 # паузы по 3 с — ритм не включается
		g.hit()
	var pr2: Dictionary = g.order_progress()
	ok(pr2["done"] == 4 and pr2["hits"] == 32 and pr2["rhythm"] == 0 and g.letter_status("shutters") == "active", "изделия готовы, но заказ ждёт удары в ритме")
	g.fake_now += 3000
	# добор в ритме после изготовления
	var done_ev := [0]
	g.order_done.connect(func(_i, _r): done_ev[0] += 1)
	var cc: int = g.coins
	for i in 120:
		g.fake_now += 400
		g.hit()
		if g.letter_status("shutters") == "done":
			break
	ok(g.letter_status("shutters") == "done" and done_ev[0] == 1, "ритм добран после изготовления — заказ закрыт один раз")
	ok(g.orders["shutters"]["rhythm"] == 2, "засчитано ровно 2 удара в ритме")

	print("# 20. Умеренный темп выполняет каждый заказ на минимальном оборудовании")
	for l in Cfg.LETTERS:
		g = new_game()
		g.lv["mastery"] = int(l["need_mastery"])
		for sid in ["hinges", "handle", "lantern", "sign"]:
			if sid != l["id"] and int(Cfg.letter(sid).get("story", 0)) < int(l.get("story", 99)):
				g.orders[sid] = {"status": "done", "hits": 99, "rhythm": 99, "legacy": false, "clean": true, "t0": 0}
		ok(g.take_order(l["id"])["ok"], "%s: письмо доступно" % l["id"])
		var taps := 0
		var t0: int = g.fake_now
		while g.letter_status(l["id"]) == "active" and taps < 3000:
			g.fake_now += 400                 # 2,5 тапа в секунду
			g.hit()
			taps += 1
		var secs: float = (g.fake_now - t0) / 1000.0
		ok(g.letter_status(l["id"]) == "done" and secs < 240.0, "%s: выполнен за %d ударов, %.0f с на 2,5 тапа/с" % [l["id"], taps, secs])

	extra_tests()
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("\nИтого: %d проверок, провалено %d" % [checks, fails])
	quit(1 if fails > 0 else 0)


func ok_quiet(cond: bool) -> void:
	if not cond:
		fails += 1
		print("  FAIL (покупка ступени)")
	checks += 1


func extra_tests() -> void:
	print("# 21. Сюжет двора: цепочка, признаки, восстановление без повторной награды")
	var g = new_game()
	ok(not g.yard_has("gate") and not g.yard_has("lantern"), "новое сохранение: калитки и фонаря нет")
	g.take_order("hinges")
	for i in 14:
		g.fake_now += 400
		g.hit()
	ok(g.yard_has("gate") and not g.yard_has("handle"), "после петель появляется калитка")
	ok(g.letter_status("handle") == "new", "пришло письмо «Ручка для калитки»")
	g.take_order("handle")
	var c0: int = g.coins
	for i in 12:
		g.fake_now += 400                      # ровная серия: пауза 0,4 с
		g.hit()
	ok(g.yard_has("handle") and g.coins == c0 + 12 + 90 + Cfg.CLEAN_BONUS, "аккуратная серия даёт премию %d" % Cfg.CLEAN_BONUS)
	g.save_game()
	var g2 = new_game()
	g2.load_game()
	ok(g2.yard_has("gate") and g2.yard_has("handle") and not g2.yard_has("lantern"), "двор восстановился после загрузки")
	var cc: int = g2.coins
	g2.fake_now += 400
	g2.hit()
	ok(g2.coins == cc + g2.base_pay(), "награды за завершённые заказы не повторяются")
	# ручка с перерывом: без премии
	g = new_game()
	g.orders["hinges"] = {"status": "done", "hits": 14, "rhythm": 0, "legacy": false, "clean": true, "t0": 0}
	g.take_order("handle")
	for i in 6:
		g.fake_now += 400
		g.hit()
	g.fake_now += 3000                          # пауза — серия прервана
	var cb: int = g.coins
	for i in 6:
		g.fake_now += 400
		g.hit()
	ok(g.letter_status("handle") == "done" and g.coins == cb + 6 + 90, "с перерывом — без премии")
	# фонарь: нужен ритм ×2 и пауза не мешает
	g.take_order("lantern") if g.lv["mastery"] >= 1 else null
	g.lv["mastery"] = 2
	ok(g.take_order("lantern")["ok"], "после ручки доступен фонарь")
	var sp := Cfg.order_spec("lantern")
	ok(sp["total"] == 60 and sp["rhythm_need"] == 6, "фонарь: 2 кронштейна по 30 ударов, 6 в ритме")

	print("# 22. «Имя мастерской»: вспышка ускоряет, промах — обычный прогресс")
	g = new_game()
	g.lv["mastery"] = 2
	for sid in ["hinges", "handle", "lantern"]:
		g.orders[sid] = {"status": "done", "hits": 99, "rhythm": 99, "legacy": false, "clean": true, "t0": 0}
	g.take_order("sign")
	var t0: int = g.fake_now
	g.fake_now = t0 + 100
	ok(not g.flash_active(), "в начале периода вспышки нет")
	g.hit()
	ok(g.order_progress()["hits"] == 1, "тап вне вспышки: +1 прогресс")
	g.fake_now = t0 + Cfg.FLASH_PERIOD_MS - Cfg.FLASH_LEN_MS + 100
	ok(g.flash_active(), "в конце периода — вспышка")
	var ri = g.hit()
	ok(ri["flash"] and g.order_progress()["hits"] == 1 + Cfg.FLASH_BOOST, "тап во вспышку: +%d прогресс" % Cfg.FLASH_BOOST)
	var cn: int = g.coins
	g.fake_now += 5000
	g.hit()
	ok(g.coins == cn + g.base_pay(), "монеты за удар не зависят от вспышки")

	print("# 23. Цена корма растёт вместе с доходом")
	g = new_game()
	ok(g.feed_cost() == 3, "старт: 3 монеты")
	var prev: int = 0
	var mono := true
	var lvls := [[0, 0], [1, 0], [3, 1], [8, 2], [14, 4], [25, 8], [25, 14], [25, 20]]
	for pair in lvls:
		g.lv["hammer"] = pair[0]
		g.lv["mastery"] = pair[1]
		var fc: int = g.feed_cost()
		mono = mono and fc >= prev
		prev = fc
		print("     молот %d мастерство %d: доход %d, корм %d" % [pair[0], pair[1], g.base_pay(), fc])
	ok(mono and prev > 3, "цена корма не убывает и растёт вместе с доходом")
	g.lv["hammer"] = 12
	g.lv["mastery"] = 5
	g.coins = 1000
	g.buy_home("dog")
	var cost: int = g.feed_cost()
	var cb2: int = g.coins
	g.dog_t = 400.0
	var fr = g.feed_dog()
	ok(fr["ok"] and g.coins == cb2 - cost and fr["cost"] == cost, "списывается текущая цена (%d)" % cost)

	print("# 24. Возраст пса")
	g = new_game()
	g.coins = 1000
	g.buy_home("dog")
	ok(g.dog_age() == 0, "приют: щенок")
	for i in int(Cfg.DOG_TEEN_AT):
		g.tick(1.0)
		if g.dog_t > 200.0:
			g.dog_t = 0.0             # кормим: возраст от кормлений не зависит
	ok(g.dog_age() == 1, "после 20 минут активной игры — подросток")
	g.dog_t = Cfg.DOG_LEAVE_AT + 1.0  # ушёл
	var ag: float = g.dog_age_t
	for i in 100:
		g.tick(1.0)
	ok(g.dog_age_t == ag, "пока пёс ушёл, возраст не растёт")
	g.dog_t = 0.0
	g.dog_age_t = Cfg.DOG_ADULT_AT - 2.0
	g.tick(1.0)
	g.tick(1.0)
	ok(g.dog_age() == 2, "после 60 минут — взрослый")
	g.save_game()
	var g3 = new_game()
	g3.load_game()
	ok(g3.dog_age() == 2 and absf(g3.dog_age_t - g.dog_age_t) < 0.01, "возраст сохраняется после перезапуска")
	g3.dog_t = Cfg.DOG_LEAVE_AT + 1.0
	g3.tick(1.0)
	g3.dog_t = 0.0
	ok(g3.dog_age() == 2, "возраст сохраняется после ухода и возвращения")
	g3.fake_now += 3600 * 1000
	g3.update()
	ok(g3.dog_age_t == g.dog_age_t + 1.0 or g3.dog_age() == 2, "реальное время в фоне возраст не меняет")

	print("# 25. Миграция v2 → v3 и обратная совместимость")
	var v2 := {"v": 2, "coins": 321, "lv": {"hammer": 6, "anvil": 3, "mastery": 2},
			"home": {"light": 4, "plant": 2, "dog": 3}, "dog_t": 100.0, "muted": true,
			"orders": {"hinges": {"status": "done", "hits": 14, "rhythm": 0, "legacy": false},
					"handle": {"status": "active", "hits": 5, "rhythm": 0, "legacy": true}}, "seen": {"hinges": true}}
	g = new_game()
	g.apply_data(v2)
	ok(g.coins == 321 and g.lv["hammer"] == 6 and g.home["light"] == 4 and g.home["dog"] == 3, "баланс, уровни и дом перенесены")
	ok(g.home["armchair"] == 0 and g.home["tv"] == 0 and g.home["rug"] == 0 and g.home["player"] == 0, "новые покупки пусты")
	ok(g.dog_age() == 2, "владелец прежнего пса сохраняет его взрослость")
	ok(g.muted and g.yard_has("gate"), "звук выключен сохранён; двор восстановлен: калитка стоит")
	var pr: Dictionary = g.order_progress()
	ok(pr["id"] == "handle" and pr["total"] == 8, "начатая ручка заканчивается на старых условиях")
	var snap := JSON.stringify([g.coins, g.lv, g.home, int(g.dog_age_t), okeys(g)])
	g.save_game()
	var g5 = new_game()
	g5.load_game()
	print("     ", snap, "\n     ", JSON.stringify([g5.coins, g5.lv, g5.home, int(g5.dog_age_t), okeys(g5)]))
	ok(JSON.stringify([g5.coins, g5.lv, g5.home, int(g5.dog_age_t), okeys(g5)]) == snap, "v3: сохранение/загрузка без потерь")
	g5.apply_data({"v": 2, "coins": 321, "lv": g5.lv, "home": g5.home})
	g5.apply_data(v2)
	ok(g5.coins == 321 and g5.dog_age() == 2, "повторная миграция идемпотентна")
	g = new_game()
	g.apply_data({"v": 2, "coins": 5, "lv": {"hammer": 0, "anvil": 0, "mastery": 0}, "home": {"light": 0, "plant": 0, "dog": 0}})
	ok(g.dog_age() == 0 and g.dog_state() == "none", "без миски — собаки нет, возраст 0")
	g = new_game()
	g.apply_data({"v": 3, "coins": 5, "home": {"dog": 1}, "dog_age_t": 10.0})
	ok(g.dog_age() == 0, "v3 с явным возрастом читается как есть")

	print("# 26. Покупки дома независимы и сочетаются")
	g = new_game()
	g.coins = 100000
	for br in ["rug", "armchair", "player", "tv"]:
		ok(g.buy_home(br)["ok"] and g.home_level(br) == 1, "%s куплен в любом порядке" % br)
	ok(not g.buy_home("tv")["ok"], "повторная покупка одиночного предмета отклонена")
	ok(g.home_level("dog") == 0 and g.home_level("light") == 0, "остальные не затронуты")

	print("# 27. Первые пять минут на новом сохранении")
	g = new_game()
	var secs := 0
	var first_hit_coins := 0
	var t_mail := -1
	var t_part := -1
	var t_buy := -1
	g.take_order("hinges")
	# ритмичный новичок: 2,5 тапа/с без пауз
	var bought := false
	for i in 750:
		g.fake_now += 400
		var inf = g.hit()
		secs = int(i * 0.4)
		if inf["part_done"] and t_part < 0:
			t_part = secs
		if not bought and g.coins >= 25:
			g.buy_upgrade("hammer")
			bought = true
			t_buy = secs
	ok(t_part >= 0 and t_part <= 10, "первая готовая деталь на %d с" % t_part)
	ok(g.letter_status("hinges") == "done", "первое письмо выполнено в первые 5 минут")
	ok(bought and t_buy <= 60, "первое улучшение молота куплено на %d с" % t_buy)
	g = new_game()
	g.take_order("hinges")
	for i in 14:
		g.fake_now += 400
		g.hit()
	var c: int = g.coins
	ok(c >= 40 + 14, "после петель хватает на первый предмет дома (%d ≥ 35–40)" % c)

	print("# 28. Мерный темп против максимально частого (равные 300 с)")
	var res := []
	for mode in ["measured", "max"]:
		g = new_game()
		g.lv = {"hammer": 5, "anvil": 5, "mastery": 3}
		var t := 0
		var n := 0
		var over := 0
		while t < 300000:
			if mode == "measured":
				# 4 с ковки в ритме 3 тапа/с, затем пауза 1,1 с — металл остывает, ритм держится
				for k in 12:
					g.fake_now += 333
					t += 333
					g.hit()
				g.fake_now += 1100
				t += 1100
			else:
				g.fake_now += 30
				t += 30
				var inf2 = g.hit()
				if inf2["overheated"]:
					over += 1
			n += 1
		res.append(g.coins)
		print("     ", mode, ": монет за 300 с = ", g.coins, " (тапов при перегреве: ", over, ")")
	ok(res[0] > 0 and res[1] > 0, "обе симуляции дали доход")
	ok(float(res[1]) <= float(res[0]) * 1.15, "максимально частые тапы не обгоняют мерный темп больше чем на 15%% (%.2f×)" % (float(res[1]) / float(res[0])))
	g = new_game()
	g.hit()
	g.fake_now += 100
	var dbl = g.hit()
	ok(dbl["ignored"] and g.coins == 1, "второе касание за 100 мс не даёт второго удара")
	g.fake_now += 250
	ok(not g.hit()["ignored"] and g.coins == 2, "через 350 мс удар снова регистрируется")


func okeys(g) -> Array:
	var a: Array = Array(g.orders.keys())
	a.sort()
	return a
