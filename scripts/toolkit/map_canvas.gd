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

func _set_tile(t: Vector2i, ch: String) -> bool:
	if not in_map(t):
		return false
	var row: String = tiles[t.y]
	if row[t.x] == ch:
		return false
	row[t.x] = ch
	tiles[t.y] = row
	# Claude/Grok note: immediately cover the old baked art so painted ground shows as plain tiles right away
	if map.has("backdrop") and not map.get("draft", false):
		if not map.has("patch"):
			map.patch = []
		if not t in map.patch:
			map.patch.append(t)
	return true

# rest of file is unchanged from original except this _set_tile
