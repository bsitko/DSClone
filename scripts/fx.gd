extends Node2D
## Short-lived effects: sword swish, hit numbers, dust puffs.

var kind := "puff"
var text := ""
var color := Color.WHITE
var t := 0.0

func _ready() -> void:
	z_index = 10

func _process(delta: float) -> void:
	t += delta
	var life := 0.18 if kind == "swing" else (0.8 if kind == "text" else 0.45)
	if t >= life:
		queue_free()
		return
	if kind == "text":
		position.y -= 25 * delta
	queue_redraw()

func _draw() -> void:
	match kind:
		"swing":
			draw_arc(Vector2.ZERO, 12, -PI, 0, 10, Color(1, 1, 0.9, 0.8 - t * 4), 3)
		"text":
			var font := ThemeDB.fallback_font
			draw_string_outline(font, Vector2(-8, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0, 0, 0, 0.8))
			draw_string(font, Vector2(-8, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)
		"puff":
			for i in 6:
				var a := i * TAU / 6.0
				draw_circle(Vector2.from_angle(a) * (6 + t * 30), 4 - t * 6, Color(color, 1.0 - t * 2))
