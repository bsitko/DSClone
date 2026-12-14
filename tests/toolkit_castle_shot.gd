extends Node
## Toolkit screenshot of the castle and square palette on the sample map:
##   xvfb-run godot --path . res://tests/toolkit_castle_shot.tscn -- --mods=/tmp/tkmods --out=/tmp/tk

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
	me.open_map("castle_town")
	me.group_pick.select(me.GROUPS.find("Castles and squares"))
	me._fill_palette()
	me.pal_list.select(1)
	await _wait(12)
	await shot("castle_palette")
	get_tree().quit()

func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)
