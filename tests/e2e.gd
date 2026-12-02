extends SceneTree
## Сквозная проверка через настоящие события ввода (мышь), с реальным временем.
## xvfb-run -a -s "-screen 0 540x1080x24" godot --path . --resolution 540x1080 -s tests/e2e.gd

var main: Control
var g: Node
var fails := 0
const OUT := "/home/claude/scratch/shots/e2e_"


func ok(c: bool, m: String) -> void:
	if not c:
		fails += 1
	print(("  ok   " if c else "  FAIL ") + m)


func click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await process_frame


func click_ctrl(c: Control) -> void:
	await click(c.get_global_rect().get_center())
	await process_frame


func shot(n: String) -> void:
	await process_frame
	await create_timer(0.1).timeout
	root.get_texture().get_image().save_png(OUT + n + ".png")


func find(path: String) -> Node:
	return main.find_child(path, true, false)


func _initialize() -> void:
	main = (load("res://scripts/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()


func _run() -> void:
	await process_frame
	await process_frame
	g = main.game
	var free := Vector2(200, 800)   # свободное место сцены (пол)
	print("# Первый удар")
	ok(g.coins == 0, "старт с 0 монет")
	await click(free)
	ok(g.coins == 1, "тап по свободному месту = +1 монета сразу")
	await shot("01_hit")

	print("# Меню не куёт")
	var c0: int = g.coins
	await click_ctrl(find("Nav_forge"))
	await click(Vector2(270, 1040))
	ok(g.coins == c0 and main.view == SceneView.Mode.SHOP, "нажатия на нижнее меню переключают экран и не приносят монет")
	await click_ctrl(find("Nav_forge"))
	await click_ctrl(find("Mailbox"))
	ok(main.view == SceneView.Mode.MAIL and g.coins == c0, "тап по ящику открывает почту, а не куёт")

	print("# Письмо → заказ")
	await click_ctrl(find("Letter_hinges"))
	ok(main.view == SceneView.Mode.LETTER, "письмо открылось")
	ok(g.unseen_count() == 0, "точка нового письма погашена")
	await click_ctrl(find("TakeOrder"))
	ok(main.view == SceneView.Mode.FORGE and g.letter_status("hinges") == "active", "заказ принят, возврат в кузню")
	for i in 10:
		await click(free)
		await create_timer(0.35).timeout
	ok(g.letter_status("hinges") == "done", "10 ударов выполнили заказ «Петли»")
	ok(g.coins == c0 + 10 + 40, "награда 40 выдана один раз (монет: %d)" % g.coins)
	await shot("02_done")

	print("# Повторное открытие письма")
	await click_ctrl(find("Mailbox"))
	await click_ctrl(find("Letter_hinges"))
	var before: int = g.coins
	await click_ctrl(find("TakeOrder"))
	ok(g.coins == before and g.letter_status("hinges") == "done", "выполненный заказ не берётся и не платит повторно")

	print("# Улучшение: нехватка → накопление → покупка")
	await click_ctrl(find("Nav_shop"))
	await click_ctrl(find("Tab_hammer"))
	g.coins = 20
	main.refresh_shop()
	await click_ctrl(find("Upgrade"))
	ok(g.lv["hammer"] == 0 and g.coins == 20, "при 20 монетах молот (25) не куплен")
	await shot("03_shop_poor")
	await click_ctrl(find("Nav_forge"))
	for i in 5:
		await click(free)
		await create_timer(0.4).timeout
	ok(g.coins == 25, "накоплено 25 монет ударами")
	await click_ctrl(find("Nav_shop"))
	await click_ctrl(find("Upgrade"))
	ok(g.lv["hammer"] == 1 and g.coins == 0 and g.base_pay() == 2, "молот куплен за 25, доход за удар 1 → 2")
	await shot("04_shop_bought")
	await click_ctrl(find("Nav_forge"))
	await click(free)
	ok(g.coins == 2, "следующий удар приносит 2 монеты")

	print("# Сохранение")
	g.save_game()
	var g2 = load("res://scripts/game.gd").new()
	g2.save_path = g.save_path
	ok(g2.load_game() and g2.lv["hammer"] == 1 and g2.coins == g.coins, "прогресс прочитан из файла")

	print("\nИтого провалено: %d" % fails)
	quit(1 if fails > 0 else 0)
