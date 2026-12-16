extends Node
## Screenshots of Marla's cellar: the alley with the cellar doors, and the cellar with its rats (one
## crouched to bite, one mid-scurry, one flipping over dead).
##   xvfb-run godot --path . res://tests/cellar_shot.tscn  ->  user://shots/cellar_*.png

var hud

func snap(name: String, frames := 30) -> void:
	for i in frames:
		await get_tree().process_frame
		hud.black.color.a = 0.0   # no fade between maps: these are about the art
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
	hud = main.world.hud
	hud.black.color.a = 0.0
	hud.bar_top.size.y = 0.0
	hud.bar_bottom.size.y = 0.0
	hud.dlg.visible = false
	hud.bubble.visible = false
	Game.time_of_day = "afternoon"
	Game.quests["tab"] = {"stage": 1, "done": false}
	main.world.load_map("village", "cellar")
	await get_tree().physics_frame
	main.world.player.facing = 1
	main.world.ambient.color = main.world._light_color()
	await snap("cellar_alley")
	main.world.load_map("tavern_cellar", "steps")
	await get_tree().physics_frame
	Game.end_dialogue()
	hud.dlg.visible = false
	hud.bubble.visible = false
	var p = main.world.player
	p.global_position = Vector2(8.5 * 32, 6.5 * 32)
	p.facing = 3
	var rats: Array = main.world.entities.get_children().filter(func(c): return c.get("type_id") == "rat")
	await snap("cellar_rats", 50)
	if rats.size() >= 2:
		rats[1].hit(999, p.global_position)
		await snap("cellar_rat_dies", 8)
	get_tree().quit()
