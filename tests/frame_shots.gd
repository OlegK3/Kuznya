extends SceneTree
## Снимки всех 4 поз для заданных сочетаний (кузнец, молот, наковальня): tests/frame_shots.gd
const OUT := "/home/claude/scratch/fr/"


func _initialize() -> void:
	var main: Control = (load("res://scripts/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run(main)


func _run(main: Control) -> void:
	await process_frame
	await process_frame
	var g = main.game
	g.autosave = false
	var combos := {"a": [1, 1, 1], "b": [3, 3, 3], "c": [4, 4, 2], "d": [2, 4, 4]}
	var lvs := {"mastery": [0, 4, 8, 12, 16], "hammer": [0, 5, 12, 20], "anvil": [0, 5, 10, 15]}
	for key in combos:
		var c: Array = combos[key]
		g.lv = {"mastery": [1, 4, 12, 20][c[0] - 1] if false else [0, 4, 12, 16][c[0] - 1], "hammer": [0, 5, 12, 20][c[1] - 1], "anvil": [0, 5, 10, 15][c[2] - 1]}
		main.scene._sol_cache.clear()
		for pose in ["idle", "wind", "strike", "rebound"]:
			main.scene.pose_override = pose
			await process_frame
			await process_frame
			await create_timer(0.15).timeout
			var im: Image = root.get_texture().get_image()
			im.save_png(OUT + "%s_%s.png" % [key, pose])
	print("e:", main.scene._equip_tiers())
	quit()
