extends CanvasLayer
## Status bar, dialogue box, and keyboard-driven menus (inventory, quests, shop, pause).

var world
var root: Control
var bar: Panel
var hp_bar: ColorRect
var mp_bar: ColorRect
var xp_bar: ColorRect
var info: Label
var loc_label: Label
var toast: Label
var toast_t := 0.0
var toasts: Array = []
var dlg: Panel
var dlg_name: Label
var dlg_text: RichTextLabel
var dlg_choices: VBoxContainer
var choices: Array = []
var choice_i := 0
var type_t := 0.0
var full_chars := 0
var menu: Panel
var menu_title: Label
var menu_list: VBoxContainer
var menu_foot: Label
var menu_rows: Array = []
var menu_i := 0
var menu_kind := ""
var dead := false
var bubble: Control           # speech bubble over whoever is talking (speech_bubble.gd)
var typing                    # the label the typewriter is filling: dlg_text, or the bubble's
var pages: Array = []         # a long spoken line split into bubble pages; Space/E steps through them
var page_i := 0
var page_who: Node2D
var page_speaker := ""

const FONT_SIZE := 12

func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	var body := ui_font(OS.get_environment("BRAMBLE_FONT"))   # look-dev override; the project font is EB Garamond
	if body:
		theme.default_font = body
	root.theme = theme
	add_child(root)
	_build_bar()
	_build_dialogue()
	_build_menu()
	toast = _label(Vector2(8, 300), "", 11)
	toast.size = Vector2(624, 16)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color.BLACK)
	toast.add_theme_constant_override("outline_size", 4)
	root.add_child(toast)
	loc_label = _label(Vector2(8, 6), "", 11)
	loc_label.add_theme_color_override("font_outline_color", Color.BLACK)
	loc_label.add_theme_constant_override("outline_size", 4)
	root.add_child(loc_label)
	_build_cinema()
	Game.stats_changed.connect(refresh)
	Game.cue.connect(_on_cue)
	Game.message.connect(func(t): toasts.append(t))
	Game.dialogue_show.connect(_on_line)
	Game.dialogue_closed.connect(func():
		dlg.visible = false
		bubble.visible = false)
	Game.shop_requested.connect(open_shop)
	Game.save_requested.connect(open_save)
	refresh()

func _style(col: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	return sb

func _label(pos: Vector2, text: String, size := FONT_SIZE) -> Label:
	var l := Label.new()
	l.position = pos
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	return l

func _bar(pos: Vector2, w: float, col: Color) -> ColorRect:
	var bg := ColorRect.new()
	bg.position = pos
	bg.size = Vector2(w, 7)
	bg.color = Color("1e1612")
	var fill := ColorRect.new()
	fill.name = "Fill"
	fill.position = Vector2(1, 1)
	fill.size = Vector2(w - 2, 5)
	fill.color = col
	bg.add_child(fill)
	bg.set_meta("w", w - 2)
	return bg

func _set_bar(b: ColorRect, value: float, max_value: float) -> void:
	var fill: ColorRect = b.get_node("Fill")
	fill.size.x = float(b.get_meta("w")) * clamp(value / max(1.0, max_value), 0.0, 1.0)

## A quiet strip under the map: thin health and magic lines, the XP progress as a hairline, and
## words only when there is something to do (unspent points). Level, gold, gear, spell and secrets
## live in the inventory (I). Stamina is drawn at Wren's feet (player.gd).
func _build_bar() -> void:
	bar = Panel.new()
	bar.position = Vector2(0, 320)
	bar.size = Vector2(640, 40)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.027, 0.024)
	sb.border_color = Color(0.2, 0.14, 0.09)
	sb.border_width_top = 1
	bar.add_theme_stylebox_override("panel", sb)
	root.add_child(bar)
	xp_bar = _bar(Vector2(0, 0), 640, Color(0.85, 0.7, 0.35, 0.55))
	xp_bar.size.y = 2
	xp_bar.color = Color(0, 0, 0, 0)
	xp_bar.get_node("Fill").position = Vector2(1, 0)
	xp_bar.get_node("Fill").size.y = 1
	bar.add_child(xp_bar)
	hp_bar = _thin(Vector2(14, 13), 120, Color("b8443c"))
	bar.add_child(hp_bar)
	mp_bar = _thin(Vector2(14, 23), 80, Color("4f74c4"))
	bar.add_child(mp_bar)
	info = _label(Vector2(150, 11), "", 10)
	info.size = Vector2(476, 16)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_theme_color_override("font_color", Color(0.86, 0.74, 0.5))
	bar.add_child(info)

func _thin(pos: Vector2, w: float, col: Color) -> ColorRect:
	var b := _bar(pos, w, col)
	b.size.y = 4
	b.color = Color(0.12, 0.09, 0.08)
	var fill: ColorRect = b.get_node("Fill")
	fill.position = Vector2(0, 0)
	fill.size = Vector2(w, 4)
	b.set_meta("w", w)
	return b

## "file.ttf" or "file.ttf:600" (weight, for variable fonts) under res://fonts. Empty = Godot's default.
static func ui_font(spec: String) -> Font:
	if spec == "":
		return null
	var parts := spec.split(":")
	var f = load("res://fonts/" + parts[0])
	if f == null:
		return null
	if parts.size() > 1:
		var v := FontVariation.new()
		v.base_font = f
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): int(parts[1])}
		return v
	return f

func _build_dialogue() -> void:
	dlg = Panel.new()
	dlg.position = Vector2(20, 210)
	dlg.size = Vector2(600, 104)
	dlg.add_theme_stylebox_override("panel", _style(Color("f4e8d0"), Color("6e4527")))
	dlg.visible = false
	root.add_child(dlg)
	dlg_name = _label(Vector2(10, 4), "", 11)
	dlg_name.add_theme_color_override("font_color", Color("8c372b"))
	var title_f: Font = ui_font(OS.get_environment("BRAMBLE_TITLE_FONT"))
	if title_f == null:
		title_f = load("res://fonts/title.tres")   # Cinzel capitals for speaker names
	if title_f:
		dlg_name.add_theme_font_override("font", title_f)
		dlg_name.add_theme_font_size_override("font_size", 12)
	dlg.add_child(dlg_name)
	dlg_text = RichTextLabel.new()
	dlg_text.position = Vector2(10, 20)
	dlg_text.size = Vector2(580, 40)
	dlg_text.add_theme_color_override("default_color", Color("2b1f1a"))
	dlg_text.add_theme_font_size_override("normal_font_size", 13)
	dlg.add_child(dlg_text)
	dlg_choices = VBoxContainer.new()
	dlg_choices.position = Vector2(16, 56)
	dlg_choices.add_theme_constant_override("separation", 0)
	dlg.add_child(dlg_choices)
	bubble = preload("res://scripts/speech_bubble.gd").new()
	bubble.set_name_font(title_f)
	root.add_child(bubble)
	typing = dlg_text

func _build_menu() -> void:
	menu = Panel.new()
	menu.position = Vector2(80, 20)
	menu.size = Vector2(480, 292)
	menu.add_theme_stylebox_override("panel", _style(Color("f4e8d0"), Color("6e4527")))
	menu.visible = false
	root.add_child(menu)
	menu_title = _label(Vector2(12, 6), "", 13)
	menu_title.add_theme_color_override("font_color", Color("8c372b"))
	menu.add_child(menu_title)
	menu_list = VBoxContainer.new()
	menu_list.position = Vector2(14, 28)
	menu_list.add_theme_constant_override("separation", 1)
	menu.add_child(menu_list)
	menu_foot = _label(Vector2(12, 270), "", 9)
	menu_foot.add_theme_color_override("font_color", Color("6e4527"))
	menu.add_child(menu_foot)

# ---------------------------------------------------------------- cut scenes: letterbox bars and fades

var bar_top: ColorRect
var bar_bottom: ColorRect
var black: ColorRect
const BAR_H := 34.0

func _build_cinema() -> void:
	black = ColorRect.new()
	black.color = Color(0.03, 0.02, 0.02, 0.0)
	black.size = Vector2(640, 360)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_top = ColorRect.new()
	bar_bottom = ColorRect.new()
	for b in [bar_top, bar_bottom]:
		b.color = Color(0.03, 0.02, 0.02)
		b.size = Vector2(640, 0)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bottom.position.y = 360
	# under the dialogue box and menus, over the world and the status bar
	for n in [black, bar_top, bar_bottom]:
		root.add_child(n)
		root.move_child(n, dlg.get_index())

func letterbox(on: bool) -> void:
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	var h := BAR_H if on else 0.0
	tw.tween_property(bar_top, "size:y", h, 0.5)
	tw.tween_property(bar_bottom, "size:y", h, 0.5)
	tw.tween_property(bar_bottom, "position:y", 360.0 - h, 0.5)
	if not on and black.color.a > 0.0:
		fade(false, 0.6, Callable())   # a scene that ends in the dark fades back in

func fade(to_black: bool, seconds: float, done: Callable) -> void:
	var tw := create_tween()
	tw.tween_property(black, "color:a", 1.0 if to_black else 0.0, max(0.05, seconds))
	if done.is_valid():
		tw.tween_callback(done)

func _on_cue(_a: Dictionary) -> void:
	dlg.visible = false   # the last line has been read; the scene moves on
	bubble.visible = false

## A line is up and waiting for the player (in the box or in a bubble).
func talking() -> bool:
	return dlg.visible or bubble.visible

func blocking() -> bool:
	return menu.visible or dead

func set_location(map_name: String, _screen: String) -> void:
	# the place name shows when you arrive somewhere new, then fades away
	if loc_label.text != map_name:
		loc_label.text = map_name
		loc_label.modulate.a = 1.0
		var tw := create_tween()
		tw.tween_interval(2.5)
		tw.tween_property(loc_label, "modulate:a", 0.0, 1.2)

func refresh() -> void:
	if Game.s.is_empty():
		return
	_set_bar(hp_bar, Game.s.hp, Game.s.max_hp)
	_set_bar(mp_bar, Game.s.mp, Game.s.max_mp)
	_set_bar(xp_bar, Game.s.xp, Game.xp_to_next())
	mp_bar.visible = not Game.spells.is_empty()
	info.text = "Stat points to spend: %d   (I)" % Game.s.points if int(Game.s.points) > 0 else ""
	if menu.visible:
		_rebuild_menu()

func _process(delta: float) -> void:
	# toasts
	if toast_t > 0:
		toast_t -= delta
		toast.modulate.a = clamp(toast_t, 0, 1)
	elif not toasts.is_empty():
		toast.text = toasts.pop_front()
		toast_t = 2.2
	else:
		toast.text = ""
	toast.position.y = (dlg.position.y - 20 if dlg.position.y > 180 else 300) if dlg.visible else 300
	# typewriter
	if talking() and typing.visible_characters >= 0 and typing.visible_characters < full_chars:
		type_t += delta * 60
		typing.visible_characters = int(type_t)
		if typing.visible_characters >= full_chars:
			typing.visible_characters = -1
			bubble.queue_redraw()
	_choices_after_bubble()
	if bubble.visible:
		_place_bubble()

func _on_line(speaker: String, text: String, opts: Array) -> void:
	bubble.visible = false
	var who = null
	if speaker != "" and text != "" and Game.speech_style() == "bubble":
		who = find_speaker(speaker, Game.line_as)
	full_chars = text.length()
	type_t = 0
	choices = opts
	choice_i = 0
	pages = []
	if who != null:
		# spoken in a bubble over them; the bottom box only comes up for Wren's replies
		pages = bubble.paginate(text)
		page_i = 0
		page_who = who
		page_speaker = speaker
		dlg_name.text = ""
		dlg_text.text = ""
		_show_page()
		return
	dlg.visible = true
	dlg_name.text = speaker
	dlg_text.text = text.replace(" | ", " ").replace("|", " ")
	if Game.line_aside:
		dlg_text.add_theme_font_override("normal_font", preload("res://fonts/italic.tres"))
	else:
		dlg_text.remove_theme_font_override("normal_font")
	full_chars = dlg_text.text.length()
	typing = dlg_text
	typing.visible_characters = 0 if text != "" else -1
	_draw_choices()

## The bubble's current page. Wren's reply choices only come up with the last one.
func _show_page() -> void:
	var t: String = pages[page_i]
	var last := page_i >= pages.size() - 1
	dlg.visible = false   # reply choices wait until the bubble has finished saying its line
	bubble.show_line(page_speaker, t, page_who, Game.line_aside)
	bubble.more = not last
	if page_i > 0:
		bubble._pop = 1.0   # the next page of the same bubble: no pop-in
		bubble.scale = Vector2.ONE
		bubble.modulate.a = 1.0
	typing = bubble.label
	full_chars = t.length()
	type_t = 0
	typing.visible_characters = 0
	_draw_choices()
	_place_bubble()

## Who says a line called `speaker`: the person a line's tag names ("Woman [isolde]: ..."), Wren,
## the person Wren is talking to, or someone on this screen whose name or id matches ("Meg" finds
## "Meg Hedge", "Granny" finds "Granny Fennick"). Only people on the screen count; anyone else's lines
## go in the box at the bottom.
func find_speaker(speaker: String, as_id := "") -> Node2D:
	if world == null or world.player == null:
		return null
	var people: Array = _people_here()
	if Game.line_at != "":
		# "Marla [at hatch]: ..." hangs the bubble over a spot or thing, e.g. a voice from downstairs
		var mark = world.anchor_node(Game.line_at)
		return mark if mark != null and _on_screen(mark) else null
	if as_id != "":
		var hit = world.actor(as_id)
		if hit == null:
			for c in world.entities.get_children():   # anything with that id, e.g. someone lying in the road
				var ce = c.get("e")
				if ce is Dictionary and str(ce.get("id", "")) == as_id:
					hit = c
		return hit if hit != null and _on_screen(hit) else null
	var s := speaker.strip_edges().to_lower()
	var hero := str(Mods.start.get("player_name", "Wren")).to_lower()
	if s in [hero, "wren", "me"]:
		return world.player
	var t = Game.talker
	if t != null and is_instance_valid(t) and _on_screen(t) and _name_score(t, s) > 0:
		return t
	var best = null
	var best_score := 0
	for c in people:
		var sc := _name_score(c, s)
		if sc > best_score:
			best_score = sc
			best = c
	return best

func _name_score(c, s: String) -> int:
	var e: Dictionary = c.e
	var nm := str(e.get("name", "")).to_lower()
	if nm == s:
		return 3
	if str(e.get("id", "")).to_lower() == s:
		return 2
	if s in nm.split(" ", false) or nm in s.split(" ", false):
		return 1
	return 0

func _people_here() -> Array:
	var out: Array = []
	for c in world.entities.get_children():
		if c.get("kind") == "npc" and not c.is_queued_for_deletion() and c.visible and _on_screen(c):
			out.append(c)
	return out

func _on_screen(n: Node2D) -> bool:
	var p: Vector2 = n.get_global_transform_with_canvas().origin
	return p.x > -8 and p.x < 648 and p.y > 0 and p.y < 330

## Keep the bubble over its speaker, clear of the letterbox bars, the status bar and the reply box.
func _place_bubble() -> void:
	bubble.top_limit = bar_top.size.y + 2.0
	bubble.bottom_limit = min(318.0, 360.0 - bar_bottom.size.y - 2.0)
	bubble.avoid = Rect2(dlg.position, dlg.size) if dlg.visible else Rect2()
	var others: Array = _people_here()
	others.append(world.player)
	bubble.follow(others)

func _draw_choices() -> void:
	for c in dlg_choices.get_children():
		c.queue_free()
	for i in choices.size():
		var l := _label(Vector2.ZERO, ("> " if i == choice_i else "   ") + choices[i], 11)
		l.add_theme_color_override("font_color", Color("8c372b") if i == choice_i else Color("4c2f1b"))
		dlg_choices.add_child(l)
	var only_choices := dlg_text.text == "" and dlg_name.text == ""
	dlg_choices.position.y = 6 if only_choices else 56
	dlg.size.y = (12 if only_choices else 64) + 14 * choices.size()
	dlg.position.y = 314 - dlg.size.y
	# in a cut scene, keep the box off the action: if Wren is in the lower half, talk at the top
	if Game.in_cutscene and world and world.player and not bubble.visible:
		var on_screen: Vector2 = world.player.global_position - world.cam.position
		if on_screen.y > 170.0:
			dlg.position.y = BAR_H + 6.0

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		if not (event.is_echo() and (event.is_action("move_up") or event.is_action("move_down"))):
			return
	if dead:
		if event.is_action_pressed("interact") or event.is_action_pressed("attack"):
			dead = false
			menu.visible = false
			world.main.continue_game()
		get_viewport().set_input_as_handled()
		return
	if Game.in_dialogue and talking():
		_dialogue_input(event)
		get_viewport().set_input_as_handled()
		return
	if Game.busy() and not menu.visible:
		get_viewport().set_input_as_handled()   # a cut scene is playing
		return
	if menu.visible:
		_menu_input(event)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("inventory"):
		open_menu("inventory")
	elif event.is_action_pressed("quests"):
		open_menu("quests")
	elif event.is_action_pressed("menu"):
		open_menu("pause")
	elif event.is_action_pressed("quicksave"):
		if Game.can_save_anywhere():
			Game.save_game(1, world.player.global_position)
			Game.message.emit("Saved to slot 1.")
		else:
			Game.message.emit(str(Mods.start.get("save_hint", "You can only save at a save spot.")))
	elif event.is_action_pressed("quickload"):
		world.main.load_slot(1)
	else:
		return
	get_viewport().set_input_as_handled()

## Bubble lines: once the last page is fully typed (or skipped with Space/E), bring up Wren's replies.
func _choices_after_bubble() -> void:
	if not bubble.visible or dlg.visible or choices.is_empty() or page_i < pages.size() - 1:
		return
	if typing == bubble.label and typing.visible_characters < 0:
		dlg.visible = true

func _dialogue_input(event: InputEvent) -> void:
	if typing.visible_characters >= 0 and typing.visible_characters < full_chars:
		if event.is_action_pressed("interact") or event.is_action_pressed("attack"):
			typing.visible_characters = -1
			type_t = full_chars
			bubble.queue_redraw()
			_choices_after_bubble()
		return
	if page_i < pages.size() - 1:
		if event.is_action_pressed("interact") or event.is_action_pressed("attack"):
			page_i += 1
			_show_page()
		return
	if not choices.is_empty():
		if event.is_action_pressed("move_up"):
			choice_i = (choice_i - 1 + choices.size()) % choices.size()
			_draw_choices()
		elif event.is_action_pressed("move_down"):
			choice_i = (choice_i + 1) % choices.size()
			_draw_choices()
		elif event.is_action_pressed("interact") or event.is_action_pressed("attack"):
			Game.dialogue_advance(choice_i)
	elif event.is_action_pressed("interact") or event.is_action_pressed("attack"):
		Game.dialogue_advance(-1)

# ---------------------------------------------------------------- menus

func open_menu(kind: String) -> void:
	menu_kind = kind
	menu_i = 0
	menu.visible = true
	_rebuild_menu()

func open_shop(shop_id: String) -> void:
	menu_kind = "shop:" + shop_id
	menu_i = 0
	menu.visible = true
	_rebuild_menu()

func close_menu() -> void:
	menu.visible = false
	menu_kind = ""

func show_death() -> void:
	dead = true
	menu.visible = true
	menu_kind = "dead"
	menu_title.text = "You have died."
	for c in menu_list.get_children():
		c.queue_free()
	menu_list.add_child(_label(Vector2.ZERO, "Wren's rounds end here. Everything since your last save is lost.", 11))
	menu_foot.text = "[E] Load your last save"

func _row(text: String, action = null, enabled := true, style := "") -> Dictionary:
	return {"text": text, "action": action, "enabled": enabled, "style": style}

func _rebuild_menu() -> void:
	menu_rows = []
	var foot := "[Up/Down] choose   [E] select   [Esc] close"
	match menu_kind:
		"inventory":
			menu_title.text = "Wren   (Level %d)" % Game.s.level
			var pts := int(Game.s.points)
			menu_rows.append(_row("Strength  %d   (weapon damage)%s" % [Game.s["str"], "   [+]" if pts > 0 else ""], func(): Game.spend_point("str"), pts > 0))
			menu_rows.append(_row("Defense   %d   (less damage taken, more HP)%s" % [Game.s.def, "   [+]" if pts > 0 else ""], func(): Game.spend_point("def"), pts > 0))
			menu_rows.append(_row("Magic     %d   (spell power and MP)%s" % [Game.s.mag, "   [+]" if pts > 0 else ""], func(): Game.spend_point("mag"), pts > 0))
			menu_rows.append(_row("HP %d/%d   MP %d/%d   XP %d/%d   Gold %d   Points to spend: %d" % [Game.s.hp, Game.s.max_hp, Game.s.mp, Game.s.max_mp, Game.s.xp, Game.xp_to_next(), Game.s.gold, pts], null, false))
			if not Game.secrets.is_empty():
				menu_rows.append(_row("Secrets found: %d" % Game.secrets.size(), null, false))
			menu_rows.append(_row("-- Items --", null, false))
			var letters: Array = []
			for id in Game.inventory:
				var it := Mods.item(id)
				if it.get("type", "") == "letter":
					letters.append(id)
					continue
				var mark := "  (equipped)" if id == Game.weapon else ""
				var cnt := " x%d" % Game.inventory[id] if int(Game.inventory[id]) > 1 else ""
				menu_rows.append(_row("%s%s%s  -  %s" % [it.get("name", id), cnt, mark, it.get("desc", "")], func(): Game.use_item(id)))
			if not letters.is_empty():
				menu_rows.append(_row("-- Letters and notes (E to read) --", null, false))
				for id in letters:
					var it := Mods.item(id)
					menu_rows.append(_row("%s  -  %s" % [it.get("name", id), it.get("desc", "")], _read.bind(id)))
			menu_rows.append(_row("-- Spells --", null, false))
			for id in Game.spells:
				var sp := Mods.spell(id)
				var mark := "  (ready)" if id == Game.spell else ""
				menu_rows.append(_row("%s  %d MP%s  -  %s" % [sp.get("name", id), int(sp.get("mp", 1)), mark, sp.get("desc", "")], _set_spell.bind(id)))
		"quests":
			menu_title.text = "Journal"
			foot = "[Esc] close" if Game.journal.is_empty() else "[Up/Down] choose   [E] read   [Esc] close"
			# open jobs first, each with what to do next under it; finished ones after, faded
			for id in Game.quests:
				var q: Dictionary = Mods.data.quests.get(id, {})
				var st: Dictionary = Game.quests[id]
				if st.done:
					continue
				var stages: Array = q.get("stages", [])
				var line: String = stages[int(st.stage)] if int(st.stage) < stages.size() else ""
				menu_rows.append(_row(q.get("name", id), null, false, "quest"))
				if line != "":
					menu_rows.append(_row(line, null, false, "step"))
			for id in Game.quests:
				if Game.quests[id].done:
					menu_rows.append(_row(Mods.data.quests.get(id, {}).get("name", id) + "  (done)", null, false, "done"))
			if Game.quests.is_empty():
				menu_rows.append(_row("Nothing yet. Talk to people!", null, false))
			if not Game.journal.is_empty():
				menu_rows.append(_row("-- Letters and notes  (found %d of %d) --" % [Game.journal.size(), Game.journal_total()], null, false))
				for id in Game.journal:
					var it := Mods.item(id)
					var gone := "" if Game.inventory.has(id) else "  (no longer carried)"
					menu_rows.append(_row("%s%s" % [it.get("name", id), gone], _read.bind(id)))
		"pause":
			menu_title.text = "Paused"
			menu_rows.append(_row("Resume", func(): close_menu()))
			for i in ([1, 2, 3] if Game.can_save_anywhere() else []):
				menu_rows.append(_row("Save to slot %d%s" % [i, "  (overwrite)" if Game.has_save(i) else ""], _save_slot.bind(i)))
			for i in [1, 2, 3]:
				menu_rows.append(_row("Load slot %d" % i, _load_slot.bind(i), Game.has_save(i)))
			menu_rows.append(_row("Quit to title", _quit_title))
		"save":
			menu_title.text = save_prompt
			for i in [1, 2, 3]:
				menu_rows.append(_row("Save to slot %d%s" % [i, "  (overwrite)" if Game.has_save(i) else ""], _save_slot.bind(i)))
			menu_rows.append(_row("Not now", func(): close_menu()))
		_:
			if menu_kind.begins_with("shop:"):
				var shop: Dictionary = Mods.data.shops.get(menu_kind.substr(5), {})
				menu_title.text = "%s   (you have %d gold)" % [shop.get("name", "Shop"), Game.s.gold]
				for id in shop.get("items", []):
					var it := Mods.item(id)
					var price := int(it.get("price", 1))
					menu_rows.append(_row("%s  -  %d gold  -  %s" % [it.get("name", id), price, it.get("desc", "")], _buy.bind(id, price), int(Game.s.gold) >= price))
				foot = "[E] buy   [Esc] leave"
	menu_foot.text = foot
	# keep selection on a selectable row
	var sel := _selectable()
	if not sel.is_empty() and not sel.has(menu_i):
		menu_i = sel[0]
	for c in menu_list.get_children():
		c.queue_free()
	for i in menu_rows.size():
		var r: Dictionary = menu_rows[i]
		var l := _label(Vector2.ZERO, ("> " if i == menu_i and r.action != null else "  ") + r.text, 10)
		# long lines wrap inside the page instead of running off it
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = menu.size.x - 28.0
		var col := Color("2b1f1a")
		match r.get("style", ""):
			"quest":   # a job's name: dark, a touch bigger, with a little air above it
				l.text = r.text
				l.add_theme_font_size_override("font_size", 11)
				l.add_theme_color_override("font_color", Color("2b1f1a"))
				if menu_list.get_child_count() > 0:
					var gap := Control.new()
					gap.custom_minimum_size.y = 3
					menu_list.add_child(gap)
				menu_list.add_child(l)
				continue
			"step":    # what to do next, under its job: indented as a block, so wrapped lines line up
				var box := MarginContainer.new()
				box.add_theme_constant_override("margin_left", 14)
				l.text = r.text
				l.custom_minimum_size.x = menu.size.x - 42.0
				l.add_theme_font_override("font", preload("res://fonts/italic.tres"))
				l.add_theme_color_override("font_color", Color("6e4527"))
				box.add_child(l)
				menu_list.add_child(box)
				continue
			"done":
				l.text = r.text
				l.add_theme_color_override("font_color", Color("a08a70"))
				menu_list.add_child(l)
				continue
		if r.action == null and r.get("style", "") != "quest":
			col = Color("6e4527")
		elif not r.enabled:
			col = Color("a08a70")
		if i == menu_i and r.action != null:
			col = Color("8c372b")
		l.add_theme_color_override("font_color", col)
		menu_list.add_child(l)

func _selectable() -> Array:
	var out: Array = []
	for i in menu_rows.size():
		if menu_rows[i].action != null:
			out.append(i)
	return out

func _menu_input(event: InputEvent) -> void:
	var sel := _selectable()
	if event.is_action_pressed("menu") or (event.is_action_pressed("inventory") and menu_kind == "inventory") or (event.is_action_pressed("quests") and menu_kind == "quests"):
		close_menu()
		return
	if sel.is_empty():
		return
	var pos := sel.find(menu_i)
	if event.is_action_pressed("move_up"):
		menu_i = sel[(pos - 1 + sel.size()) % sel.size()]
		_rebuild_menu()
	elif event.is_action_pressed("move_down"):
		menu_i = sel[(pos + 1) % sel.size()]
		_rebuild_menu()
	elif event.is_action_pressed("interact") or event.is_action_pressed("attack"):
		var r: Dictionary = menu_rows[menu_i]
		if r.enabled and r.action != null:
			r.action.call()
			if menu.visible:
				_rebuild_menu()

func _read(id: String) -> void:
	close_menu()
	Game.read_letter(id)

func _set_spell(id: String) -> void:
	Game.spell = id
	Game.stats_changed.emit()

var save_prompt := "Save your progress"

func open_save(prompt: String) -> void:
	save_prompt = prompt
	open_menu("save")

func _save_slot(i: int) -> void:
	Game.save_game(i, world.player.global_position)
	Game.message.emit("Saved to slot %d." % i)
	close_menu()

func _load_slot(i: int) -> void:
	close_menu()
	world.main.load_slot(i)

func _quit_title() -> void:
	close_menu()
	world.main.show_title()

func _buy(id: String, price: int) -> void:
	if int(Game.s.gold) < price:
		Game.message.emit("Not enough gold.")
		return
	Game.s.gold = int(Game.s.gold) - price
	Game.give_item(id)
	Game.message.emit("Bought %s." % Mods.item(id).get("name", id))
