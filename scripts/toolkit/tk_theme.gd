extends RefCounted
## The toolkit's look: warm dark panels, buttons that look like buttons, gold section headings.
## Shared helpers build the pieces every tab uses (headings, cards, foldable sections, hint bars).

const BG := Color("1f1915")
const PANEL := Color("2b231e")
const PANEL_2 := Color("352b24")
const EDGE := Color("4a3c31")
const GOLD := Color("f2d48a")
const TEXT := Color("e8dcc8")
const MUTED := Color("b3a690")
const ACCENT := Color("c9873e")
const HINT_BG := Color("3a3020")

static func box(bg: Color, edge := Color(0, 0, 0, 0), radius := 5, pad := 6, border := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + 2
	s.content_margin_right = pad + 2
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	if edge.a > 0:
		s.border_color = edge
		s.set_border_width_all(border)
	return s

static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	# buttons
	t.set_stylebox("normal", "Button", box(PANEL_2, EDGE, 5, 5))
	t.set_stylebox("hover", "Button", box(Color("43372d"), ACCENT, 5, 5))
	t.set_stylebox("pressed", "Button", box(Color("6a4a26"), GOLD, 5, 5))
	t.set_stylebox("hover_pressed", "Button", box(Color("7a5630"), GOLD, 5, 5))
	t.set_stylebox("disabled", "Button", box(Color("2a2420"), Color("3a3029"), 5, 5))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_hover_pressed_color", "Button", GOLD)
	for k in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(k, "OptionButton", t.get_stylebox(k, "Button"))
	t.set_color("font_color", "OptionButton", TEXT)
	# check boxes stay light
	t.set_stylebox("normal", "CheckBox", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 3))
	t.set_stylebox("hover", "CheckBox", box(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 4, 3))
	t.set_stylebox("pressed", "CheckBox", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 4, 3))
	t.set_stylebox("hover_pressed", "CheckBox", box(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 4, 3))
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())
	t.set_icon("checked", "CheckBox", _check_icon(true))
	t.set_icon("unchecked", "CheckBox", _check_icon(false))
	t.set_icon("checked_disabled", "CheckBox", _check_icon(true))
	t.set_icon("unchecked_disabled", "CheckBox", _check_icon(false))
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_color("font_hover_pressed_color", "CheckBox", Color.WHITE)
	# fields
	for c in ["LineEdit", "TextEdit", "SpinBox"]:
		t.set_stylebox("normal", c, box(Color("17120f"), EDGE, 4, 5))
		t.set_stylebox("focus", c, box(Color("17120f"), ACCENT, 4, 5))
		t.set_stylebox("read_only", c, box(Color("221c18"), EDGE, 4, 5))
	t.set_color("font_placeholder_color", "LineEdit", Color("7d7263"))
	# lists
	t.set_stylebox("panel", "ItemList", box(Color("17120f"), EDGE, 5, 4))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("selected", "ItemList", box(Color("6a4a26"), Color(0, 0, 0, 0), 4, 2))
	t.set_stylebox("selected_focus", "ItemList", box(Color("7a5630"), GOLD, 4, 2))
	t.set_stylebox("hovered", "ItemList", box(Color(1, 1, 1, 0.07), Color(0, 0, 0, 0), 4, 2))
	t.set_color("font_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", Color.WHITE)
	t.set_constant("v_separation", "ItemList", 6)
	t.set_constant("h_separation", "ItemList", 8)
	# tabs
	t.set_stylebox("panel", "TabContainer", box(BG, Color(0, 0, 0, 0), 0, 6))
	t.set_stylebox("tab_selected", "TabContainer", box(PANEL_2, GOLD, 5, 7))
	t.set_stylebox("tab_unselected", "TabContainer", box(PANEL, Color(0, 0, 0, 0), 5, 7))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color("3a2f27"), Color(0, 0, 0, 0), 5, 7))
	t.set_color("font_selected_color", "TabContainer", GOLD)
	t.set_color("font_unselected_color", "TabContainer", MUTED)
	t.set_font_size("font_size", "TabContainer", 17)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, EDGE, 6, 8))
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "TooltipPanel", box(Color("120e0c"), ACCENT, 4, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 6)
	return t

static func _check_icon(on: bool) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(1, 1, n - 2, n - 2), ACCENT if on else EDGE.lightened(0.25))
	img.fill_rect(Rect2i(3, 3, n - 6, n - 6), Color("6a4a26") if on else Color("17120f"))
	if on:
		for i in 5:
			img.fill_rect(Rect2i(4 + i, 8 + i, 2, 2), GOLD)
		for i in 7:
			img.fill_rect(Rect2i(8 + i, 12 - i, 2, 2), GOLD)
	return ImageTexture.create_from_image(img)

## A gold heading with an optional small line of explanation under it.
static func heading(text: String, sub := "") -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", GOLD)
	v.add_child(l)
	if sub != "":
		v.add_child(note(sub))
	return v

## Small, wrapped, muted explanation text.
static func note(text: String, size := 13) -> Label:
	var s := Label.new()
	s.text = text
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_theme_font_size_override("font_size", size)
	s.add_theme_color_override("font_color", MUTED)
	return s

## A panel holding a column of controls. Returns [panel, column].
static func card(color := PANEL) -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, EDGE, 6, 8))
	var v := VBoxContainer.new()
	p.add_child(v)
	return [p, v]

## A section that opens and closes. Returns [section, body].
static func fold(title: String, open := true) -> Array:
	var v := VBoxContainer.new()
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_stylebox_override("normal", box(PANEL_2, Color(0, 0, 0, 0), 4, 5))
	b.add_theme_color_override("font_color", GOLD)
	b.add_theme_font_size_override("font_size", 15)
	var body := VBoxContainer.new()
	body.visible = open
	var label := func(): b.text = ("▾  " if body.visible else "▸  ") + title
	label.call()
	b.pressed.connect(func():
		body.visible = not body.visible
		label.call())
	v.add_child(b)
	v.add_child(body)
	return [v, body]

## The bar that says, in words, what the current tool does.
static func hint_bar() -> Array:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(HINT_BG, Color("6b5530"), 5, 6))
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", Color("f6e7c1"))
	l.add_theme_font_size_override("font_size", 14)
	p.add_child(l)
	return [p, l]
