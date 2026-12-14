extends Node
## Title screen (New Game, Continue, Story Packs) and the switch into the world.

const World := preload("res://scripts/world.gd")
const Art := preload("res://scripts/art.gd")

var world
var title: CanvasLayer
var rows: Array = []
var idx := 0
var mode := "main"   # main | packs
var list: VBoxContainer
var note: Label

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("2b1f1a"))
	var args := OS.get_cmdline_user_args()
	# the Bramblemoor Toolkit is this same program started as the map and story editor
	if OS.has_feature("toolkit") or "--toolkit" in args:
		get_tree().change_scene_to_file.call_deferred("res://scenes/toolkit.tscn")
		return
	show_title()
	# "Bramblemoor -- --new-game" skips the title screen (handy for testing builds and mods)
	# "--at=village:start" or "--at=village:12,5" drops straight into a map (the toolkit's Play here)
	for a in args:
		if a.begins_with("--at="):
			play_at.call_deferred(a.substr(5))
			# "--scene=stranger_arrives" plays that cut scene on arrival (the toolkit's Play this cut scene)
			for b in args:
				if b.begins_with("--scene="):
					(func(): Game.fire(b.substr(8))).call_deferred()
			return
	if "--new-game" in args:
		new_game.call_deferred()

func show_title() -> void:
	if world:
		world.queue_free()
		world = null
	if title:
		title.queue_free()
	title = CanvasLayer.new()
	add_child(title)
	var bg := TextureRect.new()
	bg.texture = _title_backdrop()
	bg.size = Vector2(640, 360)
	title.add_child(bg)
	var name_l := Label.new()
	name_l.text = "Bramblemoor"
	name_l.position = Vector2(0, 50)
	name_l.size = Vector2(640, 40)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_font_override("font", load("res://fonts/title.tres"))
	name_l.add_theme_font_size_override("font_size", 34)
	name_l.add_theme_color_override("font_color", Color("f6e7c1"))
	name_l.add_theme_color_override("font_outline_color", Color("4c2f1b"))
	name_l.add_theme_constant_override("outline_size", 10)
	title.add_child(name_l)
	var sub := Label.new()
	sub.text = "Return to Sender"
	sub.position = Vector2(0, 92)
	sub.size = Vector2(640, 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_outline_color", Color("4c2f1b"))
	sub.add_theme_constant_override("outline_size", 6)
	title.add_child(sub)
	var panel := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.91, 0.82, 0.93)
	sb.border_color = Color("6e4527")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(170, 140)
	panel.size = Vector2(300, 150)
	title.add_child(panel)
	list = VBoxContainer.new()
	list.position = Vector2(16, 10)
	panel.add_child(list)
	note = Label.new()
	note.position = Vector2(10, 300)
	note.size = Vector2(620, 56)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	note.add_theme_font_size_override("font_size", 9)
	note.add_theme_color_override("font_outline_color", Color.BLACK)
	note.add_theme_constant_override("outline_size", 4)
	title.add_child(note)
	mode = "main"
	idx = 0
	_rebuild()

func _title_backdrop() -> ImageTexture:
	# the pre-rendered village (the pond and Old Nell's cottage), softly darkened behind the menu
	var village: Texture2D = Mods.texture("main_story", "art/village/ground.jpg")
	if village:
		var full := village.get_image()
		var crop := full.get_region(Rect2i(0, min(560, max(0, full.get_height() - 720)), min(1280, full.get_width()), 720))
		crop.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		crop.convert(Image.FORMAT_RGBA8)
		for y in 360:
			for x in 640:
				var c := crop.get_pixel(x, y)
				crop.set_pixel(x, y, c.darkened(0.25))
		return ImageTexture.create_from_image(crop)
	var atlas: ImageTexture = Art.make_atlas()
	var src := atlas.get_image()
	var img := Image.create(640, 360, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for y in 12:
		for x in 20:
			var k := "."
			if y >= 9:
				k = "~"
			elif y == 8:
				k = "="
			elif (x < 3 or x > 16) and r.randf() < 0.6:
				k = "T"
			var v := 3 if r.randf() < 0.15 else r.randi_range(0, 2)
			img.blit_rect(src, Rect2i(v * 32, Art.kind_index(k) * 32, 32, 32), Vector2i(x * 32, y * 32))
	return ImageTexture.create_from_image(img)

func _rebuild() -> void:
	for c in list.get_children():
		c.queue_free()
	rows = []
	if mode == "main":
		rows.append(["New Game", new_game])
		var latest := _latest_slot()
		rows.append(["Continue" if latest > 0 else "Continue (no save yet)", _continue_pressed.bind(latest)])
		rows.append(["Story Packs (mods)", _set_mode.bind("packs")])
		rows.append(["Quit", func(): get_tree().quit()])
		note.text = "Arrows/WASD move   Space swing   K magic   E talk/open   I inventory   Q quests   Esc menu"
	else:
		for m in Mods.available:
			var on: bool = Mods.enabled.get(m.id, false)
			rows.append(["[%s] %s  v%s  by %s" % ["x" if on else " ", m.get("name", m.id), m.get("version", "1"), m.get("author", "?")], _toggle.bind(m.id)])
		rows.append(["Back", _set_mode.bind("main")])
		Mods.build()
		var errs: String = "\n".join(Mods.errors)
		note.text = ("Packs live in res://mods and %s\n" % ProjectSettings.globalize_path("user://mods")) + (("Problems: " + errs) if errs != "" else "All enabled packs loaded without errors.")
	for i in rows.size():
		var l := Label.new()
		l.text = ("> " if i == idx else "   ") + rows[i][0]
		l.add_theme_font_size_override("font_size", 12 if mode == "main" else 10)
		l.add_theme_color_override("font_color", Color("8c372b") if i == idx else Color("2b1f1a"))
		list.add_child(l)

func _toggle(id: String) -> void:
	Mods.enabled[id] = not Mods.enabled.get(id, false)
	Mods.save_config()
	_rebuild()

func _latest_slot() -> int:
	var best := 0
	var best_t := 0
	for i in [1, 2, 3]:
		var p := "%s/slot%d.json" % [Game.SAVE_DIR, i]
		if FileAccess.file_exists(p):
			var t := FileAccess.get_modified_time(p)
			if t > best_t:
				best_t = t
				best = i
	return best

func _unhandled_input(event: InputEvent) -> void:
	if title == null or not event.is_pressed():
		return
	if event.is_action_pressed("move_up"):
		idx = (idx - 1 + rows.size()) % rows.size()
		_rebuild()
	elif event.is_action_pressed("move_down"):
		idx = (idx + 1) % rows.size()
		_rebuild()
	elif event.is_action_pressed("interact") or event.is_action_pressed("attack"):
		rows[idx][1].call()

func _enter_world() -> void:
	if title:
		title.queue_free()
		title = null
	if world:
		world.queue_free()
	world = World.new()
	world.main = self
	add_child(world)

func new_game() -> void:
	Game.new_game()
	if Game.map_id == "":
		note.text = "Can't start: " + "\n".join(Mods.errors)
		return
	_enter_world()
	world.start(Game.map_id, Game.spawn_pos)
	Game.fire("start")

## Test play from the toolkit: a fresh game, but starting on the given map and spot, without the
## opening scene. "map:spawn_name" or "map:x,y" (tiles).
func play_at(where: String) -> void:
	Game.new_game()
	var parts := where.split(":")
	var mid := parts[0]
	if not Mods.data.maps.has(mid):
		note.text = "Can't start: there is no map called " + mid
		return
	Game.map_id = mid
	var spot := parts[1] if parts.size() > 1 else "start"
	if "," in spot:
		var xy := spot.split(",")
		Game.spawn_pos = Vector2((float(xy[0]) + 0.5) * 32.0, (float(xy[1]) + 0.5) * 32.0)
	else:
		Game.spawn_pos = Game._spawn_point(mid, spot)
	_enter_world()
	world.start(Game.map_id, Game.spawn_pos)

func load_slot(i: int) -> void:
	if not Game.load_game(i):
		Game.message.emit("Couldn't load slot %d." % i)
		return
	_enter_world()
	world.start(Game.map_id, Game.spawn_pos)

func continue_game() -> void:
	var latest := _latest_slot()
	if latest > 0:
		load_slot(latest)
	else:
		new_game()

func _set_mode(m: String) -> void:
	mode = m
	idx = 0
	_rebuild()

func _continue_pressed(slot: int) -> void:
	if slot > 0:
		load_slot(slot)
