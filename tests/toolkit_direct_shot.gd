extends Node
## Screenshots of the toolkit's directing tools (walk, paths, wander, a voice from a spot):
##   xvfb-run godot --path . res://tests/toolkit_direct_shot.tscn -- --mods=/tmp/tkmods --out=/tmp/tkdirect

var tk
var out := "/tmp/tkdirect"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	tk = load("res://scenes/toolkit.tscn").instantiate()
	get_tree().root.add_child.call_deferred(tk)
	await _wait(20)
	tk.maps.open_map("tavern_attic")
	tk.tabs.current_tab = 1
	var st = tk.story
	st.goto_block("on start")
	var at: int = st.code.get_caret_line()
	while at < st.code.get_line_count() and not st.code.get_line(at).strip_edges().begins_with("walk wren to chamber_pot"):
		at += 1
	st._goto_line(at)
	st.code.set_caret_line(at)
	await _wait(5)
	st._walk_dialog()
	await _wait(10)
	var dlg: ConfirmationDialog = _last_dialog()
	await shot("01_walk_dialog")
	dlg.canceled.emit()
	dlg.hide()
	st._path_dialog()
	await _wait(5)
	dlg = _last_dialog()
	var stops: ItemList = _find(dlg, ItemList)
	for s in ["hatch", "wait 2", "chamber_pot", "7,3", "wait 1"]:
		stops.add_item(s)
	await _wait(10)
	await shot("02_path_dialog")
	dlg.get_ok_button().pressed.emit()
	await _wait(5)
	print("inserted: ", st.code.get_line(st.code.get_caret_line()))
	st._wander_dialog()
	await _wait(10)
	await shot("03_wander_dialog")
	_last_dialog().get_ok_button().pressed.emit()
	await _wait(5)
	print("inserted: ", st.code.get_line(st.code.get_caret_line()))
	# Marla's call from downstairs: put the bubble over the hatch
	at = 0
	while at < st.code.get_line_count() and not st.code.get_line(at).strip_edges().begins_with("Marla [at hatch]"):
		at += 1
	st.code.set_caret_line(at)
	st._say_from_dialog()
	await _wait(10)
	await shot("04_say_from_dialog")
	var d4 := _last_dialog()
	d4.canceled.emit()
	d4.hide()
	st.code.insert_line_at(st.code.get_caret_line() + 1, "    walk wren around hatch the_moon wait 2")
	st.check()
	await _wait(10)
	st._goto_line(at - 3)
	await _wait(5)
	print("problems: ", range(st.problems.item_count).map(func(i): return st.problems.get_item_text(i)))
	await shot("05_story_and_problems")
	get_tree().quit()

func _last_dialog() -> ConfirmationDialog:
	return tk.story.get_children().filter(func(c): return c is ConfirmationDialog and not c.is_queued_for_deletion())[-1]

func _find(n: Node, cls) -> Node:
	for c in n.get_children(true):
		if is_instance_of(c, cls):
			return c
		var f = _find(c, cls)
		if f != null:
			return f
	return null

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
