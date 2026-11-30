extends Node2D
## A small, quiet glint over the nearest thing Wren can use (talk to, open, read, pick up).
## Only one at a time, only when he is close, and it fades rather than pops. No text, no buttons.

const NEAR := 46.0
var world
var target: Node2D = null
var alpha := 0.0
var t := 0.0

func _ready() -> void:
	z_index = 50
	z_as_relative = false

func _process(delta: float) -> void:
	t += delta
	var want: Node2D = null
	var p = world.player if world else null
	if p != null and not Game.in_dialogue and not world.ui_blocking() and not p.frozen:
		# what E would use right now, else the nearest usable thing close by
		want = world.interact_target(p.global_position + p.dir_vec() * 18.0 + Vector2(0, -6))
		if want == null:
			var best := NEAR
			for c in get_tree().get_nodes_in_group("interactable"):
				if not is_instance_valid(c) or c.is_queued_for_deletion():
					continue
				var d: float = c.global_position.distance_to(p.global_position)
				if d < best:
					best = d
					want = c
		if want != null and want.e.get("glint", true) == false:
			want = null
	if want != target and alpha > 0.05:
		alpha = move_toward(alpha, 0.0, delta * 4.0)    # fade out before moving to the new thing
	else:
		target = want
		alpha = move_toward(alpha, 1.0 if target else 0.0, delta * (2.5 if target else 4.0))
	if target and is_instance_valid(target):
		global_position = target.global_position + Vector2(0, -_top(target) - 6.0 + sin(t * 2.2) * 1.2)
	visible = alpha > 0.01
	queue_redraw()

## How tall the thing is, so the glint sits just above it.
func _top(c) -> float:
	if c.e.has("glint_y"):
		return float(c.e.glint_y)
	if c.kind == "npc":
		if c.e.get("look", {}).has("sheet") and c.sprite.hframes == 7:
			return 22.0   # animals: pig, goat, rat
		return 46.0 if c.e.get("look", {}).has("sheet") else 30.0
	if c.e.get("art", "") == "none" or c.sprite == null or c.sprite.texture == null:
		return 12.0
	return min(-c.sprite.offset.y * 2.0 * c.sprite.scale.y, 48.0)

func _draw() -> void:
	var pulse := 0.65 + 0.35 * sin(t * 3.1)
	var a := alpha * (0.55 + 0.45 * pulse)
	var gold := Color(1.0, 0.93, 0.7, a)
	var r := 4.0 + pulse * 1.5
	draw_circle(Vector2.ZERO, r * 1.5, Color(1.0, 0.85, 0.5, a * 0.16))
	draw_circle(Vector2.ZERO, r * 0.8, Color(1.0, 0.9, 0.6, a * 0.22))
	draw_line(Vector2(-r, 0), Vector2(r, 0), gold, 1.0, true)
	draw_line(Vector2(0, -r * 1.4), Vector2(0, r * 1.4), gold, 1.0, true)
	draw_circle(Vector2.ZERO, 1.3, Color(1, 1, 0.95, a))
