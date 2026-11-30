extends Node
## Bakes one map through the toolkit's bake window (needs BRAMBLEMOOR_BPY_PYTHON or Blender):
##   BRAMBLEMOOR_BPY_PYTHON=/path/python godot --headless --path . res://tests/bake_test.tscn -- --mods=DIR --map=ID [--quick]

func _ready() -> void:
	var mid := ""
	var quick := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			mid = a.substr(6)
		quick = quick or a == "--quick"
	Mods.scan()
	var doc = preload("res://scripts/toolkit/pack_doc.gd").new()
	doc.open(Mods.get_manifest("main_story"))
	var rel: String = doc.maps[mid]
	doc.dirty[rel] = true
	print("save: ", doc.save_all())
	var w = preload("res://scripts/toolkit/bake_window.gd").new()
	add_child(w)
	w.blender_edit.text = ""
	w.quick.button_pressed = quick
	w.setup(mid, ProjectSettings.globalize_path(doc.write_path(rel)), ProjectSettings.globalize_path(Mods.overlay_root() + "/" + doc.folder))
	w.baked.connect(func(m): print("BAKED ", m))
	w.start()
	print(w.state.text)
	while w.pid >= 0 or w.start_btn.disabled:
		await get_tree().create_timer(1.0).timeout
	print(w.state.text)
	print(w.log_box.text.right(1500))
	get_tree().quit()
