extends StaticBody2D
## Things in the world you can talk to, open, break, dig or read: npc, chest, crack, bush, dig, sign, decor.

const Art := preload("res://scripts/art.gd")
const Palette := preload("res://scripts/palette.gd")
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
# runaway animals ("flee": [[x, y], ...] in tiles): bolt to the next spot whenever you get close
var flee_i := 0
var fleeing := false
# cut scenes: walk somewhere on the story's say-so, then tell the script
var script_to = null
var script_path: Array = []   # further points to walk through after script_to
var script_speed := 50.0
var script_cb: Callable
var bound := false            # a scene has them walking a path or wandering: their own strolling waits

## Columns in a rendered sheet: stand, walk frames, then cast and swing for people.
## 9 = people (6-step walk), 7 = animals (6-step trot), 3-5 = older 2-step sheets.
static func walk_count(hframes: int) -> int:
	if hframes >= 9:
		return hframes - 3
	if hframes == 7:
		return 6
	return 2

func setup(w, entity: Dictionary) -> void:
	world = w
	e = entity
	kind = entity.get("type", "decor")
	key = Game.map_id + ":" + str(entity.get("id", "%s_%s_%s" % [kind, entity.get("x", 0), entity.get("y", 0)]))

## Round, deep things whose rendered base is much bigger than a thin strip at the front: Wren must not
## walk onto the well's stones (he'd be drawn over its roof). Size in pixels, centred on the thing's spot.
## A map entity can set its own: "footprint": [w, h].
const FOOTPRINTS := {"well": Vector2(56, 38)}

func _footprint(art_name: String, rect: RectangleShape2D, shape: CollisionShape2D) -> void:
	var fp = e.get("footprint", null)
	if fp is Array and fp.size() == 2:
		rect.size = Vector2(float(fp[0]), float(fp[1]))
		shape.position = Vector2.ZERO
	elif FOOTPRINTS.has(art_name):
		rect.size = FOOTPRINTS[art_name]
		shape.position = Vector2.ZERO

func is_done() -> bool:
	return Game.broken.has(key)

func _ready() -> void:
	if e.has("z"):
		z_index = int(e.z)   # e.g. a goat up on a roof, drawn over the house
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
				var sheet := Mods.texture(world.map.get("_mod", ""), e.look.sheet)
				if sheet:
					Mods.apply_sheet(sprite, sheet)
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
			if Palette.has(str(e.get("art", ""))):
				# a pre-rendered piece, e.g. a boulder rolled in front of a cave: break it to get in
				art_name = str(e.art)
				sprite.texture = Palette.texture(art_name)
				sprite.centered = false
				sprite.scale = Vector2(0.5, 0.5)
				var r := Palette.rect(art_name, float(e.get("x", 0)), float(e.get("y", 0)))
				sprite.position = r.position - Vector2((float(e.get("x", 0)) + 0.5) * 32.0, (float(e.get("y", 0)) + 1.0) * 32.0 - 8.0)
			else:
				sprite.texture = Art.make_prop(art_name)
				sprite.offset = Vector2(0, -16)
		"chest":
			rect.size = Vector2(22, 12)
			shape.position = Vector2(0, -8)
			sprite.texture = Art.make_prop("chest_open" if is_done() else "chest")
			sprite.offset = Vector2(0, -16)
		_ when e.get("art", "") == "none":
			# an invisible spot you can look at or use (a pond's edge, a hay pile in the backdrop)
			rect.size = Vector2(float(e.get("w", 1)) * 28.0, float(e.get("h", 1)) * 20.0)
			shape.position = Vector2(0, -6)
			collision_layer = 0 if e.get("walk", true) else 1
		_ when Palette.has(str(e.get("art", kind))) and not (e.get("baked", false) and world.backdrop):
			# the pre-rendered piece from the toolkit palette (a changed map that isn't baked yet)
			var art_name: String = e.get("art", kind)
			var m := Palette.info(art_name)
			var tex := Palette.texture(art_name)
			sprite.texture = tex
			sprite.centered = false
			sprite.scale = Vector2(0.5, 0.5)
			var r := Palette.rect(art_name, float(e.get("x", 0)), float(e.get("y", 0)))
			sprite.position = r.position - Vector2((float(e.get("x", 0)) + 0.5) * 32.0, (float(e.get("y", 0)) + 1.0) * 32.0 - 8.0)
			var fw := float(e.get("w", m.get("w", 1)))
			rect.size = Vector2(fw * 32.0 - 6.0, 10)
			shape.position = Vector2((fw - 1.0) * 16.0, -5)
			_footprint(art_name, rect, shape)
			if DecorArt.WALKABLE.has(art_name) or e.get("walk", false):
				collision_layer = 0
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
			_footprint(art_name, rect, shape)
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
			if DecorArt.SMOKE.has(art_name):
				add_child(_smoke())
	if kind == "decor" and int(e.get("h", 1)) > 1 and collision_layer != 0 and not DecorArt.WALKABLE.has(str(e.get("art", ""))) and not str(e.get("art", "")) in ["stairs", "trapdoor", "hatch"]:
		# a big piece (a fountain, a bed): solid over its whole footprint, not just its front edge
		var fw := float(e.get("w", 1))
		var fh := float(e.get("h", 1))
		rect.size = Vector2(fw * 32.0 - 6.0, fh * 32.0 - 12.0)
		shape.position = Vector2((fw - 1.0) * 16.0, -24.0 + fh * 16.0 - 2.0)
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

## Soft grey smoke curling up off a forge's coals and drifting away east on the breeze.
func _smoke() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "Smoke"
	p.position = Vector2(0, -22)
	p.amount = 18
	p.lifetime = 3.2
	p.preprocess = 3.0
	p.texture = Art.radial_light(32)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 4.0
	p.direction = Vector2(0.25, -1)
	p.spread = 12.0
	p.gravity = Vector2(5, -6)
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 14.0
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(0.55, 0.52, 0.5, 0.0))
	fade.set_color(1, Color(0.7, 0.68, 0.66, 0.0))
	fade.add_point(0.15, Color(0.5, 0.48, 0.46, 0.45))
	fade.add_point(0.6, Color(0.62, 0.6, 0.58, 0.22))
	p.color_ramp = fade
	p.z_index = 2
	return p

func _process(delta: float) -> void:
	bob_t += delta
	if has_node("Light") and get_node("Light").enabled:
		var l: PointLight2D = get_node("Light")
		l.energy = 0.85 + sin(bob_t * 9.0) * 0.06 + sin(bob_t * 23.0) * 0.04
	if kind == "npc":
		if not e.get("look", {}).has("sheet"):
			sprite.position.y = -0.5 if int(bob_t * 2) % 2 == 0 else 0.0
		if script_to != null:
			_script_step(delta)
		elif bound:
			sprite.frame = face * sprite.hframes
		elif e.has("flee"):
			_flee(delta)
		elif float(e.get("wander", 0)) > 0.0:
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
	var wn: int = walk_count(sprite.hframes)
	walk_t += delta * (9.0 if wn > 2 else 6.0)
	sprite.frame = face * sprite.hframes + 1 + int(walk_t) % wn

## Walk on a scene's say-so: to a point, or through a list of points (see world.find_path).
func script_walk(to, speed: float, cb: Callable) -> void:
	script_path = to.duplicate() if to is Array else [to]
	script_to = script_path.pop_front() if not script_path.is_empty() else null
	script_speed = speed
	script_cb = cb
	if script_to == null and cb.is_valid():
		cb.call()

func script_stop() -> void:
	script_to = null
	script_path = []
	script_cb = Callable()
	if sprite:
		sprite.frame = face * sprite.hframes

func is_walking() -> bool:
	return script_to != null

func script_face(f: int) -> void:
	face = f
	sprite.frame = f * sprite.hframes

func _script_step(delta: float) -> void:
	if bound and Game.in_dialogue and not Game.in_cutscene:
		sprite.frame = face * sprite.hframes   # someone's talking to them: wait
		return
	var to: Vector2 = script_to - global_position
	if to.length() < 2.0 and not script_path.is_empty():
		global_position = script_to
		script_to = script_path.pop_front()
		return
	if to.length() < 2.0:
		global_position = script_to
		script_to = null
		home = global_position   # strollers stroll from where the scene left them
		target = home
		wait_t = 2.0
		sprite.frame = face * sprite.hframes
		var cb := script_cb
		script_cb = Callable()
		if cb.is_valid():
			cb.call()
		return
	global_position += to.normalized() * min(to.length(), script_speed * delta)
	face = (2 if to.x < 0 else 3) if abs(to.x) > abs(to.y) else (1 if to.y < 0 else 0)
	var wn: int = walk_count(sprite.hframes)
	walk_t += delta * (script_speed / 50.0) * (9.0 if wn > 2 else 6.0)
	sprite.frame = face * sprite.hframes + 1 + int(walk_t) % wn

func _flee_counter() -> String:
	return str(e.get("flee_counter", str(e.get("id", "critter")) + "_run"))

func _flee_spot(i: int) -> Vector2:
	if i == 0:
		return home
	var t: Array = e.flee[i - 1]
	return Vector2((float(t[0]) + 0.5) * 32.0, (float(t[1]) + 1.0) * 32.0 - 8.0)

func _flee(delta: float) -> void:
	if home == Vector2.ZERO:
		home = global_position
		flee_i = min(int(Game.counters.get(_flee_counter(), 0)), e.flee.size())
		global_position = _flee_spot(flee_i)
		target = global_position
	var p = world.player
	if not fleeing:
		if p and flee_i < e.flee.size() and not Game.in_dialogue and p.global_position.distance_to(global_position) < float(e.get("flee_range", 44)):
			flee_i += 1
			Game.counters[_flee_counter()] = flee_i
			target = _flee_spot(flee_i)
			fleeing = true
			Audio.play(str(e.get("flee_sound", "")))
		else:
			# idle: face the player when close, otherwise snuffle about
			if p and p.global_position.distance_to(global_position) < 90.0:
				var to_p: Vector2 = p.global_position - global_position
				face = (2 if to_p.x < 0 else 3) if abs(to_p.x) > abs(to_p.y) else (1 if to_p.y < 0 else 0)
			sprite.frame = face * sprite.hframes
			return
	var to := target - global_position
	if to.length() < 3.0:
		global_position = target
		fleeing = false
		if e.has("flee_event"):
			Game.fire("%s_%d" % [e.flee_event, flee_i])
		return
	global_position += to.normalized() * min(to.length(), float(e.get("flee_speed", 120)) * delta)
	face = (2 if to.x < 0 else 3) if abs(to.x) > abs(to.y) else (1 if to.y < 0 else 0)
	walk_t += delta * 14.0
	sprite.frame = face * sprite.hframes + 1 + int(walk_t) % walk_count(sprite.hframes)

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
			if fleeing:
				return
			if e.has("talk"):
				if not Game.busy():
					Game.talker = self   # their lines go in a bubble over them
				Game.start_dialogue(e.talk, e.get("name", ""))
			elif e.has("event"):
				Game.fire(e.event)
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
			if e.has("talk"):
				if not Game.busy():
					Game.talker = self   # their lines go in a bubble over them
				Game.start_dialogue(e.talk, e.get("name", ""))
			elif e.has("event") and not e.has("do"):
				Game.fire(e.event)
			elif e.has("text"):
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
	if NO_SHADOW.has(kind) or NO_SHADOW.has(art_name) or sprite.texture == null or not sprite.centered:
		return   # (palette pictures are not centered and carry their own shadow)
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
