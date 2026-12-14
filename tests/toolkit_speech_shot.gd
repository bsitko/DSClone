extends Node
## Screenshot of the toolkit's speech tools (bubbles or the bottom box):
##   xvfb-run godot --path . res://tests/toolkit_speech_shot.tscn -- --mods=/tmp/tkmods --out=/tmp/tkspeech

var tk
var out := "/tmp/tkspeech"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	tk = load("res://scenes/toolkit.tscn").instantiate()
	get_tree().root.add_child.call_deferred(tk)
	await _wait(20)
	tk.maps.open_map("whisperwood")
	tk.tabs.current_tab = 1
	tk.story.goto_block("on meg_in_the_holly")
	var st = tk.story
	var at: int = st.code.get_caret_line()
	while at < st.code.get_line_count() and not st.code.get_line(at).strip_edges().begins_with("Meg: It's a very common"):
		at += 1
	st._goto_line(at)
	st.code.set_caret_line(at)
	st.toggle_line_speech()   # -> [bubble]
	st.toggle_line_speech()   # -> [box]
	print("line now: ", st.code.get_line(at))
	st.code.set_caret_line(at - 3)
	st.insert_line("speech bubbles")
	st.check()
	await _wait(10)
	print("problems: ", range(st.problems.item_count).map(func(i): return st.problems.get_item_text(i)))
	await shot("01_speech_tools")
	st.speech_pick.select(1)
	st._save_speech()
	print("pack speech: ", Mods.start.get("speech"))
	st.speech_pick.select(0)
	st._save_speech()
	print("pack speech: ", Mods.start.get("speech"))
	get_tree().quit()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
