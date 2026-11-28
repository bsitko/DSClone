extends Node2D
## Small living touches on the current screen: butterflies by day, fireflies in the woods, dust in caves.

var world
var kind := ""
var bits: Array = []
var t := 0.0
var last_screen := Vector2i(-99, -99)

func _ready() -> void:
	z_index = 20

func _reset() -> void:
	bits.clear()
	var n: int = {"butterflies": 7, "fireflies": 18, "dust": 26}.get(kind, 0)
	for i in n:
		bits.append({"p": Vector2(randf() * 640, randf() * 320), "v": Vector2.from_angle(randf() * TAU) * randf_range(6, 18),
			"ph": randf() * TAU, "c": [Color("f6d55c"), Color("f4f1ea"), Color("ef9a6a"), Color("b78ce0")][i % 4]})

func _process(delta: float) -> void:
	if world == null or world.player == null:
		return
	if world.screen != last_screen:
		last_screen = world.screen
		_reset()
	t += delta
	for b in bits:
		b.ph += delta
		var wob := Vector2(sin(b.ph * 2.3), cos(b.ph * 1.7)) * (20.0 if kind == "butterflies" else 6.0)
		b.p += (b.v + wob) * delta
		if kind == "dust":
			b.p += Vector2(0, -3) * delta
		b.p.x = fposmod(b.p.x, 640.0)
		b.p.y = fposmod(b.p.y, 320.0)
	queue_redraw()

func _draw() -> void:
	if bits.is_empty() or world.sliding:
		return
	var origin: Vector2 = Vector2(world.screen) * world.SCREEN_PX
	for b in bits:
		var p: Vector2 = origin + b.p
		match kind:
			"butterflies":
				var flap: float = abs(sin(b.ph * 14.0))
				draw_rect(Rect2(p + Vector2(-2 - flap * 1.5, -1), Vector2(2, 2)), b.c)
				draw_rect(Rect2(p + Vector2(1 + flap * 1.5, -1), Vector2(2, 2)), b.c)
				draw_rect(Rect2(p + Vector2(0, -1), Vector2(1, 3)), Color("2b1f1a"))
			"fireflies":
				var glow: float = 0.5 + 0.5 * sin(b.ph * 3.0)
				draw_circle(p, 3.0, Color(1, 0.95, 0.5, 0.18 * glow))
				draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 1, 0.6, glow))
			"dust":
				draw_rect(Rect2(p, Vector2(1, 1)), Color(1, 0.9, 0.75, 0.25 + 0.2 * sin(b.ph)))
