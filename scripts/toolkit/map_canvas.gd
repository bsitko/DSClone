extends Control
## The map view of the toolkit: draws a map (its baked picture, or plain tiles while it is a draft),
## its people and things, and handles the mouse tools. Coordinates: 32 game pixels per tile.

const Art := preload("res://scripts/art.gd")
const DecorArt := preload("res://scripts/decor_art.gd")
const Palette := preload("res://scripts/palette.gd")
const DraftView := preload("res://scripts/draft_view.gd")
const T := 32.0
const DRAFT_TILE := {"X": "#", "o": "F", "s": "F"}
const HOUSE := ["r", "h", "w", "d", "m"]   # roof, wall, window, door, shop window

signal picked(index: int)          # an entity was selected (-1: none)
signal changed(bake: bool)         # the map was edited (bake: the picture needs redoing)
signal hovered(tile: Vector2i)
signal tool_used(tool: String, a: Vector2i, b: Vector2i)   # for tools the editor finishes (door, spawn, zone)

var ed                     # the map editor (for undo snapshots)
var map: Dictionary = {}
var mod_id := ""
var tiles: Array = []
var size_t := Vector2i.ZERO
var zoom := 1.0
var pan := Vector2(20, 20)
var atlas: Texture2D
var backdrop: Texture2D
var show_render := true
var show_grid := true
var show_letters := false
## Layers you can hide to see and edit what's underneath (the Layers row above the map, keys 1 to 5).
## A hidden layer isn't drawn and can't be clicked; its tiles show as faint outlines so you know where they are.
const LAYERS := [["trees", "Trees and rocks"], ["buildings", "Buildings and walls"], ["props", "Props and story things"],
	["people", "People and creatures"], ["markers", "Ways, triggers and arrival spots"]]
var layers := {"trees": true, "buildings": true, "props": true, "people": true, "markers": true}
const TREE_TILES := ["T", "R", "A", "n"]
const BUILDING_TILES := ["r", "h", "w", "d", "m", "C", "O", "G", "f", "j", "W", "Y", "#"]
var selected := -1
var sel_spawn := ""          # a selected arrival spot (by name)
var sel_house := Rect2i()    # a selected cottage (its roof and wall tiles)
var _house_off := Vector2i.ZERO
var hover := Vector2i(-1, -1)
var clip := Rect2i()        # the Copy & stamp tool's copied box (tiles)

var tool := "select"       # select | paint | rect | thin | place | house | door | spawn | zone
var paint_char := "."
var brush := 1
## Thin trees: the share of trees under the brush that go (1/3, 1/2, all). Each tree is decided once per stroke.
var thin_amount := 0.34
var _thinned := {}
var _thin_rng := RandomNumberGenerator.new()
var place_entity: Dictionary = {}
var zone_kind := "warp"

var _drag_from := Vector2i(-1, -1)
var _dragging := false
var _panning := false
var _pan_moved := 0.0      # how far a right-button drag has moved: a click without moving cancels the tool
var _pan_button := -1
var _moved := false
var _grab_offset := Vector2i.ZERO
var _frac := Vector2.ZERO
var _grab_f := Vector2.ZERO   # where on a thing it was grabbed, in tiles (free placement with Alt)
var _tex_cache := {}

func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	atlas = Art.make_atlas()
	mouse_default_cursor_shape = Control.CURSOR_ARROW

func set_map(m: Dictionary, pack_id: String) -> void:
	if not is_same(m, map):
		clip = Rect2i()   # (a copy is only good on the map it came from)
	map = m
	mod_id = pack_id
	selected = -1
	_tex_cache.clear()
	refresh()

func refresh() -> void:
	tiles = map.get("tiles", [])
	size_t = Vector2i(tiles[0].length() if tiles.size() > 0 else 0, tiles.size())
	backdrop = null
	if map.has("backdrop"):
		backdrop = _tex(str(map.backdrop))
	queue_redraw()

func fit() -> void:
	if size_t.x == 0:
		return
	# room round the edge for the + screens tabs
	var z: float = min((size.x - 110) / (size_t.x * T), (size.y - 90) / (size_t.y * T))
	zoom = clampf(z, 0.25, 3.0)
	pan = (size - Vector2(size_t) * T * zoom) / 2.0
	queue_redraw()

## How much the baked picture is shrunk to fit 32 px tiles (0.5 for a 2x render, 1/3 for a 3x one), as in the game.
func art_scale() -> float:
	if backdrop == null or size_t.x <= 0:
		return 0.5
	return float(size_t.x * T) / float(backdrop.get_width())

func is_draft() -> bool:
	return map.get("draft", false) or backdrop == null

## The baked picture stays on while you edit: what changed, moved or is hidden is covered with plain
## tiles on top of it (see draft_view.gd). Maps changed before the Toolkit kept notes fall back to plain tiles.
func rendered() -> bool:
	return show_render and backdrop != null and DraftView.usable(map)

var _plan := {}
var _plan_key := ""

## What to cover and hide over the baked picture (worked out again only when the map changes).
func plan() -> Dictionary:
	if not rendered():
		return {}
	var mid: String = ed.map_id if ed else ""
	var parts: Array = [tiles, map.get("patch", []), map.get("stamps", []), layers, map.get("draft", false), mid]
	for e in map.get("entities", []):
		if e.get("type", "") == "sprite":
			parts.append([e.get("x"), e.get("y"), e.get("hidden", false)])
	var key := str(parts.hash())
	if key != _plan_key:
		_plan_key = key
		_plan = DraftView.plan(map, mid, mod_id, layers)
	return _plan

func _tex(rel: String) -> Texture2D:
	if _tex_cache.has(rel):
		return _tex_cache[rel]
	var t: Texture2D = Mods.texture(mod_id, rel) if rel != "" else null
	_tex_cache[rel] = t
	return t

func clear_cache() -> void:
	_tex_cache.clear()

# ---------------------------------------------------------------- coordinates

func to_map(p: Vector2) -> Vector2:
	return (p - pan) / zoom

func tile_at(p: Vector2) -> Vector2i:
	var m := to_map(p) / T
	return Vector2i(floori(m.x), floori(m.y))

func in_map(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < size_t.x and t.y < size_t.y

# ---------------------------------------------------------------- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("1d1714"))
	if map.is_empty():
		return
	draw_set_transform(pan, 0.0, Vector2(zoom, zoom))
	var full := Rect2(Vector2.ZERO, Vector2(size_t) * T)
	if rendered():
		DraftView.draw_backdrop(self, map, backdrop)
		var pl := plan()
		for t in pl.get("patch", {}):
			if pl.source.has(t):
				draw_texture_rect_region(backdrop, Rect2(Vector2(t) * T, Vector2(T, T)), DraftView.source_rect(map, backdrop, pl.source[t]))
				continue
			_draw_tile(t.x, t.y, pl.ground_only.has(t), DraftView.PATCH_TINT_INSIDE if map.has("interior") else DraftView.PATCH_TINT)
	else:
		_draw_tiles()
	if show_letters or not rendered():
		_draw_letters()
	_draw_entities()
	_draw_hidden_tiles()
	if show_grid:
		_draw_grid()
	_draw_screens()
	_draw_markers()
	_draw_tool_preview()
	draw_rect(full, Color(0, 0, 0, 0.6), false, 2.0 / zoom)
	draw_set_transform(Vector2.ZERO)
	_draw_minimap()
	_draw_edge_tabs()
	if show_render and backdrop != null and not DraftView.usable(map):
		var note := "This map was changed before the Toolkit could keep its baked picture on, so it shows plain tiles until you bake it."
		draw_set_transform(Vector2.ZERO)
		var font := get_theme_default_font()
		var sz := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		draw_rect(Rect2(Vector2(8, 8), sz + Vector2(16, 12)), Color(0.08, 0.06, 0.05, 0.88))
		draw_string(font, Vector2(16, 8 + 6 + 14), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("f2d48a"))

func _draw_tiles() -> void:
	for y in size_t.y:
		for x in size_t.x:
			_draw_tile(x, y)

## One plain tile. ground_only: just the ground (a house piece stands on it).
func _draw_tile(x: int, y: int, ground_only := false, tint := Color.WHITE) -> void:
	var indoors: bool = map.has("interior")
	var ch: String = tiles[y][x]
	if ground_only or (not layers.buildings and ch in BUILDING_TILES):
		ch = "."
	var k := Art.kind_index("F" if indoors and ch == "." else DRAFT_TILE.get(ch, ch))
	if Palette.tile_piece(ch, x, y) != "":
		k = Art.kind_index(".")   # the tree or rock is drawn on top, in order with everything else
	var v := ((x * 73856093) ^ (y * 19349663)) & 0xffff
	var variant := 3 if v % 9 == 0 else v % 3
	draw_texture_rect_region(atlas, Rect2(x * T, y * T, T, T), Rect2(variant * T, k * T, T, T), tint)
	if ch == "X":
		draw_rect(Rect2(x * T, y * T, T, T), Color(0.18, 0.13, 0.1, 0.75))
	elif ch == "o":
		draw_rect(Rect2(x * T + 2, y * T + 2, T - 4, T - 4), Color(0.35, 0.22, 0.12, 0.35))
	elif ch == "s":
		for i in 4:
			draw_line(Vector2(x * T + 3, y * T + 4 + i * 8), Vector2(x * T + T - 3, y * T + 4 + i * 8), Color(0.3, 0.2, 0.1, 0.7), 2)

const LETTER_TINT := {"T": "2f7a2f", "~": "2f82ab", "=": "b08a55", "r": "b8503d", "h": "cfc0a0", "w": "f3d88a",
	"d": "8d5c34", "f": "a07045", "R": "948c85", "#": "6c655f", "X": "4a3f38", "o": "a07045", "s": "c48d5c", "p": "ef7b6a", "b": "8d5c34",
	"-": "3a9ac4", ",": "9ab8b0", "^": "7a7268", "v": "d8eef4", "C": "8a857a", "O": "a8a296", "G": "2b1f1a", ":": "b0a898", "m": "c8a050",
	"k": "8a7458", "%": "8a8478", "L": "b4ad9c", "A": "6c665c", "n": "7c6c56", "j": "8e8676", "W": "7a5a3a", "Y": "a09884", "M": "9ab850", "S": "d8c49a", "u": "5e4630"}

func _draw_letters() -> void:
	# a light wash so the tile layout reads even over the baked picture
	if not rendered():
		return
	for y in size_t.y:
		var row: String = tiles[y]
		for x in size_t.x:
			var ch := row[x]
			if LETTER_TINT.has(ch):
				draw_rect(Rect2(x * T + 1, y * T + 1, T - 2, T - 2), Color(LETTER_TINT[ch], 0.35))
				draw_string(get_theme_default_font(), Vector2(x * T + 11, y * T + 21), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.8))

func _draw_grid() -> void:
	var c := Color(1, 1, 1, 0.07 if zoom < 0.7 else 0.12)
	for x in size_t.x + 1:
		draw_line(Vector2(x * T, 0), Vector2(x * T, size_t.y * T), c, 1.0 / zoom)
	for y in size_t.y + 1:
		draw_line(Vector2(0, y * T), Vector2(size_t.x * T, y * T), c, 1.0 / zoom)

func _draw_screens() -> void:
	var font := get_theme_default_font()
	var names: Dictionary = map.get("screens", {})
	for sy in ceili(size_t.y / 10.0):
		for sx in ceili(size_t.x / 20.0):
			var r := Rect2(sx * 20 * T, sy * 10 * T, 20 * T, 10 * T)
			draw_rect(r, Color(1, 0.85, 0.4, 0.55), false, 2.0 / zoom)
			var n: String = names.get("%d,%d" % [sx, sy], "")
			tag(r.position + Vector2(6, 20) / zoom, "Screen %d,%d%s" % [sx, sy, (": " + n) if n != "" else ""], Color(1, 0.9, 0.6))

func _entity_order() -> Array:
	var order: Array = []
	var ents: Array = map.get("entities", [])
	for i in ents.size():
		var e: Dictionary = ents[i]
		var by: float
		if e.get("type", "") == "sprite":
			by = float(e.get("base_y", 0))
		else:
			by = (float(e.get("y", 0)) + float(e.get("h", 1))) * T
		order.append([by, i])
	order.sort_custom(func(a, b): return a[0] < b[0])
	return order

func _draw_entities() -> void:
	var ents: Array = map.get("entities", [])
	var render := rendered()
	var pl := plan()
	var order := _entity_order()
	if layers.trees:
		var spots: Array = pl.get("trees", []) if render else []
		if not render:
			for y in size_t.y:
				for x in size_t.x:
					spots.append(Vector2i(x, y))
		for t in spots:
			var piece := Palette.tile_piece(tiles[t.y][t.x], t.x, t.y)
			if piece != "":
				order.append([(t.y + 0.75) * T, -1, piece, t.x, t.y])
		order.sort_custom(func(a, b): return a[0] < b[0])
	for o in order:
		if o[1] == -1:
			var tex := Palette.texture(o[2])
			if tex:
				draw_texture_rect(tex, Palette.rect(o[2], o[3], o[4]), false)
			continue
		var i: int = o[1]
		var e: Dictionary = ents[i]
		var kind: String = e.get("type", "")
		if not shown(e):
			continue
		if kind == "sprite":
			if render and str(e.get("image", "")).begins_with("art/") and not e.get("hidden", false) and not pl.hide.has(i):
				var tex := _tex(str(e.image))
				if tex:
					var sc := float(e.get("scale", 0.5))   # map3d writes 32 / its pixels per tile (2x or 3x renders)
					var r := Rect2(float(e.x), float(e.y), tex.get_width() * sc, tex.get_height() * sc)
					if pl.clip.has(i):
						# a row of trees or a fence with some of it painted away: draw what's left, in strips
						for s in DraftView.keep_columns(r.position.x, r.size.x, pl.clip[i]):
							draw_texture_rect_region(tex, Rect2(s[0], r.position.y, s[1] - s[0], r.size.y),
								Rect2((s[0] - r.position.x) / sc, 0, (s[1] - s[0]) / sc, tex.get_height()))
					else:
						draw_texture_rect(tex, r, false)
			continue
		if kind in ["warp", "trigger"]:
			continue   # drawn as markers
		if render and e.get("baked", false):
			continue   # it's in the picture
		draw_entity(self, e, mod_id, _tex)
	if selected >= 0 and selected < ents.size():
		var r := entity_rect(ents[selected])
		draw_rect(r.grow(2), Color("ffd54a"), false, 2.0 / zoom)

## Invisible "look at / use" spots (art "none"): a pond's edge, a locked door, a hay pile in the picture.
const LOOK_COLOR := Color("d7b4ff")

## Made-on-the-fly pictures are kept here: a texture freed right after drawing shows as a white box.
static var _made := {}

static func _keep(key: String, make: Callable) -> Texture2D:
	if not _made.has(key):
		_made[key] = make.call()
	return _made[key]

## Draws one entity the way the game shows it (shared with the palette thumbnails).
static func draw_entity(ci: CanvasItem, e: Dictionary, mod_id: String, tex_fn: Callable) -> void:
	var kind: String = e.get("type", "")
	var x := float(e.get("x", 0))
	var y := float(e.get("y", 0))
	var foot := Vector2((x + 0.5) * T, (y + 1.0) * T - 8.0)
	match kind:
		"npc":
			var look: Dictionary = e.get("look", {})
			if look.has("sheet"):
				var sheet: Texture2D = tex_fn.call(str(look.sheet))
				if sheet:
					var face := int(e.get("face", 0))
					ci.draw_texture_rect_region(sheet, Rect2(foot.x - 40, foot.y - 28 - 40, 80, 80), Rect2(0, face * 160, 160, 160))
					return
			var tex: Texture2D = _keep("char:" + JSON.stringify(look), func(): return Art.make_character(look))
			ci.draw_texture_rect_region(tex, Rect2(foot.x - 12, foot.y - 14 - 16, 24, 32), Rect2(0, int(e.get("face", 0)) * 32, 24, 32))
		"enemy":
			var def: Dictionary = Mods.data.get("enemies", {}).get(str(e.get("enemy", "rat")), {})
			var look: Dictionary = def.get("look", {})
			if look.has("sheet"):
				var sheet: Texture2D = Mods.texture(str(def.get("_mod", mod_id)), str(look.sheet))
				if sheet:
					ci.draw_texture_rect_region(sheet, Rect2(foot.x - 40, foot.y - 28 - 40, 80, 80), Rect2(0, 0, 160, 160))
					return
			ci.draw_circle(foot + Vector2(0, -8), 9, Color("8c372b"))
		"chest", "dig", "crack", "bush":
			var pic: String = str(e.get("art", ""))
			if kind == "crack" and Palette.has(pic) and Palette.texture(pic) != null:
				# a breakable boulder, barrel, crate or weak fence: its pre-rendered picture
				ci.draw_texture_rect(Palette.texture(pic), Palette.rect(pic, x, y), false)
				return
			var name: String = kind
			if kind == "crack" and e.get("style", "") == "cave":
				name = "crack_cave"
			var tex: Texture2D = _keep("prop:" + name, func(): return Art.make_prop(name))
			if tex:
				ci.draw_texture_rect(tex, Rect2(foot.x - 16, foot.y - 32 + (8 if kind in ["crack", "bush"] else 0), 32, 32), false)
		_:
			var art: String = e.get("art", "sign" if kind == "sign" else kind)
			if art == "none":
				var w := float(e.get("w", 1))
				var r := Rect2(x * T + 2, y * T + 2, w * T - 4, float(e.get("h", 1)) * T - 4)
				ci.draw_rect(r, Color(LOOK_COLOR, 0.16))
				ci.draw_rect(r, Color(LOOK_COLOR, 0.85), false, 1.5)
				ci.draw_string(ci.get_theme_default_font(), r.position + Vector2(3, 13), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, LOOK_COLOR)
				return
			if Palette.has(art) and Palette.texture(art) != null:
				ci.draw_texture_rect(Palette.texture(art), Palette.rect(art, x, y), false)
				return
			var variant := int(e.get("variant", 0))
			var tex = _keep("decor:%s:%d" % [art, variant], func(): return DecorArt.make(art, variant))
			if tex == null:
				tex = _keep("prop:" + art, func(): return Art.make_prop(art))
			if tex:
				var sz: Vector2 = tex.get_size()
				ci.draw_texture_rect(tex, Rect2(foot.x - sz.x / 2.0, foot.y - sz.y, sz.x, sz.y), false)

## Which layer a tile belongs to ("" for ground, water and everything that is always shown).
static func tile_layer(ch: String) -> String:
	if ch in TREE_TILES:
		return "trees"
	if ch in BUILDING_TILES:
		return "buildings"
	return ""

## Which layer an entity belongs to.
static func entity_layer(e: Dictionary) -> String:
	var kind: String = e.get("type", "")
	if str(e.get("art", "")) == "none":
		return "markers"   # an invisible look-at spot: with the ways and triggers
	match kind:
		"npc", "enemy":
			return "people"
		"warp", "trigger":
			return "markers"
		"sprite":
			# a baked picture piece: trees_12.png, rocks_3.png, house2.png, castle_5.png, decor_7.png...
			var n: String = str(e.get("image", "")).get_file()
			for pre in ["trees", "rocks", "outcrop", "slope"]:
				if n.begins_with(pre):
					return "trees"
			for pre in ["house", "castle", "walls", "tower", "gate", "fence"]:   # (fencev_ too)
				if n.begins_with(pre):
					return "buildings"
			return "props"
	var art: String = str(e.get("art", ""))
	if art.begins_with("tree_") or art in ["boulder", "rock"]:
		return "trees"
	if art.begins_with("house") or art.begins_with("castle_"):
		return "buildings"
	return "props"

func shown(e: Dictionary) -> bool:
	return layers.get(entity_layer(e), true)

## Where a hidden layer's tiles are: a faint wash with an outline around each patch, so you can
## still see where the trees and walls stand while you work underneath them.
func _draw_hidden_tiles() -> void:
	if layers.trees and layers.buildings:
		return
	var w := 2.0 / zoom
	for y in size_t.y:
		var row: String = tiles[y]
		for x in size_t.x:
			var l := tile_layer(row[x])
			if l == "" or layers[l]:
				continue
			var col := Color(0.5, 1.0, 0.5, 0.75) if l == "trees" else Color(1.0, 0.8, 0.45, 0.8)
			var p := Vector2(x * T, y * T)
			draw_rect(Rect2(p, Vector2(T, T)), Color(col, 0.10))
			for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var n: Vector2i = Vector2i(x, y) + d
				if in_map(n) and tile_layer(tiles[n.y][n.x]) == l:
					continue
				var a := p + Vector2(T if d.x == 1 else 0.0, T if d.y == 1 else 0.0)
				var b := a + (Vector2(T, 0) if d.y != 0 else Vector2(0, T))
				draw_line(a, b, col, w)

## The box an entity covers, for picking and the selection outline.
func entity_rect(e: Dictionary) -> Rect2:
	var x := float(e.get("x", 0))
	var y := float(e.get("y", 0))
	var kind: String = e.get("type", "")
	var w := float(e.get("w", 1))
	var h := float(e.get("h", 1))
	if kind == "decor" and Palette.has(str(e.get("art", ""))):
		var m := Palette.info(str(e.art))
		w = float(e.get("w", m.get("w", 1)))
		h = float(e.get("h", m.get("h", 1)))
	if kind in ["npc", "enemy"]:
		return Rect2(x * T, (y - 1) * T, T, 2 * T)
	return Rect2(x * T, y * T, w * T, h * T)

func _draw_markers() -> void:
	var font := get_theme_default_font()
	var ents: Array = map.get("entities", [])
	for i in ents.size():
		var e: Dictionary = ents[i]
		var kind: String = e.get("type", "")
		if not kind in ["warp", "trigger"] or not layers.markers:
			continue
		var r := Rect2(float(e.get("x", 0)) * T, float(e.get("y", 0)) * T, float(e.get("w", 1)) * T, float(e.get("h", 1)) * T)
		var col := Color("5ab4ff") if kind == "warp" else Color("ffb84a")
		draw_rect(r, Color(col, 0.22))
		draw_rect(r, col, false, (3.0 if i == selected else 1.5) / zoom)
		var dest: String = str(e.get("to", "?"))
		if kind == "warp" and ed and ed.doc and ed.doc.maps.has(dest):
			dest = str(ed.doc.get_map(dest).get("name", dest))
		tag(r.position + Vector2(0, -2 / zoom), ("➜ to " + dest) if kind == "warp" else ("✦ story: " + str(e.get("event", e.get("id", "trigger")))), col)
	if layers.markers:
		for e in ents:
			if str(e.get("art", "")) == "none" and e.get("type", "") != "warp":
				var what: String = str(e.get("text", ""))
				if what == "":
					what = "story: " + str(e.get("event", e.get("id", "?")))
				elif what.length() > 26:
					what = what.substr(0, 24) + "…"
				tag(Vector2(float(e.get("x", 0)) * T, float(e.get("y", 0)) * T - 2 / zoom), "◎ " + what, LOOK_COLOR)
	var start_here: bool = ed != null and ed.is_start_map()
	for sname in (map.get("spawns", {}) if layers.markers else {}):
		var p: Array = map.spawns[sname]
		var c := Vector2((float(p[0]) + 0.5) * T, (float(p[1]) + 0.5) * T)
		var is_start: bool = start_here and sname == str(Mods.start.get("spawn", ""))
		var col := Color("ffd54a") if is_start else Color("7dff8a")
		var r := 9.0 / zoom
		if sname == sel_spawn:
			draw_circle(c, r * 1.8, Color(1, 1, 1, 0.35))
		draw_circle(c, r, col)
		draw_circle(c, r * 0.5, Color("1d2a12"))
		tag(c + Vector2(r + 3 / zoom, -8 / zoom), ("★ NEW GAME STARTS HERE: " if is_start else "⚑ ") + sname, col)
	if sel_house.size != Vector2i.ZERO:
		if _house_off != Vector2i.ZERO:
			# while dragging: a see-through copy of the cottage where it will go
			var piece := house_piece(sel_house)
			var tex: Texture2D = _tex(str(piece.image)) if not piece.is_empty() else null
			if tex:
				var sc := float(piece.get("scale", 0.5))
				draw_texture_rect(tex, Rect2(Vector2(float(piece.x), float(piece.y)) + Vector2(_house_off) * T, tex.get_size() * sc), false, Color(1, 1, 1, 0.75))
		var hr := Rect2(Vector2(sel_house.position + _house_off) * T, Vector2(sel_house.size) * T)
		draw_rect(hr, Color(1, 0.85, 0.3, 0.18))
		draw_rect(hr, Color("ffd54a"), false, 3.0 / zoom)

## A label that stays the same size on screen however far you zoom, on a dark pill so it reads over the art.
func tag(at: Vector2, text: String, col: Color) -> void:
	var font := get_theme_default_font()
	var fs := 13
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_set_transform(pan + at * zoom, 0.0, Vector2.ONE)
	draw_rect(Rect2(Vector2(-3, -fs - 1), sz + Vector2(6, 6)), Color(0.08, 0.06, 0.05, 0.82))
	draw_string(font, Vector2(0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	draw_set_transform(pan, 0.0, Vector2(zoom, zoom))

func _draw_tool_preview() -> void:
	if not in_map(hover) and not _dragging:
		return
	var c := Color(1, 1, 1, 0.8)
	match tool:
		"paint":
			var r := _brush_rect(hover)
			draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), c, false, 2.0 / zoom)
		"thin":
			var r := _brush_rect(hover)
			draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), Color(0.5, 1, 0.5, 0.12))
			draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), Color("9dff8a"), false, 2.0 / zoom)
		"rect", "zone", "house":
			if _dragging:
				var r := _span(_drag_from, hover)
				if tool == "house":
					r.size = Vector2i(max(3, r.size.x), max(3, r.size.y))
				draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), Color(1, 1, 1, 0.15))
				draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), c, false, 2.0 / zoom)
			elif tool == "house" and Palette.texture(house_kind):
				draw_texture_rect(Palette.texture(house_kind), Palette.rect(house_kind, hover.x, hover.y), false, Color(1, 1, 1, 0.6))
				draw_rect(Rect2(Vector2(hover) * T, Vector2(4 if house_kind == "house_shop" else 6, 3) * T), c, false, 2.0 / zoom)
			else:
				draw_rect(Rect2(Vector2(hover) * T, Vector2(T, T)), c, false, 2.0 / zoom)
		"screen":
			var sc := Vector2(20, 10) * T
			if in_map(hover):
				var hb := Vector2(Vector2i(hover.x / 20, hover.y / 10)) * sc
				draw_rect(Rect2(hb, sc), Color("9fd8ff"), false, 3.0 / zoom)
			if _dragging and in_map(_drag_from):
				var fb := Vector2(Vector2i(_drag_from.x / 20, _drag_from.y / 10)) * sc
				draw_rect(Rect2(fb, sc), Color(0.6, 0.85, 1, 0.18))
				if in_map(hover) and Vector2i(hover.x / 20, hover.y / 10) != Vector2i(_drag_from.x / 20, _drag_from.y / 10):
					var hb := Vector2(Vector2i(hover.x / 20, hover.y / 10)) * sc
					draw_rect(Rect2(hb, sc), Color(0.6, 0.85, 1, 0.18))
					draw_line(fb + sc / 2, hb + sc / 2, Color("9fd8ff"), 4.0 / zoom)
					var font := get_theme_default_font()
					draw_string(font, hb + sc / 2 + Vector2(-60, -8) , "⇄ swap", HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 / maxf(zoom, 0.5)), Color("9fd8ff"))
		"copy":
			if _dragging:
				var r := _span(_drag_from, hover)
				draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), Color(0.6, 0.85, 1, 0.15))
				draw_rect(Rect2(Vector2(r.position) * T, Vector2(r.size) * T), Color("9fd8ff"), false, 2.0 / zoom)
			elif clip.size != Vector2i.ZERO:
				var dst := Rect2(Vector2(hover) * T, Vector2(clip.size) * T)
				if rendered():
					var a := DraftView.source_rect(map, backdrop, clip.position)
					draw_texture_rect_region(backdrop, dst, Rect2(a.position, a.size * Vector2(clip.size)), Color(1, 1, 1, 0.75))
				draw_rect(dst, Color("9fd8ff"), false, 2.0 / zoom)
			else:
				draw_rect(Rect2(Vector2(hover) * T, Vector2(T, T)), Color("9fd8ff"), false, 2.0 / zoom)
			if clip.size != Vector2i.ZERO:
				# where it was copied from
				draw_rect(Rect2(Vector2(clip.position) * T, Vector2(clip.size) * T), Color("9fd8ff", 0.6), false, 1.0 / zoom)
		"place":
			if not place_entity.is_empty():
				var e := place_entity.duplicate(true)
				e.x = hover.x
				e.y = hover.y
				draw_entity(self, e, mod_id, _tex)
				draw_rect(entity_rect(e), Color(1, 1, 1, 0.7), false, 1.5 / zoom)
		"door", "spawn":
			draw_rect(Rect2(Vector2(hover) * T, Vector2(T, T)), Color("7dff8a"), false, 2.0 / zoom)

func _brush_rect(t: Vector2i) -> Rect2i:
	var o := (brush - 1) / 2
	return Rect2i(t - Vector2i(o, o), Vector2i(brush, brush))

func _span(a: Vector2i, b: Vector2i) -> Rect2i:
	var p := Vector2i(min(a.x, b.x), min(a.y, b.y))
	return Rect2i(p, (Vector2i(max(a.x, b.x), max(a.y, b.y)) - p) + Vector2i.ONE)

# ---------------------------------------------------------------- input

func _gui_input(ev: InputEvent) -> void:
	if map.is_empty():
		return
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				_take_focus()
				var before := to_map(mb.position)
				zoom = clampf(zoom * (1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.15), 0.2, 4.0)
				pan = mb.position - before * zoom
				queue_redraw()
			accept_event()
			return
		# Drag the map around with the right or middle button, or Space + left button (good on a laptop).
		# A right CLICK that doesn't move still puts the current palette tool down.
		var space_drag := mb.button_index == MOUSE_BUTTON_LEFT and Input.is_key_pressed(KEY_SPACE)
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT or space_drag \
				or (not mb.pressed and _panning and mb.button_index == _pan_button):
			if mb.pressed:
				_panning = true
				_pan_button = mb.button_index
				_pan_moved = 0.0
				mouse_default_cursor_shape = Control.CURSOR_DRAG
			elif mb.button_index == _pan_button:
				_panning = false
				_pan_button = -1
				mouse_default_cursor_shape = Control.CURSOR_ARROW
				if mb.button_index == MOUSE_BUTTON_RIGHT and _pan_moved < 4.0 and tool != "select":
					ed.cancel_tool()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			grab_focus()
			if mb.pressed and _mini.has_point(mb.position):
				_mini_drag = true
				_mini_jump(mb.position)
				accept_event()
				return
			if not mb.pressed and _mini_drag:
				_mini_drag = false
				accept_event()
				return
			if mb.pressed:
				for side in _edge_tabs:
					if (_edge_tabs[side] as Rect2).has_point(mb.position):
						var bits: PackedStringArray = str(side).split(":")
						ed.add_screens(bits[0], int(bits[1]) if bits.size() > 1 else -1)
						accept_event()
						return
			var t := tile_at(mb.position)
			if mb.pressed:
				_press(t, mb.shift_pressed)
			else:
				_release(t)
			accept_event()
	elif ev is InputEventPanGesture:   # two fingers on a trackpad slide the map
		pan -= (ev as InputEventPanGesture).delta * 12.0
		queue_redraw()
		accept_event()
	elif ev is InputEventMagnifyGesture:   # pinch to zoom
		var g := ev as InputEventMagnifyGesture
		var before := to_map(g.position)
		zoom = clampf(zoom * g.factor, 0.2, 4.0)
		pan = g.position - before * zoom
		queue_redraw()
		accept_event()
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		# so Space + drag and the arrow keys work straight away, without Space "pressing" the last button
		# you clicked or the arrows walking down the map list
		_take_focus()
		var over := ""
		for side in _edge_tabs:
			if (_edge_tabs[side] as Rect2).has_point(mm.position):
				over = side
		if over != _edge_hover:
			_edge_hover = over
			queue_redraw()
		if _mini_drag:
			_mini_jump(mm.position)
			return
		if _panning:
			pan += mm.relative
			_pan_moved += mm.relative.length()
			queue_redraw()
			return
		var t := tile_at(mm.position)
		if t != hover:
			hover = t
			hovered.emit(t)
			if _dragging:
				_drag(t)
			queue_redraw()

func _take_focus() -> void:
	var fo := get_viewport().gui_get_focus_owner()
	if fo != self and not (fo is LineEdit or fo is TextEdit):
		grab_focus()

## Arrow keys slide the map while nothing is picked (with something picked they nudge it a tile).
## Shift goes faster. +/- zoom, F fits the whole map.
func _process(delta: float) -> void:
	if map.is_empty() or not is_visible_in_tree() or not has_focus():
		return
	if selected >= 0 or sel_spawn != "" or sel_house.size != Vector2i.ZERO:
		return
	var d := Vector2(float(Input.is_key_pressed(KEY_LEFT)) - float(Input.is_key_pressed(KEY_RIGHT)),
		float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN)))
	if d == Vector2.ZERO:
		return
	pan += d * delta * (1600.0 if Input.is_key_pressed(KEY_SHIFT) else 700.0)
	queue_redraw()

func zoom_by(f: float) -> void:
	var c := size / 2.0
	var before := to_map(c)
	zoom = clampf(zoom * f, 0.2, 4.0)
	pan = c - before * zoom
	queue_redraw()

## "+ screens" tabs on the four sides of the map: click one to add a row or column of screens there.
var _edge_tabs := {}
var _edge_hover := ""

func _draw_edge_tabs() -> void:
	_edge_tabs.clear()
	if size_t.x == 0 or size.x < 40 or size.y < 40:
		return
	var font := get_theme_default_font()
	var r := Rect2(pan, Vector2(size_t) * T * zoom)
	var view := Rect2(Vector2.ZERO, size).grow(-2)
	# a whole row or column of screens: a tab at the start of each side
	var label := {"right": "＋ column ▶", "down": "＋ row ▼", "left": "◀ column ＋", "up": "▲ row ＋"}
	var tips := {"right": "add screens down the whole right side", "down": "add screens along the whole bottom",
		"left": "add screens down the whole left side", "up": "add screens along the whole top"}
	for side in label:
		var text: String = label[side] if _edge_hover != side else "%s: %s" % [label[side], tips[side]]
		var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13) + Vector2(14, 8)
		var p: Vector2
		match side:
			"right": p = Vector2(r.end.x + 6, r.position.y)
			"left": p = Vector2(r.position.x - sz.x - 6, r.position.y)
			"down": p = Vector2(r.position.x, r.end.y + 6)
			"up": p = Vector2(r.position.x, r.position.y - sz.y - 6)
		_tab(side, Rect2(p, sz), text, view, font)
	# one screen: a small + beside each screen on the edge (the rest of the new row or column is forest)
	var sw := 20.0 * T * zoom
	var sh := 10.0 * T * zoom
	var nx := ceili(size_t.x / 20.0)
	var ny := ceili(size_t.y / 10.0)
	for j in ny:
		var cy := r.position.y + (j + 0.5) * sh
		_tab("right:%d" % j, Rect2(Vector2(r.end.x + 6, cy - 12), Vector2(24, 24)), "＋", view, font, "add one screen here")
		_tab("left:%d" % j, Rect2(Vector2(r.position.x - 30, cy - 12), Vector2(24, 24)), "＋", view, font, "add one screen here")
	for i in nx:
		var cx := r.position.x + (i + 0.5) * sw
		_tab("down:%d" % i, Rect2(Vector2(cx - 12, r.end.y + 6), Vector2(24, 24)), "＋", view, font, "add one screen here")
		_tab("up:%d" % i, Rect2(Vector2(cx - 12, r.position.y - 30), Vector2(24, 24)), "＋", view, font, "add one screen here")

func _tab(key: String, box: Rect2, text: String, view: Rect2, font: Font, tip := "") -> void:
	if not view.intersects(box) or _mini.grow(6).intersects(box):
		return
	for k in _edge_tabs:
		if (_edge_tabs[k] as Rect2).intersects(box):
			return   # (a small map: the one-screen + would sit on the whole-row tab)
	_edge_tabs[key] = box
	var hot: bool = _edge_hover == key
	draw_rect(box, Color(0.16, 0.12, 0.09, 0.95) if not hot else Color(0.32, 0.24, 0.12, 0.98))
	draw_rect(box, Color(1, 0.85, 0.4, 0.55 if not hot else 0.95), false, 1.0)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, box.position + Vector2((box.size.x - tw) / 2.0, box.size.y - 7), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.9, 0.6))
	if hot and tip != "":
		var ts := font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		var tp := box.position + Vector2(box.size.x + 4, 0)
		if tp.x + ts.x + 12 > size.x:
			tp.x = box.position.x - ts.x - 16
		draw_rect(Rect2(tp, ts + Vector2(12, 8)), Color(0.08, 0.06, 0.05, 0.92))
		draw_string(font, tp + Vector2(6, ts.y + 1), tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.9, 0.6))

# ---------------------------------------------------------------- the overview map (bottom right)

var show_minimap := true
var _mini := Rect2()
var _mini_drag := false
var _mini_tex: Texture2D
var _mini_key := 0

## The whole map, small, in the bottom-right corner, with a box for what you're looking at.
## Click or drag on it to jump there.
func _draw_minimap() -> void:
	_mini = Rect2()
	if not show_minimap or size_t.x == 0 or size.x < 300 or size.y < 200:
		return
	var w := minf(230.0, size.x * 0.28)
	var h := w * size_t.y / size_t.x
	if h > size.y * 0.32:
		h = size.y * 0.32
		w = h * size_t.x / size_t.y
	# no need for it while the whole map is in view
	if Rect2(Vector2.ZERO, size).encloses(Rect2(pan, Vector2(size_t) * T * zoom)):
		return
	_mini = Rect2(size - Vector2(w, h) - Vector2(12, 12), Vector2(w, h))
	draw_rect(_mini.grow(4), Color(0.08, 0.06, 0.05, 0.9))
	var sc := w / (size_t.x * T)
	draw_texture_rect(_tile_thumb(), _mini, false)
	if rendered():
		draw_set_transform(_mini.position, 0.0, Vector2(sc, sc))
		DraftView.draw_backdrop(self, map, backdrop)
		draw_set_transform(Vector2.ZERO)
	# screens
	for sx in range(1, ceili(size_t.x / 20.0)):
		var x := _mini.position.x + sx * 20 * T * sc
		draw_line(Vector2(x, _mini.position.y), Vector2(x, _mini.end.y), Color(1, 0.85, 0.4, 0.35), 1.0)
	for sy in range(1, ceili(size_t.y / 10.0)):
		var y := _mini.position.y + sy * 10 * T * sc
		draw_line(Vector2(_mini.position.x, y), Vector2(_mini.end.x, y), Color(1, 0.85, 0.4, 0.35), 1.0)
	# what the big view shows
	var a := to_map(Vector2.ZERO) * sc + _mini.position
	var b := to_map(size) * sc + _mini.position
	var vr := Rect2(a, b - a).intersection(_mini)
	if vr.size.x > 0 and vr.size.y > 0:
		draw_rect(vr, Color(1, 1, 1, 0.12))
		draw_rect(vr, Color("ffd54a"), false, 1.5)
	draw_rect(_mini.grow(4), Color(1, 0.85, 0.4, 0.6), false, 1.0)

## A one-pixel-a-tile picture of the plain tiles, for the overview of an unbaked map.
func _tile_thumb() -> Texture2D:
	var key := str(tiles).hash()
	if _mini_tex and key == _mini_key:
		return _mini_tex
	_mini_key = key
	var img := Image.create(size_t.x, size_t.y, false, Image.FORMAT_RGB8)
	for y in size_t.y:
		for x in size_t.x:
			var ch: String = tiles[y][x]
			var c := Color("5d8a3c") if ch in [".", "M"] else Color(LETTER_TINT.get(ch, "6f6a5c"))
			if ch == "T":
				c = Color("2f5a26")
			img.set_pixel(x, y, c)
	_mini_tex = ImageTexture.create_from_image(img)
	return _mini_tex

## Centres the big view on the point of the overview under p.
func _mini_jump(p: Vector2) -> void:
	var sc := _mini.size.x / (size_t.x * T)
	var at := ((p - _mini.position) / sc).clamp(Vector2.ZERO, Vector2(size_t) * T)
	pan = size / 2.0 - at * zoom
	queue_redraw()

func _press(t: Vector2i, shift: bool) -> void:
	_drag_from = t
	_dragging = true
	_moved = false
	match tool:
		"select":
			# arrival spots first (small, and they sit on top), then people and things, then houses
			var sp := spawn_at(t)
			sel_house = Rect2i()
			if sp != "":
				sel_spawn = sp
				selected = -1
				ed.snapshot()
				picked.emit(-1)
				queue_redraw()
				return
			sel_spawn = ""
			var i := pick(t)
			if i < 0 and layers.buildings and in_map(t) and tiles[t.y][t.x] in HOUSE and not map.has("interior"):
				sel_house = house_at(t)
				_house_off = Vector2i.ZERO
				_grab_offset = t
				selected = -1
				picked.emit(-1)
				queue_redraw()
				return
			if i < 0:
				# empty ground: drag to slide the map around
				_dragging = false
				_panning = true
				_pan_button = MOUSE_BUTTON_LEFT
				_pan_moved = 0.0
				mouse_default_cursor_shape = Control.CURSOR_DRAG
			if i != selected or i < 0:
				selected = i
				picked.emit(i)
			if i >= 0:
				var e: Dictionary = map.entities[i]
				_grab_offset = t - Vector2i(floori(float(e.get("x", 0))), floori(float(e.get("y", 0))))
				# a rug laid half a tile down stays half a tile down when dragged
				_frac = Vector2(fposmod(float(e.get("x", 0)), 1.0), fposmod(float(e.get("y", 0)), 1.0))
				_grab_f = _mouse_tile() - Vector2(float(e.get("x", 0)), float(e.get("y", 0)))
				ed.snapshot()
			queue_redraw()
		"paint":
			if not in_map(t):
				return
			ed.snapshot()
			_paint(t)
		"thin":
			if not in_map(t):
				return
			ed.snapshot()
			_thinned.clear()
			_thin_rng.randomize()
			_thin(t)
		"place":
			_dragging = false
			if in_map(t) and not place_entity.is_empty():
				ed.snapshot()
				var e := place_entity.duplicate(true)
				e.x = t.x
				e.y = t.y
				ed.unique_id(e)
				map.entities.append(e)
				ed.lift(e)
				selected = map.entities.size() - 1
				picked.emit(selected)
				changed.emit(false)
				if not shift and e.get("type") in ["npc", "chest", "sign", "dig", "enemy"]:
					ed.set_tool("select")
				queue_redraw()
		"door", "spawn":
			_dragging = false
			if in_map(t):
				tool_used.emit(tool, t, t)

func _drag(t: Vector2i) -> void:
	_moved = true
	match tool:
		"select":
			if sel_spawn != "" and in_map(t):
				var p: Array = map.spawns[sel_spawn]
				if int(p[0]) != t.x or int(p[1]) != t.y:
					map.spawns[sel_spawn] = [t.x, t.y]
					changed.emit(false)
				return
			if sel_house.size != Vector2i.ZERO:
				_house_off = t - _grab_offset
				queue_redraw()
				return
			if selected >= 0 and in_map(t) and Input.is_key_pressed(KEY_ALT) and _free_ok(map.entities[selected]):
				# Alt: no snapping, it goes exactly where it's dropped (in steps of 1/16 tile, 2 pixels)
				var e: Dictionary = map.entities[selected]
				var f := ((_mouse_tile() - _grab_f) * 16.0).round() / 16.0
				if not is_equal_approx(float(e.get("x", 0)), f.x) or not is_equal_approx(float(e.get("y", 0)), f.y):
					ed.lift(e)
					e.x = int(f.x) if is_equal_approx(f.x, roundf(f.x)) else f.x
					e.y = int(f.y) if is_equal_approx(f.y, roundf(f.y)) else f.y
					_frac = Vector2(fposmod(f.x, 1.0), fposmod(f.y, 1.0))
					changed.emit(false)
				return
			if selected >= 0 and in_map(t):
				var e: Dictionary = map.entities[selected]
				var p := t - _grab_offset
				if floori(float(e.get("x", 0))) != p.x or floori(float(e.get("y", 0))) != p.y:
					ed.lift(e)
					e.x = p.x + _frac.x if _frac.x != 0.0 else p.x
					e.y = p.y + _frac.y if _frac.y != 0.0 else p.y
					changed.emit(false)
		"paint":
			if in_map(t):
				_paint(t)
		"thin":
			if in_map(t):
				_thin(t)

func _release(t: Vector2i) -> void:
	if not _dragging:
		return
	_dragging = false
	match tool:
		"select":
			if sel_house.size != Vector2i.ZERO:
				if _house_off != Vector2i.ZERO:
					ed.snapshot()
					move_house(_house_off)
					changed.emit(true)
				_house_off = Vector2i.ZERO
			elif not _moved and (selected >= 0 or sel_spawn != ""):
				ed.drop_snapshot()
		"rect":
			var r := _span(_drag_from, t)
			ed.snapshot()
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					_set_tile(Vector2i(x, y), paint_char)
			changed.emit(true)
		"house":
			var r := _span(_drag_from, t)
			if not _moved:
				r = Rect2i(_drag_from, Vector2i(4 if house_kind == "house_shop" else 6, 3))
			r.size = Vector2i(max(3, r.size.x), max(3, r.size.y))
			ed.snapshot()
			stamp_house(r)
			changed.emit(true)
		"zone":
			tool_used.emit("zone", _span(_drag_from, t).position, _span(_drag_from, t).end - Vector2i.ONE)
		"screen":
			if in_map(t) and in_map(_drag_from):
				tool_used.emit("screen", _drag_from, t)
		"copy":
			if _drag_from != t or clip.size == Vector2i.ZERO:
				var r := _span(_drag_from, t).intersection(Rect2i(Vector2i.ZERO, size_t))
				if r.size != Vector2i.ZERO:
					clip = r
					tool_used.emit("copy", r.position, r.end - Vector2i.ONE)
			elif in_map(t):
				ed.snapshot()
				stamp(t)
				changed.emit(true)
	queue_redraw()

func _paint(t: Vector2i) -> void:
	var r := _brush_rect(t)
	var any := false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			any = _set_tile(Vector2i(x, y), paint_char) or any
	if any:
		changed.emit(true)
		queue_redraw()

## Thin trees: brush over a wood and some of the trees under the brush become open grass.
## Every tree is decided once per stroke, so going back and forth doesn't clear more than you asked.
func _thin(t: Vector2i) -> void:
	var r := _brush_rect(t)
	var any := false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2i(x, y)
			if not in_map(p) or _thinned.has(p) or tiles[y][x] != "T":
				continue
			_thinned[p] = true
			if _thin_rng.randf() < thin_amount:
				any = _set_tile(p, ".") or any
	if any:
		changed.emit(true)
		queue_redraw()

## Stamps the copied box with its top-left at t: the ground letters, and on a baked map the
## baked look of the copied tiles (kept as a "stamps" note the bake clears).
func stamp(t: Vector2i) -> void:
	if clip.size == Vector2i.ZERO:
		return
	var looks := DraftView.looks_of(map, ed.map_id, mod_id, clip) if map.has("backdrop") else []
	var rows: Array = []
	for dy in clip.size.y:
		var row := ""
		for dx in clip.size.x:
			var s := clip.position + Vector2i(dx, dy)
			row += str(tiles[s.y][s.x]) if in_map(s) else "?"
		rows.append(row)
	for dy in rows.size():
		for dx in clip.size.x:
			if rows[dy][dx] != "?":
				_set_tile(t + Vector2i(dx, dy), rows[dy][dx])
	if map.has("backdrop"):
		if not map.has("stamps"):
			map.stamps = []
		map.stamps.append([t.x, t.y, clip.size.x, clip.size.y, clip.position.x, clip.position.y, rows, null, looks])

func _set_tile(t: Vector2i, ch: String) -> bool:
	if not in_map(t):
		return false
	var row: String = tiles[t.y]
	if row[t.x] == ch:
		return false
	row[t.x] = ch
	tiles[t.y] = row
	return true

## A cottage: roof rows, then the front wall with windows and a door in the middle.
## house_kind "house_shop": open shop counters (m) instead of windows.
var house_kind := "house"

func stamp_house(r: Rect2i) -> void:
	var front := r.end.y - 1
	var door := r.position.x + r.size.x / 2
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ch := "r"
			if y == front:
				ch = "h"
				if x == door:
					ch = "d"
				elif house_kind == "house_shop" and abs(x - door) == 1:
					ch = "m"
				elif x > r.position.x and x < r.end.x - 1 and abs(x - door) % 2 == 0:
					ch = "m" if house_kind == "house_shop" else "w"
			_set_tile(Vector2i(x, y), ch)

func spawn_at(t: Vector2i) -> String:
	if not layers.markers:
		return ""
	for n in map.get("spawns", {}):
		var p: Array = map.spawns[n]
		if int(p[0]) == t.x and int(p[1]) == t.y:
			return n
	return ""

## The connected block of roof, wall, window and door tiles around t.
func house_at(t: Vector2i) -> Rect2i:
	var seen := {t: true}
	var stack := [t]
	var lo := t
	var hi := t
	while stack.size() > 0:
		var c: Vector2i = stack.pop_back()
		lo = Vector2i(min(lo.x, c.x), min(lo.y, c.y))
		hi = Vector2i(max(hi.x, c.x), max(hi.y, c.y))
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if in_map(n) and not seen.has(n) and tiles[n.y][n.x] in HOUSE:
				seen[n] = true
				stack.append(n)
	return Rect2i(lo, hi - lo + Vector2i.ONE)

## Moves the selected cottage, with the doors' ways in and the arrival spots just in front of it.
func move_house(off: Vector2i) -> void:
	var r := sel_house
	var dest := Rect2i(r.position + off, r.size)
	if not in_map(dest.position) or not in_map(dest.end - Vector2i.ONE):
		ed.status.emit("The house would stick out of the map: move it a little less far.")
		return
	var block: Array = []
	for y in range(r.position.y, r.end.y):
		var row := ""
		for x in range(r.position.x, r.end.x):
			row += tiles[y][x]
		block.append(row)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if tiles[y][x] in HOUSE:
				_set_tile(Vector2i(x, y), ".")
	for j in block.size():
		for i in block[j].length():
			if block[j][i] in HOUSE:
				_set_tile(dest.position + Vector2i(i, j), block[j][i])
	var near := Rect2i(r.position, r.size + Vector2i(0, 2))
	var piece := house_piece(r)
	for e in map.entities:
		if e.get("type", "") != "sprite" and near.has_point(Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))) and e.get("type", "") in ["warp", "decor", "sign"]:
			ed.lift(e)
			e.x = int(e.x) + off.x
			e.y = int(e.y) + off.y
	if not piece.is_empty():
		# the baked cottage picture goes with it, so it still looks baked in its new spot
		piece.x = float(piece.x) + off.x * T
		piece.y = float(piece.y) + off.y * T
		piece.base_y = float(piece.base_y) + off.y * T
		var mv: Array = piece.get("moved", [0, 0])
		piece.moved = [int(mv[0]) + off.x, int(mv[1]) + off.y]
	for n in map.get("spawns", {}):
		var p: Array = map.spawns[n]
		if near.has_point(Vector2i(int(p[0]), int(p[1]))):
			map.spawns[n] = [int(p[0]) + off.x, int(p[1]) + off.y]
	sel_house = dest
	refresh()

## The baked picture piece of the cottage on these tiles ({} if it has none, e.g. a new one).
func house_piece(r: Rect2i) -> Dictionary:
	if not rendered():
		return {}
	var front := Vector2i(r.position.x + r.size.x / 2, r.end.y - 1)
	for e in map.get("entities", []):
		if DraftView.is_piece(e, ed.map_id) and str(e.image).get_file().begins_with("house") and not e.get("hidden", false):
			if DraftView.coverage(mod_id, e, float(e.x), float(e.y)).has(front):
				return e
	return {}

## The mouse on the map, in tiles (with the fraction).
func _mouse_tile() -> Vector2:
	return (get_local_mouse_position() - pan) / zoom / T

## Things that can sit anywhere (props, furniture, people). Doors, look spots and the like stay on tiles.
func _free_ok(e: Dictionary) -> bool:
	return e.get("type", "") in ["decor", "sign", "npc", "chest", "enemy"]

func _is_flat(e: Dictionary) -> bool:
	return e.get("flat", false) or Palette.info(str(e.get("art", ""))).get("flat", false)

## The entity under a tile (the one drawn on top wins).
func pick(t: Vector2i) -> int:
	var ents: Array = map.get("entities", [])
	var order := _entity_order()
	order.reverse()
	var p := Vector2(t) * T + Vector2(T, T) / 2.0
	# things lying flat on the floor (rugs, runners, hatches) come last, so what stands on them can be picked
	for flat in [false, true]:
		for o in order:
			var e: Dictionary = ents[o[1]]
			if e.get("type", "") in ["sprite", "warp", "trigger"] or not shown(e):
				continue
			if _is_flat(e) != flat:
				continue
			if entity_rect(e).has_point(p):
				return o[1]
	for i in ents.size():
		var e: Dictionary = ents[i]
		if e.get("type", "") in ["warp", "trigger"] and layers.markers and entity_rect(e).has_point(p):
			return i
	return -1
