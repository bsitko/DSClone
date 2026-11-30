extends Node
## Screenshots of the toolkit for checking its layout:
##   xvfb-run godot --path . res://tests/toolkit_shot.tscn -- --mods=/tmp/tkmods --out=/tmp/tk
## Also exercises a few editor actions (grow a map, put a room behind a door, check a story file).

var tk
var out := "/tmp/tk"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	tk = load("res://scenes/toolkit.tscn").instantiate()
	get_tree().root.add_child.call_deferred(tk)
	await _wait(20)
	await shot("01_maps_village")
	var me = tk.maps
	me.open_map("tavern")
	await _wait(10)
	await shot("02_tavern")
	me.open_map("village")
	me.group_pick.select(3)
	me._fill_palette()
	me.canvas.selected = 0
	for i in me.map.entities.size():
		if me.map.entities[i].get("type") == "npc":
			me.canvas.selected = i
			break
	me._show_inspector()
	await _wait(10)
	await shot("03_props_inspector")
	# grow the village and put a cottage with a room behind its door
	me.add_screens("right")
	me.canvas.stamp_house(Rect2i(44, 2, 6, 3))
	me._on_changed(true)
	me.make_room(Vector2i(47, 4), "test_cottage", "Test Cottage", "plank")
	me.canvas.selected = -1
	me._show_inspector()
	me.canvas.fit()
	await _wait(10)
	await shot("04_grown_draft")
	me.open_map("test_cottage")
	await _wait(10)
	await shot("05_new_room")
	tk.tabs.current_tab = 1
	tk.story.goto_block("on start")
	await _wait(10)
	await shot("06_story")
	tk.story.code.insert_line_at(tk.story.code.get_caret_line() + 1, "    give item no_such_thing banana banana")
	tk.story.check()
	await _wait(5)
	await shot("07_story_problem")
	if "--save" in OS.get_cmdline_user_args():
		tk.story.open_file(tk.story.file)
		tk.doc.texts.clear()
		print("save errors: ", tk.doc.save_all())
	get_tree().quit()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
