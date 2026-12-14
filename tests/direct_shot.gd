extends Node
## Plays the directing commands in the real game and takes screenshots (needs a display):
##   xvfb-run godot --path . res://tests/direct_shot.tscn -- --out=/tmp/direct
## Also writes numbered frames to <out>/frames for a moving picture of Wren crossing the attic.

var main
var out := "/tmp/direct"
var n := 0

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	n += 1
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [out, n, name])
	print("shot ", name)

func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame

## Show the line on screen at once (no typewriter), then wait for it to settle.
func line_up() -> void:
	for i in 300:
		await get_tree().process_frame
		if Game.in_dialogue and main.world.hud.talking() and not Game._waiting:
			break
	main.world.hud.typing.visible_characters = -1
	await frames(10)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out + "/frames")
	main = load("res://scripts/main.gd").new()
	add_child(main)
	await frames(5)
	Mods.enabled = {"main_story": true, "lost_sock": false}
	main.new_game()
	# click through the opening narration until Wren's walk to the chamber pot starts
	for i in 3000:
		await get_tree().process_frame
		if Game._waiting and main.world.player.is_walking():
			break
		if Game.in_dialogue and main.world.hud.talking() and not Game._waiting:
			main.world.hud.typing.visible_characters = -1
			await frames(2)
			Game.dialogue_advance(-1)
	var k := 0
	while main.world.player.is_walking() and k < 400:
		if k % 3 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/frames/%03d.jpg" % [out, k / 3], 0.9)
		if k == 24:
			await snap("wren_walks_to_the_chamber_pot")
		await get_tree().process_frame
		k += 1
	await line_up()
	await snap("he_finds_the_boot")
	Game.dialogue_advance(-1)
	await line_up()
	await snap("marla_calls_up_through_the_hatch")
	Game.dialogue_advance(-1)
	await frames(30)
	# downstairs: a little scene directed like a film. Marla works the room on a path with pauses,
	# and talks while she goes; Wren crosses to the bar meanwhile.
	main.world.load_map("tavern", "stairs")
	await frames(20)
	var q = Mods.Quill.new()
	var parsed: Dictionary = q.parse("""on demo
    cutscene
    walk marla around trestle_table wait 1 hearth wait 1 bar_counter
    meanwhile walk wren to trestle_table
    Marla: Mind the tables, I've only just wiped them.
    Wren: You wipe tables?
    Marla: Once a year, whether they need it or not.
    stop marla
    walk marla to wren
    Marla: Out.
""", "demo.quill")
	print("demo parse errors: ", q.errors)
	Game._run_script(parsed.events.demo[0], "")
	for f in 70:
		if f % 3 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/frames/t%03d.jpg" % [out, f / 3], 0.9)
		await get_tree().process_frame
	await line_up()
	await snap("marla_talks_while_she_walks")
	for f in 240:
		if f % 3 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/frames/u%03d.jpg" % [out, f / 3], 0.9)
		await get_tree().process_frame
	await snap("still_walking_while_the_line_is_up")
	Game.dialogue_advance(-1)
	await line_up()
	await frames(40)
	await snap("wren_answers")
	Game.dialogue_advance(-1)
	await line_up()
	Game.dialogue_advance(-1)
	await line_up()
	await snap("marla_comes_round_the_table_to_him")
	Game.dialogue_advance(-1)
	await frames(20)
	get_tree().quit()
