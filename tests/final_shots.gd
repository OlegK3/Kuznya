extends SceneTree
## Скриншоты ранней и поздней стадии (кузня и дом) на одном размере экрана: tests/final_shots.gd
const OUT := "/home/claude/scratch/final/"
var main: Control


func shot(name: String) -> void:
	await process_frame
	await process_frame
	await create_timer(0.3).timeout
	root.get_texture().get_image().save_png(OUT + name + ".png")


func _initialize() -> void:
	main = (load("res://scripts/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()


func _run() -> void:
	await process_frame
	await process_frame
	var g = main.game
	g.autosave = false
	var sc = main.scene
	# --- ранняя стадия
	g.coins = 40
	sc.pose_override = "idle"
	main.set_view(SceneView.Mode.FORGE)
	await shot("1_forge_early")
	main.set_view(SceneView.Mode.HOME)
	await shot("2_home_early")
	# --- середина: петли сданы, калитка и щенок в проходе
	g.coins = 120
	g.orders["hinges"] = {"status": "done", "hits": 14, "rhythm": 0, "legacy": false, "clean": true, "t0": 0}
	g.puppy_seen = false
	sc._visit_t0 = -100.0
	sc._visit_wait = 0.0
	main.set_view(SceneView.Mode.FORGE)
	await create_timer(1.6).timeout
	await shot("3_forge_gate_puppy")
	g.puppy_seen = true
	# --- удар: четыре облика кузнеца
	var lvs := [[0, 0, 0], [5, 5, 4], [12, 10, 12], [20, 15, 20]]
	for i in 4:
		g.lv = {"hammer": lvs[i][0], "anvil": lvs[i][1], "mastery": lvs[i][2]}
		sc._sol_cache.clear()
		sc.pose_override = "strike"
		await shot("4_strike_t%d" % (i + 1))
	# --- поздняя стадия
	g.coins = 99999
	g.lv = {"hammer": 25, "anvil": 25, "mastery": 20}
	for id in ["hinges", "handle", "lantern", "sign"]:
		g.orders[id] = {"status": "done", "hits": 99, "rhythm": 99, "legacy": false, "clean": true, "t0": 0}
	g.home = {"armchair": 1, "tv": 1, "light": 10, "rug": 1, "player": 1, "plant": 10, "dog": 10}
	g.dog_age_t = Cfg.DOG_ADULT_AT + 10.0
	g.dog_t = 20.0
	sc._sol_cache.clear()
	sc._sync_dog(true)
	sc.pose_override = "idle"
	main.set_view(SceneView.Mode.FORGE)
	await shot("5_forge_late")
	sc.tv_on = true
	main.set_view(SceneView.Mode.HOME)
	await shot("6_home_late")
	# --- три возраста пса у миски в комнате
	for age in 3:
		g.dog_age_t = [10.0, Cfg.DOG_TEEN_AT + 5.0, Cfg.DOG_ADULT_AT + 5.0][age]
		g.home = {"armchair": 0, "tv": 0, "light": 4, "rug": 1, "player": 0, "plant": 4, "dog": 4}
		g.dog_t = 20.0
		await shot("7_dog_age%d" % age)
	quit()
