extends HSplitContainer
## The Maps tab: map list, asset palette, the map canvas and an inspector for whatever is selected.

const Canvas := preload("res://scripts/toolkit/map_canvas.gd")
const Art := preload("res://scripts/art.gd")
const Palette := preload("res://scripts/palette.gd")
const TK := preload("res://scripts/toolkit/tk_theme.gd")
const DraftView := preload("res://scripts/draft_view.gd")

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
var thin_pick: OptionButton
var info_label: Label
var hint_label: Label
var size_box: VBoxContainer
var size_label: VBoxContainer
var undo_stack := {}        # map id -> [snapshots]
var redo_stack := {}
var atlas: Texture2D
var layer_checks := {}

const GROUPS := ["Ground", "Rocks and stone", "Fences and walls", "Water and cliffs", "Buildings", "Castles and squares", "Nature", "Props", "Furniture", "Cellar", "Rooms (inside)", "People", "Creatures", "Story things"]

func _ready() -> void:
	atlas = Art.make_atlas()
	split_offset = 0
	# ---- left column: 1 pick a map, 2 its size, 3 the palette
	var left_scroll := VBoxContainer.new()
	left_scroll.custom_minimum_size = Vector2(300, 0)
	add_child(left_scroll)
	var c1: Array = TK.card()
	left_scroll.add_child(c1[0])
	c1[1].add_child(TK.heading("1. Pick a map"))
	map_list = ItemList.new()
	map_list.custom_minimum_size = Vector2(0, 190)
	map_list.item_selected.connect(func(i):
		if map_list.get_item_metadata(i) != null:
			open_map(map_list.get_item_metadata(i)))
	c1[1].add_child(map_list)
	var mrow := HBoxContainer.new()
	c1[1].add_child(mrow)
	mrow.add_child(_button("+ New outdoor map", _new_map_dialog.bind(false), "A new map outside: a forest, a road, another village"))
	mrow.add_child(_button("+ New room", _new_map_dialog.bind(true), "A new inside room. Tip: the Door tool makes a room AND links it to a door for you."))
	for b in mrow.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var c2: Array = TK.card()
	left_scroll.add_child(c2[0])
	size_box = c2[1]
	size_label = TK.heading("2. Map size", "")
	c2[1].add_child(size_label)
	var grid_add := GridContainer.new()
	grid_add.columns = 2
	c2[1].add_child(grid_add)
	for d in [["Add screens right  ▶", "right"], ["Add screens below  ▼", "down"], ["◀  Add screens left", "left"], ["▲  Add screens above", "up"]]:
		var b := _button(d[0], add_screens.bind(d[1]), "Adds a whole column or row of screens (20 x 10 tiles each) on that side. Everything already there stays where it is.")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_add.add_child(b)
	var rem := HBoxContainer.new()
	c2[1].add_child(rem)
	var rl := TK.note("Remove:")
	rl.autowrap_mode = TextServer.AUTOWRAP_OFF
	rem.add_child(rl)
	rem.add_child(_button("right column", remove_screens.bind("right"), "Removes the rightmost column of screens and everything on them"))
	rem.add_child(_button("bottom row", remove_screens.bind("down"), "Removes the bottom row of screens and everything on them"))
	var mv := _button("⇄ Move a screen", set_tool.bind("screen"), "Drag a whole screen onto another one: the two swap places, with everything on them")
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c2[1].add_child(mv)
	var c3: Array = TK.card()
	c3[0].size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(c3[0])
	c3[1].add_child(TK.heading("3. Pick something to add", "Then click on the map."))
	group_pick = OptionButton.new()
	for g in GROUPS:
		group_pick.add_item(g)
	group_pick.item_selected.connect(func(_i): _fill_palette())
	c3[1].add_child(group_pick)
	pal_list = ItemList.new()
	pal_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pal_list.icon_mode = ItemList.ICON_MODE_TOP
	pal_list.max_columns = 0
	pal_list.fixed_icon_size = Vector2i(54, 54)
	pal_list.fixed_column_width = 74
	pal_list.same_column_width = true
	pal_list.add_theme_font_size_override("font_size", 13)
	pal_list.item_selected.connect(_palette_picked)
	c3[1].add_child(pal_list)
	# ---- middle: tools, what the tool does, the map, what's under the mouse
	var mid_split := HSplitContainer.new()
	add_child(mid_split)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_split.add_child(mid)
	var bar := HBoxContainer.new()
	mid.add_child(bar)
	var tl := TK.note("Tool:", 14)
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	bar.add_child(tl)
	for t in [["select", "Select", "Pick, move or delete things on the map"],
			["paint", "Paint", "Paint the ground or tile picked in the palette"],
			["rect", "▭ Fill box", "Drag a box to fill with the ground picked in the palette"],
			["copy", "⧉ Copy & stamp", "Drag a box round some ground to copy it, then click to stamp copies of it (baked look and all)"],
			["thin", "Thin trees", "Brush over woods to take out some of the trees and open up clearings"],
			["house", "⌂ House", "Drop a cottage"],
			["door", "Door", "Click a door to build a room behind it, or send it to another map"],
			["spawn", "⚑ Arrival spot", "Mark a named spot where the player arrives"]]:
		var b := Button.new()
		b.text = t[1]
		b.tooltip_text = t[2]
		b.toggle_mode = true
		if t[0] == "house":
			b.pressed.connect(func(): canvas.house_kind = "house")
		if t[0] == "copy":
			b.pressed.connect(func(): canvas.clip = Rect2i())   # (pressing it again starts a new copy)
		b.pressed.connect(set_tool.bind(t[0]))
		tool_buttons[t[0]] = b
		bar.add_child(b)
	brush_pick = OptionButton.new()
	for n in [1, 2, 3, 5, 7, 9]:
		brush_pick.add_item("Brush size %d" % n)
		brush_pick.set_item_metadata(brush_pick.item_count - 1, n)
	brush_pick.tooltip_text = "How many tiles Paint and Thin trees cover at once"
	brush_pick.item_selected.connect(func(i): canvas.brush = brush_pick.get_item_metadata(i))
	bar.add_child(brush_pick)
	thin_pick = OptionButton.new()
	for o in [["Thin a few (1 in 3)", 0.34], ["Thin half", 0.5], ["Clear them all", 1.0]]:
		thin_pick.add_item(o[0])
		thin_pick.set_item_metadata(thin_pick.item_count - 1, o[1])
	thin_pick.tooltip_text = "How many of the trees under the brush Thin trees takes out"
	thin_pick.item_selected.connect(func(i): canvas.thin_amount = thin_pick.get_item_metadata(i))
	thin_pick.visible = false
	bar.add_child(thin_pick)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_button("⤢ Fit", func(): canvas.fit(), "Zoom to see the whole map"))
	# ---- layers: hide trees, buildings, people... to see and edit what's underneath
	var lrow := HFlowContainer.new()
	lrow.add_theme_constant_override("h_separation", 2)
	mid.add_child(lrow)
	var ll := TK.note("Show:", 14)
	ll.autowrap_mode = TextServer.AUTOWRAP_OFF
	lrow.add_child(ll)
	var short := {"trees": "Trees & rocks", "buildings": "Buildings", "props": "Props", "people": "People", "markers": "Ways & spots"}
	for i in Canvas.LAYERS.size():
		var id: String = Canvas.LAYERS[i][0]
		var cb := CheckBox.new()
		cb.text = "%d %s" % [i + 1, short[id]]
		cb.button_pressed = true
		cb.focus_mode = Control.FOCUS_NONE
		cb.tooltip_text = "%s: untick to hide them so you can see and edit what's underneath.\nHidden things can't be clicked. Key %d switches this on and off, 0 shows everything." % [Canvas.LAYERS[i][1], i + 1]
		cb.toggled.connect(set_layer.bind(id))
		layer_checks[id] = cb
		lrow.add_child(cb)
	lrow.add_child(VSeparator.new())
	for v in [["render", "Baked picture", true, "Off: show the plain tiles instead of the baked picture"],
			["letters", "Tile types", false, "Colour each tile by its type (ground, water, wall...) over the picture"],
			["grid", "Grid", true, "Tile grid lines"]]:
		var cb := CheckBox.new()
		cb.text = v[1]
		cb.button_pressed = v[2]
		cb.focus_mode = Control.FOCUS_NONE
		cb.tooltip_text = v[3]
		cb.toggled.connect(func(on):
			match v[0]:
				"render": canvas.show_render = on
				"letters": canvas.show_letters = on
				"grid": canvas.show_grid = on
			canvas.queue_redraw())
		lrow.add_child(cb)
	var hb: Array = TK.hint_bar()
	mid.add_child(hb[0])
	hint_label = hb[1]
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
	info_label.add_theme_color_override("font_color", TK.MUTED)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(info_label)
	# ---- right: details of what's selected
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(340, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid_split.add_child(scroll)
	inspector = VBoxContainer.new()
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inspector.add_theme_constant_override("separation", 8)
	scroll.add_child(inspector)
	set_tool("select")

## Shows or hides one layer of the map (trees, buildings, props, people, markers).
func set_layer(on: bool, id: String) -> void:
	canvas.layers[id] = on
	if layer_checks.has(id) and layer_checks[id].button_pressed != on:
		layer_checks[id].set_pressed_no_signal(on)
	# something hidden can't stay selected
	if not on and canvas.selected >= 0 and canvas.selected < map.get("entities", []).size() and not canvas.shown(map.entities[canvas.selected]):
		canvas.selected = -1
		_show_inspector()
	if not on and id == "markers":
		canvas.sel_spawn = ""
	if not on and id == "buildings":
		canvas.sel_house = Rect2i()
	canvas.queue_redraw()
	var hidden: Array = []
	for l in Canvas.LAYERS:
		if not canvas.layers[l[0]]:
			hidden.append(str(l[1]).to_lower())
	status.emit("Hidden: %s. Press 0 to show everything." % ", ".join(hidden) if hidden.size() > 0 else "Showing every layer.")

func _title(t: String) -> Control:
	return TK.heading(t)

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
	for inside in [false, true]:
		map_list.add_item("OUTDOORS" if not inside else "ROOMS AND INSIDES")
		var hi := map_list.item_count - 1
		map_list.set_item_selectable(hi, false)
		map_list.set_item_custom_fg_color(hi, TK.ACCENT)
		var ids: Array = []
		for mid in doc.map_ids():
			if doc.get_map(mid).has("interior") == inside:
				ids.append(mid)
		ids.sort_custom(func(a, b): return str(doc.get_map(a).get("name", a)) < str(doc.get_map(b).get("name", b)))
		for mid in ids:
			var m: Dictionary = doc.get_map(mid)
			var label := "   " + str(m.get("name", mid))
			if m.get("draft", false) or not m.has("backdrop"):
				label += "   ✎ not baked"
			map_list.add_item(label)
			var i := map_list.item_count - 1
			map_list.set_item_metadata(i, mid)
			map_list.set_item_tooltip(i, "%s (id: %s)%s" % [m.get("name", mid), mid,
				"\nChanged since its last bake: plays with simple ground until you bake it." if m.get("draft", false) else ""])
			if mid == map_id:
				map_list.select(i)
				map_list.ensure_current_is_visible()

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
	if map.has("interior") and g in ["Ground", "Rocks and stone", "Fences and walls", "Water and cliffs", "Buildings", "Castles and squares", "Nature"]:
		group_pick.select(GROUPS.find("Furniture"))
		_fill_palette()
	elif not map.has("interior") and g in ["Furniture", "Cellar", "Rooms (inside)"]:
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
	var sw := ceili(w / 20.0)
	var sh := ceili(h / 10.0)
	size_label.get_child(0).text = "2. Map size: %d x %d screens" % [sw, sh]
	if size_label.get_child_count() < 2:
		size_label.add_child(TK.note(""))
	size_label.get_child(1).text = "A screen is one view of the game (20 x 10 tiles). No size limit."
	var s := ""
	if map.get("draft", false):
		s = ("✎ Changed since its last bake: the changed spots show as plain tiles (and moved things leave their shadow) until you press Bake this map." if DraftView.usable(map)
			else "✎ Changed since its last bake: plays with plain ground until you press Bake this map.")
	elif map.get("rebake", false):
		s = "Props moved since the last bake: they show as separate pieces over the baked picture. Bake this map to blend them in."
	elif not map.has("backdrop"):
		s = "✎ Not baked yet: plays with plain ground until you press Bake this map."
	if canvas.in_map(canvas.hover):
		var ch: String = map.tiles[canvas.hover.y][canvas.hover.x]
		var scr: String = map.get("screens", {}).get("%d,%d" % [canvas.hover.x / 20, canvas.hover.y / 10], "")
		s = "Mouse: tile %d, %d, %s%s.   " % [canvas.hover.x, canvas.hover.y, TILE_NAMES.get(ch, ch),
			(" on screen '%s'" % scr) if scr != "" else ""] + s
	info_label.text = s

func _on_hover(_t: Vector2i) -> void:
	_update_info()

## Props the bake drew into the map's picture walk with the map, so moving one doesn't throw the whole
## baked picture away. A moved, changed, copied or deleted prop is "lifted": it (and anything the bake
## drew into the same picture piece) shows as its own palette piece over the baked picture, in the
## toolkit and in the game. Things painted flat into the ground (hatches, stairs, bottles) leave their
## old painted copy behind until the next bake, which also tidies the lighting.
func lift(e: Dictionary) -> void:
	if not e.get("type", "") in ["decor", "sign"]:
		return
	if map.has("backdrop") and not map.get("draft", false):
		map.rebake = true
	if not e.get("baked", false):
		return
	var piece := _piece_of(e)
	e.erase("baked")
	# its copy is still painted into the baked ground: cover where it stood with plain floor until the next bake
	var art := str(e.get("art", e.get("type", "")))
	if Palette.has(art) and Palette.texture(art) != null:
		DraftView.add_patch_tiles(map, DraftView.palette_coverage(art, float(e.get("x", 0)), float(e.get("y", 0))))
	else:
		DraftView.add_patch(map, Rect2i(int(e.get("x", 0)), int(e.get("y", 0)), int(e.get("w", 1)), int(e.get("h", 1))))
	if piece == "":
		return
	for o in map.entities:
		if o.get("type", "") == "sprite" and str(o.get("image", "")) == piece:
			o.hidden = true
		elif o.get("baked", false) and _piece_of(o) == piece:
			o.erase("baked")

## The picture piece the bake put a prop in (tools/render/map3d.py groups them by the row they stand on).
func _piece_of(e: Dictionary) -> String:
	var art: String = str(e.get("art", e.get("type", "")))
	# which pieces are painted into the ground picture comes from tools/render/kit.py (FLAT), via palette.json
	if Palette.info(art).get("flat", false) or e.get("flat", false):
		return ""   # painted into the ground picture
	return "art/%s/decor_%d.png" % [map_id, int(float(e.get("y", 0)) + float(e.get("h", 1)) - 0.2)]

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
	# the first change to a baked map: keep a note of its tiles as baked, so the Toolkit and the game can
	# go on showing the baked picture and cover only what changed (see draft_view.gd)
	if map.has("backdrop") and not map.get("draft", false) and not map.has("baked_tiles"):
		map.baked_tiles = map.tiles.duplicate()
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
	if t == "select" or t == "thin":
		pal_list.deselect_all()
	if thin_pick:
		thin_pick.visible = t == "thin"
	canvas.queue_redraw()
	var what: String = TILE_NAMES.get(canvas.paint_char, canvas.paint_char)
	var hints := {"select": "SELECT: click a person or thing to change it on the right, or drag it to move it (hold Alt while dragging to place it exactly, off the grid). Delete key removes it. Move around: drag empty ground (or hold the right button), or the arrow keys; the wheel or + and - zoom, F fits.",
		"paint": "PAINTING %s: click or drag on the map. Pick another ground in the palette, or press Esc (or right-click) when you're done." % what.to_upper(),
		"rect": "▭ FILL BOX with %s: drag a box on the map. Esc when you're done." % what,
		"copy": ("⧉ STAMP: click to stamp the %d x %d tiles you copied (its top-left goes where you click); keep clicking for more. Drag a new box to copy something else (or press the ⧉ Copy & stamp button again to copy a single tile). Esc when you're done." % [canvas.clip.size.x, canvas.clip.size.y] if canvas.clip.size != Vector2i.ZERO else "⧉ COPY: click a tile to copy it, or drag a box round some ground (grass, a path, a stretch of riverbank). Then click anywhere to stamp copies of it, picture and all."),
		"screen": "⇄ MOVE A SCREEN: drag a screen onto another one and the two swap places, with everything on them (ground, houses, people, things, doors, arrival spots and the screen's name). Drag one onto an empty forest screen to move it there. Ctrl+Z undoes it. Esc when you're done.",
		"thin": "THIN TREES: drag over a wood and some of its trees become open grass (pick how many next to the brush size). Ctrl+Z undoes a stroke. Esc when you're done.",
		"house": ("⌂ SHOP: click where the top-left corner of the roof goes to drop a small shop (open counters either side of the door), or drag to make it bigger. Then use Door on its door to build the shop inside." if canvas.house_kind == "house_shop" else "⌂ HOUSE: click where the top-left corner of the roof goes to drop a cottage, or drag to make it bigger. Then use Door on its door to build the room inside."),
		"door": "DOOR: click a door (the brown d tile on the front of a house) or a castle gate (G). You can build a new room behind it, linked both ways, or send it to another map.",
		"spawn": "⚑ ARRIVAL SPOT: click where the player should appear, then give it a name. Doors and scripts send the player to spots by name, and cut scenes use them as marks to walk people to.",
		"place": "PLACING %s: click on the map. Hold Shift to place several. Esc or right-click when you're done." % _placing_name().to_upper(),
		"zone": "Drag a box on the map for the zone (for example across the edge where the road leaves). Then pick where it leads on the right."}
	if hint_label:
		hint_label.text = hints.get(t, "")

func _placing_name() -> String:
	var sel := pal_list.get_selected_items() if pal_list else PackedInt32Array()
	return pal_list.get_item_text(sel[0]) if sel.size() > 0 else "it"

func cancel_tool() -> void:
	set_tool("select")

const LIGHTS := ["morning", "midday", "afternoon", "late_afternoon", "dusk"]
const TILE_NAMES := {".": "grass (floor inside)", "=": "dirt road", "~": "pond water", "b": "bridge", "p": "flower bed",
	"-": "stream (flowing water)", ",": "ford (shallow, walk through)", "^": "cliff", "v": "waterfall",
	"T": "tree", "R": "boulder", "f": "rail fence", "j": "split-rail fence", "W": "wattle fence", "Y": "dry-stone wall",
	"k": "stony ground", "%": "scree (loose stones)", "L": "bare rock", "A": "rock outcrop", "n": "rocky slope",
	"M": "meadow (long grass)", "S": "sandy ground", "u": "mud", "#": "rock wall", "_": "cave floor", "F": "wooden floor",
	"r": "roof", "h": "house wall", "w": "window", "d": "door", "X": "room wall", "o": "furniture (solid floor)", "s": "stairs",
	"C": "castle wall", "O": "castle tower", "G": "castle gate", ":": "paving (flagstones)", "m": "shop window"}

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
			for ch in [".", "M", "S", "=", "u", ":", "~", "b", "p", "_", "#", "F"]:
				_pal(TILE_NAMES[ch].capitalize(), _tile_icon(ch), {"tile": ch})
		"Rocks and stone":
			# walkable grounds first, then the solid rock; outcrops and slopes shed scree round their feet by themselves
			_pal("Stony ground (walk on)", _tile_icon("k"), {"tile": "k"})
			_pal("Scree, loose stones (walk on)", _tile_icon("%"), {"tile": "%"})
			_pal("Bare rock slabs (walk on)", _tile_icon("L"), {"tile": "L"})
			_pal("Boulder", Palette.texture("boulder"), {"tile": "R"})
			_pal("Rock outcrop (paint a patch)", Palette.texture("outcrop") if Palette.has("outcrop") else _tile_icon("A"), {"tile": "A"})
			_pal("Rocky slope (paint a row)", _tile_icon("n"), {"tile": "n"})
			_pal("Cliff", _tile_icon("^"), {"tile": "^"})
			_pal("Breakable boulder (hides a way)", Palette.texture("boulder"), {"entity": {"type": "crack", "id": "boulder", "art": "boulder", "secret": true,
				"hint": "This boulder doesn't sit quite right. Something might be behind it."}})
		"Fences and walls":
			# painted like ground: runs along rows and down columns, corners join up by themselves
			for ch in ["f", "j", "W", "Y"]:
				var pn: String = {"f": "fence", "j": "fence_split_rail", "W": "fence_wattle", "Y": "wall_drystone"}[ch]
				_pal(TILE_NAMES[ch].capitalize(), Palette.texture(pn) if Palette.has(pn) else _tile_icon(ch), {"tile": ch})
			# weak sections: leave a one-tile gap in the fence and drop one in; a swing breaks it
			for w in [["weak_fence", "Rotten rail fence (breakable)"], ["weak_split_rail", "Tumbled split-rail (breakable)"],
					["weak_wattle", "Holed wattle (breakable)"], ["weak_wall", "Slumped wall (breakable)"]]:
				if Palette.has(w[0]):
					_pal(w[1], Palette.texture(w[0]), {"entity": {"type": "crack", "id": w[0].trim_prefix("weak_"), "art": w[0], "secret": true,
						"hint": "This part looks weak. A good whack might do it."}})
			for b in [["barrel", "Breakable barrel (loot)"], ["crate", "Breakable crate (loot)"]]:
				if Palette.has(b[0]):
					_pal(b[1], Palette.texture(b[0]), {"entity": {"type": "crack", "id": b[0], "art": b[0],
						"hint": "Just a %s. It wouldn't take much to smash it." % b[0], "do": [{"do": "give_item", "item": "potion"}]}})
		"Water and cliffs":
			# banks come by themselves: mud and reeds along still water, stones and foam along streams
			_pal("Pond or lake (still)", _tile_icon("~"), {"tile": "~"})
			_pal("Stream or river (flowing)", _tile_icon("-"), {"tile": "-"})
			_pal("Ford (shallow, walk through)", _tile_icon(","), {"tile": ","})
			_pal("Bridge", _tile_icon("b"), {"tile": "b"})
			_pal("Cliff", _tile_icon("^"), {"tile": "^"})
			_pal("Waterfall (in a cliff)", _tile_icon("v"), {"tile": "v"})
			_pal("Boulder", Palette.texture("boulder"), {"tile": "R"})
		"Buildings":
			_pal("Cottage", Palette.texture("house"), {"house": "house"})
			_pal("Small shop", Palette.texture("house_shop"), {"house": "house_shop"})
			for ch in ["r", "h", "w", "m", "d"]:
				_pal(TILE_NAMES[ch].capitalize(), _tile_icon(ch), {"tile": ch})
		"Castles and squares":
			# walls, towers and gates are painted like fences; the render builds battlements,
			# round towers and the gatehouse from their shape
			_pal("Castle wall", Palette.texture("castle_wall") if Palette.has("castle_wall") else _tile_icon("C"), {"tile": "C"})
			_pal("Tower (paint 2x2 or 3x3)", Palette.texture("castle_tower") if Palette.has("castle_tower") else _tile_icon("O"), {"tile": "O"})
			_pal("Gate (1-3 tiles in a wall)", Palette.texture("castle_gate") if Palette.has("castle_gate") else _tile_icon("G"), {"tile": "G"})
			_pal("Moat (pond water)", _tile_icon("~"), {"tile": "~"})
			_pal("Drawbridge (bridge before a gate)", _tile_icon("b"), {"tile": "b"})
			_pal("Paving (flagstones)", _tile_icon(":"), {"tile": ":"})
			_pal("Small shop", Palette.texture("house_shop"), {"house": "house_shop"})
			_pal("Shop window", _tile_icon("m"), {"tile": "m"})
			for n in ["fountain", "bench_back", "bench_stone", "bench", "stall", "lantern", "banner", "torch", "flower_box", "barrel", "well"]:
				if Palette.has(n):
					var e := {"type": "decor", "art": n}
					if n == "fountain":
						e.w = 3
						e.h = 3
						e.text = "Cool water spills from the upper bowl."
					if n.begins_with("bench"):
						e.save = true
						e.text = "A bench. A good place to sit a while."
					_pal(n.replace("_", " ").capitalize(), Palette.texture(n), {"entity": e})
		"Nature":
			_pal("Tree", Palette.texture("tree_oak"), {"tile": "T"})
			_pal("Boulder", Palette.texture("boulder"), {"tile": "R"})
			_pal("Fence", Palette.texture("fence"), {"tile": "f"})
			_pal("Rock outcrop", Palette.texture("outcrop") if Palette.has("outcrop") else _tile_icon("A"), {"tile": "A"})
			_pal("Water", _tile_icon("~"), {"tile": "~"})
			_pal("Flower bed", _tile_icon("p"), {"tile": "p"})
			_decor_group("Nature")
		"Props":
			_decor_group("Props")
		"Furniture":
			_decor_group("Furniture")
		"Cellar":
			# the cellar set: steps up to the outside, casks, bins, hams, cobwebs, rat holes (cellar doors are in Props)
			_decor_group("Cellar")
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
					at.region = Rect2(0, 0, tex.get_height() / 4, tex.get_height() / 4)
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
						at.region = Rect2(0, 0, tex.get_height() / 4, tex.get_height() / 4)
						icon = at
				_pal(str(def.get("name", en)), icon, {"entity": {"type": "enemy", "enemy": en}})
		"Story things":
			_pal("Sign", Palette.texture("sign"), {"entity": {"type": "sign", "text": "Write the sign here."}})
			_pal("Chest", Art.make_prop("chest"), {"entity": {"type": "chest", "id": "chest", "do": [{"do": "give_gold", "amount": 10}]}})
			_pal("Dig spot", Art.make_prop("dig"), {"entity": {"type": "dig", "id": "dig", "secret": true, "do": []}})
			_pal("Cracked wall", Art.make_prop("crack"), {"entity": {"type": "crack", "id": "crack", "secret": true}})
			_pal("Bramble bush", Art.make_prop("bush"), {"entity": {"type": "bush", "id": "bramble", "secret": true}})
			if Palette.has("barrel"):
				_pal("Breakable barrel (loot)", Palette.texture("barrel"), {"entity": {"type": "crack", "id": "barrel", "art": "barrel",
					"hint": "Just a barrel. It wouldn't take much to smash it.", "do": [{"do": "give_item", "item": "potion"}]}})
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
		var sized: bool = g in ["Furniture", "Cellar"] or n in ["cellar_doors", "charcoal"]
		if (sized or n == "fountain") and int(m.get("w", 1)) > 1:
			e.w = int(m.w)
		if n == "fountain":
			e.h = 3
		if sized and int(m.get("h", 1)) > 1:
			e.h = int(m.get("h", 1))   # stairs, beds, stairwells: they take a depth too
		if m.get("walk", false):
			e.walk = true   # rugs, stairwells, things on the wall (kit.WALK)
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
				if tex and tex.get_height() in [640, 960] and tex.get_width() >= tex.get_height() / 4 * 9:   # character sheets: 4 rows of 9 frames, 160 or 240 px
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
		canvas.house_kind = str(w.house) if typeof(w.house) == TYPE_STRING else "house"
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
	elif k.ctrl_pressed and k.keycode == KEY_D:
		duplicate_selected()
	elif k.ctrl_pressed and k.keycode == KEY_C:
		copy_selected()
	elif k.ctrl_pressed and k.keycode == KEY_V:
		paste()
	elif not k.ctrl_pressed and not k.alt_pressed and k.keycode >= KEY_1 and k.keycode < KEY_1 + Canvas.LAYERS.size():
		var id: String = Canvas.LAYERS[k.keycode - KEY_1][0]
		set_layer(not canvas.layers[id], id)
	elif not k.ctrl_pressed and not k.alt_pressed and k.keycode == KEY_0:
		for l in Canvas.LAYERS:
			set_layer(true, l[0])
	elif k.keycode == KEY_DELETE or k.keycode == KEY_BACKSPACE:
		delete_selected()
	elif k.keycode == KEY_ESCAPE:
		# first Esc puts the tool down, the next one lets go of what's picked (then the arrows slide the map)
		if canvas.tool != "select":
			set_tool("select")
		else:
			canvas.selected = -1
			canvas.sel_spawn = ""
			canvas.sel_house = Rect2i()
			canvas.queue_redraw()
			_show_inspector()
	elif not k.ctrl_pressed and k.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
		canvas.zoom_by(1.25)
	elif not k.ctrl_pressed and k.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		canvas.zoom_by(1 / 1.25)
	elif not k.ctrl_pressed and k.keycode == KEY_F:
		canvas.fit()
	elif canvas.sel_spawn != "" and k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		snapshot()
		var p: Array = map.spawns[canvas.sel_spawn]
		map.spawns[canvas.sel_spawn] = [int(p[0]) + (1 if k.keycode == KEY_RIGHT else -1 if k.keycode == KEY_LEFT else 0),
			int(p[1]) + (1 if k.keycode == KEY_DOWN else -1 if k.keycode == KEY_UP else 0)]
		_on_changed(false)
		canvas.queue_redraw()
	elif canvas.selected >= 0 and k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var e: Dictionary = map.entities[canvas.selected]
		snapshot()
		lift(e)
		e.x = int(e.get("x", 0)) + (1 if k.keycode == KEY_RIGHT else -1 if k.keycode == KEY_LEFT else 0)
		e.y = int(e.get("y", 0)) + (1 if k.keycode == KEY_DOWN else -1 if k.keycode == KEY_UP else 0)
		_on_changed(false)
		canvas.queue_redraw()
	elif k.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		pass   # nothing picked: the map slides (map_canvas.gd _process)
	else:
		return
	get_viewport().set_input_as_handled()

var clipboard: Dictionary = {}

func copy_selected() -> void:
	if canvas.selected >= 0:
		clipboard = map.entities[canvas.selected].duplicate(true)
		status.emit("Copied. Ctrl+V puts a copy where the mouse is.")

func paste() -> void:
	if clipboard.is_empty():
		return
	var t := canvas.hover if canvas.in_map(canvas.hover) else Vector2i(int(clipboard.get("x", 0)) + 1, int(clipboard.get("y", 0)))
	_add_copy(clipboard, t)

func duplicate_selected() -> void:
	if canvas.selected < 0:
		return
	var e: Dictionary = map.entities[canvas.selected]
	_add_copy(e, Vector2i(int(e.get("x", 0)) + int(e.get("w", 1)), int(e.get("y", 0))))

func _add_copy(src: Dictionary, at: Vector2i) -> void:
	snapshot()
	var e := src.duplicate(true)
	e.erase("baked")
	e.x = at.x
	e.y = at.y
	unique_id(e)
	map.entities.append(e)
	lift(e)
	canvas.selected = map.entities.size() - 1
	canvas.sel_spawn = ""
	_on_changed(false)
	canvas.queue_redraw()
	_show_inspector()

func is_start_map() -> bool:
	return map_id == str(Mods.start.get("map", ""))

func delete_selected() -> void:
	if canvas.sel_spawn != "":
		snapshot()
		map.spawns.erase(canvas.sel_spawn)
		canvas.sel_spawn = ""
		_on_changed(false)
		canvas.queue_redraw()
		_show_inspector()
		return
	if canvas.sel_house.size != Vector2i.ZERO:
		snapshot()
		var r: Rect2i = canvas.sel_house
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				canvas._set_tile(Vector2i(x, y), ".")
		canvas.sel_house = Rect2i()
		_on_changed(true)
		canvas.refresh()
		_show_inspector()
		return
	if canvas.selected < 0:
		return
	snapshot()
	var e: Dictionary = map.entities[canvas.selected]
	lift(e)
	map.entities.remove_at(canvas.selected)
	canvas.selected = -1
	_on_changed(false)
	canvas.queue_redraw()
	_show_inspector()

# ---------------------------------------------------------------- doors, spots, zones

func _on_tool_used(t: String, a: Vector2i, b: Vector2i) -> void:
	match t:
		"screen":
			swap_screens(Vector2i(a.x / 20, a.y / 10), Vector2i(b.x / 20, b.y / 10))
		"copy":
			set_tool("copy")   # (the hint now says how to stamp it)
			status.emit("Copied %d x %d tiles. Click to stamp them." % [b.x - a.x + 1, b.y - a.y + 1])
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
	var is_gate: bool = map.tiles[t.y][t.x] == "G"
	var is_door: bool = map.tiles[t.y][t.x] == "d" or is_gate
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
	room_name.text = "Castle Hall" if is_gate else "New Cottage"
	room_name.custom_minimum_size = Vector2(240, 0)
	room_box.add_child(room_name)
	room_box.add_child(_lbl("Walls"))
	var walls := OptionButton.new()
	walls.add_item("plaster")
	walls.add_item("plank")
	walls.add_item("stone")
	walls.add_item("cellar")
	if is_gate:
		walls.select(2)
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
	var inside := {"wall_h": 2.6, "walls": walls, "windows": [4, 15]}
	if walls == "cellar":
		# below ground: low damp walls, no windows, a cool dim fill and the lanterns doing the work
		inside = {"wall_h": 2.2, "walls": "cellar", "windows": [], "sun": 0.0, "fill": 0.08, "room_fill": 220,
			"fill_color": [0.75, 0.82, 1.0], "exposure": 1.35}
	var room := {"name": title, "ambient": "fff2e0", "music": "", "ambience": "",
		"interior": inside,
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
## only >= 0: just one new screen, next to screen number `only` along that side; the rest of the new
## row or column is thick forest (a map is always a rectangle of screens).
func add_screens(side: String, only := -1) -> void:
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
	if only >= 0:
		var wall := "X" if map.has("interior") else "T"
		var nw: int = tiles[0].length()
		var nh: int = tiles.size()
		var x0 := 0 if side == "left" else (nw - 20 if side == "right" else 0)
		var y0 := 0 if side == "up" else (nh - 10 if side == "down" else 0)
		var across := side in ["up", "down"]
		for y in (range(y0, y0 + 10) if across else range(nh)):
			var row: String = tiles[y]
			for x in (range(nw) if across else range(x0, x0 + 20)):
				var scr: int = (x / 20) if across else (y / 10)
				if scr != only:
					row[x] = wall
			tiles[y] = row
	if shift != Vector2i.ZERO:
		_shift_all(shift)
	_on_changed(true)
	canvas.refresh()
	# keep looking at the same spot (new screens on the left or top push everything over)
	canvas.pan -= Vector2(shift) * 32.0 * canvas.zoom
	canvas.queue_redraw()
	if only >= 0:
		var where: String = {"right": "right", "left": "left", "up": "top", "down": "bottom"}[side]
		status.emit("Added one screen on the %s. The rest of that new %s is forest: paint a way into the new screen, then Bake when you're happy." % [where, "row" if side in ["up", "down"] else "column"])
	else:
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

## Swaps two screens (screen coordinates) with everything on them. On a baked map both keep their baked
## look: each is stamped with the other's picture (draft_view.gd stamps), and house pieces move along.
func swap_screens(a: Vector2i, b: Vector2i) -> void:
	if map.is_empty() or a == b:
		return
	var tiles: Array = map.tiles
	var w: int = (tiles[0] as String).length()
	var h: int = tiles.size()
	var ra := Rect2i(a * Vector2i(20, 10), Vector2i(20, 10))
	var rb := Rect2i(b * Vector2i(20, 10), Vector2i(20, 10))
	var whole := Rect2i(0, 0, w, h)
	if not whole.encloses(ra) or not whole.encloses(rb):
		return
	snapshot()
	var d := rb.position - ra.position
	var looks_a := DraftView.looks_of(map, map_id, canvas.mod_id, ra) if map.has("backdrop") else []
	var looks_b := DraftView.looks_of(map, map_id, canvas.mod_id, rb) if map.has("backdrop") else []
	# the ground
	var rows_a: Array = []
	var rows_b: Array = []
	for y in 10:
		rows_a.append((tiles[ra.position.y + y] as String).substr(ra.position.x, 20))
		rows_b.append((tiles[rb.position.y + y] as String).substr(rb.position.x, 20))
	for y in 10:
		var r: String = tiles[ra.position.y + y]
		tiles[ra.position.y + y] = r.substr(0, ra.position.x) + rows_b[y] + r.substr(ra.end.x)
		r = tiles[rb.position.y + y]
		tiles[rb.position.y + y] = r.substr(0, rb.position.x) + rows_a[y] + r.substr(rb.end.x)
	# everything standing on them
	var hide_pieces := {}
	for e in map.entities:
		if e.get("type") == "sprite":
			var name := str(e.get("image", "")).get_file()
			if not str(e.get("image", "")).begins_with("art/%s/" % map_id):
				continue
			if name.begins_with("decor_"):
				# a row of cut-out props can't follow its screen: it goes (the picture keeps the props)
				for t in DraftView.coverage(canvas.mod_id, e, float(e.x), float(e.y)):
					if ra.has_point(t) or rb.has_point(t):
						hide_pieces[str(e.image)] = true
						break
			elif name.begins_with("house"):
				var cov := DraftView.coverage(canvas.mod_id, e, float(e.x), float(e.y))
				var mid := Vector2.ZERO
				for t in cov:
					mid += Vector2(t)
				if cov.is_empty():
					continue
				var c := Vector2i((mid / cov.size()).floor())
				var off := d if ra.has_point(c) else -d if rb.has_point(c) else Vector2i.ZERO
				if off != Vector2i.ZERO:
					e.x = float(e.x) + off.x * 32
					e.y = float(e.y) + off.y * 32
					e.base_y = float(e.get("base_y", e.y)) + off.y * 32
					var mvd: Array = e.get("moved", [0, 0])
					e.moved = [int(mvd[0]) + off.x, int(mvd[1]) + off.y]
			continue
		var p := Vector2i(floori(float(e.get("x", 0))), floori(float(e.get("y", 0))))
		var off := d if ra.has_point(p) else -d if rb.has_point(p) else Vector2i.ZERO
		if off == Vector2i.ZERO:
			continue
		_nudge(e, off)
		if e.get("baked", false):
			var piece := _piece_of(e)
			if piece != "":
				hide_pieces[piece] = true   # a row of cut-out props can't follow: it goes, the picture stays
	for o in map.entities:
		if o.get("type", "") == "sprite" and hide_pieces.has(str(o.get("image", ""))):
			o.hidden = true
	for k in map.get("spawns", {}):
		var sp: Array = map.spawns[k]
		var p := Vector2i(int(sp[0]), int(sp[1]))
		var off := d if ra.has_point(p) else -d if rb.has_point(p) else Vector2i.ZERO
		map.spawns[k] = [p.x + off.x, p.y + off.y]
	# the screens' names
	var ka := "%d,%d" % [a.x, a.y]
	var kb := "%d,%d" % [b.x, b.y]
	var screens: Dictionary = map.get("screens", {})
	var na = screens.get(ka)
	var nb = screens.get(kb)
	screens.erase(ka)
	screens.erase(kb)
	if na != null:
		screens[kb] = na
	if nb != null:
		screens[ka] = nb
	map.screens = screens
	# the baked look goes with them
	if map.has("backdrop"):
		if map.get("draft", false) and not map.has("baked_tiles"):
			pass   # (an old draft with no note of its baked tiles shows plain tiles anyway)
		else:
			map.rebake = true
			var old: Array = map.get("stamps", [])
			var keep: Array = []
			var moved: Array = []
			for st in old:
				var to := Vector2i(int(st[0]), int(st[1]))
				if ra.has_point(to) or rb.has_point(to):
					var off := d if ra.has_point(to) else -d
					var n: Array = st.duplicate(true)
					n[0] = to.x + off.x
					n[1] = to.y + off.y
					moved.append(n)
				else:
					keep.append(st)
			keep.append([rb.position.x, rb.position.y, 20, 10, ra.position.x, ra.position.y, rows_a, null, looks_a])
			keep.append([ra.position.x, ra.position.y, 20, 10, rb.position.x, rb.position.y, rows_b, null, looks_b])
			map.stamps = keep + moved
	if canvas.clip.size != Vector2i.ZERO and (ra.encloses(canvas.clip) or rb.encloses(canvas.clip)):
		canvas.clip = Rect2i()
	_on_changed(true)
	canvas.refresh()
	status.emit("Swapped screen %s with screen %s." % [ka, kb] + (" (%s is now at %s.)" % [na, kb] if na != null else ""))

## Moves a person or thing by whole tiles (a rug laid half a tile down stays half a tile down).
func _nudge(e: Dictionary, d: Vector2i) -> void:
	for k in ["x", "y"]:
		var v := float(e.get(k, 0))
		var n := v + (d.x if k == "x" else d.y)
		e[k] = int(n) if is_equal_approx(v, roundf(v)) else n
	if e.has("flee"):
		for p in e.flee:
			p[0] = int(p[0]) + d.x
			p[1] = int(p[1]) + d.y

func _shift_all(d: Vector2i) -> void:
	for e in map.entities:
		if e.get("type") == "sprite":
			e.x = float(e.x) + d.x * 32
			e.y = float(e.y) + d.y * 32
			e.base_y = float(e.base_y) + d.y * 32
		else:
			_nudge(e, d)
	for s in map.get("spawns", {}):
		var p: Array = map.spawns[s]
		map.spawns[s] = [int(p[0]) + d.x, int(p[1]) + d.y]
	if map.has("backdrop"):
		var at: Array = map.get("baked_at", [0, 0])
		map.baked_at = [int(at[0]) + d.x, int(at[1]) + d.y]
		for p in map.get("patch", []):
			p[0] = int(p[0]) + d.x
			p[1] = int(p[1]) + d.y
		for p in map.get("stamps", []):
			p[0] = int(p[0]) + d.x
			p[1] = int(p[1]) + d.y
			p[4] = int(p[4]) + d.x
			p[5] = int(p[5]) + d.y
			if p.size() > 8:
				for l in p[8]:
					if l != null:
						l[0] = int(l[0]) + d.x
						l[1] = int(l[1]) + d.y
	if canvas.clip.size != Vector2i.ZERO:
		canvas.clip.position += d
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
	"crack": [["id", "str"], ["do", "loot"], ["hint", "text"], ["secret", "bool"]],
	"bush": [["id", "str"], ["secret", "bool"]],
	"warp": [["to", "map"], ["spawn", "spawn"], ["w", "int"], ["h", "int"], ["if", "str"], ["blocked", "text"]],
	"trigger": [["event", "str"], ["id", "str"], ["once", "bool"], ["w", "int"], ["h", "int"], ["if", "str"]],
}
const FIELD_NAMES := {"art": "Picture", "w": "Width (tiles)", "h": "Height (tiles)", "talk": "Conversation",
	"face": "Facing (0 down, 1 up, 2 left, 3 right)", "if": "Only when", "to": "Leads to map", "spawn": "Arrives at spot",
	"text": "What it says when you press E", "event": "Story part to run", "enemy": "Kind of creature",
	"id": "Id (unique on this map)", "hint": "Hint text", "blocked": "Message while shut", "do": "When it breaks, it gives"}
const FIELD_HELP := {"if": "Only there while this is true, e.g. quest tab active",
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
	if canvas.sel_spawn != "" and map.get("spawns", {}).has(canvas.sel_spawn):
		_spawn_inspector(canvas.sel_spawn)
		return
	if canvas.sel_house.size != Vector2i.ZERO:
		_house_inspector()
		return
	var i := canvas.selected
	if i < 0 or i >= map.entities.size():
		_map_inspector()
		return
	var e: Dictionary = map.entities[i]
	var kind: String = e.get("type", "")
	var title: String = {"npc": "Person", "enemy": "Creature", "decor": "Thing", "warp": "Way to another map",
		"trigger": "Story trigger", "sign": "Sign", "chest": "Chest", "dig": "Dig spot", "crack": "Cracked wall", "bush": "Bramble bush"}.get(kind, kind.capitalize())
	if kind == "crack" and str(e.get("art", "")) != "":
		title = "Breakable: " + str(e.art).replace("weak_", "").replace("_", " ")
	if kind == "npc":
		title += ": " + str(e.get("name", ""))
	elif kind == "decor" and e.get("art", "") != "none":
		title += ": " + str(e.get("art", "")).replace("_", " ")
	inspector.add_child(TK.heading(title, {"warp": "Stepping into this box takes the player to another map.",
		"trigger": "Stepping into this box runs a part of your story ('on <event>').",
		"npc": "Drag them on the map to move them. Their words are in the Story tab."}.get(kind, "Drag it on the map to move it, or use the arrow keys.")))
	_pos_label = TK.note("")
	inspector.add_child(_pos_label)
	_refresh_position_fields()
	var acts := HBoxContainer.new()
	inspector.add_child(acts)
	acts.add_child(_button("Duplicate", duplicate_selected, "Ctrl+D: a copy right next to it"))
	acts.add_child(_button("✕ Delete", delete_selected, "Delete key"))
	_script_card(e, kind)
	if kind == "warp" and doc.maps.has(str(e.get("to", ""))):
		inspector.add_child(_button("Open %s ➜" % doc.get_map(str(e.to)).get("name", e.to), func(): open_map(str(e.to))))
	var f1: Array = TK.fold("Details", true)
	inspector.add_child(f1[0])
	var keep := inspector
	inspector = f1[1]
	for f in FIELDS.get(kind, []):
		_field(e, f[0], f[1])
	inspector = keep
	var f2: Array = TK.fold("Everything (advanced)", false)
	inspector.add_child(f2[0])
	inspector = f2[1]
	_json_box(e, func(d):
		e.clear()
		e.merge(d))
	inspector = keep

## The link between this thing and the story, as a button that writes or opens its script.
func _script_card(e: Dictionary, kind: String) -> void:
	var c: Array = TK.card(Color("23301f"))
	inspector.add_child(c[0])
	var box: VBoxContainer = c[1]
	var who: String = str(e.get("name", e.get("art", kind))).replace("_", " ")
	match kind:
		"npc":
			box.add_child(TK.heading("Script: what %s says" % who))
			var talk := str(e.get("talk", ""))
			if talk != "":
				box.add_child(TK.note("Talks with the conversation '%s'." % talk))
				box.add_child(_button("✎ Open their conversation", func(): _open_script(e, "dialogue " + talk, "")))
			else:
				box.add_child(TK.note("Says nothing yet."))
				box.add_child(_button("✎ Write a conversation for %s" % who, func():
					var id := _slug(str(e.get("id", who)))
					snapshot()
					e.talk = id
					_on_changed(false)
					_open_script(e, "dialogue " + id, "dialogue %s \"%s\"\n== start\n%s: Hello there.\n* Who are you?\n    %s: Just someone in Mossbury.\n* Bye.\n    %s: Off you go then." % [id, who, who, who, who])))
		"warp":
			box.add_child(TK.heading("Script"))
			box.add_child(TK.note("Ways to other maps don't need one. To make one locked until something happens, fill in 'If' below."))
		"enemy":
			box.add_child(TK.heading("Script: when it's beaten"))
			var en := str(e.get("id", e.get("enemy", "rat")))
			box.add_child(_button("✎ Write what happens when it's beaten", func():
				_open_script(e, "on kill " + en, "on kill %s\n    > It's down.\n    give xp 5" % en)))
		_:
			var trig := kind == "trigger"
			box.add_child(TK.heading("Script: when the player %s" % ("walks in here" if trig else "presses E on it")))
			var ev := str(e.get("event", ""))
			if ev != "":
				box.add_child(TK.note("Runs the story part 'on %s'." % ev))
				box.add_child(_button("✎ Open its script", func(): _open_script(e, "on " + ev, "on %s\n    > Something happens." % ev)))
			else:
				if not trig and e.has("text"):
					box.add_child(TK.note("Right now it only shows its text. A script can do more: talk, give items, start quests."))
				box.add_child(_button("✎ Write its script", func():
					var base := _slug(str(e.get("id", e.get("art", kind)))) + "_" + map_id
					var name := base
					var n := 2
					while tk.story.has_block("on " + name):
						name = "%s_%d" % [base, n]
						n += 1
					snapshot()
					e.event = name
					_on_changed(false)
					_open_script(e, "on " + name, "on %s\n    > %s\n    # add lines here: talk, give item, start quest, set a flag..." % [name, str(e.get("text", "Something happens.")).replace("\n", " ")])))

func _open_script(_e: Dictionary, head: String, starter: String) -> void:
	tk.tabs.current_tab = 1
	tk.story.open_or_create(head, starter)

func _spawn_inspector(n: String) -> void:
	var p: Array = map.spawns[n]
	var is_start: bool = is_start_map() and str(Mods.start.get("spawn", "")) == n
	inspector.add_child(TK.heading("Arrival spot: " + n, "Where the player appears when a door, a way in, or a script sends them here. Drag the marker on the map to move it, or use the arrow keys."))
	inspector.add_child(TK.note("At tile %d, %d" % [int(p[0]), int(p[1])]))
	if is_start:
		var l := TK.note("★ A new game starts here.", 15)
		l.add_theme_color_override("font_color", TK.GOLD)
		inspector.add_child(l)
	else:
		inspector.add_child(_button("★ Start new games here", func():
			tk.story.set_start(map_id, n)
			canvas.queue_redraw()
			_show_inspector(), "The opening scene plays, then the player is here"))
	inspector.add_child(_button("▶ Play from this spot", func(): tk.play_at(map_id, n)))
	var row := HBoxContainer.new()
	inspector.add_child(row)
	var le := LineEdit.new()
	le.text = n
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(le)
	row.add_child(_button("Rename", func():
		var nn := _slug(le.text)
		if nn == "" or nn == n or map.spawns.has(nn):
			return
		snapshot()
		map.spawns[nn] = map.spawns[n]
		map.spawns.erase(n)
		var count := 0
		for mid in doc.map_ids():
			for e in doc.get_map(mid).get("entities", []):
				if e.get("type", "") == "warp" and str(e.get("to", "")) == map_id and str(e.get("spawn", "")) == n:
					e.spawn = nn
					doc.touch_map(mid)
					count += 1
		if is_start:
			tk.story.set_start(map_id, nn)
		canvas.sel_spawn = nn
		_on_changed(false)
		canvas.queue_redraw()
		_show_inspector()
		status.emit("Renamed. %d door%s that lead here now use the new name." % [count, "" if count == 1 else "s"])))
	inspector.add_child(_button("✕ Delete this spot", delete_selected))

func _house_inspector() -> void:
	var r: Rect2i = canvas.sel_house
	inspector.add_child(TK.heading("Cottage", "Drag it on the map to move it. Its door, the way inside and the spot in front move with it."))
	inspector.add_child(TK.note("%d x %d tiles, top-left at %d, %d" % [r.size.x, r.size.y, r.position.x, r.position.y]))
	inspector.add_child(_button("✕ Remove this cottage", delete_selected))

func _refresh_position_fields() -> void:
	if _pos_label and canvas.selected >= 0 and canvas.selected < map.entities.size():
		var e: Dictionary = map.entities[canvas.selected]
		_pos_label.text = "At tile %d, %d" % [int(e.get("x", 0)), int(e.get("y", 0))]

func _field(e: Dictionary, key: String, kind: String) -> void:
	var row := VBoxContainer.new()
	inspector.add_child(row)
	var l := _lbl(FIELD_NAMES.get(key, key.capitalize()) + ("  (%s)" % FIELD_HELP[key] if FIELD_HELP.has(key) else ""))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", TK.MUTED)
	row.add_child(l)
	var set_val := func(v):
		snapshot()
		if key in ["art", "w", "h"]:
			lift(e)
		if (typeof(v) == TYPE_STRING and v == "") or (typeof(v) == TYPE_BOOL and not v and key != "walk"):
			e.erase(key)
		else:
			e[key] = v
		_on_changed(false)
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
		"loot":
			# what a barrel, crate or weak fence drops when it's smashed: gold or one item.
			# Only the give lines are swapped; anything else in "do" (a flag, a quest step) stays.
			var ob := OptionButton.new()
			var opts: Array = [["Nothing", {}], ["5 gold", {"do": "give_gold", "amount": 5}], ["10 gold", {"do": "give_gold", "amount": 10}],
				["25 gold", {"do": "give_gold", "amount": 25}]]
			var items: Array = Mods.data.get("items", {}).keys()
			items.sort()
			for it in items:
				opts.append([str(Mods.item(it).get("name", it)), {"do": "give_item", "item": it}])
			var acts: Array = e.get("do", [])
			var cur := {}
			for a in acts:
				if typeof(a) == TYPE_DICTIONARY and str(a.get("do", "")) in ["give_gold", "give_item"]:
					cur = a
			for o in opts:
				ob.add_item(o[0])
				var d: Dictionary = o[1]
				if (cur.is_empty() and d.is_empty()) or (not cur.is_empty() and not d.is_empty() and str(cur.get("do")) == d.do
						and str(cur.get("item", "")) == str(d.get("item", "")) and int(cur.get("amount", 0)) == int(d.get("amount", 0))):
					ob.select(ob.item_count - 1)
			if ob.selected < 0 and not cur.is_empty():
				ob.add_item("(set in the script)")
				ob.select(ob.item_count - 1)
			ob.item_selected.connect(func(ix):
				if ix >= opts.size():
					return
				snapshot()
				var keep_acts: Array = []
				for a in e.get("do", []):
					if not (typeof(a) == TYPE_DICTIONARY and str(a.get("do", "")) in ["give_gold", "give_item"]):
						keep_acts.append(a)
				if not (opts[ix][1] as Dictionary).is_empty():
					keep_acts.append((opts[ix][1] as Dictionary).duplicate())
				if keep_acts.is_empty():
					e.erase("do")
				else:
					e["do"] = keep_acts
				_on_changed(false))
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
	var gs: Array = TK.card(Color("2f2a1c"))
	inspector.add_child(gs[0])
	gs[1].add_child(TK.heading("How to use the map editor"))
	gs[1].add_child(TK.note("• Click a person, thing, house or ⚑ arrival spot on the map to change it. Drag to move it; hold Alt while dragging to place a thing exactly, off the grid (on a rug, against a wall).\n• To add something: pick it in step 3 on the left, then click the map.\n• Ground, roads, water and trees are painted.\n• Move around: drag empty ground, or use the arrow keys (Shift for faster). Wheel or + / - zoom, F fits the whole map. With something picked, the arrows nudge it instead; Esc lets go.\n• ◎ purple boxes are invisible spots the player can look at with E (a pond's edge, a locked door). Blue boxes are ways to other maps.\n• ＋ tabs on the map's edges add screens: a whole row or column, or just one screen (the rest of that row or column becomes forest). ⇄ Move a screen (step 2) swaps two screens, everything on them included.\n• The small map in the bottom-right corner shows the whole map: click or drag on it to jump there.\n• Ctrl+Z undoes. Ctrl+D duplicates. Delete removes.\n• Moved or changed things show as plain pieces over the baked picture until you Bake the map.\n• Save, then ▶ Play this map to try it.", 14))
	inspector.add_child(TK.heading(str(map.get("name", map_id)), "Settings for this whole map."))
	var f1: Array = TK.fold("Arrival spots (where the player appears)", true)
	inspector.add_child(f1[0])
	f1[1].add_child(TK.note("Drag the ⚑ markers on the map to move them. Add one with the ⚑ Arrival spot tool."))
	for sname in map.get("spawns", {}):
		var row := HBoxContainer.new()
		f1[1].add_child(row)
		var p: Array = map.spawns[sname]
		var star: bool = is_start_map() and str(Mods.start.get("spawn", "")) == sname
		var nm: String = sname
		var b := _button(("★ " if star else "⚑ ") + "%s  (%d, %d)" % [sname, int(p[0]), int(p[1])], func():
			canvas.sel_spawn = nm
			canvas.selected = -1
			canvas.queue_redraw()
			_show_inspector(), "Select it")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		row.add_child(_button("▶", func(): tk.play_at(map_id, nm), "Play from here"))
	var f0: Array = TK.fold("Name, music and light", false)
	inspector.add_child(f0[0])
	var box: VBoxContainer = f0[1]
	for f in [["name", "Name shown on screen"], ["music", "Music track"], ["ambience", "Background sound loop"],
			["ambient", "Light color (hex, e.g. fff6e8)"], ["life", "Ambient life: butterflies, fireflies, bats or empty"]]:
		box.add_child(TK.note(f[1]))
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
		box.add_child(le)
	if not map.has("interior"):
		# the bake's sun: same direction (upper left) at every time, only its height and color change
		box.add_child(TK.note("Time of day the map is baked in (Bake to see it):"))
		var tod := OptionButton.new()
		for t in LIGHTS:
			tod.add_item(str(t).replace("_", " ").capitalize())
		tod.select(maxi(0, LIGHTS.find(str(map.get("light", "afternoon")))))
		tod.item_selected.connect(func(i):
			snapshot()
			if LIGHTS[i] == "afternoon":
				map.erase("light")
			else:
				map.light = LIGHTS[i]
			map.rebake = true
			_on_changed(false))
		box.add_child(tod)
		box.add_child(TK.note("Streams flow away from waterfalls. With no waterfall, they flow in from this edge:"))
		var ff := OptionButton.new()
		var sides := ["north", "south", "west", "east"]
		for sd in sides:
			ff.add_item(sd.capitalize())
		ff.select(maxi(0, sides.find(str(map.get("flow_from", "north")))))
		ff.item_selected.connect(func(i):
			snapshot()
			map.flow_from = sides[i]
			_on_changed(true))
		box.add_child(ff)
	var dark := CheckBox.new()
	dark.text = "Dark (the player carries a light)"
	dark.button_pressed = map.get("dark", false)
	dark.toggled.connect(func(on):
		snapshot()
		map.dark = on
		_on_changed(false))
	box.add_child(dark)
	var f2: Array = TK.fold("Screens and their scripts", false)
	inspector.add_child(f2[0])
	f2[1].add_child(TK.note("A script can run when the player walks onto a screen: 'on enter <name>'."))
	for sy in ceili(map.tiles.size() / 10.0):
		for sx in ceili(map.tiles[0].length() / 20.0):
			var key := "%d,%d" % [sx, sy]
			var row := HBoxContainer.new()
			f2[1].add_child(row)
			var sl := TK.note("Screen " + key, 14)
			sl.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(sl)
			var le := LineEdit.new()
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.text = str(map.get("screens", {}).get(key, ""))
			le.placeholder_text = "%s_%d_%d" % [map_id, sx, sy]
			var commit := func(_t = null):
				if le.text == str(map.get("screens", {}).get(key, "")):
					return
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
			le.focus_exited.connect(commit)
			row.add_child(le)
			row.add_child(_button("✎", func():
				commit.call()
				var sn: String = str(map.get("screens", {}).get(key, "%s_%s" % [map_id, key.replace(",", "_")]))
				_open_script({}, "on enter " + sn, "on enter %s\n    # runs every time the player walks onto this screen\n    > You look around." % sn), "Write a script that runs when the player walks onto this screen"))
	var f3: Array = TK.fold("Everything (advanced)", false)
	inspector.add_child(f3[0])
	var keep := inspector
	inspector = f3[1]
	_json_box(map, func(d):
		for k in d:
			map[k] = d[k]
		for k in map.keys():
			if not d.has(k) and not k in ["tiles", "entities"]:
				map.erase(k), ["tiles", "entities"])
	inspector = keep
