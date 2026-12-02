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

	print("# 7. Заказ: полный цикл")
	g = new_game()
	ok(g.letter_status("hinges") == "new" and g.letter_status("handle") == "locked", "первое письмо доступно, второе закрыто")
	ok(g.unseen_count() == 1, "в ящике одно новое письмо")
	ok(g.take_order("hinges")["ok"] and g.letter_status("hinges") == "active", "заказ принят")
	ok(g.unseen_count() == 0, "после открытия письма новых нет")
	var coins0: int = g.coins
	var done_events := [0]
	g.order_done.connect(func(_i, _r): done_events[0] += 1)
	var parts_seen := []
	for i in 10:
		var info = g.hit()
		g.fake_now += 350
		if info["part_done"]:
			parts_seen.append(g.order_progress().get("done", g.orders["hinges"]["hits"] / 5))
	ok(parts_seen.size() == 2, "две петли выложены (по 5 ударов)")
	ok(g.letter_status("hinges") == "done" and done_events[0] == 1, "заказ выполнен один раз")
	ok(g.coins == coins0 + 10 + 40, "10 монет за удары + 40 награда (%d)" % (g.coins - coins0))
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
	var bh = g.buy_home("lamp")
	ok(not bh["ok"] and bh["missing"] == 15 and not g.home["lamp"], "торшер: не хватает 15")
	g.coins = 35
	ok(g.buy_home("lamp")["ok"] and g.home["lamp"] and g.coins == 0, "торшер куплен за 35")
	ok(not g.buy_home("lamp")["ok"], "бытовая покупка однократна")

	print("# 10. Сохранение и восстановление")
	g = new_game()
	g.coins = 300
	g.buy_upgrade("hammer")
	g.buy_home("bowl")
	g.take_order("hinges")
	tap_series(g, 7, 300)
	var saved_coins: int = g.coins
	var g2 = new_game()
	ok(g2.load_game(), "файл сохранения прочитан")
	ok(g2.coins == saved_coins and g2.lv["hammer"] == 1 and g2.home["bowl"], "монеты, уровни, покупки восстановлены")
	ok(g2.letter_status("hinges") == "active" and g2.orders["hinges"]["hits"] == 7, "прогресс заказа восстановлен (7 ударов)")
	ok(not g2.rhythm and g2.heat == 0.0 and g2.streak_start == -1 and not g2.is_overheated(), "ритм и перегрев начаты заново")

	print("# 11. Уход со сцены завершает серию")
	g = new_game()
	for i in 14:
		g.hit()
		g.fake_now += 400
	ok(g.rhythm, "ритм был активен")
	g.end_series()
	ok(not g.rhythm and g.streak_start == -1, "end_series() сбросил ритм")

	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("\nИтого: %d проверок, провалено %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
