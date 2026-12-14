extends Node2D
## Short-lived effects: sword swish, hit numbers, dust puffs, ripples round your legs in a ford.

var kind := "puff"
var text := ""
var color := Color.WHITE
var t := 0.0

func _ready() -> void:
	z_index = 0 if kind == "ripple" else 10

func _process(delta: float) -> void:
	t += delta
	var life := 0.18 if kind == "swing" else (0.8 if kind == "text" else (0.9 if kind == "ripple" else 0.45))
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
		"ripple":
			# rings spreading over the water (flattened: we look at it at an angle)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
			for k in 2:
				var r := 5.0 + (t - k * 0.2) * 22.0
				if r > 4.0:
					draw_arc(Vector2.ZERO, r, 0, TAU, 24, Color(0.9, 0.96, 1.0, (0.55 - t * 0.6) * (1.0 - k * 0.35)), 1.2)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"puff":
			for i in 6:
				var a := i * TAU / 6.0
				draw_circle(Vector2.from_angle(a) * (6 + t * 30), 4 - t * 6, Color(color, 1.0 - t * 2))
