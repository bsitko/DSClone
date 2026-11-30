extends Node
## Takes screenshots of key moments into user://shots (needs a display; not headless).

var main
var out := "user://shots"

func snap(name: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out, name])
	print("shot ", name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://scripts/main.gd").new()
	add_child(main)
	await snap("01_title")
	Mods.enabled = {"main_story": true, "lost_sock": false}
	main.new_game()
	await snap("02_opening")
	Game.end_dialogue()
	await snap("03_attic")
	main.world.player.global_position = Vector2(9 * 32, 4.6 * 32)
	main.world.player.facing = 1
	for i in 40:
		await get_tree().process_frame
	await snap("03b_attic_glint")
	main.world.load_map("tavern", "door")
	main.world.player.global_position = Vector2(11.5 * 32, 5.6 * 32)
	main.world.player.facing = 1
	await snap("03c_tavern")
	for room in ["post_station", "fennick_cottage", "nell_cottage"]:
		main.world.load_map(room, "door")
		main.world.player.facing = 1
		await snap("03d_" + room)
	main.world.load_map("tavern", "door")
	main.world.player.global_position = Vector2(11.5 * 32, 5.6 * 32)
	Game.start_dialogue("marla")
	for i in 2:
		Game.dialogue_advance(-1)
	main.world.hud.dlg_text.visible_characters = -1
	await snap("04_marla")
	Game.end_dialogue()
	main.world.load_map("village", "tavern")
	Game.give_item("bucket")
	main.world.player.global_position = Vector2(33 * 32, 6.6 * 32)
	main.world.player.facing = 3
	await snap("04b_bucket")
	Game.take_item("bucket")
	# walking: catch a mid-stride frame
	main.world.player.global_position = Vector2(26 * 32, 7.8 * 32)
	Input.action_press("move_left")
	for i in 9:
		await get_tree().physics_frame
	await snap("05_walking")
	Input.action_release("move_left")
	Game.quests["goat"] = {"stage": 0, "done": false}
	main.world.player.global_position = Vector2(7 * 32, 15.5 * 32)
	await snap("06_goat_on_roof")
	Game.quests["pig"] = {"stage": 0, "done": false}
	Game.stats_changed.emit()
	main.world.player.global_position = Vector2(26 * 32, 15.5 * 32)
	await snap("07_pig")
	Game.flags["pig_in_woods"] = true
	main.world.load_map("whisperwood", "west")
	await snap("08_whisperwood")
	Game.flags["cart_found"] = true
	Game.stats_changed.emit()
	main.world.player.global_position = Vector2(29 * 32, 5 * 32)
	await snap("09_the_cart")
	main.world.load_map("gloomhollow", "west")
	main.world.player.global_position = Vector2(34 * 32, 5 * 32)
	await snap("10_goblin_hall")
	Game.learn_spell("spark")
	Game.give_item("rusty_sword")
	main.world.hud.open_menu("inventory")
	await snap("11_inventory")
	get_tree().quit()
