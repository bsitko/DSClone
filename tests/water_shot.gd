extends Node
## Screenshots and short frame runs of the water: godot res://tests/water_shot.tscn -- OUT_DIR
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
	main.play_at("brook:north")      # a fresh game without the opening scene
	await get_tree().process_frame
	var only := OS.get_environment("SHOTS")
	var shots := [["brook_meadow", "brook", 15.5, 3.0], ["old_mill", "brook", 22.0, 8.8], ["bramble_falls", "brook", 46.0, 7.0],
		["reed_marsh", "brook", 16.5, 13.0], ["the_ford", "brook", 25.0, 17.6], ["stony_glade", "brook", 54.0, 14.0],
		["grotto", "falls_grotto", 8.5, 7.5], ["village_south", "village", 15.5, 17.5], ["whisperwood_ravine", "whisperwood", 3.0, 7.5]]
	for s in shots:
		if only != "" and not (s[0] in only.split(",")):
			continue
		if not Mods.data.maps.has(s[1]):
			continue
		at(s[1], s[2], s[3])
		await snap(s[0], int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 1)
	get_tree().quit()
