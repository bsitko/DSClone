extends HSplitContainer
## The Maps tab: map list, asset palette, the map canvas and an inspector for whatever is selected.

const Canvas := preload("res://scripts/toolkit/map_canvas.gd")
const Art := preload("res://scripts/art.gd")
const Palette := preload("res://scripts/palette.gd")

signal status(text: String)
signal dirty_changed

var tk                      # the toolkit (top window)
var doc                     # PackDoc
var map_id := ""
var map: Dictionary = {}
var canvas: Canvas
var map_list: ItemList
var group_pick: OptionButton
var pal_list: ItemList
var pal_items: Array = []
var inspector: VBoxContainer
var tool_buttons := {}
var brush_pick: OptionButton
var info_label: Label
var undo_stack := {}        # map id -> [snapshots]
var redo_stack := {}
var atlas: Texture2D

const GROUPS := ["Ground", "Buildings", "Nature", "Props", "Furniture", "Rooms (inside)", "People", "Creatures", "Story things"]

func _ready() -> void:
	atlas = Art.make_atlas()
	split_offset = 0
	# ---- left: maps and palette
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(270, 0)
	add_child(left)
	left.add_child(_title("Maps"))
	map_list = ItemList.new()
	map_list.custom_minimum_size = Vector2(0, 170)
	map_list.item_selected.connect(func(i): open_map(map_list.get_item_metadata(i)))
	left.add_child(map_list)
	var mrow := HBoxContainer.new()
	left.add_child(mrow)
	mrow.add_child(_button("New map", _new_map_dialog.bind(false), "A new outdoor map"))
	mrow.add_child(_button("New room", _new_map_dialog.bind(true), "A new inside room (not linked to a door yet: use the Door tool for that)"))
	var grow := HBoxContainer.new()
	left.add_child(grow)
	grow.add_child(Label.new())
	grow.get_child(0).text = "Grow:"
	for d in [["→", "right"], ["↓", "down"], ["←", "left"], ["↑", "up"]]:
		grow.add_child(_button(d[0], add_screens.bind(d[1]), "Add a row or column of screens on the " + d[1]))
	grow.add_child(_button("−→", remove_screens.bind("right"), "Remove the rightmost column of screens"))
	grow.add_child(_button("−↓", remove_screens.bind("down"), "Remove the bottom row of screens"))
	left.add_child(_title("Palette"))
	group_pick = OptionButton.new()
	for g in GROUPS:
		group_pick.add_item(g)
	group_pick.item_selected.connect(func(_i): _fill_palette())
	left.add_child(group_pick)
	pal_list = ItemList.new()
	pal_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pal_list.icon_mode = ItemList.ICON_MODE_TOP
	pal_list.max_columns = 0
	pal_list.fixed_icon_size = Vector2i(64, 64)
	pal_list.fixed_column_width = 76
	pal_list.same_column_width = true
	pal_list.item_selected.connect(_palette_picked)
	left.add_child(pal_list)
	# ---- middle: tools and canvas
	var mid_split := HSplitContainer.new()
	add_child(mid_split)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_split.add_child(mid)
	var bar := HBoxContainer.new()
	mid.add_child(bar)
	for t in [["select", "Select", "Pick, drag or delete things (Del). Arrow keys nudge."],
			["paint", "Paint", "Paint the chosen ground tile"],
			["rect", "Fill box", "Drag a box to fill with the chosen tile"],
			["house", "House", "Click for a 6 x 3 cottage, or drag to size it"],
			["door", "Door", "Click a door to make a room behind it or link it to a map"],
			["spawn", "Arrival spot", "Click to mark a named spot where the player arrives"]]:
		var b := Button.new()
		b.text = t[1]
		b.tooltip_text = t[2]
		b.toggle_mode = true
		b.pressed.connect(set_tool.bind(t[0]))
		tool_buttons[t[0]] = b
		bar.add_child(b)
	bar.add_child(VSeparator.new())
	brush_pick = OptionButton.new()
	for n in [1, 2, 3, 5]:
		brush_pick.add_item("Brush %d" % n)
		brush_pick.set_item_metadata(brush_pick.item_count - 1, n)
	brush_pick.item_selected.connect(func(i): canvas.brush = brush_pick.get_item_metadata(i))
	bar.add_child(brush_pick)
	var pic := CheckBox.new()
	pic.text = "Picture"
	pic.tooltip_text = "Show the baked picture (off: plain tiles)"
	pic.button_pressed = true
	pic.toggled.connect(func(on):
		canvas.show_render = on
		canvas.queue_redraw())
	bar.add_child(pic)
	var letters := CheckBox.new()
	letters.text = "Tiles"
	letters.tooltip_text = "Show what each tile is, over the picture"
	letters.toggled.connect(func(on):
		canvas.show_letters = on
		canvas.queue_redraw())
	bar.add_child(letters)
	var grid := CheckBox.new()
	grid.text = "Grid"
	grid.button_pressed = true
	grid.toggled.connect(func(on):
		canvas.show_grid = on
		canvas.queue_redraw())
	bar.add_child(grid)
	bar.add_child(_button("Fit", func(): canvas.fit(), "Fit the whole map in view"))
	canvas = Canvas.new()
	canvas.ed = self
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.picked.connect(func(_i): _show_inspector())
	canvas.changed.connect(_on_changed)
	canvas.hovered.connect(_on_hover)
	canvas.tool_used.connect(_on_tool_used)
	mid.add_child(canvas)
	info_label = Label.new()
	info_label.add_theme_font_size_override("font_size", 13)
	mid.add_child(info_label)
	# ---- right: inspector
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(320, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid_split.add_child(scroll)
	inspector = VBoxContainer.new()
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inspector)
	set_tool("select")

func _title(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color("f2d48a"))
	return l

func _button(t: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b

# ---------------------------------------------------------------- maps

func set_doc(d) -> void:
	doc = d
	undo_stack.clear()
	redo_stack.clear()
	refresh_list()
	_fill_palette()
	var ids: Array = doc.map_ids()
	if ids.has(map_id):
		open_map(map_id)
	elif ids.size() > 0:
		open_map(Mods.start.get("map", ids[0]) if ids.has(Mods.start.get("map", "")) else ids[0])

func refresh_list() -> void:
	map_list.clear()
	for mid in doc.map_ids():
		var m: Dictionary = doc.get_map(mid)
		var label := "%s  (%s)" % [m.get("name", mid), mid]
		if m.get("draft", false):
			label += "  • draft"
		map_list.add_item(label)
		map_list.set_item_metadata(map_list.item_count - 1, mid)
		if mid == map_id:
			map_list.select(map_list.item_count - 1)

func open_map(mid: String) -> void:
	if not doc.maps.has(mid):
		return
	map_id = mid
	map = doc.get_map(mid)
	if not map.has("entities"):
		map.entities = []
	canvas.set_map(map, doc.id)
	# inside rooms want furniture, outside wants the ground and nature
	var g: String = GROUPS[group_pick.selected]
	if map.has("interior") and g in ["Ground", "Buildings", "Nature"]:
		group_pick.select(GROUPS.find("Furniture"))
		_fill_palette()
	elif not map.has("interior") and g in ["Furniture", "Rooms (inside)"]:
		group_pick.select(GROUPS.find("Ground"))
		_fill_palette()
	await get_tree().process_frame
	canvas.fit()
	refresh_list()
	_show_inspector()
	_update_info()

func _update_info() -> void:
	if map.is_empty():
		info_label.text = ""
		return
	var w: int = map.tiles[0].length()
	var h: int = map.tiles.size()
	var s := "%s: %d x %d tiles (%d x %d screens)." % [map.get("name", map_id), w, h, ceili(w / 20.0), ceili(h / 10.0)]
	if map.get("draft", false):
		s += "  Draft: changed since its picture was baked. It plays with simple art until you Bake it."
	elif not map.has("backdrop"):
		s += "  Not baked yet: plays with simple art."
	if canvas.in_map(canvas.hover):
		s += "   Tile %d, %d" % [canvas.hover.x, canvas.hover.y]
		var ch: String = map.tiles[canvas.hover.y][canvas.hover.x]
		s += " (%s)" % TILE_NAMES.get(ch, ch)
	info_label.text = s

func _on_hover(_t: Vector2i) -> void:
	_update_info()

func _on_changed(bake: bool) -> void:
	if bake:
		map.draft = true
	doc.touch_map(map_id)
	redo_stack[map_id] = []
	dirty_changed.emit()
	if bake:
		refresh_list()
	_update_info()
	if canvas.selected >= 0:
		_refresh_position_fields()

# ---------------------------------------------------------------- undo

func snapshot() -> void:
	if not undo_stack.has(map_id):
		undo_stack[map_id] = []
	undo_stack[map_id].append(map.duplicate(true))
	if undo_stack[map_id].size() > 80:
		undo_stack[map_id].pop_front()

func drop_snapshot() -> void:
	if undo_stack.get(map_id, []).size() > 0:
		undo_stack[map_id].pop_back()

func undo() -> void:
	_swap(undo_stack, redo_stack)

func redo() -> void:
	_swap(redo_stack, undo_stack)

func _swap(from: Dictionary, to: Dictionary) -> void:
	var st: Array = from.get(map_id, [])
	if st.is_empty():
		status.emit("Nothing to undo." if from == undo_stack else "Nothing to redo.")
		return
	if not to.has(map_id):
		to[map_id] = []
	to[map_id].append(map.duplicate(true))
	var snap: Dictionary = st.pop_back()
	map.clear()
	map.merge(snap)
	canvas.selected = -1
	canvas.refresh()
	doc.touch_map(map_id)
	dirty_changed.emit()
	_show_inspector()
	refresh_list()

# ---------------------------------------------------------------- tools and palette

func set_tool(t: String) -> void:
	canvas.tool = t
	for k in tool_buttons:
		tool_buttons[k].button_pressed = k == t
	if t == "select":
		pal_list.deselect_all()
	canvas.queue_redraw()
	var hints := {"select": "Click to pick something, drag to move it. Del deletes. Right-drag or middle-drag pans, wheel zooms.",
		"paint": "Painting: %s. Right-click to stop." % TILE_NAMES.get(canvas.paint_char, canvas.paint_char),
		"rect": "Drag a box to fill with %s." % TILE_NAMES.get(canvas.paint_char, canvas.paint_char),
		"house": "Click to drop a 6 x 3 cottage (top-left corner), or drag to size it. The door goes in the middle of the front.",
		"door": "Click a door tile to put a room behind it, or to send it to another map.",
		"spawn": "Click where the player should arrive, then name the spot.",
		"place": "Click to place it. Hold Shift to place several. Right-click to stop.",
		"zone": "Drag a box for the zone."}
	status.emit(hints.get(t, ""))

func cancel_tool() -> void:
	set_tool("select")

const TILE_NAMES := {".": "grass (floor inside)", "=": "dirt road", "~": "water", "b": "bridge", "p": "flower bed",
	"T": "tree", "R": "boulder", "f": "fence", "#": "rock wall", "_": "cave floor", "F": "wooden floor",
	"r": "roof", "h": "house wall", "w": "window", "d": "door", "X": "room wall", "o": "furniture (solid floor)", "s": "stairs"}

func _tile_icon(ch: String) -> Texture2D:
	var at := AtlasTexture.new()
	at.atlas = atlas
	at.region = Rect2(0, Art.kind_index({"X": "#", "o": "F", "s": "F"}.get(ch, ch)) * 32, 32, 32)
	return at

func _fill_palette() -> void:
	pal_list.clear()
	pal_items.clear()
	if doc == null:
		return
	var g: String = GROUPS[group_pick.selected]
	match g:
		"Ground":
			for ch in [".", "=", "~", "b", "p", "_", "#", "F"]:
				_pal(TILE_NAMES[ch].capitalize(), _tile_icon(ch), {"tile": ch})
		"Buildings":
			_pal("Cottage", Palette.texture("house"), {"house": true})
			for ch in ["r", "h", "w", "d"]:
				_pal(TILE_NAMES[ch].capitalize(), _tile_icon(ch), {"tile": ch})
		"Nature":
			_pal("Tree", Palette.texture("tree_oak"), {"tile": "T"})
			_pal("Boulder", Palette.texture("boulder"), {"tile": "R"})
			_pal("Fence", Palette.texture("fence"), {"tile": "f"})
			_pal("Water", _tile_icon("~"), {"tile": "~"})
			_pal("Flower bed", _tile_icon("p"), {"tile": "p"})
			_decor_group("Nature")
		"Props":
			_decor_group("Props")
		"Furniture":
			_decor_group("Furniture")
		"Rooms (inside)":
			for ch in ["X", ".", "o", "s", "d"]:
				_pal(TILE_NAMES[ch].capitalize(), _tile_icon(ch), {"tile": ch})
		"People":
			_pal("Plain villager", Art.make_character({}), {"entity": {"type": "npc", "id": "villager", "name": "Villager", "talk": "", "look": {}}})
			for rel in _sheets():
				var nm: String = rel.get_file().get_basename()
				var tex: Texture2D = Mods.texture(doc.id, rel)
				var icon: Texture2D = tex
				if tex:
					var at := AtlasTexture.new()
					at.atlas = tex
					at.region = Rect2(0, 0, 160, 160)
					icon = at
				_pal(nm.capitalize(), icon, {"entity": {"type": "npc", "id": nm, "name": nm.capitalize(), "talk": "", "look": {"sheet": rel}}})
		"Creatures":
			var ens: Array = Mods.data.get("enemies", {}).keys()
			ens.sort()
			for en in ens:
				var def: Dictionary = Mods.data.enemies[en]
				var icon: Texture2D = null
				if def.get("look", {}).has("sheet"):
					var tex: Texture2D = Mods.texture(str(def.get("_mod", doc.id)), str(def.look.sheet))
					if tex:
						var at := AtlasTexture.new()
						at.atlas = tex
						at.region = Rect2(0, 0, 160, 160)
						icon = at
				_pal(str(def.get("name", en)), icon, {"entity": {"type": "enemy", "enemy": en}})
		"Story things":
			_pal("Sign", Palette.texture("sign"), {"entity": {"type": "sign", "text": "Write the sign here."}})
			_pal("Chest", Art.make_prop("chest"), {"entity": {"type": "chest", "id": "chest", "do": [{"do": "give_gold", "amount": 10}]}})
			_pal("Dig spot", Art.make_prop("dig"), {"entity": {"type": "dig", "id": "dig", "secret": true, "do": []}})
			_pal("Cracked wall", Art.make_prop("crack"), {"entity": {"type": "crack", "id": "crack", "secret": true}})
			_pal("Bramble bush", Art.make_prop("bush"), {"entity": {"type": "bush", "id": "bramble", "secret": true}})
			_pal("Look spot (E)", null, {"entity": {"type": "decor", "art": "none", "text": "What the player sees when pressing E here."}})
			_pal("Way to a map", null, {"zone": "warp"})
			_pal("Story trigger", null, {"zone": "trigger"})
			_pal("Arrival spot", null, {"tool": "spawn"})

func _pal(label: String, icon: Texture2D, what: Dictionary) -> void:
	pal_list.add_item(label, icon)
	pal_list.set_item_tooltip(pal_list.item_count - 1, label)
	pal_items.append(what)

func _decor_group(g: String) -> void:
	var names: Array = []
	for n in Palette.meta():
		if Palette.info(n).get("group", "") == g and not (n.begins_with("tree_") or n in ["boulder", "fence", "house", "house_timber"]):
			names.append(n)
	names.sort()
	for n in names:
		var e := {"type": "decor", "art": n}
		var m := Palette.info(n)
		if g == "Furniture" and int(m.get("w", 1)) > 1:
			e.w = int(m.w)
		if n in ["stairs", "bed"]:
			e.h = int(m.get("h", 1))
		_pal(n.replace("_", " ").capitalize(), Palette.texture(n), {"entity": e})

func _sheets() -> Array:
	var out: Array = []
	var seen := {}
	for layer in doc.manifest.get("layers", []):
		var d := DirAccess.open(str(layer) + "/art")
		if d == null:
			continue
		for f in d.get_files():
			if f.ends_with(".png") and not f.begins_with("carry_") and not seen.has(f):
				var tex: Texture2D = Mods.texture(doc.id, "art/" + f)
				if tex and tex.get_height() == 640:
					seen[f] = true
					out.append("art/" + f)
	out.sort()
	return out

func _palette_picked(i: int) -> void:
	var w: Dictionary = pal_items[i]
	if w.has("tile"):
		canvas.paint_char = w.tile
		set_tool("rect" if canvas.tool == "rect" else "paint")
	elif w.has("house"):
		set_tool("house")
	elif w.has("entity"):
		canvas.place_entity = w.entity
		set_tool("place")
	elif w.has("zone"):
		canvas.zone_kind = w.zone
		set_tool("zone")
	elif w.has("tool"):
		set_tool(w.tool)

## Ids must be unique on a map (they key chests opened, rats killed...): number copies.
func unique_id(e: Dictionary) -> void:
	if not e.has("id"):
		return
	var base: String = str(e.id)
	var taken := {}
	for x in map.entities:
		if x.has("id"):
			taken[str(x.id)] = true
	if not taken.has(base):
		return
	var n := 2
	while taken.has("%s%d" % [base, n]):
		n += 1
	e.id = "%s%d" % [base, n]

# ---------------------------------------------------------------- keys

func _unhandled_key_input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or not (ev is InputEventKey) or not ev.pressed:
		return
	var k := ev as InputEventKey
	if get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit:
		return
	if k.ctrl_pressed and k.keycode == KEY_Z:
		if k.shift_pressed:
			redo()
		else:
			undo()
	elif k.ctrl_pressed and k.keycode == KEY_Y:
		redo()
	elif k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE:
		delete_selected()
	elif k.keycode == KEY_ESCAPE:
		set_tool("select")
	elif canvas.selected >= 0 and k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var e: Dictionary = map.entities[canvas.selected]
		snapshot()
		e.x = int(e.get("x", 0)) + (1 if k.keycode == KEY_RIGHT else -1 if k.keycode == KEY_LEFT else 0)
		e.y = int(e.get("y", 0)) + (1 if k.keycode == KEY_DOWN else -1 if k.keycode == KEY_UP else 0)
		_on_changed(e.get("type", "") in ["decor", "sign"])
		canvas.queue_redraw()
	else:
		return
	get_viewport().set_input_as_handled()

func delete_selected() -> void:
	if canvas.selected < 0:
		return
	snapshot()
	var e: Dictionary = map.entities[canvas.selected]
	map.entities.remove_at(canvas.selected)
	canvas.selected = -1
	_on_changed(e.get("type", "") in ["decor", "sign"])
	canvas.queue_redraw()
	_show_inspector()

# ---------------------------------------------------------------- doors, spots, zones

func _on_tool_used(t: String, a: Vector2i, b: Vector2i) -> void:
	match t:
		"spawn":
			_ask("Name this arrival spot (scripts and doors use the name):", "spot", func(name):
				name = _slug(name)
				if name == "":
					return
				snapshot()
				if not map.has("spawns"):
					map.spawns = {}
				map.spawns[name] = [a.x, a.y]
				_on_changed(false)
				canvas.queue_redraw()
				_show_inspector())
		"zone":
			snapshot()
			var e := {"type": canvas.zone_kind, "x": a.x, "y": a.y, "w": b.x - a.x + 1, "h": b.y - a.y + 1}
			if canvas.zone_kind == "warp":
				e.to = ""
				e.spawn = "start"
			else:
				e.id = "trigger"
				e.event = "my_event"
				e.once = true
				unique_id(e)
			map.entities.append(e)
			canvas.selected = map.entities.size() - 1
			_on_changed(false)
			set_tool("select")
			_show_inspector()
		"door":
			for i in map.entities.size():
				var e: Dictionary = map.entities[i]
				if e.get("type") == "warp" and Rect2i(int(e.x), int(e.y), int(e.get("w", 1)), int(e.get("h", 1))).has_point(a):
					canvas.selected = i
					set_tool("select")
					_show_inspector()
					return
			_door_dialog(a)

func _door_dialog(t: Vector2i) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Door at %d, %d" % [t.x, t.y]
	dlg.ok_button_text = "Make it"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	var is_door: bool = map.tiles[t.y][t.x] == "d"
	if not is_door:
		var warn := Label.new()
		warn.text = "This tile isn't a door (d). The way will still work, but walls block it."
		warn.add_theme_color_override("font_color", Color("ffb84a"))
		box.add_child(warn)
	var new_room := CheckBox.new()
	new_room.text = "Make a new room behind this door"
	new_room.button_pressed = not map.has("interior")
	box.add_child(new_room)
	var room_box := GridContainer.new()
	room_box.columns = 2
	box.add_child(room_box)
	room_box.add_child(_lbl("Room name"))
	var room_name := LineEdit.new()
	room_name.text = "New Cottage"
	room_name.custom_minimum_size = Vector2(240, 0)
	room_box.add_child(room_name)
	room_box.add_child(_lbl("Walls"))
	var walls := OptionButton.new()
	walls.add_item("plaster")
	walls.add_item("plank")
	room_box.add_child(walls)
	var link_box := GridContainer.new()
	link_box.columns = 2
	box.add_child(link_box)
	link_box.add_child(_lbl("Or lead to map"))
	var to := OptionButton.new()
	for mid in doc.map_ids():
		to.add_item(mid)
	link_box.add_child(to)
	link_box.add_child(_lbl("Arrive at spot"))
	var spot := OptionButton.new()
	link_box.add_child(spot)
	var fill_spots := func():
		spot.clear()
		if to.item_count == 0:
			return
		var other: Dictionary = doc.get_map(to.get_item_text(to.selected))
		for s in other.get("spawns", {"start": []}):
			spot.add_item(s)
	to.item_selected.connect(func(_i): fill_spots.call())
	fill_spots.call()
	var sync := func(on):
		room_box.visible = on
		link_box.visible = not on
	new_room.toggled.connect(sync)
	sync.call(new_room.button_pressed)
	dlg.confirmed.connect(func():
		snapshot()
		if new_room.button_pressed:
			var rid := _free_map_id(_slug(room_name.text))
			make_room(t, rid, room_name.text, walls.get_item_text(walls.selected))
			status.emit("Made the room '%s' behind the door. Double-check it in the map list, then furnish it." % room_name.text)
		elif to.item_count > 0:
			map.entities.append({"type": "warp", "x": t.x, "y": t.y, "w": 1, "h": 1, "to": to.get_item_text(to.selected),
				"spawn": spot.get_item_text(spot.selected) if spot.item_count > 0 else "start"})
		_on_changed(false)
		canvas.queue_redraw()
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()

## A new one-screen room linked both ways with the door at tile t on this map.
func make_room(t: Vector2i, rid: String, title: String, walls: String) -> void:
	var rows: Array = []
	for y in 10:
		if y < 2:
			rows.append("X".repeat(20))
		elif y == 9:
			rows.append("X".repeat(10) + "d" + "X".repeat(9))
		else:
			rows.append("X" + ".".repeat(18) + "X")
	var outside := map_id
	var back := "from_" + rid
	var room := {"name": title, "ambient": "fff2e0", "music": "", "ambience": "",
		"interior": {"wall_h": 2.6, "walls": walls, "windows": [4, 15]},
		"spawns": {"door": [10, 8]}, "screens": {"0,0": rid}, "tiles": rows,
		"entities": [{"type": "warp", "x": 10, "y": 9, "w": 1, "h": 1, "to": outside, "spawn": back}],
		"actor_tint": "d8c4a8", "draft": true}
	doc.add_map(rid, room)
	if not map.has("spawns"):
		map.spawns = {}
	map.spawns[back] = [t.x, t.y + 1]
	map.entities.append({"type": "warp", "x": t.x, "y": t.y, "w": 1, "h": 1, "to": rid, "spawn": "door"})
	refresh_list()

func _free_map_id(base: String) -> String:
	if base == "":
		base = "room"
	var id := base
	var n := 2
	while doc.maps.has(id):
		id = "%s_%d" % [base, n]
		n += 1
	return id

static func _slug(s: String) -> String:
	var out := ""
	for c in s.strip_edges().to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
		elif out != "" and not out.ends_with("_"):
			out += "_"
	return out.trim_suffix("_")

func _lbl(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l

func _ask(question: String, default: String, cb: Callable) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Bramblemoor Toolkit"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	box.add_child(_lbl(question))
	var le := LineEdit.new()
	le.text = default
	le.custom_minimum_size = Vector2(300, 0)
	box.add_child(le)
	le.text_submitted.connect(func(_t): dlg.get_ok_button().pressed.emit())
	dlg.confirmed.connect(func():
		cb.call(le.text)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()
	le.grab_focus()
	le.select_all()

# ---------------------------------------------------------------- new maps and resizing

func _new_map_dialog(room: bool) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "New room" if room else "New map"
	var g := GridContainer.new()
	g.columns = 2
	dlg.add_child(g)
	g.add_child(_lbl("Name"))
	var nm := LineEdit.new()
	nm.text = "New Room" if room else "New Map"
	nm.custom_minimum_size = Vector2(240, 0)
	g.add_child(nm)
	var sw := SpinBox.new()
	var sh := SpinBox.new()
	if not room:
		g.add_child(_lbl("Screens across"))
		sw.min_value = 1
		sw.max_value = 12
		sw.value = 2
		g.add_child(sw)
		g.add_child(_lbl("Screens down"))
		sh.min_value = 1
		sh.max_value = 12
		sh.value = 1
		g.add_child(sh)
	dlg.confirmed.connect(func():
		var mid := _free_map_id(_slug(nm.text))
		if room:
			var rows: Array = []
			for y in 10:
				rows.append("X".repeat(20) if y < 2 or y == 9 else "X" + ".".repeat(18) + "X")
			doc.add_map(mid, {"name": nm.text, "ambient": "fff2e0", "music": "", "ambience": "",
				"interior": {"wall_h": 2.6, "walls": "plaster", "windows": [4, 15]}, "spawns": {"start": [10, 6]},
				"screens": {"0,0": mid}, "tiles": rows, "entities": [], "actor_tint": "d8c4a8", "draft": true})
		else:
			var w := int(sw.value) * 20
			var h := int(sh.value) * 10
			var rows: Array = []
			for y in h:
				rows.append(".".repeat(w))
			doc.add_map(mid, {"name": nm.text, "ambient": "fff6e8", "music": "", "ambience": "", "life": "butterflies",
				"spawns": {"start": [w / 2, h / 2]}, "screens": {}, "tiles": rows, "entities": [], "draft": true})
		dirty_changed.emit()
		refresh_list()
		open_map(mid)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()

## Grow the map by a column (20 tiles) or row (10 tiles) of screens. Left and up shift everything over.
func add_screens(side: String) -> void:
	if map.is_empty():
		return
	snapshot()
	var fill := "X" if map.has("interior") else "."
	var tiles: Array = map.tiles
	var w: int = tiles[0].length()
	var shift := Vector2i(20 if side == "left" else 0, 10 if side == "up" else 0)
	match side:
		"right":
			for y in tiles.size():
				tiles[y] = tiles[y] + fill.repeat(20)
		"left":
			for y in tiles.size():
				tiles[y] = fill.repeat(20) + tiles[y]
		"down":
			for i in 10:
				tiles.append(fill.repeat(w))
		"up":
			for i in 10:
				tiles.insert(0, fill.repeat(w))
	if shift != Vector2i.ZERO:
		_shift_all(shift)
	_on_changed(true)
	canvas.refresh()
	canvas.fit()
	status.emit("Added screens on the %s. Paint them, then Bake when you're happy." % side)

func remove_screens(side: String) -> void:
	if map.is_empty():
		return
	var tiles: Array = map.tiles
	var w: int = tiles[0].length()
	var h: int = tiles.size()
	if (side == "right" and w <= 20) or (side == "down" and h <= 10):
		status.emit("A map needs at least one screen.")
		return
	snapshot()
	if side == "right":
		for y in h:
			tiles[y] = tiles[y].substr(0, w - 20)
	else:
		tiles.resize(h - 10)
	var nw: int = tiles[0].length()
	var nh: int = tiles.size()
	var kept: Array = []
	for e in map.entities:
		if e.get("type") == "sprite" or (int(e.get("x", 0)) < nw and int(e.get("y", 0)) < nh):
			kept.append(e)
	map.entities = kept
	for s in map.get("spawns", {}).keys():
		var p: Array = map.spawns[s]
		if int(p[0]) >= nw or int(p[1]) >= nh:
			map.spawns.erase(s)
	_on_changed(true)
	canvas.refresh()
	canvas.fit()

func _shift_all(d: Vector2i) -> void:
	for e in map.entities:
		if e.get("type") == "sprite":
			e.x = float(e.x) + d.x * 32
			e.y = float(e.y) + d.y * 32
			e.base_y = float(e.base_y) + d.y * 32
		else:
			e.x = int(e.get("x", 0)) + d.x
			e.y = int(e.get("y", 0)) + d.y
			if e.has("flee"):
				for p in e.flee:
					p[0] = int(p[0]) + d.x
					p[1] = int(p[1]) + d.y
	for s in map.get("spawns", {}):
		var p: Array = map.spawns[s]
		map.spawns[s] = [int(p[0]) + d.x, int(p[1]) + d.y]
	var screens := {}
	for k in map.get("screens", {}):
		var xy: PackedStringArray = k.split(",")
		screens["%d,%d" % [int(xy[0]) + d.x / 20, int(xy[1]) + d.y / 10]] = map.screens[k]
	map.screens = screens
	# warps on other maps that arrive at coordinates aren't used; spawns are by name, so doors keep working

# ---------------------------------------------------------------- inspector

const FIELDS := {
	"npc": [["name", "str"], ["id", "str"], ["talk", "dialogue"], ["face", "face"], ["wander", "int"], ["event", "str"], ["if", "str"]],
	"enemy": [["enemy", "enemy"], ["id", "str"], ["if", "str"]],
	"sign": [["text", "text"], ["event", "str"], ["if", "str"]],
	"decor": [["art", "str"], ["text", "text"], ["event", "str"], ["w", "int"], ["h", "int"], ["walk", "bool"], ["save", "bool"], ["if", "str"]],
	"chest": [["id", "str"], ["secret", "bool"], ["if", "str"]],
	"dig": [["id", "str"], ["hint", "text"], ["secret", "bool"]],
	"crack": [["id", "str"], ["secret", "bool"]],
	"bush": [["id", "str"], ["secret", "bool"]],
	"warp": [["to", "map"], ["spawn", "spawn"], ["w", "int"], ["h", "int"], ["if", "str"], ["blocked", "text"]],
	"trigger": [["event", "str"], ["id", "str"], ["once", "bool"], ["w", "int"], ["h", "int"], ["if", "str"]],
}
const FIELD_HELP := {"talk": "The dialogue (in the story files) this person uses", "if": "Only there while this is true, e.g. quest tab active",
	"event": "Runs 'on <event>' in your story when used", "wander": "Strolls up to this many tiles from here",
	"walk": "Can be walked through", "save": "Pressing E here offers to save", "once": "Fires only the first time",
	"blocked": "Message shown while the 'if' keeps the way shut", "secret": "Counts toward the secrets found"}

var _pos_label: Label

func _show_inspector() -> void:
	for c in inspector.get_children():
		c.queue_free()
	_pos_label = null
	if map.is_empty():
		return
	var i := canvas.selected
	if i < 0 or i >= map.entities.size():
		_map_inspector()
		return
	var e: Dictionary = map.entities[i]
	var kind: String = e.get("type", "")
	inspector.add_child(_title({"npc": "Person", "enemy": "Creature", "decor": "Thing", "warp": "Way to a map",
		"trigger": "Story trigger", "sign": "Sign", "chest": "Chest", "dig": "Dig spot", "crack": "Cracked wall", "bush": "Bramble bush"}.get(kind, kind.capitalize())))
	_pos_label = _lbl("")
	inspector.add_child(_pos_label)
	_refresh_position_fields()
	for f in FIELDS.get(kind, []):
		_field(e, f[0], f[1])
	if kind == "warp" and doc.maps.has(str(e.get("to", ""))):
		inspector.add_child(_button("Open %s" % e.to, func(): open_map(str(e.to))))
	if kind == "npc" and str(e.get("talk", "")) != "":
		inspector.add_child(_button("Edit '%s' in the story" % e.talk, func(): tk.show_dialogue(str(e.talk))))
	inspector.add_child(HSeparator.new())
	_json_box(e, func(d):
		e.clear()
		e.merge(d))
	inspector.add_child(_button("Delete (Del)", delete_selected))

func _refresh_position_fields() -> void:
	if _pos_label and canvas.selected >= 0 and canvas.selected < map.entities.size():
		var e: Dictionary = map.entities[canvas.selected]
		_pos_label.text = "At tile %d, %d" % [int(e.get("x", 0)), int(e.get("y", 0))]

func _field(e: Dictionary, key: String, kind: String) -> void:
	var row := VBoxContainer.new()
	inspector.add_child(row)
	var l := _lbl(key.capitalize() + ("  (%s)" % FIELD_HELP[key] if FIELD_HELP.has(key) else ""))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color("c9c0b0"))
	row.add_child(l)
	var set_val := func(v):
		snapshot()
		if (typeof(v) == TYPE_STRING and v == "") or (typeof(v) == TYPE_BOOL and not v and key != "walk"):
			e.erase(key)
		else:
			e[key] = v
		_on_changed(e.get("type", "") in ["decor", "sign"] and key in ["art", "w", "h"])
		canvas.queue_redraw()
	match kind:
		"bool":
			var cb := CheckBox.new()
			cb.text = "yes"
			cb.button_pressed = bool(e.get(key, false))
			cb.toggled.connect(set_val)
			row.add_child(cb)
		"int", "face":
			var sp := SpinBox.new()
			sp.min_value = 0
			sp.max_value = 3 if kind == "face" else 200
			sp.value = int(e.get(key, 1 if key in ["w", "h"] else 0))
			if kind == "face":
				sp.tooltip_text = "0 down, 1 up, 2 left, 3 right"
			sp.value_changed.connect(func(v): set_val.call(int(v)))
			row.add_child(sp)
		"text":
			var te := TextEdit.new()
			te.text = str(e.get(key, ""))
			te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			te.custom_minimum_size = Vector2(0, 70)
			te.focus_exited.connect(func():
				if te.text != str(e.get(key, "")):
					set_val.call(te.text))
			row.add_child(te)
		"map", "spawn", "dialogue", "enemy":
			var ob := OptionButton.new()
			var opts: Array = []
			match kind:
				"map":
					opts = doc.map_ids()
				"spawn":
					var target: String = str(e.get("to", map_id))
					opts = doc.get_map(target).get("spawns", {}).keys() if doc.maps.has(target) else []
				"dialogue":
					opts = [""] + Mods.data.get("dialogue", {}).keys()
				"enemy":
					opts = Mods.data.get("enemies", {}).keys()
			var cur := str(e.get(key, ""))
			if cur != "" and not opts.has(cur):
				opts.append(cur)
			for o in opts:
				ob.add_item(o if o != "" else "(nobody)")
				ob.set_item_metadata(ob.item_count - 1, o)
				if o == cur:
					ob.select(ob.item_count - 1)
			ob.item_selected.connect(func(ix):
				set_val.call(ob.get_item_metadata(ix))
				if kind == "map":
					_show_inspector())
			row.add_child(ob)
		_:
			var le := LineEdit.new()
			le.text = str(e.get(key, ""))
			var commit := func(_t = null):
				if le.text != str(e.get(key, "")):
					set_val.call(le.text)
			le.text_submitted.connect(commit)
			le.focus_exited.connect(commit)
			row.add_child(le)

func _json_box(d: Dictionary, apply: Callable, skip := []) -> void:
	var l := _lbl("Everything (advanced, JSON)")
	l.add_theme_font_size_override("font_size", 12)
	inspector.add_child(l)
	var shown := {}
	for k in d:
		if not skip.has(k):
			shown[k] = d[k]
	var te := TextEdit.new()
	te.text = doc.dump(shown)
	te.custom_minimum_size = Vector2(0, 160)
	te.add_theme_font_size_override("font_size", 12)
	inspector.add_child(te)
	inspector.add_child(_button("Apply", func():
		var parsed = JSON.parse_string(te.text)
		if typeof(parsed) != TYPE_DICTIONARY:
			status.emit("That isn't valid JSON: check the commas and quotes.")
			return
		snapshot()
		apply.call(parsed)
		_on_changed(true)
		canvas.refresh()
		_show_inspector()))

func _map_inspector() -> void:
	inspector.add_child(_title("Map: " + map_id))
	var hint := _lbl("Nothing selected. Pick something on the map to change it, or set up the map here.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	inspector.add_child(hint)
	for f in [["name", "Name shown on screen"], ["music", "Music track name"], ["ambience", "Background sound loop"],
			["ambient", "Light color (hex, e.g. fff6e8)"], ["life", "Ambient life: butterflies, fireflies, bats or empty"]]:
		inspector.add_child(_lbl(f[1]))
		var le := LineEdit.new()
		le.text = str(map.get(f[0], ""))
		var key: String = f[0]
		var commit := func(_t = null):
			if le.text != str(map.get(key, "")):
				snapshot()
				map[key] = le.text
				_on_changed(false)
				refresh_list()
		le.text_submitted.connect(commit)
		le.focus_exited.connect(commit)
		inspector.add_child(le)
	var dark := CheckBox.new()
	dark.text = "Dark (the player carries a light)"
	dark.button_pressed = map.get("dark", false)
	dark.toggled.connect(func(on):
		snapshot()
		map.dark = on
		_on_changed(false))
	inspector.add_child(dark)
	inspector.add_child(_title("Screens"))
	var sh := _lbl("Each 20 x 10 screen can have a name. Story scripts use 'on enter <name>'.")
	sh.autowrap_mode = TextServer.AUTOWRAP_WORD
	inspector.add_child(sh)
	for sy in ceili(map.tiles.size() / 10.0):
		for sx in ceili(map.tiles[0].length() / 20.0):
			var key := "%d,%d" % [sx, sy]
			var row := HBoxContainer.new()
			inspector.add_child(row)
			row.add_child(_lbl(key))
			var le := LineEdit.new()
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.text = str(map.get("screens", {}).get(key, ""))
			le.placeholder_text = "%s_%d_%d" % [map_id, sx, sy]
			var commit := func(_t = null):
				snapshot()
				if not map.has("screens"):
					map.screens = {}
				if le.text.strip_edges() == "":
					map.screens.erase(key)
				else:
					map.screens[key] = _slug(le.text)
				_on_changed(false)
				canvas.queue_redraw()
			le.text_submitted.connect(commit)
			le.focus_exited.connect(func(): if le.text != str(map.get("screens", {}).get(key, "")): commit.call())
			row.add_child(le)
	inspector.add_child(_title("Arrival spots"))
	for s in map.get("spawns", {}):
		var row := HBoxContainer.new()
		inspector.add_child(row)
		var p: Array = map.spawns[s]
		var l := _lbl("%s  (%d, %d)" % [s, int(p[0]), int(p[1])])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var sname: String = s
		row.add_child(_button("Play here", func(): tk.play_at(map_id, sname)))
		row.add_child(_button("✕", func():
			snapshot()
			map.spawns.erase(sname)
			_on_changed(false)
			_show_inspector()))
	inspector.add_child(HSeparator.new())
	_json_box(map, func(d):
		for k in d:
			map[k] = d[k]
		for k in map.keys():
			if not d.has(k) and not k in ["tiles", "entities"]:
				map.erase(k), ["tiles", "entities"])
