extends SceneTree
## Снимки двора и дома с новыми предметами: tests/new_shots.gd
const OUT := "/home/claude/scratch/new/"
var main: Control


func shot(name: String) -> void:
	await process_frame
	await process_frame
	await create_timer(0.25).timeout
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
	g.coins = 5000
	g.lv = {"hammer": 5, "anvil": 5, "mastery": 4}
	for id in ["hinges", "handle", "lantern", "sign"]:
		g.orders[id] = {"status": "done", "hits": 99, "rhythm": 99, "legacy": false, "clean": true, "t0": 0}
	g.puppy_seen = true
	g.home = {"armchair": 1, "tv": 1, "light": 4, "rug": 1, "player": 1, "plant": 4, "dog": 4}
	g.dog_age_t = 100.0
	g.dog_t = 10.0
	main.scene._sync_dog(true)
	main.scene.pose_override = "idle"
	main.set_view(SceneView.Mode.FORGE)
	await shot("forge_yard")
	main.scene.gate_open_for(3.0)
	await create_timer(0.5).timeout
	await shot("forge_gate_open")
	main.scene.tv_on = true
	main.scene.player_on = true
	main.set_view(SceneView.Mode.HOME)
	await shot("home_all")
	main.scene.smith_in_chair = true
	g.home["armchair"] = 1
	g.home["tv"] = 0
	main.scene.tv_on = false
	await shot("home_chair")
	quit()
