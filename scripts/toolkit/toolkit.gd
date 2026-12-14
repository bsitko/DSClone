extends Control
## The Bramblemoor Toolkit: a map editor and a story editor for story packs.
## Everything it saves goes to the "mods" folder next to the game, where it overrides the game's own
## files, so the game picks changes up the next time it starts. Nothing needs rebuilding.

const PackDoc := preload("res://scripts/toolkit/pack_doc.gd")
const MapEditor := preload("res://scripts/toolkit/map_editor.gd")
const StoryEditor := preload("res://scripts/toolkit/story_editor.gd")
const BakeWindow := preload("res://scripts/toolkit/bake_window.gd")
const TK := preload("res://scripts/toolkit/tk_theme.gd")

## The step-by-step guide to the toolkit, with pictures (a shared document, opens in the browser).
const GUIDE_URL := "https://claude.ai/artifact/7ykbnenfrkKsbyaywwXAAj"

var doc = PackDoc.new()
var pack_pick: OptionButton
var tabs: TabContainer
var maps: MapEditor
var story: StoryEditor
var save_btn: Button
var status_l: Label
var bake_win: BakeWindow

func _ready() -> void:
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	win.title = "Bramblemoor Toolkit"
	var screen := DisplayServer.screen_get_usable_rect(win.current_screen)
	win.size = Vector2i(mini(1600, screen.size.x - 40), mini(940, screen.size.y - 60))
	win.position = screen.position + (screen.size - win.size) / 2
	if not "--windowed" in OS.get_cmdline_user_args():
		win.mode = Window.MODE_MAXIMIZED   # fills the screen without hiding the taskbar
	win.min_size = Vector2i(1100, 650)
	theme = TK.make()
	get_tree().root.theme = theme   # dialogs too
	get_tree().auto_accept_quit = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = TK.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 6
	root.offset_right = -6
	root.offset_top = 4
	root.offset_bottom = -4
	add_child(root)
	# ---- top bar
	var bar := HBoxContainer.new()
	root.add_child(bar)
	var name_l := Label.new()
	name_l.text = "Bramblemoor Toolkit"
	name_l.add_theme_font_override("font", load("res://fonts/title.tres"))
	name_l.add_theme_font_size_override("font_size", 20)
	name_l.add_theme_color_override("font_color", Color("f2d48a"))
	bar.add_child(name_l)
	bar.add_child(VSeparator.new())
	var pl := Label.new()
	pl.text = "Story pack:"
	bar.add_child(pl)
	pack_pick = OptionButton.new()
	pack_pick.item_selected.connect(func(i): _open_pack(pack_pick.get_item_metadata(i)))
	bar.add_child(pack_pick)
	save_btn = _button("Save  (Ctrl+S)", save, "Save every change to the mods folder next to the game")
	bar.add_child(save_btn)
	bar.add_child(VSeparator.new())
	bar.add_child(_button("▶ Play from the start", play_from_start, "Save, then start a new game (with the opening scene)"))
	bar.add_child(_button("▶ Play this map", func(): play_at(maps.map_id, ""), "Save, then start on this map, at the selected spot or the middle of the screen you're looking at"))
	bar.add_child(_button("Bake this map…", open_bake, "Render the open map in the full 3D look with Blender"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	bar.add_child(_button("Open mods folder", func(): OS.shell_open(ProjectSettings.globalize_path(Mods.overlay_root())), "Where your edits are saved"))
	bar.add_child(_button("Help", _help, "How the toolkit works, and a link to the full guide with pictures"))
	# ---- tabs
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	maps = MapEditor.new()
	maps.name = "Maps"
	maps.tk = self
	tabs.add_child(maps)
	story = StoryEditor.new()
	story.name = "Story"
	story.tk = self
	tabs.add_child(story)
	for ed in [maps, story]:
		ed.status.connect(set_status)
		ed.dirty_changed.connect(_update_title)
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", TK.box(Color("17120f"), TK.EDGE, 4, 4))
	root.add_child(sp)
	status_l = Label.new()
	status_l.add_theme_color_override("font_color", Color("d8cfc0"))
	status_l.add_theme_font_size_override("font_size", 14)
	status_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sp.add_child(status_l)
	bake_win = BakeWindow.new()
	bake_win.tk = self
	bake_win.baked.connect(_on_baked)
	add_child(bake_win)
	bake_win.hide()
	# ---- packs
	Mods.scan()
	Mods._load_config()
	for m in Mods.available:
		pack_pick.add_item(str(m.get("name", m.id)))
		pack_pick.set_item_metadata(pack_pick.item_count - 1, m.id)
	var first := 0
	for i in pack_pick.item_count:
		if pack_pick.get_item_metadata(i) == "main_story":
			first = i
	if pack_pick.item_count > 0:
		pack_pick.select(first)
		_open_pack(pack_pick.get_item_metadata(first))
	set_status("Edits are saved to %s and override the game's own files. Nothing needs rebuilding." % ProjectSettings.globalize_path(Mods.overlay_root()))

func _button(t: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b

func set_status(t: String) -> void:
	if t != "":
		status_l.text = t

func _open_pack(id: String) -> void:
	# load every enabled pack (and this one) so people, creatures and dialogue names are known
	var ids: Array = Mods.active_ids()
	if not ids.has(id):
		ids.append(id)
	for r in Mods.get_manifest(id).get("requires", []):
		if not ids.has(r):
			ids.append(r)
	Mods.build(ids)
	doc.open(Mods.get_manifest(id))
	maps.set_doc(doc)
	story.set_doc(doc)
	_update_title()

func _update_title() -> void:
	var n: int = doc.dirty.size()
	get_window().title = "Bramblemoor Toolkit" + ("  •  %d unsaved file%s" % [n, "" if n == 1 else "s"] if n > 0 else "")
	save_btn.text = "Save  (Ctrl+S)" + ("  •  %d unsaved" % n if n > 0 else "")
	save_btn.add_theme_color_override("font_color", TK.GOLD if n > 0 else TK.TEXT)

func save() -> bool:
	var n: int = doc.dirty.size()
	var errs: Array = doc.save_all()
	_update_title()
	if not errs.is_empty():
		set_status("Couldn't save: " + "; ".join(errs))
		return false
	if n > 0:
		set_status("Saved %d file%s to %s." % [n, "" if n == 1 else "s", ProjectSettings.globalize_path(Mods.overlay_root() + "/" + doc.folder)])
	# reload so the story editor's names and the palette reflect what was saved
	Mods.scan()
	Mods.build(Mods.active_ids() if Mods.active_ids().has(doc.id) else [doc.id])
	return true

func _shortcut_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and ev.ctrl_pressed and ev.keycode == KEY_S:
		save()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if doc.dirty.is_empty():
			get_tree().quit()
			return
		var dlg := ConfirmationDialog.new()
		dlg.dialog_text = "Save your changes before closing?"
		dlg.ok_button_text = "Save and close"
		dlg.add_button("Close without saving", true, "discard")
		dlg.confirmed.connect(func():
			if save():
				get_tree().quit())
		dlg.custom_action.connect(func(_a): get_tree().quit())
		add_child(dlg)
		dlg.popup_centered()

# ---------------------------------------------------------------- playing and baking

## How to start the game itself: the Bramblemoor program next to the toolkit, or Godot on the source.
func _game_command() -> Array:
	var extra: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mods="):
			extra.append(a)
	if OS.has_feature("template"):
		var dir := OS.get_executable_path().get_base_dir()
		for n in ["Bramblemoor.exe", "Bramblemoor.x86_64", "Bramblemoor"]:
			if FileAccess.file_exists(dir + "/" + n):
				return [dir + "/" + n, ["--"] + extra]
		return []
	return [OS.get_executable_path(), ["--path", ProjectSettings.globalize_path("res://"), "--"] + extra]

func _launch(user_args: Array) -> void:
	if not save():
		return
	var cmd := _game_command()
	if cmd.is_empty():
		set_status("Couldn't find Bramblemoor next to the toolkit. Keep both in the same folder.")
		return
	var args: Array = cmd[1] + user_args
	OS.create_process(cmd[0], PackedStringArray(args))
	set_status("Started the game. Close it and come back to keep editing (the toolkit stays open).")

func play_from_start() -> void:
	_launch(["--new-game"])

## Start on a map: at a named spot, or (spot "") at the selected thing or the screen in view.
func play_at(mid: String, spot: String) -> void:
	if mid == "":
		return
	if spot == "":
		var c = maps.canvas
		var t: Vector2i
		if c.selected >= 0:
			var e: Dictionary = maps.map.entities[c.selected]
			t = Vector2i(int(e.get("x", 0)), int(e.get("y", 0)) + 1)
		else:
			t = c.tile_at(c.size / 2.0)
			t = Vector2i(clampi(t.x, 1, c.size_t.x - 2), clampi(t.y, 1, c.size_t.y - 2))
		spot = "%d,%d" % [t.x, t.y]
	_launch(["--at=%s:%s" % [mid, spot]])

func open_bake() -> void:
	if maps.map_id == "":
		return
	var rel: String = doc.maps[maps.map_id]
	doc.dirty[rel] = true   # make sure the map file is in the mods folder, where the bake writes
	if not save():
		return
	bake_win.setup(maps.map_id, ProjectSettings.globalize_path(doc.write_path(rel)),
		ProjectSettings.globalize_path(Mods.overlay_root() + "/" + doc.folder))
	bake_win.popup_centered()

func _on_baked(mid: String) -> void:
	doc.reload_map_file(doc.maps[mid])
	Mods.clear_caches()
	maps.canvas.clear_cache()
	if maps.map_id == mid:
		maps.open_map(mid)
	maps.refresh_list()
	set_status("Baked %s." % mid)

func show_dialogue(id: String) -> void:
	tabs.current_tab = 1
	story.goto_block("dialogue " + id)

func _help() -> void:
	var dlg := AcceptDialog.new()
	dlg.title = "How the toolkit works"
	var l := Label.new()
	l.custom_minimum_size = Vector2(640, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.text = """MAPS
• Pick a map on the left. Wheel zooms, right-drag or middle-drag pans.
• Pick something in the Palette, then click on the map. Ground, trees, water and fences are tiles you paint; props, furniture, people and creatures are placed. Right-click or Esc goes back to Select.
• House: click to drop a cottage, or drag to size it. Door: click a cottage's door to make a room behind it (both ways are linked for you) or to send it to another map.
• Show: untick a layer (or press 1 to 5) to hide trees, buildings, props, people or markers and edit what's underneath. 0 shows everything.
• Grow: the arrows add a column or row of screens (20 x 10 tiles each) to that side.
• Select something to change it on the right (what it says, who a person talks to, when it appears). Del deletes, arrow keys nudge, Ctrl+Z undoes.

DRAFTS AND BAKING
• When you change the ground or buildings, the map becomes a draft: it plays straight away with simple art. Bake this map… renders it in the full look with Blender (free, blender.org). Big maps take a while.\n• Moving a prop keeps the baked picture: the prop shows as its own piece on top until you bake again.

STORY
• Story files are written in Quill. Problems show at the bottom as you type. Go to the opening scene jumps to 'on start'; the map and spot at the top set where a new game begins.

SAVING AND PLAYING
• Save writes your changes into the 'mods' folder next to the game. They override the game's own files. To undo everything, delete that folder.
• Play from the start starts a new game; Play this map starts right on the map you're editing."""
	dlg.add_child(l)
	dlg.ok_button_text = "Close"
	dlg.add_button("Open the full guide (with pictures)", true, "guide")
	dlg.custom_action.connect(func(action):
		if action == "guide":
			OS.shell_open(GUIDE_URL))
	add_child(dlg)
	dlg.popup_centered()
