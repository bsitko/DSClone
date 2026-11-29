extends Area2D
## A magic bolt. Hurts enemies, burns bushes, stops at walls.
## style: "fire" (fireball with embers and smoke), "frost" (ice shard with sparkles),
## "lightning" (fast crackling bolt). Each lights up the ground around it and bursts on impact.

const Art := preload("res://scripts/art.gd")
const Burst := preload("res://scripts/spell_burst.gd")

var dir := Vector2.RIGHT
var damage := 5
var color := Color("ff9a3c")
var burns := false
var style := "fire"
var life := 1.2
var t := 0.0
var speed := 220.0
var light: PointLight2D
var glow: Sprite2D
var trail: Array = []

static var _glow_tex: Texture2D

static func glow_texture() -> Texture2D:
	if _glow_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
				var a := clampf(1.0 - d, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a))
		_glow_tex = ImageTexture.create_from_image(img)
	return _glow_tex

static func additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m

func _ready() -> void:
	z_index = 5
	collision_layer = 0
	collision_mask = 1 | 4
	var shape := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 4
	shape.shape = c
	add_child(shape)
	body_entered.connect(_on_body)
	if style == "lightning":
		speed = 520.0
		life = 0.6
	elif style == "frost":
		speed = 260.0
	light = PointLight2D.new()
	light.texture = Art.radial_light(128)
	light.color = color
	light.energy = 0.45
	light.texture_scale = 0.7
	add_child(light)
	glow = Sprite2D.new()
	glow.texture = glow_texture()
	glow.material = additive()
	glow.modulate = Color(color, 0.7)
	glow.scale = Vector2(0.35, 0.35)
	add_child(glow)
	add_child(_trail_particles())
	if style == "fire":
		add_child(_smoke())

func _trail_particles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.local_coords = false
	p.material = additive()
	p.texture = glow_texture()
	var g := Gradient.new()
	match style:
		"frost":
			p.amount = 28
			p.lifetime = 0.5
			p.gravity = Vector2(0, 20)
			p.initial_velocity_min = 5
			p.initial_velocity_max = 25
			p.spread = 180
			p.scale_amount_min = 0.04
			p.scale_amount_max = 0.1
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(0.5, 0.8, 1.0, 0))
		"lightning":
			p.amount = 30
			p.lifetime = 0.25
			p.gravity = Vector2.ZERO
			p.initial_velocity_min = 30
			p.initial_velocity_max = 90
			p.spread = 180
			p.scale_amount_min = 0.03
			p.scale_amount_max = 0.07
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(0.7, 0.6, 1.0, 0))
		_:
			p.amount = 46
			p.lifetime = 0.45
			p.gravity = Vector2(0, -40)
			p.direction = -dir
			p.spread = 25
			p.initial_velocity_min = 10
			p.initial_velocity_max = 45
			p.scale_amount_min = 0.12
			p.scale_amount_max = 0.28
			g.set_color(0, Color(1.0, 0.95, 0.6, 1))
			g.add_point(0.35, Color(1.0, 0.55, 0.15, 0.9))
			g.set_color(g.get_point_count() - 1, Color(0.6, 0.1, 0.05, 0))
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0.2))
	p.scale_amount_curve = curve
	p.color_ramp = g
	return p

func _smoke() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.local_coords = false
	p.texture = glow_texture()
	p.amount = 16
	p.lifetime = 0.7
	p.gravity = Vector2(0, -25)
	p.initial_velocity_min = 3
	p.initial_velocity_max = 12
	p.spread = 180
	p.scale_amount_min = 0.15
	p.scale_amount_max = 0.3
	var g := Gradient.new()
	g.set_color(0, Color(0.25, 0.22, 0.2, 0.0))
	g.add_point(0.3, Color(0.25, 0.22, 0.2, 0.35))
	g.set_color(g.get_point_count() - 1, Color(0.3, 0.3, 0.3, 0))
	p.color_ramp = g
	p.z_index = -1
	return p

func _physics_process(delta: float) -> void:
	position += dir * speed * delta
	t += delta
	life -= delta
	light.energy = 0.4 + sin(t * 40.0) * 0.06 + randf() * 0.08
	glow.scale = Vector2.ONE * (0.33 + sin(t * 30.0) * 0.03)
	trail.push_front(global_position)
	if trail.size() > 7:
		trail.pop_back()
	queue_redraw()
	if life <= 0:
		_burst()
		queue_free()

func _draw() -> void:
	match style:
		"frost":
			# an ice shard pointing where it flies
			var f := dir * 9.0
			var s := dir.orthogonal() * 3.0
			draw_colored_polygon(PackedVector2Array([f, s, -f * 0.6, -s]), Color(0.75, 0.92, 1.0, 0.95))
			draw_colored_polygon(PackedVector2Array([f, s * 0.4, -f * 0.2]), Color(1, 1, 1, 0.95))
		"lightning":
			# a crackling bolt redrawn every frame along the recent path
			var pts := PackedVector2Array()
			for i in trail.size():
				var p: Vector2 = trail[i] - global_position
				pts.append(p + dir.orthogonal() * randf_range(-5, 5) * (1 if i > 0 else 0))
			if pts.size() > 1:
				draw_polyline(pts, Color(0.7, 0.6, 1.0, 0.6), 4.0)
				draw_polyline(pts, Color(1, 1, 1, 1), 1.5)
			draw_circle(Vector2.ZERO, 3.0, Color(1, 1, 1))
		_:
			draw_circle(Vector2.ZERO, 5.0, Color(1.0, 0.55, 0.15, 0.9))
			draw_circle(Vector2.ZERO, 3.2, Color(1.0, 0.85, 0.4))
			draw_circle(Vector2.ZERO, 1.6, Color(1, 1, 0.9))

func _burst() -> void:
	var b := Burst.new()
	b.style = style
	b.color = color
	b.global_position = global_position
	get_parent().add_child(b)

func _on_body(body: Node) -> void:
	if body.has_method("hit_by_spell"):
		body.hit_by_spell(damage, burns, global_position)
		_burst()
		queue_free()
	elif body is StaticBody2D or body is TileMap:
		_burst()
		queue_free()
