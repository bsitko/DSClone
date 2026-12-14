extends Node
## Screenshots of the sample castle and town square: godot res://tests/castle_shot.tscn -- OUT_DIR
## (needs a display). Frames named <shot>_fNN.png show the water moving.

var main
var out := "user://shots"

func snap(name: String, frames := 1) -> void:
	for i in 8:
		await get_tree().process_frame
	main.world.water_clock_manual = frames > 1
	for f in frames:
		if frames > 1:
			main.world.water_clock = f / 15.0
			(main.world.water_fx.material as ShaderMaterial).set_shader_parameter("now", main.world.water_clock)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/%s.png" % [out, name if frames == 1 else "%s_f%02d" % [name, f]])
		for k in 3:
			await get_tree().process_frame
	print("shot ", name)

func at(map_id: String, x: float, y: float, face := 0) -> void:
	main.world.load_map(map_id, "start")
	main.world.player.global_position = Vector2(x * 32, y * 32)
	main.world.player.facing = face

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scripts/main.gd").new()
	add_child(main)
	Mods.enabled = {"main_story": true, "lost_sock": false}
	main.play_at("castle_town:start")      # a fresh game without the opening scene
	await get_tree().process_frame
	var only := OS.get_environment("SHOTS")
	var shots := [["castle_gate", "castle_town", 19.0, 9.6], ["castle_east", "castle_town", 27.0, 8.6],
		["town_square", "castle_town", 16.0, 15.6], ["square_east", "castle_town", 29.0, 17.6],
		["castle_hall", "castle_hall", 10.0, 7.0], ["bakery", "bakery", 9.0, 7.0]]
	for s in shots:
		if only != "" and not (s[0] in only.split(",")):
			continue
		if not Mods.data.maps.has(s[1]):
			continue
		at(s[1], s[2], s[3])
		await snap(s[0], int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 1)
	get_tree().quit()
