extends Node
## Dialogue box screenshot for font look-dev: BRAMBLE_FONT=... godot res://tests/font_shot.tscn -- out.png
var main

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	main = load("res://scripts/main.gd").new()
	add_child(main)
	await get_tree().process_frame
	Mods.enabled = {"main_story": true, "lost_sock": false}
	main.new_game()
	Game.end_dialogue()
	main.world.player.global_position = Vector2(35 * 32, 6.5 * 32)
	Game.start_dialogue("marla")
	for i in 3:
		Game.dialogue_advance(-1)
	main.world.hud.dlg_text.visible_characters = -1
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
