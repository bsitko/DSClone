extends Node2D
## Builds a map from story-pack data and runs it screen by screen.
## A map is a grid of screens, each 20 x 10 tiles. Walking off a screen slides to the next one.

const Art := preload("res://scripts/art.gd")
const Player := preload("res://scripts/player.gd")
const Enemy := preload("res://scripts/enemy.gd")
const Prop := preload("res://scripts/prop.gd")
const HUD := preload("res://scripts/hud.gd")
const DecorArt := preload("res://scripts/decor_art.gd")
const Ambient := preload("res://scripts/ambient.gd")
const Palette := preload("res://scripts/palette.gd")
const DraftView := preload("res://scripts/draft_view.gd")

## Default ground details scattered per tile type: [detail, weight].
const SCATTER := {
	".": [["tall_grass", 26], ["flowers", 16], ["flowers2", 12], ["flowers3", 8], ["clover", 16], ["pebbles", 5], ["mushrooms", 3]],
	"_": [["cave_pebbles", 50], ["puddle", 12], ["cave_crystal", 10]],
	"~": [["lily", 1]],
	"=": [["path_stones", 1]],
}

## Interior tiles have no plain art of their own: draw them as the nearest tile that does.
const DRAFT_TILE := {"X": "#", "o": "F", "s": "F"}

const T := 32
const SCREEN_W := 20
const SCREEN_H := 10
const SCREEN_PX := Vector2(SCREEN_W * T, SCREEN_H * T)

var main
var map: Dictionary = {}
var tiles: Array = []
var map_size := Vector2i.ZERO
var atlas: ImageTexture
var detail_atlas: ImageTexture
var ambient_life
var occupied := {}
var backdrop: Texture2D
var draft := false
var draft_plan := {}     # a changed map still shows its baked picture: what to cover and hide (draft_view.gd)
var ground: Node2D
var water_fx: Sprite2D      # moving water over the ground picture (see shaders/water.gdshader)
var water_clock := 0.0
var scenery: Array = []        # [{sprite, rect}] pre-rendered pieces you can walk behind
var see_through := ShaderMaterial.new()
var see_through_prop := ShaderMaterial.new()   # props (a well's roof, a stall): only a faint spot, so they still read as in front
var water_clock_manual := false   # tests step the water's clock themselves
var cast: Node2D
var entities: Node2D
var player
var cam: Camera2D
var ambient: CanvasModulate
var hud
var screen := Vector2i(-1, -1)
var sliding := false
var slide_tween: Tween
var triggers: Array = []   # [{rect, e, inside}]
var warps: Array = []
var flagged: Array = []    # [{e, node}] entities with an "if" condition, re-checked as the story moves

func _ready() -> void:
	# the art is rendered larger than it is shown; mipmaps keep it sharp instead of shimmering
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	atlas = Art.make_atlas()
	detail_atlas = DecorArt.make_detail_atlas()
	ambient = CanvasModulate.new()
	add_child(ambient)
	ground = Node2D.new()
	ground.draw.connect(_draw_ground)
	add_child(ground)
	water_fx = Sprite2D.new()
	water_fx.centered = false
	var wm := ShaderMaterial.new()
	wm.shader = preload("res://shaders/water.gdshader")
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	nt.noise = fn
	wm.set_shader_parameter("noise", nt)
	water_fx.material = wm
	water_fx.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(water_fx)
	cast = Node2D.new()
	cast.draw.connect(_draw_cast_shadows)
	add_child(cast)
	entities = Node2D.new()
	var hint := Node2D.new()
	hint.set_script(preload("res://scripts/hint.gd"))
	hint.world = self
	hint.name = "Hint"
	add_child(hint)
	entities.y_sort_enabled = true
	add_child(entities)
	ambient_life = Ambient.new()
	ambient_life.world = self
	add_child(ambient_life)
	cam = Camera2D.new()
	cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	add_child(cam)
	cam.make_current()
	hud = HUD.new()
	hud.world = self
	add_child(hud)
	Game.warp_requested.connect(func(m, s): load_map(m, s))
	Game.stats_changed.connect(_refresh_flagged)
	Game.cue.connect(_on_cue)
	Game.time_changed.connect(_on_time_changed)

func ui_blocking() -> bool:
	return hud.blocking()

func start(map_id: String, pos: Vector2) -> void:
	_build(map_id)
	_spawn_player(pos)

func load_map(map_id: String, spawn: String) -> void:
	_build(map_id)
	_spawn_player(Game._spawn_point(map_id, spawn))

func _spawn_player(pos: Vector2) -> void:
	if player == null:
		player = Player.new()
		player.world = self
		entities.add_child(player)
	player.global_position = pos
	player.wait_release = true
	player.light.enabled = map.get("dark", false)
	screen = Vector2i(-1, -1)
	_check_screen(true)

func _build(map_id: String) -> void:
	map = Mods.data.maps.get(map_id, {})
	if map.is_empty():
		push_error("Unknown map " + map_id)
		return
	Game.map_id = map_id
	if slide_tween and slide_tween.is_valid():
		slide_tween.kill()
	sliding = false
	if player:
		player.frozen = false
	tiles = map.tiles
	map_size = Vector2i(tiles[0].length(), tiles.size())
	ambient.color = _light_color()
	for c in entities.get_children():
		if c != player:
			c.queue_free()
	for c in get_children():
		if c is StaticBody2D:
			c.queue_free()
	triggers.clear()
	scenery.clear()
	warps.clear()
	flagged.clear()
	occupied.clear()
	routes.clear()
	waiting_for = null
	_nav = null
	for e in map.get("entities", []):
		if e.has("x"):
			occupied[Vector2i(int(e.x), int(e.y))] = true
	ambient_life.kind = map.get("life", "")
	# "draft": changed in the toolkit since its last render, so the old picture no longer matches.
	# The baked picture stays, with the changed spots covered by plain tiles (draft_view.gd); maps changed
	# before the Toolkit kept notes of what was baked are drawn with the plain tile art until baked again.
	draft = map.get("draft", false)
	backdrop = Mods.texture(map.get("_mod", ""), map.backdrop) if DraftView.usable(map) else null
	draft_plan = DraftView.plan(map, map_id, str(map.get("_mod", ""))) if backdrop else {}
	_build_solids()
	_setup_water()
	for e in map.get("entities", []):
		_spawn_entity(e)
	if backdrop == null:
		_spawn_tile_pieces()
	else:
		_spawn_tile_pieces(draft_plan.get("trees", []))
	ground.queue_redraw()
	cast.queue_redraw()
	Audio.music(str(map.get("music", "")))
	Audio.ambient(str(map.get("ambience", "")))
	_tint_actors()
	_set_lamps()
	Game.fire("enter_map:" + map_id)

## Plain-art maps (drafts from the toolkit, or never baked) still get real trees and boulders: the
## pre-rendered palette pieces, sorted with everything else so you walk behind them.
func _spawn_tile_pieces(only = null) -> void:
	for y in map_size.y:
		var row: String = tiles[y]
		for x in map_size.x:
			if only != null and not (only as Array).has(Vector2i(x, y)):
				continue
			var piece := Palette.tile_piece(row[x], x, y)
			if piece == "":
				continue
			var r := Palette.rect(piece, x, y)
			var sp := Sprite2D.new()
			sp.texture = Palette.texture(piece)
			sp.centered = false
			sp.scale = Vector2(0.5, 0.5)
			var base := (y + 0.75) * T
			sp.position = Vector2(0, r.position.y - base)
			var holder := Node2D.new()
			holder.position = Vector2(r.position.x, base)
			holder.add_child(sp)
			entities.add_child(holder)

## People and creatures are rendered in daylight; indoors ("actor_tint" on the map) they are dimmed
## and warmed to sit in the room's light. The baked room itself is left alone.
## A map baked at another time of day tints its people to match (they are rendered in plain daylight).
const LIGHT_ACTOR_TINT := {"morning": "eef2ff", "late_afternoon": "fff0dc", "dusk": "c4aab0"}

func _tint_actors() -> void:
	var tint := Color(map.get("actor_tint", LIGHT_ACTOR_TINT.get(str(map.get("light", "")), "ffffff")))
	if player:
		player.modulate = tint
	for c in entities.get_children():
		if c == player or not is_instance_valid(c):
			continue
		if c is CharacterBody2D or (c.get("kind") == "npc"):
			c.modulate = tint

func _build_solids() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	add_child(body)
	# a door with a warp on it is a way in, not a wall
	var doors := {}
	for e in map.get("entities", []):
		if e.get("type", "") == "warp":
			for dy in int(e.get("h", 1)):
				for dx in int(e.get("w", 1)):
					doors[Vector2i(int(e.x) + dx, int(e.y) + dy)] = true
	var solid := func(x: int, y: int) -> bool:
		return Art.SOLID.has(tiles[y][x]) and not doors.has(Vector2i(x, y))
	for y in map_size.y:
		var row: String = tiles[y]
		var x := 0
		while x < map_size.x:
			if solid.call(x, y):
				var start := x
				while x < map_size.x and solid.call(x, y):
					x += 1
				var shape := CollisionShape2D.new()
				var r := RectangleShape2D.new()
				r.size = Vector2((x - start) * T, T)
				shape.shape = r
				shape.position = Vector2((start + x) * T / 2.0, y * T + T / 2.0)
				body.add_child(shape)
			else:
				x += 1
	# map edges
	for edge in [Rect2(-T, -T, map_size.x * T + 2 * T, T), Rect2(-T, map_size.y * T, map_size.x * T + 2 * T, T),
			Rect2(-T, 0, T, map_size.y * T), Rect2(map_size.x * T, 0, T, map_size.y * T)]:
		var shape := CollisionShape2D.new()
		var r := RectangleShape2D.new()
		r.size = edge.size
		shape.shape = r
		shape.position = edge.get_center()
		body.add_child(shape)

## How much the map's backdrop picture is shrunk to fit 32 px tiles (0.5 for a 2x render).
## Moving water: baked maps bring a water picture from the render (exact shorelines, which way the
## current runs, where the falls are); drafts and old maps get one made from their water tiles.
func _setup_water() -> void:
	var tex: Texture2D = null
	if backdrop and map.has("water_fx"):
		tex = Mods.texture(map.get("_mod", ""), map.water_fx)
	if tex == null:
		tex = _tile_water_fx()
	water_fx.visible = tex != null
	if tex == null:
		return
	water_fx.texture = tex
	var px := Vector2(map_size) * T
	water_fx.scale = px / Vector2(tex.get_size())
	(water_fx.material as ShaderMaterial).set_shader_parameter("map_px", px)

const WATER_TILES := {"~": Vector2(0.0, 0.05), "-": Vector2(0.0, 0.6), ",": Vector2(0.0, 0.5), "v": Vector2(0.0, 1.0)}

func _tile_water_fx() -> Texture2D:
	var any := false
	for row in tiles:
		for ch in WATER_TILES:
			if (row as String).contains(ch):
				any = true
	if not any:
		return null
	var img := Image.create(map_size.x, map_size.y, false, Image.FORMAT_RGBA8)
	for y in map_size.y:
		var row: String = tiles[y]
		for x in map_size.x:
			var ch := row[x]
			if WATER_TILES.has(ch):
				var fl: Vector2 = WATER_TILES[ch]
				img.set_pixel(x, y, Color(1.0, 0.5 + fl.x * 0.5, 0.5 + fl.y * 0.5, 1.0 if ch == "v" else 0.0))
			else:
				img.set_pixel(x, y, Color(0, 0.5, 0.5, 0))
	return ImageTexture.create_from_image(img)

func art_scale() -> float:
	if backdrop == null or map_size.x <= 0:
		return 0.5
	return float(map_size.x * T) / float(backdrop.get_width())

func _draw_ground() -> void:
	var indoors := map.has("interior")
	if backdrop:
		# pre-rendered screens are 2x or 3x the game's 32 px tiles; stretch them over the map
		DraftView.draw_backdrop(ground, map, backdrop)
		# a map changed in the Toolkit since its bake: plain tiles over the spots that changed
		for t in draft_plan.get("patch", {}):
			if draft_plan.source.has(t):
				ground.draw_texture_rect_region(backdrop, Rect2(Vector2(t) * T, Vector2(T, T)), DraftView.source_rect(map, backdrop, draft_plan.source[t]))
				continue
			_ground_tile(t.x, t.y, indoors, draft_plan.ground_only.has(t), DraftView.PATCH_TINT_INSIDE if indoors else DraftView.PATCH_TINT)
		return
	for y in map_size.y:
		for x in map_size.x:
			_ground_tile(x, y, indoors)
	# scattered details: flowers, grass tufts, pebbles, lily pads...
	if indoors:
		return
	var custom: Dictionary = map.get("scatter", {})
	var density: Dictionary = map.get("scatter_density", {".": 0.45, "_": 0.3, "~": 0.12, "=": 0.12})
	for y in map_size.y:
		var row: String = tiles[y]
		for x in map_size.x:
			var ch := row[x]
			var table: Array = custom.get(ch, SCATTER.get(ch, []))
			if table.is_empty() or occupied.has(Vector2i(x, y)):
				continue
			var hsh := ((x * 92837111) ^ (y * 689287499) ^ 0x5bd1e995) & 0x7fffffff
			if float(hsh % 1000) / 1000.0 >= float(density.get(ch, 0.3)):
				continue
			var total := 0
			for t in table:
				total += int(t[1])
			var pick := (hsh / 1000) % total
			var dname: String = table[0][0]
			for t in table:
				pick -= int(t[1])
				if pick < 0:
					dname = t[0]
					break
			var di := DecorArt.DETAILS.find(dname)
			if di >= 0:
				ground.draw_texture_rect_region(detail_atlas, Rect2(x * T, y * T, T, T), Rect2(di * 32, 0, 32, 32))

func _ground_tile(x: int, y: int, indoors: bool, ground_only := false, tint := Color.WHITE) -> void:
	var ch: String = "." if ground_only else tiles[y][x]
	var k := Art.kind_index("F" if indoors and ch == "." else DRAFT_TILE.get(ch, ch))
	if Palette.tile_piece(ch, x, y) != "":
		k = Art.kind_index(".")
	var v := ((x * 73856093) ^ (y * 19349663)) & 0xffff
	var variant := 3 if v % 9 == 0 else v % 3
	ground.draw_texture_rect_region(atlas, Rect2(x * T, y * T, T, T), Rect2(variant * T, k * T, T, T), tint)

## Cast shadows from buildings, trees, fences and walls. Light comes from the upper left.
func _draw_cast_shadows() -> void:
	if backdrop:
		return  # shadows are already baked into the render
	var shade := Color(0.08, 0.05, 0.14, 0.26)
	var soft := Color(0.08, 0.05, 0.14, 0.12)
	var tall := ["h", "w", "d", "m", "#", "C", "O", "n"]   # (outcrops A are palette pieces with their own shadow)
	for y in map_size.y:
		var row: String = tiles[y]
		for x in map_size.x:
			var ch := row[x]
			var below: String = tiles[y + 1][x] if y + 1 < map_size.y else "#"
			var above: String = tiles[y - 1][x] if y > 0 else "#"
			var right: String = row[x + 1] if x + 1 < map_size.x else "#"
			var below_open := not Art.SOLID.has(below)
			var right_open := not Art.SOLID.has(right) and right != "r"
			var px := x * T
			var py := y * T
			if tall.has(ch) and below_open:
				cast.draw_rect(Rect2(px + 4, py + T, T, 10), shade)
				cast.draw_rect(Rect2(px + 6, py + T + 10, T, 6), soft)
			if (ch == "r" or tall.has(ch)) and right_open:
				var top := 8 if ch == "r" and above != "r" else 0
				cast.draw_rect(Rect2(px + T, py + top, 10, T - top), shade)
				cast.draw_rect(Rect2(px + T + 10, py + top + 4, 5, T - top), soft)
			if (ch == "T" or ch == "R") and Palette.tile_piece(ch, x, y) != "":
				pass   # a pre-rendered tree or rock, shadow included
			elif (ch == "T" or ch == "R") and below_open:
				_cast_oval(Vector2(px + 20, py + T + 1), Vector2(15, 6))
			elif ch == "T" and right_open:
				_cast_oval(Vector2(px + T + 4, py + 26), Vector2(9, 5))
			if ch in ["f", "j", "W", "Y"] and below_open:
				cast.draw_rect(Rect2(px + 3, py + 27, T, 4), soft)
			if ch == "~" and above != "~" and above != "#":
				cast.draw_rect(Rect2(px, py, T, 4), Color(0.05, 0.2, 0.3, 0.25))  # bank edge

func _cast_oval(c: Vector2, r: Vector2) -> void:
	for i in 3:
		var rr := r * (1.0 + i * 0.22)
		var pts := PackedVector2Array()
		for k in 20:
			var a := k * TAU / 20.0
			pts.append(c + Vector2(cos(a) * rr.x, sin(a) * rr.y))
		cast.draw_colored_polygon(pts, Color(0.08, 0.05, 0.14, 0.13 - i * 0.03))

func _tile_pos(e: Dictionary) -> Vector2:
	return Vector2((float(e.get("x", 0)) + 0.5) * T, (float(e.get("y", 0)) + 1.0) * T)

func _spawn_entity(e: Dictionary) -> Node:
	var kind: String = e.get("type", "")
	if e.has("if") and not kind in ["warp", "trigger"]:
		var f := {"e": e, "node": null, "c": _cond(e["if"])}
		flagged.append(f)
		if Game.check(f.c):
			f.node = _spawn_entity_now(e)
		return f.node
	return _spawn_entity_now(e)

func _spawn_entity_now(e: Dictionary) -> Node:
	var kind: String = e.get("type", "")
	match kind:
		"enemy":
			if e.has("id") and Game.broken.has(Game.map_id + ":" + str(e.id)):
				return
			var en := Enemy.new()
			en.setup(self, e.get("enemy", "rat"), e)
			en.position = _tile_pos(e) - Vector2(0, 8)
			entities.add_child(en)
			return en
		"sprite":
			if draft and backdrop == null and str(e.get("image", "")).begins_with("art/%s/" % Game.map_id):
				return null   # part of the out-of-date render
			if e.get("hidden", false):
				return null   # its props were moved in the toolkit and now draw on their own
			var idx: int = map.get("entities", []).find(e)
			if draft_plan.get("hide", {}).has(idx):
				return null   # a cottage changed in the toolkit: drawn from its tiles until the next bake
			var tex := Mods.texture(map.get("_mod", ""), e.image)
			if tex and draft_plan.get("clip", {}).has(idx):
				return _spawn_clipped(e, tex, draft_plan.clip[idx])
			if tex:
				var sp := Sprite2D.new()
				sp.texture = tex
				sp.centered = false
				sp.scale = Vector2.ONE * float(e.get("scale", 0.5))   # map3d writes 32 / its pixels per tile
				sp.position = Vector2(0, float(e.y) - float(e.base_y))
				var holder := Node2D.new()
				holder.position = Vector2(float(e.x), float(e.base_y))
				holder.add_child(sp)
				entities.add_child(holder)
				scenery.append({"sprite": sp, "base": float(e.base_y), "prop": str(e.image).get_file().begins_with("decor_"),
					"rect": Rect2(Vector2(float(e.x), float(e.y)), tex.get_size() * sp.scale)})
				return holder
		"warp", "trigger":
			var r := Rect2(float(e.get("x", 0)) * T, float(e.get("y", 0)) * T, float(e.get("w", 1)) * T, float(e.get("h", 1)) * T)
			(warps if kind == "warp" else triggers).append({"rect": r, "e": e, "inside": true})
		_:
			var p := Prop.new()
			p.setup(self, e)
			p.position = _tile_pos(e) - Vector2(0, 0 if kind in ["crack", "bush"] else 8)
			entities.add_child(p)
			return p
	return null

## A row of baked trees or a fence with some of it painted away in the toolkit: the rest, in strips.
func _spawn_clipped(e: Dictionary, tex: Texture2D, cuts: Array) -> Node:
	var sc := float(e.get("scale", 0.5))
	var holder := Node2D.new()
	holder.position = Vector2(float(e.x), float(e.base_y))
	for s in DraftView.keep_columns(float(e.x), tex.get_width() * sc, cuts):
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = false
		sp.region_enabled = true
		sp.region_rect = Rect2((s[0] - float(e.x)) / sc, 0, (s[1] - s[0]) / sc, tex.get_height())
		sp.scale = Vector2.ONE * sc
		sp.position = Vector2(s[0] - float(e.x), float(e.y) - float(e.base_y))
		holder.add_child(sp)
		scenery.append({"sprite": sp, "base": float(e.base_y), "prop": false,
			"rect": Rect2(Vector2(s[0], float(e.y)), Vector2(s[1] - s[0], tex.get_height() * sc))})
	entities.add_child(holder)
	return holder

## Entity conditions can be written as Quill text ("quest parcel active") or as JSON.
func _cond(c):
	if typeof(c) == TYPE_STRING:
		var q = preload("res://scripts/quill.gd").new()
		return q._cond(c, 0)
	return c

## Re-check which conditional characters and things should exist (after story changes), so a
## goat can come down off a roof or goblins can appear without reloading the map.
func _refresh_flagged() -> void:
	_nav = null   # people and things may have come or gone: find the way afresh
	for f in flagged:
		var ok := Game.check(f.c)
		var alive: bool = f.node != null and is_instance_valid(f.node) and not f.node.is_queued_for_deletion()
		if ok and not alive and not (f.e.get("type", "") == "enemy" and f.e.has("id") and Game.broken.has(Game.map_id + ":" + str(f.e.id))):
			f.node = _spawn_entity_now(f.e)
			if f.node and world_ready() and not Game.in_cutscene:
				puff(f.node.global_position + Vector2(0, -10))
		elif not ok and alive:
			f.node.queue_free()
			f.node = null

# ---------------------------------------------------------------- time of day
# The story pack's start section can list times of day, each tinting the light outdoors and indoors:
#   "times": {"afternoon": {"outdoor": "ffe6c4", "indoor": "fff0dc"}, "dusk": {..., "lamps": true}}
# Quill's `time dusk` switches to one; the light eases over a few seconds.

func _time_info() -> Dictionary:
	var t = Mods.start.get("times", {}).get(Game.time_of_day, {})
	return t if typeof(t) == TYPE_DICTIONARY else {}

func _light_color() -> Color:
	var base := Color(map.get("ambient", "ffffff"))
	var t := _time_info()
	var tint := Color(str(t.get("indoor" if map.has("interior") else "outdoor", "ffffff")))
	return base * tint

func _on_time_changed() -> void:
	if map.is_empty():
		return
	var tw := create_tween()
	tw.tween_property(ambient, "color", _light_color(), float(_time_info().get("ease", 4.0))).set_trans(Tween.TRANS_SINE)
	_set_lamps()

## Lanterns and hearths glow on dark maps, and outdoors once the time of day says "lamps" or the map
## was baked at dusk. Cottage windows light up then too (see _window_lights).
func _set_lamps() -> void:
	var on: bool = map.get("dark", false) or bool(_time_info().get("lamps", false)) or str(map.get("light", "")) == "dusk"
	for c in entities.get_children():
		if c.has_node("Light"):
			var l: PointLight2D = c.get_node("Light")
			l.enabled = on
			if on and l.energy <= 0.0:
				l.energy = 0.9
	_window_lights(on and not map.has("interior"))

## A warm glow behind every window ("w" tile) once the lamps are lit: someone's home, with the fire in.
func _window_lights(on: bool) -> void:
	var have := entities.get_node_or_null("WindowLights")
	if not on:
		if have:
			have.queue_free()
		return
	if have:
		return
	var holder := Node2D.new()
	holder.name = "WindowLights"
	holder.y_sort_enabled = true
	entities.add_child(holder)
	var tex := Art.radial_light(64)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for y in map_size.y:
		var row: String = tiles[y]
		for x in map_size.x:
			if row[x] != "w":
				continue
			# sorted just in front of the house's picture, drawn up on the wall where the glass is
			var n := Node2D.new()
			n.position = Vector2((x + 0.5) * T, (y + 0.95) * T)
			var g := Sprite2D.new()
			g.texture = tex
			g.material = add
			g.scale = Vector2(0.42, 0.36)
			g.position = Vector2(0, -0.98 * T)
			g.modulate = Color(1.0, 0.62, 0.28, 0.85)
			n.add_child(g)
			var l := PointLight2D.new()
			l.texture = tex
			l.texture_scale = 1.6
			l.color = Color("ffb060")
			l.energy = 0.55
			l.position = Vector2(0, -0.2 * T)
			n.add_child(l)
			holder.add_child(n)

# ---------------------------------------------------------------- cut scenes
# Quill's walk / face / wait / fade / cutscene steps arrive here. The script waits for cue_done().

func _on_cue(a: Dictionary) -> void:
	match str(a.get("do", "")):
		"walk":
			var who = actor(str(a.get("who", "")))
			var blocking: bool = a.get("wait", true)
			var fin := Game.cue_finisher()
			var goal = _cue_target(a, who)
			if who == null or goal == null:
				push_warning("Cut scene: can't walk '%s' to %s" % [a.get("who", ""), a.get("to", "%s,%s" % [a.get("x", "?"), a.get("y", "?")])])
				if blocking:
					fin.call_deferred()
				return
			_unbind(who)
			_walk_to(who, goal, float(a.get("speed", 50.0)), func():
				_arrived(who)
				if blocking:
					fin.call())
		"route":
			var who = actor(str(a.get("who", "")))
			if who == null:
				push_warning("Cut scene: nobody called '%s' to walk around" % a.get("who", ""))
				return
			_unbind(who)
			var loop: bool = a.get("loop", true)
			var blocking: bool = not loop and a.get("wait", true)
			routes[who.get_instance_id()] = {"who": who, "stops": a.get("stops", []), "i": 0, "speed": float(a.get("speed", 50.0)),
				"loop": loop, "blocking": blocking, "fin": Game.cue_finisher()}
			_bind(who, true)
			_route_next(who)
		"wander":
			var who = actor(str(a.get("who", "")))
			if who == null:
				push_warning("Cut scene: nobody called '%s' to wander" % a.get("who", ""))
				return
			_unbind(who)
			routes[who.get_instance_id()] = {"who": who, "wander": float(a.get("tiles", 2.0)) * T, "home": who.global_position,
				"speed": float(a.get("speed", 30.0))}
			_bind(who, true)
			_route_next(who)
		"halt":
			var who = actor(str(a.get("who", "")))
			if who != null:
				_unbind(who)
				who.script_stop()
				_arrived(who)
		"wait_for":
			var who = actor(str(a.get("who", "")))
			var r = routes.get(who.get_instance_id()) if who != null else null
			if who == null or not (who.is_walking() or (r != null and not r.get("loop", true))):
				Game.cue_done.call_deferred()
			else:
				waiting_for = who
		"face":
			var who = actor(str(a.get("who", "")))
			if who == null:
				return
			var d := str(a.get("dir", "down"))
			var dirs := {"down": 0, "up": 1, "left": 2, "right": 3}
			if dirs.has(d):
				who.script_face(dirs[d])
			else:
				var other = thing(d)
				if other is Node2D:
					_face_toward(who, other.global_position)
		"wait":
			get_tree().create_timer(max(0.05, float(a.get("seconds", 1.0)))).timeout.connect(Game.cue_finisher())
		"fade":
			hud.fade(bool(a.get("out", true)), float(a.get("seconds", 1.0)), Game.cue_finisher())
		"cutscene":
			hud.letterbox(true)
		"cutscene_end":
			hud.letterbox(false)
			# Wren is the player's again: whatever the scene had him doing, he stops
			if player != null:
				_unbind(player)
				player.script_stop()
				_arrived(player)

## A person (or creature) on this map by its id, or Wren ("wren", "player", "me").
func actor(id: String):
	if id in ["wren", "player", "me", "hero"]:
		return player
	for c in entities.get_children():
		if c.get("kind") == "npc" and str(c.e.get("id", "")) == id and not c.is_queued_for_deletion():
			return c
	return null

## Anything a scene can name on this map: a person, or a thing (a prop, a chest, a sign...) by its id,
## its event or its art, so `chamber_pot` finds the chamber pot. The nearest one to the camera wins.
func thing(name: String):
	var a = actor(name)
	if a != null:
		return a
	var best = null
	var best_d := INF
	var mid: Vector2 = cam.position + Vector2(320, 180) if cam else Vector2.ZERO
	for c in entities.get_children():
		var ce = c.get("e")
		if not (ce is Dictionary) or c.is_queued_for_deletion() or not (c is Node2D):
			continue
		if name in [str(ce.get("id", "")), str(ce.get("event", "")), str(ce.get("art", ""))]:
			var d: float = (c as Node2D).global_position.distance_to(mid)
			if d < best_d:
				best_d = d
				best = c
	return best

## An arrival spot (⚑ in the toolkit) of this map, as a point in the world, or null.
func spot(name: String):
	var spawns: Dictionary = map.get("spawns", {})
	if spawns.has(name):
		var p: Array = spawns[name]
		return Vector2((float(p[0]) + 0.5) * T, (float(p[1]) + 0.5) * T)
	return null

## Where a walk goes, as {"at": point, "look": a node to face on arrival (or null)}: tile x y, an arrival
## spot's name, or up to a person or a thing, on whichever free side of it is nearest.
func _cue_target(a: Dictionary, who = null):
	if a.has("x"):
		return {"at": Vector2((float(a.x) + 0.5) * T, (float(a.y) + 1.0) * T - 8.0), "look": null}
	return _target(str(a.get("to", "")), who)

func _target(to: String, who = null):
	var sp = spot(to)
	if sp != null:
		return {"at": sp, "look": null}
	var other = thing(to)
	if other != null and other != who:
		return {"at": _beside(other, who), "look": other}
	return null

## The spot to stand at to use something: the free side of it the walker can reach soonest.
func _beside(other: Node2D, who) -> Vector2:
	var r := _footprint(other)
	var from: Vector2 = who.global_position if who != null else r.get_center() + Vector2(0, 40)
	var cands: Array = []
	var person: bool = other == player or other.get("kind") == "npc"
	var gap := 18.0 if person else 9.0   # people keep a polite distance; a pot you lean right over
	var x := r.position.x + 6.0
	while x <= r.end.x - 6.0 + 0.1:
		cands.append([Vector2(x, r.end.y + gap + 4.0), 0.0])   # in front: the natural way to use a thing
		cands.append([Vector2(x, r.position.y - gap + 2.0), 48.0])
		x += 12.0
	if cands.is_empty():
		cands.append([Vector2(r.get_center().x, r.end.y + gap + 4.0), 0.0])
		cands.append([Vector2(r.get_center().x, r.position.y - gap + 2.0), 48.0])
	var y := r.position.y + 4.0
	while y <= r.end.y + 4.0:
		cands.append([Vector2(r.position.x - gap - 6.0, y), 0.0 if person else 30.0])   # face to face, side by side
		cands.append([Vector2(r.end.x + gap + 6.0, y), 0.0 if person else 30.0])
		y += 12.0
	var best: Vector2 = cands[0][0]
	var best_cost := INF
	for c in cands:
		var p: Vector2 = c[0]
		if not _free_at(p, who):
			continue
		var path := find_path(from, p)
		var cost: float = c[1]
		var prev := from
		for q in path:
			cost += prev.distance_to(q)
			prev = q
		if path.is_empty() or path[-1].distance_to(p) > 1.0:
			cost += 2000.0
		if cost < best_cost:
			best_cost = cost
			best = p
	return best

## The ground a thing stands on, from its collision shape (or a tile around its feet).
func _footprint(n: Node2D) -> Rect2:
	for c in n.get_children():
		if c is CollisionShape2D and c.shape is RectangleShape2D:
			var sz: Vector2 = (c.shape as RectangleShape2D).size
			var at: Vector2 = c.global_position
			return Rect2(at - sz / 2.0, sz)
	return Rect2(n.global_position - Vector2(8, 6), Vector2(16, 8))

func _face_toward(who, p: Vector2) -> void:
	var to_o: Vector2 = p - who.global_position
	if to_o.length() < 0.5:
		return
	who.script_face((2 if to_o.x < 0 else 3) if abs(to_o.x) > abs(to_o.y) else (1 if to_o.y < 0 else 0))

func _walk_to(who, goal: Dictionary, speed: float, done: Callable) -> void:
	var path := find_path(who.global_position, goal.at)
	var look = goal.look
	who.script_walk(path, speed, func():
		if look != null and is_instance_valid(look):
			_face_toward(who, _footprint(look).get_center())
		done.call())

# ---------------------------------------------------------------- people bound to a path
# `walk kit around well bench gate` loops kit through those stops, `wander kit 3` lets him stroll,
# `stop kit` ends either. The scene carries on meanwhile. Bindings last until the map changes.

var routes := {}        # walker's instance id -> {who, stops, i, speed} or {who, wander, home, speed}
var waiting_for = null  # `wait for kit`: the walker the script is waiting on

func _bind(who, on: bool) -> void:
	if "bound" in who:
		who.bound = on

func _unbind(who) -> void:
	routes.erase(who.get_instance_id())
	_bind(who, false)

func _route_next(who) -> void:
	if not is_instance_valid(who):
		return
	var r = routes.get(who.get_instance_id())
	if r == null:
		return
	if r.has("wander"):
		var goal = _wander_spot(r.home, r.wander, who)
		_walk_to(who, {"at": goal, "look": null}, r.speed, func():
			_arrived(who)
			get_tree().create_timer(randf_range(0.8, 2.6)).timeout.connect(func(): _route_next(who)))
		return
	if r.stops.is_empty() or (not r.get("loop", true) and r.i >= r.stops.size()):
		# `walk kit through a b c` is over: he stays at the last stop
		_unbind(who)
		_arrived(who)
		if r.get("blocking", false):
			r.fin.call()
		return
	var stop = r.stops[r.i % r.stops.size()]
	r.i += 1
	if stop is Dictionary and stop.has("wait"):
		# a pause on the way: stand still a moment before moving again
		who.script_stop()
		get_tree().create_timer(max(0.05, float(stop.wait))).timeout.connect(func(): _route_next(who))
		return
	var goal = _cue_target(stop, who) if stop is Dictionary else _target(str(stop), who)
	if goal == null:
		push_warning("Cut scene: '%s' isn't a spot, person or thing on this map" % str(stop))
		_unbind(who)
		return
	_walk_to(who, {"at": goal.at, "look": null}, r.speed, func():
		if r.get("loop", true):
			_arrived(who)   # `wait for` someone walking a loop waits for their next stop
		get_tree().create_timer(0.05).timeout.connect(func(): _route_next(who)))

func _wander_spot(home: Vector2, radius: float, who) -> Vector2:
	for i in 12:
		var p := home + Vector2(randf_range(-radius, radius), randf_range(-radius * 0.6, radius * 0.6))
		p.x = clamp(p.x, 8.0, map_size.x * T - 8.0)
		p.y = clamp(p.y, 8.0, map_size.y * T - 4.0)
		if _free_at(p, who) and p.distance_to(who.global_position) > 20.0:
			return p
	return home

## Someone finished a stretch of walking: let a script waiting on them carry on.
func _arrived(who) -> void:
	if waiting_for != null and waiting_for == who:
		waiting_for = null
		Game.cue_done()

# ---------------------------------------------------------------- finding the way
# Scripted walks go round furniture and walls: a grid of half tiles over the map, each free if a
# person's feet fit there, searched with A*, then straightened so people don't walk in zig-zags.

const CELL := 16
var _nav: AStarGrid2D
var _nav_excl: Array = []

func _people_rids() -> Array:
	var out: Array = []
	if player:
		out.append(player.get_rid())
	for c in entities.get_children():
		if c is CollisionObject2D and c.get("kind") == "npc":
			out.append(c.get_rid())
	return out

func _feet_query() -> PhysicsShapeQueryParameters2D:
	var q := PhysicsShapeQueryParameters2D.new()
	var sh := RectangleShape2D.new()
	sh.size = Vector2(12, 6)
	q.shape = sh
	q.collision_mask = 1
	q.exclude = _nav_excl
	return q

func _free_at(p: Vector2, _who = null) -> bool:
	if p.x < 4 or p.y < 4 or p.x > map_size.x * T - 4 or p.y > map_size.y * T - 2:
		return false
	var q := _feet_query()
	_nav_excl = _people_rids()
	q.exclude = _nav_excl
	q.transform = Transform2D(0.0, p + Vector2(0, -3))
	return get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()

func _nav_grid() -> AStarGrid2D:
	if _nav != null:
		return _nav
	_nav_excl = _people_rids()
	_nav = AStarGrid2D.new()
	_nav.region = Rect2i(0, 0, map_size.x * T / CELL, map_size.y * T / CELL)
	_nav.cell_size = Vector2(CELL, CELL)
	_nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_nav.update()
	var space := get_world_2d().direct_space_state
	var q := _feet_query()
	for y in _nav.region.size.y:
		for x in _nav.region.size.x:
			q.transform = Transform2D(0.0, Vector2((x + 0.5) * CELL, (y + 0.5) * CELL + 2.0))
			if not space.intersect_shape(q, 1).is_empty():
				_nav.set_point_solid(Vector2i(x, y))
	return _nav

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / CELL), 0, map_size.x * T / CELL - 1), clampi(int(p.y / CELL), 0, map_size.y * T / CELL - 1))

## The nearest cell people can stand in.
func _open_cell(c: Vector2i) -> Vector2i:
	var g := _nav_grid()
	if not g.is_point_solid(c):
		return c
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if g.is_in_boundsv(n) and not g.is_point_solid(n):
					return n
	return c

## The way from one point to another as a list of points to walk through, ending at `to`. If there is
## no way at all, straight there (the old behavior: scenes never get stuck).
func find_path(from: Vector2, to: Vector2) -> Array:
	if map_size.x <= 0:
		return [to]
	var g := _nav_grid()
	var a := _open_cell(_cell(from))
	var b := _open_cell(_cell(to))
	var ids := g.get_id_path(a, b)
	if ids.is_empty():
		return [to]
	var pts: Array = []
	for id in ids:
		pts.append(Vector2((id.x + 0.5) * CELL, (id.y + 0.5) * CELL))
	pts[-1] = to
	# straighten: from each point, head for the furthest point still in plain sight
	var out: Array = []
	var cur := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not _clear_line(cur, pts[j]):
			j -= 1
		out.append(pts[j])
		cur = pts[j]
		i = j + 1
	return out

func _clear_line(a: Vector2, b: Vector2) -> bool:
	var g := _nav_grid()
	var n := int(ceil(a.distance_to(b) / 6.0))
	for k in range(1, n + 1):
		var p := a.lerp(b, float(k) / float(n))
		for off in [Vector2(-5, 0), Vector2(5, 0)]:
			var c := _cell(p + off)
			if g.is_point_solid(c) and c != _cell(a) and c != _cell(b):
				return false
	return true

## Speech bubbles can hang over a spot or a thing instead of a person (`Marla [at hatch]: Wren!`):
## a person or thing by name, or a marker on an arrival spot.
var _mark: Node2D
func anchor_node(name: String):
	var sp = spot(name)
	if sp == null:
		return thing(name)
	if _mark == null:
		_mark = Node2D.new()
		_mark.name = "BubbleMark"
		add_child(_mark)
	_mark.global_position = sp
	return _mark

func world_ready() -> bool:
	return player != null and not sliding

func _process(delta: float) -> void:
	_see_through()
	if water_fx.visible and not water_clock_manual:
		water_clock += delta
		(water_fx.material as ShaderMaterial).set_shader_parameter("now", water_clock)

func _physics_process(_delta: float) -> void:
	if player == null or map.is_empty():
		return
	_check_screen(false)
	var p: Vector2 = player.global_position
	_wade(p, _delta)
	for w in warps:
		if w.rect.has_point(p):
			if w.e.has("if") and not Game.check(_cond(w.e["if"])):
				if not w.inside and w.e.has("blocked"):
					Game.message.emit(w.e.blocked)
				w.inside = true
				continue
			if not w.inside and not sliding:
				w.inside = true
				call_deferred("load_map", w.e.to, w.e.get("spawn", "start"))
				return
		else:
			w.inside = false
	for t in triggers:
		var inside: bool = t.rect.has_point(p)
		if inside and not t.inside:
			var e: Dictionary = t.e
			var once_key := Game.map_id + ":" + str(e.get("id", ""))
			if not (e.get("once", false) and Game.broken.has(once_key)) and Game.check(_cond(e.get("if"))):
				if e.get("once", false):
					Game.broken.append(once_key)
				Game.run_actions(e.get("do", []))
				if e.has("event"):
					Game.fire(e.event)
		t.inside = inside

## Trees, roofs and walls in front of the player get a soft see-through spot round him.
func _see_through() -> void:
	if see_through.shader == null:
		see_through.shader = preload("res://shaders/see_through.gdshader")
	if player == null or not is_instance_valid(player):
		return
	var mid: Vector2 = player.global_position - Vector2(0, 16)
	see_through.set_shader_parameter("hole", mid)
	if see_through_prop.shader == null:
		see_through_prop.shader = see_through.shader
		see_through_prop.set_shader_parameter("min_alpha", 0.7)
	see_through_prop.set_shader_parameter("hole", mid)
	for s in scenery:
		var sp: Sprite2D = s.sprite
		if not is_instance_valid(sp):
			continue
		var front: bool = s.base > player.global_position.y and (s.rect as Rect2).grow(-4).has_point(mid)
		var prop: bool = s.get("prop", false)
		sp.material = (see_through_prop if prop else see_through) if front else null

## Wading through a ford: rings spread round your legs and the water splashes as you go.
var _wade_t := 0.0
var _wade_last := Vector2.ZERO
func _wade(p: Vector2, delta: float) -> void:
	var tx := int(p.x / T)
	var ty := int((p.y - 2.0) / T)
	if ty < 0 or ty >= map_size.y or tx < 0 or tx >= map_size.x or tiles[ty][tx] != ",":
		_wade_t = 0.0
		_wade_last = p
		return
	_wade_t -= delta
	if _wade_t <= 0.0:
		var moving := p.distance_to(_wade_last) > 1.0
		_wade_t = 0.42 if moving else 1.6
		_wade_last = p
		var fx := Node2D.new()
		fx.set_script(preload("res://scripts/fx.gd"))
		fx.kind = "ripple"
		fx.position = p + Vector2(0, -1)
		entities.add_child(fx)
		if moving:
			Audio.play("splash", -6.0, 0.15)

func screen_of(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / SCREEN_PX.x), floori(pos.y / SCREEN_PX.y))

func on_current_screen(pos: Vector2) -> bool:
	return screen_of(pos) == screen and not sliding

func screen_name(s: Vector2i) -> String:
	return map.get("screens", {}).get("%d,%d" % [s.x, s.y], "%s_%d_%d" % [Game.map_id, s.x, s.y])

func _check_screen(instant: bool) -> void:
	var s := screen_of(player.global_position)
	if s == screen or sliding:
		return
	var target := Vector2(s) * SCREEN_PX
	var first := screen == Vector2i(-1, -1)
	screen = s
	if instant or first:
		cam.position = target
		_entered_screen()
		return
	sliding = true
	player.frozen = true
	var nudge: Vector2 = player.dir_vec() * 10.0
	var tw := create_tween()
	slide_tween = tw
	tw.tween_property(cam, "position", target, 0.28).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(player, "global_position", player.global_position + nudge, 0.28)
	tw.tween_callback(func():
		sliding = false
		player.frozen = false   # held move keys carry Wren straight on into the new screen
		_entered_screen())

func _entered_screen() -> void:
	var n := screen_name(screen)
	hud.set_location(map.get("name", ""), n)
	Game.fire("enter:" + n)

# ---------------------------------------------------------------- combat helpers

func swing(_src, at: Vector2, damage: int) -> void:
	var arc := Node2D.new()
	arc.position = at
	arc.set_script(preload("res://scripts/fx.gd"))
	arc.kind = "swing"
	entities.add_child(arc)
	Audio.play("swing")
	for c in entities.get_children():
		if c == player or not c.has_method("hit"):
			continue
		var cp: Vector2 = c.global_position + Vector2(0, -8)
		if cp.distance_to(at) < 24.0:
			c.hit(damage, player.global_position)

func interact(at: Vector2) -> void:
	var best = interact_target(at)
	if best != null:
		best.interact()

## What pressing E at this spot would use (also where the hint glint goes).
func interact_target(at: Vector2):
	var best = null
	var best_d := 26.0
	for c in get_tree().get_nodes_in_group("interactable"):
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			continue
		var d: float = (c.global_position + Vector2(0, -8)).distance_to(at)
		if d < best_d:
			best_d = d
			best = c
	if best == null and player:
		# talk across a counter: a person a tile further on, behind the bar
		var far: Vector2 = at + player.dir_vec() * 40.0
		best_d = 24.0
		for c in get_tree().get_nodes_in_group("interactable"):
			if not is_instance_valid(c) or c.get("kind") != "npc":
				continue
			var d2: float = (c.global_position + Vector2(0, -8)).distance_to(far)
			if d2 < best_d:
				best_d = d2
				best = c
	return best

func float_text(pos: Vector2, text: String, col: Color) -> void:
	var fx := Node2D.new()
	fx.set_script(preload("res://scripts/fx.gd"))
	fx.kind = "text"
	fx.text = text
	fx.color = col
	fx.position = pos
	entities.add_child(fx)

func puff(pos: Vector2, col := Color("e8e0d0")) -> void:
	var fx := Node2D.new()
	fx.set_script(preload("res://scripts/fx.gd"))
	fx.kind = "puff"
	fx.color = col
	fx.position = pos
	entities.add_child(fx)

func player_died() -> void:
	Audio.play("death")
	Audio.music("")
	hud.show_death()
