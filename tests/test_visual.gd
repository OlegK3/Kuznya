extends SceneTree
## Визуальная согласованность: поза удара у всех комбинаций облика, смена рисунков после покупки и перезапуска.
## KUZNYA_SAVE=/tmp/v.json godot --headless --path . -s tests/test_visual.gd
var fails := 0
var checks := 0


func ok(c: bool, m: String) -> void:
	checks += 1
	if not c:
		fails += 1
	print(("  ok   " if c else "  FAIL ") + m)


func _initialize() -> void:
	_run()


func _run() -> void:
	var main: Control = (load("res://scripts/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var sc: SceneView = main.scene
	var g = main.game
	print("# Поза удара: боёк на рабочей точке во всех 64 комбинациях")
	var worst := 0.0
	var reach_bad := 0
	for st in range(1, 5):
		for ht in range(1, 5):
			for at in range(1, 5):
				var sol: Dictionary = sc._solve(st, ht, at)
				worst = maxf(worst, float(sol["err"]))
				if float(sol["err"]) > 1.0:
					reach_bad += 1
	ok(reach_bad == 0, "ошибка попадания бойка ≤ 1 арт-пикселя (максимум %.2f)" % worst)
	print("# Смена рисунка после покупки и перезапуска")
	g.autosave = false
	g.lv = {"hammer": 4, "anvil": 4, "mastery": 4}
	var e1: Array = sc._equip_tiers()
	g.lv = {"hammer": 5, "anvil": 12, "mastery": 10}
	var e2: Array = sc._equip_tiers()
	ok(e1 == [1, 1, 1] and e2 == [3, 2, 3], "облики до/после рубежей: %s → %s" % [e1, e2])
	g.lv = {"hammer": 25, "anvil": 25, "mastery": 20}
	ok(sc._equip_tiers() == [4, 4, 4], "максимальные уровни — четвёртые облики")
	g.save_game()
	var g2 = load("res://scripts/game.gd").new()
	g2.save_path = g.save_path
	g2.load_game()
	ok(g2.lv == g.lv, "после перезапуска те же уровни → те же рисунки")
	print("# Файлы рисунков существуют")
	var miss := 0
	for t in range(1, 5):
		for n in ["hammer_t%d", "hammer_big_t%d", "anvil_t%d", "anvil_big_t%d", "smith_body_t%d", "smith_arm_t%d", "smith_big_t%d",
				"bed_t%d", "lamp_t%d", "plant_t%d", "win_lamp_t%d", "win_plant_t%d"]:
			if not ResourceLoader.exists("res://art/%s.png" % (n % t)):
				miss += 1
	for n in ["dog_idle", "dog_hungry", "dog_bark", "dog_leave", "dog_idle_r", "dog_hungry_r", "dog_bark_r", "dog_leave_r",
			"bowl_empty", "bowl_full", "food_bag", "treat"]:
		if not ResourceLoader.exists("res://art/%s.png" % n):
			miss += 1
	ok(miss == 0, "все PNG на месте (%d отсутствуют)" % miss)
	print("# Рост пса: одна высота во всех позах")
	var hs := []
	for pose in ["idle", "hungry", "bark", "leave"]:
		hs.append(float(ArtMeta.M["dog_" + pose]["size"].y))
	print("   высоты поз:", hs)
	ok(hs.max() - hs.min() <= 20.0, "разница роста между позами ≤ 20 арт-пикселей")
	print("# Новые кадры кузнеца, щенок, калитка, предметы дома")
	var miss2 := 0
	for t in range(1, 5):
		for f in ["idle", "wind", "strike", "rebound"]:
			for suf in ["", "_fist"]:
				if not ResourceLoader.exists("res://art/smith_t%d_%s%s.png" % [t, f, suf]):
					miss2 += 1
	for age in range(3):
		for pose in ["idle", "wag1", "wag2", "hungry", "bark", "walk1", "walk2", "eat", "sleep"]:
			for suf in ["", "_r"]:
				if not ResourceLoader.exists("res://art/dg%d_%s%s.png" % [age, pose, suf]):
					miss2 += 1
	for n in ["gate_closed", "gate_ajar", "gate_open", "gate_frame", "armchair", "television", "rug_home", "record_player",
			"courtyard_lantern", "forge_sign"]:
		if not ResourceLoader.exists("res://art/%s.png" % n):
			miss2 += 1
	ok(miss2 == 0, "16 кадров кузнеца с масками кулака, 3×9 поз пса, калитка и предметы на месте (%d отсутствуют)" % miss2)
	var worst2 := 0.0
	for st in range(1, 5):
		for ht in range(1, 5):
			for at in range(1, 5):
				worst2 = maxf(worst2, float(sc._solve(st, ht, at)["err"]))
	ok(worst2 < 0.6, "боёк попадает на рабочую точку во всех 64 сочетаниях, макс. ошибка %.2f арт-пикселей" % worst2)
	var hs2 := []
	for age in range(3):
		hs2.append(float(ArtMeta.M["dg%d_idle" % age]["size"].y))
	ok(hs2[0] < hs2[1] and hs2[1] < hs2[2], "размеры пса растут: щенок %s < подросток %s < взрослый %s" % hs2)
	# фазы анимации и один контакт на удар
	ok(sc.pose_at(10) == "wind" and sc.pose_at(80) == "strike" and sc.pose_at(150) == "rebound" and sc.pose_at(400) == "idle", "кадры идут wind → strike → rebound → idle")
	var got := [0]
	sc.contact.connect(func(_i): got[0] += 1)
	sc.on_hit({"rhythm": false})
	sc.on_hit({"rhythm": false})
	await create_timer(0.25).timeout
	ok(got[0] == 2, "два удара — два контакта (искры, звук) ровно по одному на удар")
	print("\nИтого: %d проверок, провалено %d" % [checks, fails])
	quit(1 if fails > 0 else 0)
