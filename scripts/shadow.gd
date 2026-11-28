extends Node2D
## A soft oval shadow on the ground under a character or object. The light comes from the
## upper left, so shadows lean slightly to the lower right.

var radius := Vector2(8, 3)
var strength := 0.28

func _ready() -> void:
	show_behind_parent = true

func _draw() -> void:
	# three stacked ovals give a soft edge
	for i in 3:
		var k := 1.0 - i * 0.28
		_oval(Vector2(2, 0), radius * (1.0 + i * 0.25), Color(0.08, 0.05, 0.12, strength * k * 0.55))

func _oval(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := i * TAU / 20.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)
