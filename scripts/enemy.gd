extends CharacterBody2D
const Prop := preload("res://scripts/prop.gd")
## A monster defined in a story pack's enemies data. Only acts on the screen the player is on.

const Art := preload("res://scripts/art.gd")

var world
var def: Dictionary = {}
var ent: Dictionary = {}
var type_id := ""
var hp := 5
var sprite: Sprite2D
var facing := 0
var anim_t := 0.0
var hurt_t := 0.0
var touch_cd := 0.0
var knock := Vector2.ZERO
var home := Vector2.ZERO
var wander := Vector2.ZERO
var wander_t := 0.0
# attack cycle: "move" -> "windup" (readable lean back) -> "strike" -> "recover" (an opening for the player)
var state := "move"
var state_t := 0.0
var strike_dir := Vector2.DOWN

func setup(w, enemy_type: String, e: Dictionary) -> void:
	world = w
	type_id = enemy_type
	def = Mods.data.enemies.get(enemy_type, {})
	ent = e
	hp = int(def.get("hp", 5))

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 4
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	var big: bool = def.get("boss", false)
	rect.size = Vector2(18, 10) if big else Vector2(14, 8)
	shape.shape = rect
	add_child(shape)
	var sh = preload("res://scripts/shadow.gd").new()
	sh.radius = Vector2(11, 4) if def.get("boss", false) else (Vector2(9, 3) if def.get("look", {}).get("shape", "") == "critter" else Vector2(8, 3))
	add_child(sh)
	sprite = Sprite2D.new()
	var look: Dictionary = def.get("look", {})
	sprite.hframes = 3
	sprite.vframes = 4
	var sheet: Texture2D = Mods.texture(str(def.get("_mod", "")), look.sheet) if look.has("sheet") else null
	if sheet:
		# pre-rendered sheet: 160 px frames drawn at half size, feet 24 px above the frame bottom
		Mods.apply_sheet(sprite, sheet, float(look.get("scale", 1.0)))
	else:
		sprite.texture = Art.make_critter(look) if look.get("shape", "") == "critter" else Art.make_character(look)
		sprite.offset = Vector2(0, -14)
	if big:
		sprite.scale *= 1.3
	add_child(sprite)
	home = global_position

func _physics_process(delta: float) -> void:
	hurt_t = max(0.0, hurt_t - delta)
	touch_cd = max(0.0, touch_cd - delta)
	if hurt_t > 0.15:
		sprite.modulate = Color(2, 2, 2)
	elif state != "windup":
		sprite.modulate = Color.WHITE
	if not world.on_current_screen(global_position) or Game.in_dialogue or world.ui_blocking():
		velocity = Vector2.ZERO
		if state == "windup":
			state = "move"
			sprite.position = Vector2.ZERO
		return
	var p = world.player
	var to_p: Vector2 = p.global_position - global_position
	var speed := float(def.get("speed", 40))
	var move := Vector2.ZERO
	state_t = max(0.0, state_t - delta)
	var lean := Vector2.ZERO
	match state:
		"windup":
			# stand and pull back, then strike; the player can read it and step away
			var k: float = 1.0 - state_t / max(0.01, windup_time())
			lean = -strike_dir * 4.0 * k
			sprite.modulate = Color(1.0, 1.0 - 0.25 * k, 1.0 - 0.3 * k)
			if state_t <= 0.0:
				_strike(p)
		"recover":
			if state_t <= 0.0:
				state = "move"
		_:
			if to_p.length() < reach() and touch_cd <= 0.0 and p.hurt_t <= 0.0:
				state = "windup"
				state_t = windup_time()
				strike_dir = to_p.normalized()
				facing = (2 if to_p.x < 0 else 3) if abs(to_p.x) > abs(to_p.y) else (1 if to_p.y < 0 else 0)
			elif to_p.length() < float(def.get("sight", 130)):
				move = to_p.normalized() * speed
				if to_p.length() < reach() * 0.7:
					move = Vector2.ZERO   # close enough: don't push into the player
			else:
				wander_t -= delta
				if wander_t <= 0:
					wander_t = randf_range(0.8, 2.0)
					wander = Vector2.from_angle(randf() * TAU) * speed * 0.4 if randf() < 0.7 else Vector2.ZERO
				move = wander
	sprite.position = lean
	velocity = move + knock
	knock = knock.move_toward(Vector2.ZERO, 500 * delta)
	move_and_slide()
	if move.length() > 1:
		facing = (2 if move.x < 0 else 3) if abs(move.x) > abs(move.y) else (1 if move.y < 0 else 0)
		anim_t += delta * float(def.get("anim_fps", 11.0 if walk_n() > 2 else 7.0))
	var f := (1 + int(anim_t) % walk_n()) if move.length() > 1 else 0
	if sprite.hframes >= 9 and state == "windup" and def.get("windup_pose", false):
		f = sprite.hframes - 2   # the crouch before the bite (critters draw it in the "cast" column)
	if sprite.hframes >= 9 and state == "recover" and state_t > recover_time() - 0.25:
		f = sprite.hframes - 1   # swing frame right after the strike
	sprite.frame = facing * sprite.hframes + f

func windup_time() -> float:
	return float(def.get("windup", 0.45))

func recover_time() -> float:
	return float(def.get("recover", 0.6))

func reach() -> float:
	return float(def.get("reach", 26.0 if def.get("boss", false) else 21.0))

func _strike(p) -> void:
	state = "recover"
	state_t = recover_time()
	touch_cd = recover_time()
	sprite.modulate = Color.WHITE
	knock = strike_dir * float(def.get("lunge", 90.0))
	Audio.play(str(def.get("attack_sound", "swing")), -6.0)
	var to_p: Vector2 = p.global_position - global_position
	if to_p.length() < reach() + 6.0 and to_p.normalized().dot(strike_dir) > 0.2:
		p.take_hit(int(def.get("damage", 2)), global_position)

func hit(amount: int, from: Vector2) -> void:
	var dmg: int = max(1, amount - int(def.get("defense", 0)))
	hp -= dmg
	hurt_t = 0.25
	if state == "windup" and def.get("stagger", true):
		state = "recover"   # a hit knocks the swing out of them
		state_t = 0.35
	knock = (global_position - from).normalized() * 200.0
	world.float_text(global_position + Vector2(0, -30), str(dmg), Color("fff1a8"))
	Audio.play(str(def.get("hurt_sound", "hit")))
	if hp <= 0:
		die()

func hit_by_spell(amount: int, _burns: bool, from: Vector2) -> void:
	hit(amount, from)

func die() -> void:
	Audio.play(str(def.get("death_sound", "enemy_die")))
	Game.add_xp(int(def.get("xp", 1)))
	var gold := int(def.get("gold", 0))
	if gold > 0:
		Game.s.gold = int(Game.s.gold) + randi_range(max(0, gold - 1), gold + 1)
	Game.counters["kill." + type_id] = int(Game.counters.get("kill." + type_id, 0)) + 1
	if ent.has("id"):
		Game.broken.append(Game.map_id + ":" + str(ent.id))
	Game.run_actions(def.get("on_death", []))
	Game.run_actions(ent.get("on_death", []))
	Game.fire("kill:" + type_id)
	if ent.has("id"):
		Game.fire("kill:" + str(ent.id))
	Game.stats_changed.emit()
	if def.get("death_flip", false):
		_death_flip()
	else:
		world.puff(global_position)
	queue_free()

## Critters don't just vanish: the body flips over with a little hop, lies a moment, then fades.
func _death_flip() -> void:
	var g := Sprite2D.new()
	g.texture = sprite.texture
	g.hframes = sprite.hframes
	g.vframes = sprite.vframes
	g.frame = facing * sprite.hframes
	g.scale = sprite.scale
	g.offset = sprite.offset
	g.z_index = z_index
	get_parent().add_child(g)
	g.global_position = global_position
	var side := -1.0 if facing == 2 else 1.0
	var t := g.create_tween()
	t.tween_property(g, "position:y", g.position.y - 10.0, 0.12).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(g, "rotation", side * PI * 0.55, 0.22)
	t.parallel().tween_property(g, "scale:y", -g.scale.y * 0.9, 0.22)
	t.tween_property(g, "position:y", g.position.y + 2.0, 0.1).set_ease(Tween.EASE_IN)
	t.tween_interval(0.7)
	t.tween_property(g, "modulate:a", 0.0, 0.45)
	t.tween_callback(g.queue_free)

func walk_n() -> int:
	return Prop.walk_count(sprite.hframes)
