extends Node
## Screenshots of the map layers (hide trees, buildings, people... to see what's underneath):
##   xvfb-run godot --path . res://tests/toolkit_layers_shot.tscn -- --mods=/tmp/tkmods --out=/tmp/tkl
## Also checks that a hidden layer can't be clicked.

var tk
var out := "/tmp/tkl"

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	tk = load("res://scenes/toolkit.tscn").instantiate()
	get_tree().root.add_child.call_deferred(tk)
	await _wait(20)
	var me = tk.maps
	for m in ["village", "whisperwood"]:
		me.open_map(m)
		await _wait(10)
		await shot("%s_1_everything" % m)
		me.set_layer(false, "trees")
		await _wait(5)
		await shot("%s_2_no_trees" % m)
		me.set_layer(false, "buildings")
		me.set_layer(false, "people")
		await _wait(5)
		await shot("%s_3_ground_only" % m)
		for l in me.Canvas.LAYERS:
			me.set_layer(true, l[0])
	# a hidden person can't be picked
	me.open_map("village")
	await _wait(5)
	var npc := -1
	for i in me.map.entities.size():
		if me.map.entities[i].get("type") == "npc":
			npc = i
			break
	var at := Vector2i(int(me.map.entities[npc].x), int(me.map.entities[npc].y))
	var seen: int = me.canvas.pick(at)
	me.set_layer(false, "people")
	var hidden: int = me.canvas.pick(at)
	print("pick person: shown=", seen == npc, " hidden=", hidden != npc)
	# the draft (plain tiles) view with trees hidden
	me.set_layer(true, "people")
	me.canvas.show_render = false
	me.open_map("whisperwood")
	await _wait(10)
	await shot("whisperwood_4_draft_everything")
	me.set_layer(false, "trees")
	await _wait(5)
	await shot("whisperwood_5_draft_no_trees")
	get_tree().quit()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
