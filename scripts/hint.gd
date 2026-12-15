extends Node2D
## A small, quiet glint over the thing Wren is facing and can use (talk to, open, read, pick up).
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
		# only what E would use right now (Bill: the glint was too big and too eager)
		want = world.interact_target(p.global_position + p.dir_vec() * 18.0 + Vector2(0, -6))
		if want != null and (want.e.get("glint", true) == false or not _usable(want)):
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

## Plain decor with nothing to say or do gets no glint (a stool with no line).
func _usable(c) -> bool:
	if c.get("kind") != "decor":
		return true
	var e: Dictionary = c.e
	return e.has("text") or e.has("event") or e.has("talk") or e.has("do")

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
	# a small, soft twinkle: a dot with short rays, no big cross
	var pulse := 0.65 + 0.35 * sin(t * 3.1)
	var a := alpha * (0.45 + 0.35 * pulse)
	var gold := Color(1.0, 0.93, 0.7, a)
	var r := 1.6 + pulse * 0.6
	draw_circle(Vector2.ZERO, r * 1.4, Color(1.0, 0.85, 0.5, a * 0.18))
	draw_line(Vector2(-r, 0), Vector2(r, 0), gold, 0.6, true)
	draw_line(Vector2(0, -r * 1.2), Vector2(0, r * 1.2), gold, 0.6, true)
	draw_circle(Vector2.ZERO, 0.8, Color(1, 1, 0.95, a))
