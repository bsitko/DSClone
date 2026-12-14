extends CharacterBody2D
## Wren. Keyboard first: move, swing, cast, talk. Position is at the feet.

const Art := preload("res://scripts/art.gd")
const Projectile := preload("res://scripts/projectile.gd")
const SPEED := 95.0
const DIRS := [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]

var world
var facing := 0
var sprite: Sprite2D
var anim_t := 0.0
var attack_t := 0.0
var cast_t := 0.0
var hurt_t := 0.0
var knock := Vector2.ZERO
var frozen := false
var script_to = null   # cut scenes walk Wren on their own
var script_speed := 50.0
var script_cb: Callable
var light: PointLight2D
# something carried in hand or on the shoulder (an item with "carry": "art/....png" in data.json)
var carry: Sprite2D
var carry_item := ""
var carry_at := "hand"

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14, 8)
	shape.shape = rect
	add_child(shape)
	var sh = preload("res://scripts/shadow.gd").new()
	sh.radius = Vector2(8, 3)
	add_child(sh)
	sprite = Sprite2D.new()
	sprite.texture = Art.make_character({"skin": "eac29a", "hair": "8a4b2a", "shirt": "4f6a8a",
		"pants": "5a4636", "hat_style": "cap", "hat_color": "3f5a78", "bag": "8d5c34", "scarf": "a8483a"})
	sprite.hframes = 3
	sprite.vframes = 4
	sprite.offset = Vector2(0, -14)
	if Mods.start.has("player_sheet"):
		var tex := Mods.texture(Mods.start_mod, Mods.start.player_sheet)
		if tex:
			sprite.texture = tex
			sprite.hframes = int(tex.get_width() / 160)   # 3 walk frames, plus cast and swing if rendered
			sprite.scale = Vector2(0.5, 0.5)
			sprite.offset = Vector2(0, -56)
			sh.visible = false
	add_child(sprite)
	carry = Sprite2D.new()
	carry.scale = Vector2(0.5, 0.5)
	carry.visible = false
	add_child(carry)
	Game.stats_changed.connect(_update_carry)
	_update_carry()
	light = PointLight2D.new()
	light.texture = Art.radial_light()
	light.texture_scale = 1.3
	light.energy = 1.1
	light.enabled = false
	add_child(light)

func dir_vec() -> Vector2:
	return DIRS[facing]

func _physics_process(delta: float) -> void:
	attack_t = max(0.0, attack_t - delta)
	cast_t = max(0.0, cast_t - delta)
	hurt_t = max(0.0, hurt_t - delta)
	sprite.modulate = Color(1, 0.5, 0.5) if hurt_t > 0.3 else Color.WHITE
	sprite.visible = not (hurt_t > 0 and int(hurt_t * 20) % 2 == 0)
	if script_to != null:
		_script_step(delta)
		return
	if frozen or Game.in_dialogue or world.ui_blocking():
		velocity = Vector2.ZERO
		sprite.frame = facing * sprite.hframes
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if attack_t > 0.15:
		input = Vector2.ZERO
	if input != Vector2.ZERO:
		if abs(input.x) > abs(input.y):
			facing = 2 if input.x < 0 else 3
		else:
			facing = 1 if input.y < 0 else 0
		anim_t += delta * (11.0 if walk_frames() > 2 else 8.0)
	else:
		anim_t = 0.0
	var speed := SPEED
	if carry_item != "":
		speed *= float(Mods.item(carry_item).get("carry_speed", 0.8))
	velocity = input.normalized() * speed + knock
	knock = knock.move_toward(Vector2.ZERO, 600 * delta)
	move_and_slide()
	var wn := walk_frames()
	var f := 0 if input == Vector2.ZERO else 1 + int(anim_t) % wn
	if sprite.hframes >= 5 and attack_t > 0.05:
		f = wn + 2
	elif sprite.hframes >= 4 and cast_t > 0.15:
		f = wn + 1
	sprite.frame = facing * sprite.hframes + f
	_place_carry(f)
	if attack_t > 0.0 and sprite.hframes < 5:
		sprite.position = dir_vec() * 3.0
	else:
		sprite.position = Vector2.ZERO

func script_walk(to: Vector2, speed: float, cb: Callable) -> void:
	script_to = to
	script_speed = speed
	script_cb = cb

func script_face(f: int) -> void:
	facing = f
	sprite.frame = f * sprite.hframes

## Walked by a cut scene: straight there, through anything, with the walk cycle.
func _script_step(delta: float) -> void:
	var to: Vector2 = script_to - global_position
	if to.length() < 2.0:
		global_position = script_to
		script_to = null
		anim_t = 0.0
		sprite.frame = facing * sprite.hframes
		_place_carry(0)
		if script_cb.is_valid():
			script_cb.call()
		return
	global_position += to.normalized() * min(to.length(), script_speed * delta)
	facing = (2 if to.x < 0 else 3) if abs(to.x) > abs(to.y) else (1 if to.y < 0 else 0)
	anim_t += delta * (script_speed / SPEED) * (11.0 if walk_frames() > 2 else 8.0)
	var f := 1 + int(anim_t) % walk_frames()
	sprite.frame = facing * sprite.hframes + f
	_place_carry(f)

func _unhandled_input(event: InputEvent) -> void:
	if frozen or Game.in_dialogue or world.ui_blocking():
		return
	if event.is_action_pressed("attack") and attack_t <= 0.0:
		attack()
	elif event.is_action_pressed("cast") and cast_t <= 0.0:
		cast()
	elif event.is_action_pressed("interact"):
		world.interact(global_position + dir_vec() * 18.0 + Vector2(0, -6))

func attack() -> void:
	attack_t = 0.3
	world.swing(self, global_position + dir_vec() * 18.0 + Vector2(0, -8), Game.attack_damage())
	queue_redraw()

func cast() -> void:
	if Game.spell == "":
		Game.message.emit("You don't know any spells yet.")
		return
	var sp: Dictionary = Mods.spell(Game.spell)
	if int(Game.s.mp) < int(sp.get("mp", 1)):
		Game.message.emit("Not enough magic.")
		return
	Game.s.mp = int(Game.s.mp) - int(sp.get("mp", 1))
	Game.stats_changed.emit()
	cast_t = 0.4
	Audio.play(str(sp.get("sound", "cast_" + str(sp.get("fx", "fire")) if sp.get("kind", "bolt") != "heal" else "heal")))
	if sp.get("kind", "bolt") == "heal":
		Game.s.hp = min(int(Game.s.max_hp), int(Game.s.hp) + Game.spell_power(sp))
		Game.stats_changed.emit()
		world.float_text(global_position + Vector2(0, -30), "+heal", Color("8fe07a"))
		return
	var p := Projectile.new()
	p.dir = dir_vec()
	p.damage = Game.spell_power(sp)
	p.color = Color(sp.get("color", "ff9a3c"))
	p.burns = sp.get("burns", false)
	p.style = sp.get("fx", "fire")
	p.global_position = global_position + dir_vec() * 12.0 + Vector2(0, -10)
	world.entities.add_child(p)

func _draw() -> void:
	pass

func take_hit(amount: int, from: Vector2) -> void:
	if hurt_t > 0.0:
		return
	var dmg := Game.hurt(amount)
	hurt_t = 0.8
	Audio.play("hurt")
	knock = (global_position - from).normalized() * 220.0
	world.float_text(global_position + Vector2(0, -30), str(dmg), Color("ff6b5b"))
	if int(Game.s.hp) <= 0:
		world.player_died()


# Sheet layout: stand, N walk frames, then cast and swing if rendered.
# 9 columns = 6-frame walk; older 3/4/5-column sheets have a 2-step walk.
func walk_frames() -> int:
	return sprite.hframes - 3 if sprite.hframes >= 9 else 2


# The first carried item in the inventory is shown on Wren: a bucket swinging from his hand,
# a sack over his shoulder. Carrying slows him down a little.
func _update_carry() -> void:
	carry_item = ""
	for id in Game.inventory:
		var it: Dictionary = Mods.item(id)
		if it.has("carry"):
			var tex := Mods.texture(it.get("_mod", Mods.start_mod), it.carry)
			if tex:
				carry.texture = tex
				carry_item = id
				carry_at = str(it.get("carry_at", "hand"))
				break
	carry.visible = carry_item != ""

func _place_carry(f: int) -> void:
	if carry_item == "":
		return
	var bob := 0.0 if f == 0 else (1.0 if f % 2 == 0 else 0.0)
	var sway := 0.0 if f == 0 else sin(anim_t * 1.6) * 0.12
	var h := 34.0 if carry_at == "shoulder" else 13.0
	var side := 8.0 if carry_at == "hand" else 5.0
	match facing:
		0: carry.position = Vector2(side, -h + bob); carry.z_index = 1
		1: carry.position = Vector2(-side, -h + bob); carry.z_index = -1
		2: carry.position = Vector2(-2.0 if carry_at == "hand" else 3.0, -h + bob); carry.z_index = 1 if carry_at == "hand" else -1
		3: carry.position = Vector2(2.0 if carry_at == "hand" else -3.0, -h + bob); carry.z_index = 1 if carry_at == "hand" else -1
	carry.rotation = sway if carry_at == "hand" else 0.0
	carry.flip_h = facing == 2
	carry.visible = not (hurt_t > 0 and int(hurt_t * 20) % 2 == 0)
