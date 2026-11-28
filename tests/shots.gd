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
	Mods.enabled = {"main_story": true, "lost_sock": true}
	main.new_game()
	await snap("02_opening")
	Game.end_dialogue()
	await snap("03_cottages")
	main.world.player.global_position = Vector2(8 * 32, 6.5 * 32)
	await snap("04_post_office")
	Game.start_dialogue("odo")
	for i in 3:
		Game.dialogue_advance(-1)
	main.world.hud.dlg_text.visible_characters = -1
	await snap("05_dialogue_choice")
	Game.end_dialogue()
	main.world.player.global_position = Vector2(30 * 32, 6.5 * 32)
	await snap("06_market_row")
	main.world.player.global_position = Vector2(30 * 32, 16.5 * 32)
	await snap("06b_east_road")
	main.world.load_map("whisperwood", "west")
	await snap("07_whisperwood")
	main.world.load_map("gloomhollow", "west")
	main.world.player.global_position = Vector2(34 * 32, 5 * 32)
	await snap("08_goblin_hall")
	Game.learn_spell("spark")
	Game.give_item("rusty_sword")
	main.world.hud.open_menu("inventory")
	await snap("09_inventory")
	get_tree().quit()
