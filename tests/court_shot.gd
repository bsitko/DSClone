extends Node
## Screenshots of the court and war cast standing in the castle hall and the town square:
##   xvfb-run godot --path . res://tests/court_shot.tscn -- OUT_DIR

var main
var out := "user://shots"

func snap(name: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func place(who: Array) -> void:
	for w in who:
		var e := {"type": "npc", "id": w[0], "name": w[0].capitalize(), "talk": "", "x": w[1], "y": w[2], "look": {"sheet": "art/%s.png" % w[0]}}
		var n = main.world._spawn_entity(e)
		if n and w.size() > 3 and "facing" in n:
			n.facing = w[3]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scripts/main.gd").new()
	add_child(main)
	Mods.enabled = {"main_story": true, "lost_sock": false}
	main.play_at("castle_town:start")
	await get_tree().process_frame
	main.world.load_map("castle_hall", "start")
	main.world.player.global_position = Vector2(10 * 32, 8.5 * 32)
	main.world.player.facing = 1
	place([["king", 9.2, 4], ["queen", 10.8, 4], ["queen_knight", 8, 6.2], ["royal_guard", 11.2, 6.2]])
	await snap("court_castle_hall")
	main.world.load_map("castle_town", "start")
	main.world.player.global_position = Vector2(11 * 32, 18.6 * 32)
	main.world.player.facing = 1
	place([["edric", 11, 16.3], ["boar_knight", 9.8, 16.6], ["boar_knight", 12.2, 16.6], ["varne_man", 8.6, 17.1], ["bailiff", 13.4, 17.1]])
	await snap("varne_in_the_square")
	get_tree().quit()
