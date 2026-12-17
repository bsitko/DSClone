extends Node
## Editing a baked map keeps the baked picture: moving a cottage or a prop, painting, hiding layers,
## adding screens. Use a copy of the mods folder (nothing is saved):
##   xvfb-run godot --path . --resolution 1600x900 res://tests/toolkit_draft_shot.tscn -- --mods=/tmp/tkmods
var tk
var out := "/tmp/repro"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	tk = load("res://scenes/toolkit.tscn").instantiate()
	get_tree().root.add_child.call_deferred(tk)
	await _wait(20)
	var me = tk.maps
	me.open_map("village")
	await _wait(10)
	await shot("1_baked")
	me.set_layer(false, "trees")
	await _wait(5)
	await shot("2_no_trees")
	me.set_layer(false, "buildings")
	await _wait(5)
	await shot("2b_no_trees_buildings")
	me.set_layer(true, "trees")
	me.set_layer(true, "buildings")
	var c = me.canvas
	c.tool = "select"
	# move the post office house down-right
	c._press(Vector2i(6, 3), false)
	c._drag(Vector2i(7, 4))
	await _wait(3)
	await shot("3a_house_dragging")
	c._release(Vector2i(7, 4))
	await _wait(5)
	await shot("3_house_moved")
	# drag a baked prop (first baked decor)
	for i in me.map.entities.size():
		var e: Dictionary = me.map.entities[i]
		if e.get("baked", false) and e.get("type") == "decor" and int(e.y) > 11:
			print("dragging ", e.get("art"), " at ", e.x, ",", e.y)
			var at := Vector2i(int(e.x), int(e.y))
			c._press(at, false)
			c._drag(at + Vector2i(3, 1))
			c._release(at + Vector2i(3, 1))
			break
	# paint road and thin trees on the right edge
	c.tool = "paint"
	c.paint_char = "="
	c._press(Vector2i(24, 12), false)
	c._drag(Vector2i(25, 12))
	c._release(Vector2i(25, 12))
	c.paint_char = "."
	c._press(Vector2i(38, 12), false)
	c._release(Vector2i(38, 12))
	c.tool = "select"
	await _wait(5)
	await shot("4_prop_paint_tree")
	me.add_screens("right")
	await _wait(5)
	await shot("5_added_right")
	me.add_screens("up")
	await _wait(5)
	await shot("6_added_up")
	get_tree().quit()
func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
