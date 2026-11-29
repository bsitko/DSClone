extends Node2D
## The flash where a spell lands: a burst of embers, ice chips or sparks, an expanding ring and a fading light.

const Art := preload("res://scripts/art.gd")
const Projectile := preload("res://scripts/projectile.gd")

var style := "fire"
var color := Color("ff9a3c")
var t := 0.0
var light: PointLight2D
const LIFE := 0.6

func _ready() -> void:
	z_index = 6
	light = PointLight2D.new()
	light.texture = Art.radial_light(128)
	light.color = color
	light.energy = 0.8
	light.texture_scale = 1.0
	add_child(light)
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = true
	p.texture = Projectile.glow_texture()
	p.material = Projectile.additive()
	p.spread = 180
	var g := Gradient.new()
	match style:
		"frost":
			p.amount = 24
			p.lifetime = 0.55
			p.initial_velocity_min = 30
			p.initial_velocity_max = 80
			p.gravity = Vector2(0, 120)
			p.scale_amount_min = 0.05
			p.scale_amount_max = 0.12
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(0.5, 0.8, 1.0, 0))
		"lightning":
			p.amount = 30
			p.lifetime = 0.35
			p.initial_velocity_min = 60
			p.initial_velocity_max = 140
			p.gravity = Vector2.ZERO
			p.scale_amount_min = 0.03
			p.scale_amount_max = 0.08
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(0.7, 0.6, 1.0, 0))
		_:
			p.amount = 36
			p.lifetime = 0.5
			p.initial_velocity_min = 25
			p.initial_velocity_max = 85
			p.gravity = Vector2(0, -60)
			p.scale_amount_min = 0.12
			p.scale_amount_max = 0.3
			g.set_color(0, Color(1.0, 0.95, 0.6, 1))
			g.add_point(0.3, Color(1.0, 0.5, 0.12, 0.9))
			g.set_color(g.get_point_count() - 1, Color(0.4, 0.08, 0.04, 0))
	p.color_ramp = g
	add_child(p)

func _process(delta: float) -> void:
	t += delta
	light.energy = maxf(0.0, 0.8 * (1.0 - t / LIFE))
	queue_redraw()
	if t >= LIFE + 0.3:
		queue_free()

func _draw() -> void:
	var k := clampf(t / 0.3, 0.0, 1.0)
	if k >= 1.0:
		return
	var c := Color(1, 0.8, 0.4) if style == "fire" else (Color(0.8, 0.95, 1.0) if style == "frost" else Color(0.9, 0.85, 1.0))
	draw_arc(Vector2.ZERO, 4.0 + k * 18.0, 0, TAU, 24, Color(c, (1.0 - k) * 0.8), 2.0 * (1.0 - k) + 0.5)
	draw_circle(Vector2.ZERO, 6.0 * (1.0 - k), Color(1, 1, 1, (1.0 - k)))
