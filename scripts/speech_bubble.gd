extends Control
## A parchment speech bubble with a tail, floated over whoever is talking. It follows them every
## frame (people can walk while a line is up in a cut scene), stays inside the screen and out of the
## letterbox bars and the reply box, and drops below the speaker when there's no room above.
## The HUD owns it: show_line() to put a line up, hide() to take it away.

const MAX_TEXT_W := 210.0     # longer lines wrap
const MAX_LINES := 3          # more than this and the line goes on over several bubble pages (Space/E)
const TEXT_SIZE := 12
const PAD := Vector2(8, 5)
const TAIL_H := 8.0
const TAIL_W := 10.0
const NAME_H := 13.0
const BG := Color("f4e8d0")
const EDGE := Color("6e4527")

var name_label: Label
var label: Label              # the HUD's typewriter drives label.visible_characters
var target: Node2D            # the speaker (a person or Wren)
var avoid: Rect2 = Rect2()    # the reply box, when it's up
var top_limit := 2.0
var bottom_limit := 318.0
var below := false            # no room above their head: the bubble sits under their feet
var tail_tip := Vector2.ZERO  # in local coordinates
var _box := StyleBoxFlat.new()
var _pop := 1.0
var more := false             # another page of this line follows: draws a small arrow in the corner

## Split a spoken line into bubble pages of at most MAX_LINES lines: at a sentence end where one is
## handy, otherwise between words. A " | " in the text forces a new page there. The toolkit uses this
## too, to show writers where their long lines will split.
static func paginate(text: String) -> Array:
	var f: Font = load("res://fonts/body.tres")
	var pages: Array = []
	for part in text.split("|", false):
		part = part.strip_edges()
		if part == "":
			continue
		if f == null:
			pages.append(part)
			continue
		var cur := ""
		for w in part.split(" ", false):
			var cand: String = w if cur == "" else cur + " " + w
			if cur != "" and _lines(f, cand) > MAX_LINES:
				var cut := _sentence_cut(cur)
				if cut > 0:
					pages.append(cur.substr(0, cut).strip_edges())
					cur = cur.substr(cut).strip_edges() + " " + w
				else:
					pages.append(cur)
					cur = w
			else:
				cur = cand
		if cur != "":
			pages.append(cur)
	return pages if not pages.is_empty() else [text]

static func _lines(f: Font, t: String) -> int:
	var h := f.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, MAX_TEXT_W, TEXT_SIZE, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y
	return roundi(h / f.get_height(TEXT_SIZE))

## Where the last sentence in `t` ends (after its punctuation), if that leaves a decent first page.
static func _sentence_cut(t: String) -> int:
	var best := -1
	for i in range(t.length() - 1):
		if t[i] in [".", "!", "?"] and t[i + 1] == " ":
			best = i + 1
	return best if best >= int(t.length() * 0.4) else -1

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_box.bg_color = BG
	_box.border_color = EDGE
	_box.set_border_width_all(2)
	_box.set_corner_radius_all(6)
	_box.shadow_color = Color(0, 0, 0, 0.28)
	_box.shadow_size = 3
	_box.shadow_offset = Vector2(1, 2)
	name_label = Label.new()
	name_label.add_theme_color_override("font_color", Color("8c372b"))
	name_label.add_theme_font_size_override("font_size", 9)
	name_label.position = PAD + Vector2(0, -2)
	add_child(name_label)
	label = Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color("2b1f1a"))
	label.add_theme_font_size_override("font_size", TEXT_SIZE)
	label.add_theme_constant_override("line_spacing", -2)
	add_child(label)

func set_name_font(f: Font) -> void:
	if f:
		name_label.add_theme_font_override("font", f)

## Lines said to oneself ("Wren [aside]: ...") are set in italics.
var italic: Font = preload("res://fonts/italic.tres")
var upright: Font = null

func show_line(speaker: String, text: String, who: Node2D, aside := false) -> void:
	target = who
	if upright == null:
		upright = label.get_theme_font("font")
	label.add_theme_font_override("font", italic if aside else upright)
	name_label.text = speaker
	label.text = text
	label.visible_characters = 0
	more = false
	# size: as wide as the line needs, up to MAX_TEXT_W, then wrap
	var f: Font = label.get_theme_font("font")
	var fs := label.get_theme_font_size("font_size")
	var one_line := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var nf: Font = name_label.get_theme_font("font")
	var name_w := nf.get_string_size(speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var tw: float = clamp(max(one_line + 2.0, name_w), 40.0, MAX_TEXT_W)
	var th := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y
	var lines: int = max(1, roundi(th / f.get_height(fs)))
	th = lines * (f.get_height(fs) - 2.0) + 2.0
	var name_h := NAME_H if speaker != "" else 0.0
	label.position = PAD + Vector2(0, name_h - 1)
	label.size = Vector2(tw + 2.0, th)
	size = Vector2(tw + PAD.x * 2 + 2.0, th + name_h + PAD.y * 2)
	_pop = 0.0
	visible = true
	follow()

## Where the speaker's head is on screen, and where their feet are.
func _anchor(who: Node2D = null) -> Array:
	if who == null:
		who = target
	var spr = who.get("sprite")
	if spr is Sprite2D and spr.visible and spr.texture != null:
		var r: Rect2 = spr.get_rect()
		var xf: Transform2D = spr.get_global_transform_with_canvas()
		var top: float = r.position.y + _opaque_top(spr) * r.size.y
		var head: Vector2 = xf * Vector2(r.position.x + r.size.x * 0.5, top)
		var feet: Vector2 = xf * Vector2(r.position.x + r.size.x * 0.5, r.end.y)
		return [head, feet]
	var p: Vector2 = who.get_global_transform_with_canvas().origin
	return [p + Vector2(0, -10), p]   # something with no picture of its own, like a person lying in the road

## Rendered people stand in a frame with empty space above them: find where the picture really starts
## (as a fraction of the frame's height), once per sheet and frame.
static var _tops := {}
func _opaque_top(spr: Sprite2D) -> float:
	var key := "%s:%d" % [spr.texture.get_rid(), spr.frame]
	if _tops.has(key):
		return _tops[key]
	var frac := 0.0
	var img: Image = spr.texture.get_image()
	if img != null:
		if img.is_compressed():
			img.decompress()
		var fw: int = img.get_width() / max(1, spr.hframes)
		var fh: int = img.get_height() / max(1, spr.vframes)
		var fx: int = (spr.frame % spr.hframes) * fw
		var fy: int = (spr.frame / spr.hframes) * fh
		if spr.region_enabled:
			fx = int(spr.region_rect.position.x)
			fy = int(spr.region_rect.position.y)
			fw = int(spr.region_rect.size.x) / max(1, spr.hframes)
			fh = int(spr.region_rect.size.y) / max(1, spr.vframes)
		# first row with something solid in it (sheets can carry a faint haze of near-clear pixels)
		var part: Image = img.get_region(Rect2i(fx, fy, fw, fh))
		var sw: int = max(1, fw / 4)
		var sh: int = max(1, fh / 4)
		part.resize(sw, sh, Image.INTERPOLATE_BILINEAR)
		for y in sh:
			var solid := false
			for x in sw:
				if part.get_pixel(x, y).a > 0.5:
					solid = true
					break
			if solid:
				frac = float(y) / float(sh)
				break
	_tops[key] = frac
	return frac

## Push the bubble to the side away from someone standing close, so its tail clearly picks the speaker.
func _nudge(others: Array) -> float:
	var me: Vector2 = target.get_global_transform_with_canvas().origin
	var best := 999.0
	var side := 0.0
	for o in others:
		if o == target or not is_instance_valid(o) or not o.visible:
			continue
		var p: Vector2 = o.get_global_transform_with_canvas().origin
		var dx: float = p.x - me.x
		if abs(dx) < 56.0 and abs(p.y - me.y) < 44.0 and abs(dx) < best:
			best = abs(dx)
			side = -1.0 if dx > 0.0 else 1.0
	return side * size.x * 0.3

func follow(others: Array = []) -> void:
	if target == null or not is_instance_valid(target):
		visible = false
		return
	var a := _anchor()
	var head: Vector2 = a[0]
	var feet: Vector2 = a[1]
	var lo := bottom_limit
	var hi := top_limit
	if avoid.size != Vector2.ZERO:
		if avoid.position.y > 180.0:
			lo = min(lo, avoid.position.y - 4.0)
		else:
			hi = max(hi, avoid.end.y + 4.0)
	# the other people's bodies, which the bubble shouldn't cover
	var bodies: Array = []
	for o in others:
		if o == target or not is_instance_valid(o) or not o.visible:
			continue
		var oa := _anchor(o)
		bodies.append(Rect2(oa[0].x - 10.0, oa[0].y, 20.0, max(8.0, oa[1].y - oa[0].y)))
	# try: above their head (pushed away from a close neighbour), above to the left or right, then below
	var nudge := _nudge(others)
	var above_y: float = head.y - 3.0 - TAIL_H - size.y
	var below_y: float = feet.y + 2.0 + TAIL_H
	var tries := [
		[head.x - size.x * 0.5 + nudge, above_y, false],
		[head.x - size.x * 0.2, above_y, false],
		[head.x - size.x * 0.8, above_y, false],
		[head.x - size.x * 0.5 + nudge, below_y, true],
	]
	var pick = null
	for t in tries:
		var x: float = clamp(t[0], 4.0, 636.0 - size.x)
		var y: float = t[1]
		if y < hi or y + size.y > lo:
			continue
		var r := Rect2(x, y, size.x, size.y)
		if bodies.all(func(bd): return not r.intersects(bd)):
			pick = [x, y, t[2]]
			break
	if pick == null:
		# nothing is clear: above if it fits, else below, kept on the screen
		var x0: float = clamp(head.x - size.x * 0.5 + nudge, 4.0, 636.0 - size.x)
		var b := above_y < hi
		pick = [x0, clamp(below_y if b else above_y, hi, lo - size.y), b]
	below = pick[2]
	position = Vector2(roundf(pick[0]), roundf(pick[1]))
	var tip_y: float = (feet.y + 2.0) if below else (head.y - 3.0)
	tail_tip = Vector2(clamp(head.x, position.x + 6.0, position.x + size.x - 6.0), tip_y) - position
	queue_redraw()

func _process(delta: float) -> void:
	if visible and _pop < 1.0:
		_pop = min(1.0, _pop + delta * 12.0)
		scale = Vector2.ONE * lerp(0.82, 1.0, ease(_pop, 0.4))
		pivot_offset = tail_tip
		modulate.a = min(1.0, _pop * 1.6)

func _draw() -> void:
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	# the tail: from the bubble's edge toward the speaker, its base kept off the rounded corners
	var bx: float = clamp(tail_tip.x, 8.0 + TAIL_W * 0.5, size.x - 8.0 - TAIL_W * 0.5)
	var edge_y := size.y - 1.0 if not below else 1.0
	var tip := tail_tip
	# keep the tail short and readable even when the bubble was pushed away by the screen edge
	var lean: float = clamp(tip.x - bx, -14.0, 14.0)
	tip = Vector2(bx + lean, edge_y + (TAIL_H + 1.0) * (1.0 if not below else -1.0))
	var l := Vector2(bx - TAIL_W * 0.5, edge_y)
	var r := Vector2(bx + TAIL_W * 0.5, edge_y)
	draw_colored_polygon(PackedVector2Array([l + Vector2(0, -1 if not below else 1), r + Vector2(0, -1 if not below else 1), tip]), BG)
	draw_line(l, tip, EDGE, 2.0, true)
	draw_line(r, tip, EDGE, 2.0, true)
	if more and label.visible_characters < 0:
		# more of this line on the next page
		var c := Vector2(size.x - 9.0, size.y - 7.0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-3.5, -2), c + Vector2(3.5, -2), c + Vector2(0, 2.5)]), Color("8c372b"))
