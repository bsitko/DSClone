extends Area2D
## A magic bolt. Hurts enemies, burns bushes, stops at walls.

var dir := Vector2.RIGHT
var damage := 5
var color := Color("ff9a3c")
var burns := false
var life := 1.2
var t := 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 4
	var shape := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 4
	shape.shape = c
	add_child(shape)
	body_entered.connect(_on_body)
	var l := PointLight2D.new()
	l.texture = preload("res://scripts/art.gd").radial_light(128)
	l.color = color
	l.energy = 0.9
	add_child(l)

func _physics_process(delta: float) -> void:
	position += dir * 220.0 * delta
	t += delta
	life -= delta
	queue_redraw()
	if life <= 0:
		queue_free()

func _draw() -> void:
	draw_circle(-dir * 6, 3, Color(color, 0.35))
	draw_circle(Vector2.ZERO, 5, Color(color, 0.6))
	draw_circle(Vector2.ZERO, 3, color.lightened(0.5))

func _on_body(body: Node) -> void:
	if body.has_method("hit_by_spell"):
		body.hit_by_spell(damage, burns, global_position)
		queue_free()
	elif body is StaticBody2D or body is TileMap:
		queue_free()
