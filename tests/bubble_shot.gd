extends "res://tests/cutscene_shot.gd"
## Speech bubbles in the real game: Marla in the tavern, then Meg in the holly at dusk (needs a display):
##   xvfb-run godot --path . res://tests/bubble_shot.tscn -- --out=/tmp/bubbles

func _ready() -> void:
	out = "/tmp/bubbles"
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
	Game.end_dialogue()
	await frames(5)
	# Marla behind the bar
	main.world.load_map("tavern", "stairs")
	await frames(10)
	var marla = main.world.actor("marla")
	main.world.player.global_position = marla.global_position + Vector2(0, 52)
	main.world.player.facing = 1
	await frames(10)
	marla.interact()
	await play_out([1, 2, 3, 4, 5, 6], 600)
	Game.end_dialogue()
	await frames(5)
	# Meg in the holly, after the cart fight
	Game.run_action({"do": "time", "time": "dusk"})
	Game.flags["pig_in_woods"] = true
	Game.flags["courier_seen"] = true
	Game.quests["pig"] = {"stage": 2, "done": false}
	Game.flags["cart_found"] = true
	Game.flags["goblins_gone"] = true   # the goblins are already beaten
	Game.counters["cart_goblins"] = 3
	for i in 8:
		Game.broken.append("whisperwood:cart_goblin%d" % i)
	main.world.load_map("whisperwood", "east")
	await frames(10)
	main.world.player.global_position = Vector2(29.5 * 32, 5.6 * 32)
	await frames(400)
	Game.fire("meg_in_the_holly")
	await play_out(range(1, 40), 9000)
	get_tree().quit()
