extends SceneTree
## Снимки всех экранов для визуальной проверки.
## xvfb-run -a -s "-screen 0 540x1080x24" godot --path . --resolution 540x1080 -s tests/shots.gd

var main: Control
const OUT := "/home/claude/scratch/shots/"


func shot(name: String) -> void:
	await process_frame
	await process_frame
	await create_timer(0.15).timeout
	var img := root.get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("saved ", name, " ", img.get_size())


func _initialize() -> void:
	var packed := load("res://scripts/main.tscn") as PackedScene
	main = packed.instantiate()
	root.add_child(main)
	_run()


func _run() -> void:
	await process_frame
	await process_frame
	var g = main.game
	g.coins = 48
	await shot("01_forge")
	g.fake_now = -1
	# серия ударов
	for i in 3:
		main.forge_tap(Vector2(270, 500))
		await create_timer(0.05).timeout
	await shot("02_forge_hit")
	main.set_view(SceneView.Mode.MAIL)
	await shot("03_mail")
	main.scene.letter_id = "hinges"
	main.set_view(SceneView.Mode.LETTER)
	await shot("04_letter")
	g.coins = 80
	main.set_view(SceneView.Mode.SHOP)
	main.scene.shop_tab = "anvil"
	main.refresh_shop()
	await shot("05_shop_anvil")
	main.set_view(SceneView.Mode.HOME)
	await shot("06_home")
	quit(0)
