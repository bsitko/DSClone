extends Node
## Screenshots of the pre-rendered art test screen.

func snap(name: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("shot ", name)

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots")
	var main = load("res://scripts/main.gd").new()
	add_child(main)
	await get_tree().process_frame
	Mods.enabled = {"main_story": false, "lost_sock": false, "art_test": true}
	main.new_game()
	Game.end_dialogue()
	print("errors: ", Mods.errors)
	await snap("art_01_yard")
	main.world.player.global_position = Vector2(8.6 * 32, 8.2 * 32)
	main.world.player.facing = 3
	Game.start_dialogue("odo_test")
	await snap("art_02_talk")
	Game.end_dialogue()
	main.world.player.global_position = Vector2(14 * 32, 2.2 * 32)
	main.world.player.facing = 1
	await snap("art_03_behind_fence")
	# magic: one of each spell in flight, Wren in her casting pose, and a fire burst
	var pl = main.world.player
	pl.facing = 3
	for i in 3:
		var id: String = ["spark", "frost", "thunder"][i]
		Game.spell = id
		Game.s.mp = 99
		pl.global_position = Vector2(3 * 32, (6.4 + i * 1.1) * 32)
		pl.cast()
		for k in 4:
			await get_tree().physics_frame
	var b = load("res://scripts/spell_burst.gd").new()
	b.global_position = Vector2(12 * 32, 8.6 * 32)
	main.world.entities.add_child(b)
	await snap("art_04_magic")
	get_tree().quit()
