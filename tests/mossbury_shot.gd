extends Node
## Screenshots of Mossbury's landmarks through the day: morning, afternoon, evening (lamps lit) and dusk.
##   xvfb-run godot --path . res://tests/mossbury_shot.tscn  ->  user://shots/mossbury_*.png

func snap(name: String) -> void:
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	var main = load("res://scripts/main.gd").new()
	add_child(main)
	await get_tree().process_frame
	main.new_game()
	Game.end_dialogue()
	main.world.load_map("village", "tavern")
	await get_tree().physics_frame
	main.world.player.global_position = Vector2(34.5 * 32, 7.6 * 32)
	main.world.player.facing = 1
	# skip the opening scene's black and letterbox: this is only about the village's light
	var hud = main.world.hud
	hud.black.color.a = 0.0
	hud.bar_top.size.y = 0.0
	hud.bar_bottom.size.y = 0.0
	hud.dlg.visible = false
	hud.bubble.visible = false
	for t in ["morning", "afternoon", "evening", "dusk"]:
		Game.time_of_day = t
		main.world.ambient.color = main.world._light_color()
		main.world._set_lamps()
		await snap("mossbury_" + t)
	get_tree().quit()
