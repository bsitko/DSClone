extends Node
## Toolkit screenshots of the rocks, fences and thin-trees tools on Whisperwood:
##   xvfb-run godot --path . res://tests/toolkit_rocks_shot.tscn -- --out=/tmp/tk
## Nothing is saved: the map is only changed in memory.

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
	var me = tk.maps
	me.open_map("whisperwood")
	me.canvas.fit()
	for g in ["Rocks and stone", "Fences and walls"]:
		me.group_pick.select(me.GROUPS.find(g))
		me._fill_palette()
		me.pal_list.select(0)
		me._palette_picked(0)
		await _wait(8)
		await shot("palette_" + g.split(" ")[0].to_lower())
	# thin trees: one stroke along the southern treeline
	me.set_tool("thin")
	me.brush_pick.select(3)
	me.canvas.brush = 5
	me.thin_pick.select(1)
	me.canvas.thin_amount = 0.5
	var before := 0
	for r in me.canvas.tiles:
		before += r.count("T")
	me.canvas.hover = Vector2i(4, 8)
	me.canvas._press(Vector2i(4, 8), false)
	for x in range(5, 20):
		me.canvas.hover = Vector2i(x, 8)
		me.canvas._drag(Vector2i(x, 8))
	me.canvas._release(Vector2i(19, 8))
	var after := 0
	for r in me.canvas.tiles:
		after += r.count("T")
	print("thinned trees: %d -> %d" % [before, after])
	await _wait(8)
	await shot("thin_trees")
	# a breakable barrel with loot, selected
	me.set_tool("select")
	var e := {"type": "crack", "id": "barrel", "art": "barrel", "hint": "Just a barrel.", "do": [{"do": "give_item", "item": "potion"}], "x": 30, "y": 7}
	me.map.entities.append(e)
	me.canvas.selected = me.map.entities.size() - 1
	me._show_inspector()
	await _wait(8)
	await shot("barrel_loot")
	get_tree().quit()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
