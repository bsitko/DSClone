extends Node
## Screenshots of the toolkit's cut scene tools:
##   xvfb-run godot --path . res://tests/toolkit_cut_shot.tscn -- --mods=/tmp/tkmods --out=/tmp/tkcut

var tk
var out := "/tmp/tkcut"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	tk = load("res://scenes/toolkit.tscn").instantiate()
	get_tree().root.add_child.call_deferred(tk)
	await _wait(20)
	tk.maps.open_map("village")
	tk.tabs.current_tab = 1
	tk.story.goto_block("on courier_rides_in")
	tk.story._goto_line(tk.story.code.get_caret_line() + 6)
	await _wait(10)
	await shot("01_story_cutscene")
	print("problems: ", range(tk.story.problems.item_count).map(func(i): return tk.story.problems.get_item_text(i)))
	tk.story._who_dialog("walk")
	await _wait(10)
	await shot("02_walk_dialog")
	var dlg: ConfirmationDialog = tk.story.get_children().filter(func(c): return c is ConfirmationDialog)[-1]
	dlg.get_ok_button().pressed.emit()
	await _wait(5)
	print("inserted: ", tk.story.code.get_line(tk.story.code.get_caret_line()))
	tk.story._new_scene_dialog()
	await _wait(10)
	await shot("03_new_scene_dialog")
	dlg = tk.story.get_children().filter(func(c): return c is ConfirmationDialog)[-1]
	dlg.get_ok_button().pressed.emit()
	await _wait(10)
	await shot("04_new_scene_written")
	print("scene exists: ", tk.story.has_block("on my_scene"))
	tk.story.code.insert_line_at(tk.story.code.get_caret_line() + 1, "    walk nobody_here to the_moon")
	tk.story.check()
	await _wait(5)
	print("problems after bad walk: ", range(tk.story.problems.item_count).map(func(i): return tk.story.problems.get_item_text(i)))
	await shot("05_problem")
	get_tree().quit()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
