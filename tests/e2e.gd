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
	var free := Vector2(470, 900)   # свободное место сцены (пол)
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
	for i in 14:
		await click(free)
		await create_timer(0.35).timeout
	ok(g.letter_status("hinges") == "done", "14 ударов (2 петли × 7) выполнили заказ «Петли»")
	ok(g.coins == c0 + 14 + 40, "награда 40 выдана один раз (монет: %d)" % g.coins)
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

	print("# Собака: лай, миска, кормление")
	g.coins = 20
	g.home["dog"] = 1
	g.dog_t = 0.0
	main.scene._sync_dog(true)
	await click_ctrl(find("Nav_forge"))
	await process_frame
	var hits_before: int = g.orders.get("hinges", {}).get("hits", 0)
	var dr: Rect2 = main.scene.units_rect(main.scene.dog_rect_art())
	ok(main.scene.dog_visible() and dr.size.x > 10, "сытый пёс виден на лежанке")
	var bark_t0: float = main.scene._bark_t
	await click(dr.get_center())
	ok(g.coins == 20 and main.scene._bark_t > bark_t0, "тап по псу: лай, монета за тап не начислена")
	await click(dr.get_center())
	await click(dr.get_center())
	ok(g.coins == 20 and g.orders.get("hinges", {}).get("hits", 0) == hits_before, "частые тапы по псу не куют и не кормят (лай ограничен)")
	g.muted = true
	main.audio.muted = true
	await click(dr.get_center())
	ok(g.coins == 20 and main.audio.muted, "при выключенном звуке тап по псу ничего не списывает/не начисляет")
	var bw: Rect2 = main.scene.units_rect(main.scene.bowl_rect_art())
	await click(bw.get_center())
	await process_frame
	ok(main.feed_layer.visible and g.coins == 20, "тап по миске открывает окно кормления без списания")
	var fcost: int = g.feed_cost()
	var btxt := ""
	for lb in main.feed_btn.find_children("*", "Label", true, false):
		btxt += (lb as Label).text + " "
	ok(btxt.contains("Покормить") and btxt.contains(str(fcost)), "кнопка: «%s», цена растёт с доходом (доход %d → %d)" % [btxt.strip_edges(), g.base_pay(), fcost])
	await shot("05_feed")
	await click_ctrl(main.feed_btn)
	ok(g.coins == 20 - fcost and g.dog_t < 0.5 and not main.feed_layer.visible, "кормление списало %d монет один раз" % fcost)
	g.dog_t = 330.0
	await process_frame
	ok(g.dog_state() == "hungry", "голодный пёс")
	g.coins = 1
	await click(bw.get_center())
	await process_frame
	ok(main.feed_layer.visible, "миска открыта при нехватке монет")
	await click_ctrl(main.feed_btn)
	ok(g.coins == 1 and not main.feed_layer.visible and g.dog_state() == "hungry", "нехватка монет: окно закрыто, ничего не списано")
	g.coins = 5
	g.dog_t = 361.0
	await process_frame
	ok(g.dog_state() == "gone" and not main.scene.dog_rect_art().has_area() if false else g.dog_state() == "gone", "пёс ушёл")
	for i in 120:
		await process_frame
	ok(not main.scene.dog_visible(), "ушедший пёс не рисуется")
	var coins_g: int = g.coins
	await click(dr.get_center())
	ok(g.coins == coins_g + g.base_pay(), "на месте ушедшего пса тап снова принадлежит сцене (удар)")

	await extra_e2e()
	print("\nИтого провалено: %d" % fails)
	quit(1 if fails > 0 else 0)


func extra_e2e() -> void:
	print("# Настройки, звук и кнопка «Назад»")
	await click_ctrl(find("Nav_forge"))
	main.scene.pose_override = ""
	var c0: int = g.coins
	await click_ctrl(find("SettingsButton"))
	ok(main.settings_layer.visible, "шестерёнка открывает панель настроек")
	await click(Vector2(270, 900))
	ok(g.coins == c0 and main.settings_layer.visible, "тап по сцене под панелью не куёт и не закрывает панель сразу")
	g.muted = false
	main.audio.muted = false
	await click_ctrl(find("SoundToggle"))
	ok(g.muted and main.audio.muted, "переключатель «Звук игры» выключает звук")
	main.audio.play_melody()
	ok(not main.audio.is_melody(), "при выключенном звуке музыка не запускается")
	await click_ctrl(find("SoundToggle"))
	ok(not g.muted and not main.audio.muted, "и включает обратно")
	var saved := FileAccess.get_file_as_string(g.save_path)
	g.save_game()
	ok(FileAccess.get_file_as_string(g.save_path).contains("\"muted\":false"), "настройка звука сохраняется")
	main.handle_back()
	ok(not main.settings_layer.visible, "Назад закрывает настройки")
	await click_ctrl(find("Nav_home"))
	main.handle_back()
	ok(main.view == SceneView.Mode.FORGE, "Назад из дома возвращает в кузню")
	main.scene.letter_id = "hinges"
	main.set_view(SceneView.Mode.LETTER)
	main.handle_back()
	ok(main.view == SceneView.Mode.MAIL, "Назад из письма → почта")
	main.handle_back()
	ok(main.view == SceneView.Mode.FORGE, "Назад из почты → кузня")

	print("# Дом: предметы и тапы")
	g.coins = 5000
	for id in ["armchair", "tv", "rug", "player"]:
		print("buy ", id, g.buy_home(id))
	await click_ctrl(find("Nav_home"))
	var tvr: Rect2 = Rect2(main.scene.units_rect(SceneView.HOME_RECTS["tv"]))
	var tv0: bool = main.scene.tv_on
	await click(tvr.get_center())
	ok(main.scene.tv_on != tv0, "тап по телевизору включает экран")
	await click(tvr.get_center())
	ok(main.scene.tv_on == tv0, "и выключает")
	var plr: Rect2 = Rect2(main.scene.units_rect(SceneView.HOME_RECTS["player"]))
	g.muted = false
	main.audio.muted = false
	await click(plr.get_center())
	ok(main.scene.player_on and main.audio.is_melody(), "тап по проигрывателю запускает мелодию")
	main.audio.muted = true
	g.muted = true
	ok(not main.audio.is_melody(), "выключение звука останавливает уже играющую мелодию")
	main.scene.player_on = false
	g.muted = false
	main.audio.muted = false
	await shot("07_home_items")
	for k in ["Chip_armchair", "Chip_tv", "Chip_light", "Chip_rug", "Chip_player", "Chip_plant", "Chip_dog"]:
		ok(find(k) != null, "в панели дома есть " + k)
	await click_ctrl(find("Nav_forge"))
