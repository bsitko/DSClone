extends StaticBody2D
## Things in the world you can talk to, open, break, dig or read: npc, chest, crack, bush, dig, sign, decor.

const Art := preload("res://scripts/art.gd")
const DecorArt := preload("res://scripts/decor_art.gd")

var world
var e: Dictionary = {}
var kind := ""
var sprite: Sprite2D
var key := ""
var bob_t := 0.0
# strolling villagers ("wander": radius in tiles)
var home := Vector2.ZERO
var target := Vector2.ZERO
var wait_t := 0.0
var walk_t := 0.0
var face := 0

func setup(w, entity: Dictionary) -> void:
	world = w
	e = entity
	kind = entity.get("type", "decor")
	key = Game.map_id + ":" + str(entity.get("id", "%s_%s_%s" % [kind, entity.get("x", 0), entity.get("y", 0)]))

func is_done() -> bool:
	return Game.broken.has(key)

func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	sprite = Sprite2D.new()
	match kind:
		"npc":
			rect.size = Vector2(14, 8)
			sprite.hframes = 3
			sprite.vframes = 4
			if e.get("look", {}).has("sheet"):
				sprite.texture = Mods.texture(world.map.get("_mod", ""), e.look.sheet)
				if sprite.texture:
					sprite.hframes = int(sprite.texture.get_width() / 160)
				sprite.scale = Vector2(0.5, 0.5)
				sprite.offset = Vector2(0, -56)
			else:
				sprite.texture = Art.make_character(e.get("look", {}))
				sprite.offset = Vector2(0, -14)
			sprite.frame = int(e.get("face", 0)) * sprite.hframes
		"dig":
			sprite.texture = Art.make_prop("hole" if is_done() else "dig")
			sprite.offset = Vector2(0, -16)
			collision_layer = 0  # you can walk over it
		"crack", "bush":
			if is_done():
				queue_free()
				return
			rect.size = Vector2(32, 32)
			shape.position = Vector2(0, -16)
			var art_name: String = kind
			if kind == "crack" and e.get("style", "") == "cave":
				art_name = "crack_cave"
			sprite.texture = Art.make_prop(art_name)
			sprite.offset = Vector2(0, -16)
		"chest":
			rect.size = Vector2(22, 12)
			shape.position = Vector2(0, -8)
			sprite.texture = Art.make_prop("chest_open" if is_done() else "chest")
			sprite.offset = Vector2(0, -16)
		_:
			var art_name: String = e.get("art", kind)
			var tex = DecorArt.make(art_name, int(e.get("variant", 0)))
			if tex == null:
				tex = Art.make_prop(art_name)
			sprite.texture = tex
			var sz: Vector2 = tex.get_size()
			sprite.offset = Vector2(0, -sz.y / 2.0)
			rect.size = Vector2(sz.x * 0.75, 10)
			shape.position = Vector2(0, -5)
			if DecorArt.WALKABLE.has(art_name) or e.get("walk", false):
				collision_layer = 0
			if DecorArt.LIGHTS.has(art_name):
				var l := PointLight2D.new()
				l.texture = Art.radial_light(256)
				l.color = DecorArt.LIGHTS[art_name]
				l.energy = 0.9 if world.map.get("dark", false) else 0.0
				l.enabled = world.map.get("dark", false)
				l.texture_scale = 0.7 if art_name != "campfire" else 1.1
				l.position = Vector2(0, -sz.y * 0.7)
				l.name = "Light"
				add_child(l)
	shape.shape = rect
	add_child(shape)
	if e.get("baked", false) and world.backdrop:
		# drawn by the pre-rendered map; this node only collides and can be read
		sprite.visible = false
		add_child(sprite)
		add_to_group("interactable")
		return
	_add_shadow()
	add_child(sprite)
	add_to_group("interactable")

func _process(delta: float) -> void:
	bob_t += delta
	if has_node("Light") and get_node("Light").enabled:
		var l: PointLight2D = get_node("Light")
		l.energy = 0.85 + sin(bob_t * 9.0) * 0.06 + sin(bob_t * 23.0) * 0.04
	if kind == "npc":
		if not e.get("look", {}).has("sheet"):
			sprite.position.y = -0.5 if int(bob_t * 2) % 2 == 0 else 0.0
		if float(e.get("wander", 0)) > 0.0:
			_wander(delta)

func _wander(delta: float) -> void:
	if home == Vector2.ZERO:
		home = global_position
		target = home
		face = int(e.get("face", 0))
	var p = world.player
	var busy: bool = Game.in_dialogue or (p and p.global_position.distance_to(global_position) < 34.0)
	if busy or wait_t > 0.0:
		wait_t = max(0.0, wait_t - delta)
		sprite.frame = face * sprite.hframes
		return
	var to := target - global_position
	if to.length() < 2.0:
		wait_t = randf_range(2.0, 6.0)
		_pick_target()
		return
	var step := to.normalized() * 26.0 * delta
	global_position += step
	face = (2 if to.x < 0 else 3) if abs(to.x) > abs(to.y) else (1 if to.y < 0 else 0)
	walk_t += delta * 6.0
	sprite.frame = face * sprite.hframes + 1 + int(walk_t) % 2

func _pick_target() -> void:
	var r := float(e.get("wander", 0)) * 32.0
	for i in 8:
		var t := home + Vector2(randf_range(-r, r), randf_range(-r * 0.6, r * 0.6))
		var q := PhysicsShapeQueryParameters2D.new()
		var sh := RectangleShape2D.new()
		sh.size = Vector2(16, 10)
		q.shape = sh
		q.collision_mask = 1 | 2
		q.exclude = [get_rid()]
		# the whole way must be clear, not just the end
		q.transform = Transform2D(0.0, global_position)
		q.motion = t - global_position
		var res := get_world_2d().direct_space_state.cast_motion(q)
		if res.size() > 0 and res[0] >= 1.0:
			target = t
			return
	target = global_position

func interact() -> void:
	if e.get("save", false) and kind != "npc":
		if e.has("text"):
			Game.message.emit(e.text)
		Game.run_action({"do": "save", "prompt": e.get("save_prompt", Mods.start.get("save_prompt", "Save your progress"))})
		return
	match kind:
		"npc":
			var to_p: Vector2 = world.player.global_position - global_position
			var f := (2 if to_p.x < 0 else 3) if abs(to_p.x) > abs(to_p.y) else (1 if to_p.y < 0 else 0)
			sprite.frame = f * sprite.hframes
			if e.has("talk"):
				Game.start_dialogue(e.talk, e.get("name", ""))
		"sign":
			Game._run_script({"nodes": {"start": [{"t": "line", "who": "", "text": e.get("text", "...")}]}}, "")
		"chest":
			if is_done():
				Game.message.emit("Empty.")
				return
			_complete()
			Audio.play("chest")
			sprite.texture = Art.make_prop("chest_open")
		"dig":
			if is_done():
				return
			var tool: String = e.get("needs", "shovel")
			if not Game.inventory.has(tool):
				Game.message.emit(e.get("hint", "The earth here looks freshly turned..."))
				return
			_complete()
			Audio.play("dig")
			sprite.texture = Art.make_prop("hole")
		"crack":
			Game.message.emit(e.get("hint", "This wall looks cracked."))
		"bush":
			Game.message.emit(e.get("hint", "A thick, dry bramble. It looks like it would burn."))
		_:
			if e.has("text"):
				Game._run_script({"nodes": {"start": [{"t": "line", "who": "", "text": e.text}]}}, "")

## Melee swing.
func hit(_amount: int, _from: Vector2) -> void:
	if kind == "crack" and not is_done():
		Audio.play("break")
		_complete()
		world.puff(global_position + Vector2(0, -16))
		queue_free()
	elif kind == "bush" and e.get("cuttable", false) and not is_done():
		_complete()
		world.puff(global_position + Vector2(0, -16))
		queue_free()

func hit_by_spell(_amount: int, burns: bool, _from: Vector2) -> void:
	if kind == "bush" and burns and not is_done():
		Audio.play("burn")
		_complete()
		world.puff(global_position + Vector2(0, -16), Color("ff9a3c"))
		queue_free()

func _complete() -> void:
	Game.broken.append(key)
	if e.get("secret", false):
		Game.mark_secret(Game.map_id + ":" + str(e.get("id", "")))
	Game.run_actions(e.get("do", []))
	if e.has("event"):
		Game.fire(e.event)
	Game.stats_changed.emit()

const NO_SHADOW := ["dig", "crack", "flowers", "tall_grass", "mushrooms", "lily", "bones", "fern", "pebbles", "leaves", "puddle"]

func _add_shadow() -> void:
	var art_name: String = e.get("art", kind)
	if NO_SHADOW.has(kind) or NO_SHADOW.has(art_name) or sprite.texture == null:
		return
	var sh = preload("res://scripts/shadow.gd").new()
	var w: float = sprite.texture.get_size().x
	if kind == "npc":
		if e.get("look", {}).has("sheet"):
			return  # shadow is baked into the render
		w = 18.0
	elif kind == "bush":
		w = 30.0
	sh.radius = Vector2(max(4.0, w * 0.42), max(2.5, w * 0.13))
	if ["lantern", "torch", "banner", "sunflower", "mailbox"].has(art_name):
		sh.radius = Vector2(5, 2)
	add_child(sh)
