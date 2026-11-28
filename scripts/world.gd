extends Node2D
## Builds a map from story-pack data and runs it screen by screen.
## A map is a grid of screens, each 20 x 10 tiles. Walking off a screen slides to the next one.

const Art := preload("res://scripts/art.gd")
const Player := preload("res://scripts/player.gd")
const Enemy := preload("res://scripts/enemy.gd")
const Prop := preload("res://scripts/prop.gd")
const HUD := preload("res://scripts/hud.gd")

const T := 32
const SCREEN_W := 20
const SCREEN_H := 10
const SCREEN_PX := Vector2(SCREEN_W * T, SCREEN_H * T)

var main
var map: Dictionary = {}
var tiles: Array = []
var map_size := Vector2i.ZERO
var atlas: ImageTexture
var ground: Node2D
var entities: Node2D
var player
var cam: Camera2D
var ambient: CanvasModulate
var hud
var screen := Vector2i(-1, -1)
var sliding := false
var triggers: Array = []   # [{rect, e, inside}]
var warps: Array = []

func _ready() -> void:
	atlas = Art.make_atlas()
	ambient = CanvasModulate.new()
	add_child(ambient)
	ground = Node2D.new()
	ground.draw.connect(_draw_ground)
	add_child(ground)
	entities = Node2D.new()
	entities.y_sort_enabled = true
	add_child(entities)
	cam = Camera2D.new()
	cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	add_child(cam)
	cam.make_current()
	hud = HUD.new()
	hud.world = self
	add_child(hud)
	Game.warp_requested.connect(func(m, s): load_map(m, s))
	Game.stats_changed.connect(_refresh_flagged)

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
	player.light.enabled = map.get("dark", false)
	screen = Vector2i(-1, -1)
	_check_screen(true)

func _build(map_id: String) -> void:
	map = Mods.data.maps.get(map_id, {})
	if map.is_empty():
		push_error("Unknown map " + map_id)
		return
	Game.map_id = map_id
	tiles = map.tiles
	map_size = Vector2i(tiles[0].length(), tiles.size())
	ambient.color = Color(map.get("ambient", "ffffff"))
	for c in entities.get_children():
		if c != player:
			c.queue_free()
	for c in get_children():
		if c is StaticBody2D:
			c.queue_free()
	triggers.clear()
	warps.clear()
	_build_solids()
	for e in map.get("entities", []):
		_spawn_entity(e)
	ground.queue_redraw()
	Game.fire("enter_map:" + map_id)

func _build_solids() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	add_child(body)
	for y in map_size.y:
		var row: String = tiles[y]
		var x := 0
		while x < map_size.x:
			if Art.SOLID.has(row[x]):
				var start := x
				while x < map_size.x and Art.SOLID.has(row[x]):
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

func _draw_ground() -> void:
	for y in map_size.y:
		var row: String = tiles[y]
		for x in map_size.x:
			var ch := row[x]
			var k := Art.kind_index(ch)
			var v := ((x * 73856093) ^ (y * 19349663)) & 0xffff
			var variant := 3 if v % 9 == 0 else v % 3
			ground.draw_texture_rect_region(atlas, Rect2(x * T, y * T, T, T), Rect2(variant * T, k * T, T, T))

func _tile_pos(e: Dictionary) -> Vector2:
	return Vector2((float(e.get("x", 0)) + 0.5) * T, (float(e.get("y", 0)) + 1.0) * T)

func _spawn_entity(e: Dictionary) -> void:
	if e.has("if") and not Game.check(_cond(e["if"])):
		return
	var kind: String = e.get("type", "")
	match kind:
		"enemy":
			if e.has("id") and Game.broken.has(Game.map_id + ":" + str(e.id)):
				return
			var en := Enemy.new()
			en.setup(self, e.get("enemy", "rat"), e)
			en.position = _tile_pos(e) - Vector2(0, 8)
			entities.add_child(en)
		"warp", "trigger":
			var r := Rect2(float(e.get("x", 0)) * T, float(e.get("y", 0)) * T, float(e.get("w", 1)) * T, float(e.get("h", 1)) * T)
			(warps if kind == "warp" else triggers).append({"rect": r, "e": e, "inside": true})
		_:
			var p := Prop.new()
			p.setup(self, e)
			p.position = _tile_pos(e) - Vector2(0, 0 if kind in ["crack", "bush"] else 8)
			entities.add_child(p)

## Entity conditions can be written as Quill text ("quest parcel active") or as JSON.
func _cond(c):
	if typeof(c) == TYPE_STRING:
		var q = preload("res://scripts/quill.gd").new()
		return q._cond(c, 0)
	return c

## Re-check which conditional NPCs should exist (after story changes).
func _refresh_flagged() -> void:
	pass

func _physics_process(_delta: float) -> void:
	if player == null or map.is_empty():
		return
	_check_screen(false)
	var p: Vector2 = player.global_position
	for w in warps:
		if w.rect.has_point(p):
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
	tw.tween_property(cam, "position", target, 0.28).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(player, "global_position", player.global_position + nudge, 0.28)
	tw.tween_callback(func():
		sliding = false
		player.frozen = false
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
	for c in entities.get_children():
		if c == player or not c.has_method("hit"):
			continue
		var cp: Vector2 = c.global_position + Vector2(0, -8)
		if cp.distance_to(at) < 24.0:
			c.hit(damage, player.global_position)

func interact(at: Vector2) -> void:
	var best = null
	var best_d := 26.0
	for c in get_tree().get_nodes_in_group("interactable"):
		if not is_instance_valid(c) or c.is_queued_for_deletion():
			continue
		var d: float = (c.global_position + Vector2(0, -8)).distance_to(at)
		if d < best_d:
			best_d = d
			best = c
	if best != null:
		best.interact()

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
	hud.show_death()
