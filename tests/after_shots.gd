extends SceneTree
## Снимки «после» на одном размере экрана (1080×2160):
## KUZNYA_SAVE=/tmp/x.json xvfb-run -a -s "-screen 0 1080x2160x24" godot --path . --rendering-driver opengl3 --resolution 1080x2160 -s tests/after_shots.gd

var main: Control
const OUT := "/home/claude/scratch/after/"


func shot(name: String) -> void:
	await process_frame
	await process_frame
	await create_timer(0.2).timeout
	root.get_texture().get_image().save_png(OUT + name + ".png")
	print("saved ", name)


func _initialize() -> void:
	main = (load("res://scripts/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()


func _run() -> void:
	await process_frame
	await process_frame
	var g = main.game
	g.autosave = false
	g.coins = 48
	g.home = {"light": 0, "plant": 0, "dog": 0}
	main.scene.pose_override = "idle"
	await shot("forge_start")
	main.set_view(SceneView.Mode.HOME)
	await shot("home_start")
	# то же состояние, что на снимках «до»: купленные лампа, растение и миска (после миграции — ур. 1)
	g.home = {"light": 1, "plant": 1, "dog": 1}
	g.dog_t = 0.0
	main.scene._sync_dog(true)
	main.set_view(SceneView.Mode.FORGE)
	await shot("forge_migrated")
	main.scene.home_selected = "light"
	main.refresh_home()
	main.set_view(SceneView.Mode.HOME)
	await shot("home_migrated")
	# несколько улучшений
	g.lv = {"hammer": 12, "anvil": 20, "mastery": 10}
	g.home = {"light": 7, "plant": 7, "dog": 7}
	g.dog_t = 0.0
	g.coins = 4120
	main.scene._sync_dog(true)
	main.set_view(SceneView.Mode.FORGE)
	await shot("forge_upgraded")
	main.scene.pose_override = "strike"
	await shot("forge_upgraded_strike")
	main.scene.pose_override = "wind"
	await shot("forge_upgraded_wind")
	main.scene.pose_override = "idle"
	main.set_view(SceneView.Mode.HOME)
	await shot("home_upgraded")
	main.scene.home_selected = "plant"
	main.refresh_home()
	await shot("home_buy_window_plant")
	main.scene.home_selected = "dog"
	main.refresh_home()
	await shot("home_buy_window_dog")
	g.lv = {"hammer": 11, "anvil": 4, "mastery": 4}
	g.coins = 700
	main.set_view(SceneView.Mode.SHOP)
	main.scene.shop_tab = "hammer"
	main.refresh_shop()
	await shot("shop_hammer")
	main.scene.shop_tab = "anvil"
	main.refresh_shop()
	await shot("shop_anvil")
	main.scene.shop_tab = "mastery"
	main.refresh_shop()
	await shot("shop_mastery")
	# голодный пёс
	g.lv = {"hammer": 12, "anvil": 20, "mastery": 10}
	g.dog_t = 330.0
	main.set_view(SceneView.Mode.FORGE)
	for i in 90:
		await process_frame
	await shot("forge_hungry_dog")
	main.open_feed()
	await shot("feed_window")
	main.close_feed()
	# письма: прокрутка, выполненные внизу
	g.lv["mastery"] = 10
	g.orders = {"hinges": {"status": "done", "hits": 14, "rhythm": 0, "legacy": false},
			"shutters": {"status": "active", "hits": 5, "rhythm": 0, "legacy": false}}
	main.set_view(SceneView.Mode.MAIL)
	await shot("mail_list")
	# письмо
	main.scene.letter_id = "shutters"
	main.set_view(SceneView.Mode.LETTER)
	await shot("letter_conditions")
	quit(0)
