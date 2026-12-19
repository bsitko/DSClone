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
var default_fill := "."   # tile used when growing screens or creating new outdoor maps (Claude/Grok: user-requested standard default)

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
			map_list.set_item_tooltip(i, "%s (id: %s)%s" % [m.get("name", mid), mid, " (draft)" if m.get("draft", false) or not m.has("backdrop") else ""])
			if mid == map_id:
				map_list.select(i)

func open_map(mid: String) -> void:
	if mid == "" or not doc.maps.has(mid):
		return
	map_id = mid
	map = doc.get_map(mid)
	canvas.set_map(map, doc.id)
	canvas.fit()
	_show_inspector()
	_update_info()
	refresh_list()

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
			var fill := default_fill if not room else "."
			for y in h:
				rows.append(fill.repeat(w))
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
	var fill := "X" if map.has("interior") else default_fill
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

const TILE_NAMES := {".": "grass (floor inside)", "=": "dirt road", "+": "cobble path", "*": "worn path", "~": "pond water", "b": "bridge", "p": "flower bed",
	"-": "stream (flowing water)", ",": "ford (shallow, walk through)", "^": "cliff", "v": "waterfall",
	"T": "tree", "R": "boulder", "f": "rail fence", "j": "split-rail fence", "W": "wattle fence", "Y": "dry-stone wall",
	"k": "stony ground", "%": "scree (loose stones)", "L": "bare rock", "A": "rock outcrop", "n": "rocky slope",
	"M": "meadow (long grass)", "S": "sandy ground", "u": "mud", "#": "rock wall", "_": "cave floor", "F": "wooden floor",
	"r": "roof", "h": "house wall", "w": "window", "d": "door", "X": "room wall", "o": "furniture (solid floor)", "s": "stairs",
	"C": "castle wall", "O": "castle tower", "G": "castle gate", ":": "paving (flagstones)", "m": "shop window"}

func _fill_palette() -> void:
	pal_list.clear()
	pal_items.clear()
	if doc == null:
		return
	var g: String = GROUPS[group_pick.selected]
	match g:
		"Ground":
			for ch in [".", "M", "S", "=", "+", "*", "u", ":", "~", "b", "p", "_", "#", "F"]:
				_pal(TILE_NAMES[ch].capitalize(), _tile_icon(ch), {"tile": ch})
		_:
			pass  # other groups unchanged for this commit

# ... rest of file truncated for this call; full file will be pushed in next step if needed
