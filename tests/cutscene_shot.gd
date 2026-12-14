extends Node
## Plays the opening's cut scenes in real time and takes screenshots (needs a display):
##   xvfb-run godot --path . res://tests/cutscene_shot.tscn -- --out=/tmp/cut

var main
var out := "/tmp/cut"
var n := 0

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	n += 1
	get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [out, n, name])
	print("shot ", name)

func frames(k: int) -> void:
	for i in k:
		await get_tree().process_frame

## Let a script play out by itself: read each line (snapping the ones asked for), pick choice 0.
func play_out(snap_lines: Array = [], max_frames := 4000) -> void:
	var seen := 0
	for f in max_frames:
		await get_tree().process_frame
		if not Game.busy():
			return
		var hud = main.world.hud
		if Game.in_dialogue and hud.talking() and not Game._waiting:
			hud.typing.visible_characters = -1
			seen += 1
			if seen in snap_lines:
				await frames(8)   # let a speech bubble finish popping in
				await snap("line_%d" % seen)
			while hud.page_i < hud.pages.size() - 1:   # a long line's further bubble pages
				hud.page_i += 1
				hud._show_page()
				hud.typing.visible_characters = -1
				if seen in snap_lines:
					await frames(4)
					await snap("line_%d_page_%d" % [seen, hud.page_i + 1])
			await frames(2)
			Game.dialogue_advance(0 if not Game._choices.is_empty() else -1)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scripts/main.gd").new()
	add_child(main)
	await frames(5)
	Mods.enabled = {"main_story": true, "lost_sock": false}
	main.new_game()
	await frames(20)
	await snap("opening_black")
	await play_out([3, 4])
	await snap("attic_after_opening")
	# skip ahead: tab paid, two jobs done, Wren crossing the square in the morning
	Game.quests["tab"] = {"stage": 2, "done": true}
	Game.counters["jobs"] = 2
	Game.counters["jobs"] = 1
	main.world.load_map("village", "post")
	await frames(10)
	main.world.player.global_position = Vector2(15.5 * 32, 7.6 * 32)
	await frames(10)
	await snap("morning_square_stranger")
	# step out of the square and back in: the royal rider rides in
	Game.counters["jobs"] = 2
	main.world.player.global_position = Vector2(15.5 * 32, 10.6 * 32)
	await frames(40)
	main.world.player.global_position = Vector2(12.5 * 32, 8.6 * 32)
	await frames(60)
	await snap("rider_walking_in")
	await play_out([2, 5, 9, 14])
	await snap("afternoon_after_rider")
	await frames(200)
	await snap("afternoon_light")
	Game.run_action({"do": "time", "time": "evening"})
	await frames(260)
	main.world.player.global_position = Vector2(30.5 * 32, 16.6 * 32)
	await frames(10)
	await snap("evening_pumpkins")
	Game.run_action({"do": "time", "time": "dusk"})
	await frames(400)
	await snap("dusk_village")
	Game.flags["pig_in_woods"] = true
	Game.quests["pig"] = {"stage": 1, "done": false}
	main.world.load_map("whisperwood", "east")
	main.world.player.global_position = Vector2(29.5 * 32, 5.6 * 32)
	await frames(10)
	Game.fire("pig_woods_3")
	await play_out([5, 7])
	await snap("cart_fight_at_dusk")
	get_tree().quit()
