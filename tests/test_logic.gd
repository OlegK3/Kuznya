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
	ok(g.heat > 0.0, "удар нагревает наковальню")

	print("# 2. Ритм ×2 после 5 секунд серии")
	g = new_game()
	var gains := []
	for i in 14:   # 14 ударов с шагом 400 мс = 5,2 с, нагрев ≤ ёмкости
		gains.append(g.hit()["gain"])
		g.fake_now += 400
	ok(gains[0] == 1 and gains[10] == 1 and gains[12] == 1, "до 5 с выплата базовая")
	ok(gains[13] == 2 and g.rhythm, "после 5 с выплата ×2, ритм активен")
	g.fake_now += 1600
	g.update()
	ok(not g.rhythm, "пауза > 1,5 с сбрасывает ритм")
	ok(g.hit()["gain"] == 1, "новая серия снова начинается с базовой выплаты")

	print("# 3. Пауза ровно в пределах 1,5 с не рвёт серию")
	g = new_game()
	g.hit()
	g.fake_now += 1400
	g.hit()
	ok(g.streak_start == 1000, "серия продолжилась после паузы 1,4 с")

	print("# 4. Перегрев")
	g = new_game()
	var rs := tap_series(g, 11, 50)
	ok(not g.is_overheated(), "11 быстрых ударов — ещё без перегрева (ёмкость 12)")
	rs = tap_series(g, 3, 50)
	ok(g.is_overheated() and (rs[0]["overheat_started"] or rs[1]["overheat_started"]), "12–13-й быстрый удар заполняет шкалу")
	ok(not g.rhythm and g.streak_start == -1, "при перегреве серия сброшена")
	var c0: int = g.coins
	var r2 = g.hit()
	ok(r2["overheated"] and r2["gain"] == 1 and g.coins == c0 + 1, "во время перегрева — базовая выплата за удар")
	g.fake_now += 2800
	var r3 = g.hit()
	ok(g.is_overheated() and r3["gain"] == 1, "ещё перегрев через 2,9 с после его начала")
	g.fake_now += 400
	g.update()
	ok(not g.is_overheated() and g.heat == 0.0, "через 3 с наковальня остыла")
	var r4 = g.hit()
	ok(not r4["overheated"] and g.streak_start >= 0, "после остывания разрешена новая серия")

	print("# 5. Остывание по времени")
	g = new_game()
	tap_series(g, 6, 100)
	var h_before: float = g.heat
	g.fake_now += 2000
	g.update()
	ok(g.heat < h_before and g.heat >= 0.0, "после паузы металл остывает (%.1f → %.1f)" % [h_before, g.heat])

	print("# 6. Рост дохода и множитель")
	g = new_game()
	g.coins = 200
	ok(g.base_pay() == 1 and g.capacity() == 12, "старт: 1 монета, ёмкость 12")
	ok(g.buy_upgrade("hammer")["ok"] and g.coins == 175 and g.base_pay() == 2, "молот 25: +1 к выплате")
	ok(g.buy_upgrade("anvil")["ok"] and g.coins == 115 and g.capacity() == 18, "наковальня 60: ёмкость 12 → 18")
	ok(g.buy_upgrade("mastery")["ok"] and g.coins == 35 and g.base_pay() == 3, "мастерство 80: +1 к выплате")
	g.fake_now = 1000
	for i in 14:
		g.hit()
		g.fake_now += 400
	g.fake_now -= 400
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
	ok(g.letter_status("handle") == "new", "мастерство открыло письмо «Ручка»")
	g.take_order("hinges")
	var t2 = g.take_order("handle")
	ok(not t2["ok"] and t2["reason"] == "busy", "второй заказ при активном отклонён")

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
	tap_series(g, 7, 300)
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
	for i in 14:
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
	ok(g.base_pay() == 1 + 72 + 54 and g.capacity() == 12 + 103, "итоговые характеристики: выплата %d, ёмкость %d" % [g.base_pay(), g.capacity()])

	print("# 14. Дом: 3 ветки по 10 ступеней")
	g = new_game()
	g.coins = 10000000
	for br in Cfg.HOME_ORDER:
		ok(Cfg.HOME_BRANCHES[br]["levels"].size() == 10 and g.home_level(br) == 0, "%s: 10 ступеней, старт 0" % br)
		var inc2 := true
		var prev2 := 0
		for lv2 in Cfg.HOME_BRANCHES[br]["levels"]:
			inc2 = inc2 and int(lv2["cost"]) > prev2 and str(lv2["effect"]).length() > 5
			prev2 = int(lv2["cost"])
		ok(inc2, "%s: цены растут, у каждой ступени есть подпись эффекта" % br)
		for i in 10:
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
	var need := {"hinges": 0, "handle": 1, "hooks": 2, "shutters": 4, "horseshoes": 8, "brackets": 12, "grate": 16, "axe": 20}
	var all_ok := true
	for l in Cfg.LETTERS:
		all_ok = all_ok and int(l["need_mastery"]) == need[l["id"]]
	ok(all_ok, "письма открываются на мастерстве 0/1/2/4/8/12/16/20")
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
	for i in 20:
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
		g.take_order(l["id"])
		var taps := 0
		var t0: int = g.fake_now
		while g.letter_status(l["id"]) == "active" and taps < 3000:
			g.fake_now += 400                 # 2,5 тапа в секунду
			g.hit()
			taps += 1
		var secs: float = (g.fake_now - t0) / 1000.0
		ok(g.letter_status(l["id"]) == "done" and secs < 240.0, "%s: выполнен за %d ударов, %.0f с на 2,5 тапа/с" % [l["id"], taps, secs])

	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("\nИтого: %d проверок, провалено %d" % [checks, fails])
	quit(1 if fails > 0 else 0)


func ok_quiet(cond: bool) -> void:
	if not cond:
		fails += 1
		print("  FAIL (покупка ступени)")
	checks += 1
