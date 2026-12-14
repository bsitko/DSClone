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
	me.group_pick.select(me.GROUPS.find("Props"))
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
	# select an arrival spot, a cottage, a thing with its script card
	me.open_map("village")
	await _wait(5)
	me.canvas.sel_spawn = "start"
	me._show_inspector()
	me.canvas.queue_redraw()
	await _wait(5)
	await shot("08_spawn_selected")
	me.canvas.sel_spawn = ""
	me.canvas.sel_house = me.canvas.house_at(Vector2i(5, 3))
	me._show_inspector()
	me.canvas.queue_redraw()
	await _wait(5)
	await shot("09_house_selected")
	me.canvas.sel_house = Rect2i()
	for i in me.map.entities.size():
		if me.map.entities[i].get("art") == "well":
			me.canvas.selected = i
	me._show_inspector()
	me.set_tool("select")
	await _wait(5)
	await shot("10_thing_script")
	# drag an arrival spot, move a cottage, write a script for a sign
	me.canvas.sel_spawn = "start"
	me.canvas._dragging = true
	me.canvas.tool = "select"
	me.canvas._drag(Vector2i(20, 6))
	print("spot moved: ", me.map.spawns.start)
	me.canvas.sel_spawn = ""
	me.canvas.sel_house = me.canvas.house_at(Vector2i(5, 3))
	var before: Rect2i = me.canvas.sel_house
	me.canvas.move_house(Vector2i(0, 1))
	print("house ", before, " -> ", me.canvas.sel_house, " warps: ", me.map.entities.filter(func(e): return e.get("type") == "warp" and e.get("to") == "post_station"))
	me.canvas.sel_house = Rect2i()
	var sign := {"type": "sign", "x": 3, "y": 6, "text": "Hello"}
	me.map.entities.append(sign)
	me.canvas.selected = me.map.entities.size() - 1
	me._show_inspector()
	me._open_script(sign, "on sign_village", "on sign_village\n    > hi")
	sign.event = "sign_village"
	print("script exists: ", tk.story.has_block("on sign_village"))
	await _wait(5)
	await shot("11_new_script")
	tk.tabs.current_tab = 0
	me.set_tool("paint")
	await _wait(3)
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
