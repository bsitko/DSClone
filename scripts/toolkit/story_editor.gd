extends VBoxContainer
## The Story tab: where the game starts, the story files (Quill), an outline to jump around in, and
## a live check that points at mistakes as you type.

const Quill := preload("res://scripts/quill.gd")

signal status(text: String)
signal dirty_changed

var tk
var doc
var file := ""
var files_list: ItemList
var outline: ItemList
var code: CodeEdit
var problems: ItemList
var start_map: OptionButton
var start_spot: OptionButton
var find_box: LineEdit
var _check_timer: Timer
var _loading := false

const KEYWORDS := ["dialogue", "quest", "on", "if", "else", "end", "stage", "reward", "give", "take", "set", "clear",
	"add", "start", "complete", "learn", "heal", "notify", "shop", "warp", "talk", "play", "stop", "save", "and", "or",
	"not", "has", "flag", "knows", "active", "done", "started", "item", "gold", "xp", "points", "spell", "sound",
	"music", "ambience", "enter", "enter_map", "kill", "level"]

func _ready() -> void:
	# ---- where the game starts
	var top := HBoxContainer.new()
	add_child(top)
	top.add_child(_lbl("The game starts on map"))
	start_map = OptionButton.new()
	start_map.item_selected.connect(func(_i):
		_fill_spots()
		_save_start())
	top.add_child(start_map)
	top.add_child(_lbl("at spot"))
	start_spot = OptionButton.new()
	start_spot.item_selected.connect(func(_i): _save_start())
	top.add_child(start_spot)
	top.add_child(_button("Go to the opening scene", func(): goto_block("on start"), "The script that plays when a new game begins"))
	top.add_child(VSeparator.new())
	find_box = LineEdit.new()
	find_box.placeholder_text = "Find (Enter for next)"
	find_box.custom_minimum_size = Vector2(220, 0)
	find_box.text_submitted.connect(func(_t): find_next())
	top.add_child(find_box)
	top.add_child(_button("Quill help", func(): OS.shell_open("https://github.com/bsitko/DSClone/blob/main/docs/QUILL.md")))
	# ---- files and outline | code | problems
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	split.add_child(left)
	left.add_child(_title("Story files"))
	files_list = ItemList.new()
	files_list.custom_minimum_size = Vector2(0, 120)
	files_list.item_selected.connect(func(i): open_file(files_list.get_item_metadata(i)))
	left.add_child(files_list)
	left.add_child(_button("New story file", _new_file))
	left.add_child(_title("Outline"))
	outline = ItemList.new()
	outline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outline.item_selected.connect(func(i): _goto_line(outline.get_item_metadata(i)))
	left.add_child(outline)
	var right := VSplitContainer.new()
	split.add_child(right)
	code = CodeEdit.new()
	code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.gutters_draw_line_numbers = true
	code.indent_use_spaces = true
	code.indent_size = 4
	code.auto_brace_completion_enabled = true
	code.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	code.minimap_draw = true
	code.add_theme_font_size_override("font_size", 16)
	code.syntax_highlighter = preload("res://scripts/toolkit/quill_highlighter.gd").new()
	code.text_changed.connect(_on_text_changed)
	right.add_child(code)
	problems = ItemList.new()
	problems.custom_minimum_size = Vector2(0, 110)
	problems.item_activated.connect(func(i): _goto_line(problems.get_item_metadata(i)))
	problems.item_selected.connect(func(i): _goto_line(problems.get_item_metadata(i)))
	right.add_child(problems)
	_check_timer = Timer.new()
	_check_timer.one_shot = true
	_check_timer.wait_time = 0.6
	_check_timer.timeout.connect(check)
	add_child(_check_timer)

func _lbl(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l

func _title(t: String) -> Label:
	var l := _lbl(t)
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", Color("f2d48a"))
	return l

func _button(t: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b

# ---------------------------------------------------------------- files

func set_doc(d) -> void:
	doc = d
	files_list.clear()
	for rel in doc.story_files():
		files_list.add_item(rel + ("  (edited)" if doc.is_edited(rel) else ""))
		files_list.set_item_metadata(files_list.item_count - 1, rel)
	_fill_start()
	var fs: Array = doc.story_files()
	if fs.has(file):
		open_file(file)
	elif fs.size() > 0:
		open_file(fs[0])
	else:
		file = ""
		code.text = ""

func open_file(rel: String) -> void:
	if file != "" and file != rel and doc.texts.has(file):
		pass  # edits stay in memory until saved
	file = rel
	_loading = true
	code.text = doc.read_text(rel)
	code.clear_undo_history()
	_loading = false
	for i in files_list.item_count:
		if files_list.get_item_metadata(i) == rel:
			files_list.select(i)
	check()

func _new_file() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "New story file"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	box.add_child(_lbl("Name (e.g. chapter2):"))
	var le := LineEdit.new()
	le.text = "chapter2"
	box.add_child(le)
	dlg.confirmed.connect(func():
		var name: String = le.text.strip_edges().to_lower().replace(" ", "_")
		if name == "":
			return
		var rel := "story/%s.quill" % name
		if not doc.files.has(rel):
			doc.files[rel] = doc.write_path(rel)
			doc.set_text(rel, "# %s\n# Written in Quill. See the Quill help button for every command.\n\n" % name)
			dirty_changed.emit()
		set_doc(doc)
		open_file(rel)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()

func _on_text_changed() -> void:
	if _loading or file == "":
		return
	doc.set_text(file, code.text)
	dirty_changed.emit()
	_check_timer.start()

# ---------------------------------------------------------------- outline, checks, navigation

func check() -> void:
	outline.clear()
	problems.clear()
	for i in code.get_line_count():
		code.set_line_background_color(i, Color(0, 0, 0, 0))
	var lines := code.text.split("\n")
	for i in lines.size():
		var l: String = lines[i]
		if l.begins_with("dialogue ") or l.begins_with("quest ") or l.begins_with("on "):
			outline.add_item(l.strip_edges())
			outline.set_item_metadata(outline.item_count - 1, i)
			if l.begins_with("on start"):
				outline.set_item_custom_fg_color(outline.item_count - 1, Color("f2d48a"))
		elif l.begins_with("=="):
			outline.add_item("      " + l.strip_edges())
			outline.set_item_metadata(outline.item_count - 1, i)
	var q = Quill.new()
	q.parse(code.text, file)
	var re := RegEx.new()
	re.compile("line (\\d+): (.*)")
	for err in q.errors:
		var m := re.search(err)
		var line := int(m.get_string(1)) - 1 if m else 0
		problems.add_item("Line %d: %s" % [line + 1, m.get_string(2) if m else err])
		problems.set_item_metadata(problems.item_count - 1, line)
		problems.set_item_custom_fg_color(problems.item_count - 1, Color("ff8a7a"))
		if line < code.get_line_count():
			code.set_line_background_color(line, Color(0.6, 0.15, 0.1, 0.35))
	var warns := _check_names(code.text, q)
	for w in warns:
		problems.add_item("Line %d: %s" % [w[0] + 1, w[1]])
		problems.set_item_metadata(problems.item_count - 1, w[0])
		problems.set_item_custom_fg_color(problems.item_count - 1, Color("ffcf6a"))
		if w[0] < code.get_line_count():
			code.set_line_background_color(w[0], Color(0.55, 0.42, 0.05, 0.3))
	if q.errors.is_empty() and warns.is_empty():
		problems.add_item("No problems found in %s." % file.get_file())
		problems.set_item_metadata(0, code.get_caret_line())
		problems.set_item_custom_fg_color(0, Color("9cc77e"))
	status.emit("%s: %d problem%s." % [file.get_file(), q.errors.size(), "" if q.errors.size() == 1 else "s"] if not q.errors.is_empty() else "")

## Names that point at nothing: an item, quest, map, spell or conversation the game doesn't know.
## (The game would silently do nothing, which is hard to notice while playing.)
func _check_names(text: String, q) -> Array:
	var out: Array = []
	var d: Dictionary = Mods.data
	var quests: Dictionary = d.get("quests", {}).duplicate()
	var dialogue: Dictionary = d.get("dialogue", {}).duplicate()
	var parsed: Dictionary = q.parse(text, file)
	quests.merge(parsed.get("quests", {}))
	dialogue.merge(parsed.get("dialogue", {}))
	var checks := [
		["^\\s*(give|take) item (\\w+)", 2, d.get("items", {}), "There's no item called '%s' (items are listed in data.json)."],
		["\\bhas (\\w+)", 1, d.get("items", {}), "There's no item called '%s'.", true],
		["^\\s*(start|complete) quest (\\w+)", 2, quests, "There's no quest called '%s'."],
		["^\\s*quest (\\w+) stage", 1, quests, "There's no quest called '%s'."],
		["\\bquest (\\w+) (active|done|not started|stage)", 1, quests, "There's no quest called '%s'.", true],
		["^\\s*warp (\\w+)", 1, doc.maps, "There's no map called '%s'."],
		["^\\s*talk (\\w+)", 1, dialogue, "There's no conversation called '%s'."],
		["^\\s*learn spell (\\w+)", 1, d.get("spells", {}), "There's no spell called '%s'."],
		["\\bknows (\\w+)", 1, d.get("spells", {}), "There's no spell called '%s'.", true],
	]
	var lines := text.split("\n")
	for c in checks:
		var re := RegEx.new()
		re.compile(c[0])
		for i in lines.size():
			var l: String = lines[i]
			var st := l.strip_edges()
			if st.begins_with("#") or l.begins_with("quest "):
				continue
			# conditions only count on lines that test something, not in what people say
			if c.size() > 4 and not (st.begins_with("if ") or st.begins_with("else") or st.begins_with("*")):
				continue
			for m in re.search_all(l):
				var name := m.get_string(c[1])
				if not c[2].has(name):
					out.append([i, c[3] % name])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

func _goto_line(line: int) -> void:
	code.set_caret_line(line)
	code.set_caret_column(0)
	code.center_viewport_to_caret()
	code.grab_focus()

## Does a block like "on old_well" or "dialogue marla" exist in any story file?
func has_block(head: String) -> bool:
	for rel in doc.story_files():
		for l in doc.read_text(rel).split("\n"):
			var t: String = l.strip_edges()
			if t == head or t.begins_with(head + " "):
				return true
	return false

## Open a block, writing a starter one at the end of the main story file if it isn't there yet.
func open_or_create(head: String, starter: String) -> void:
	if not has_block(head):
		var files: Array = doc.story_files()
		var rel: String = files[0] if files.size() > 0 else "story/story.quill"
		if files.is_empty():
			doc.files[rel] = doc.write_path(rel)
		var text: String = doc.read_text(rel)
		if not text.ends_with("\n"):
			text += "\n"
		doc.set_text(rel, text + "\n" + starter.strip_edges() + "\n")
		if file == rel:
			_loading = true
			code.text = doc.texts[rel]
			_loading = false
		dirty_changed.emit()
		set_doc(doc)
		status.emit("Wrote a starter script for you. Change the lines, then Save.")
	goto_block(head)

## Jump to a block like "on start" or "dialogue marla", in whichever file has it.
func goto_block(head: String) -> void:
	for rel in doc.story_files():
		var lines: PackedStringArray = doc.read_text(rel).split("\n")
		for i in lines.size():
			var l: String = lines[i].strip_edges()
			if l == head or l.begins_with(head + " "):
				if rel != file:
					open_file(rel)
				_goto_line(i)
				return
	status.emit("Couldn't find '%s' in the story files." % head)

func find_next() -> void:
	var t := find_box.text
	if t == "":
		return
	var from_line := code.get_caret_line()
	var from_col := code.get_caret_column()
	var r := code.search(t, 0, from_line, from_col + 1)
	if r.x < 0:
		status.emit("Not found: " + t)
		return
	code.select(r.y, r.x, r.y, r.x + t.length())
	code.set_caret_line(r.y)
	code.set_caret_column(r.x + t.length())
	code.center_viewport_to_caret()

# ---------------------------------------------------------------- where the game starts (data.json "start")

func _start_file() -> String:
	for rel in doc.data_files():
		var d = JSON.parse_string(doc.read_text(rel))
		if typeof(d) == TYPE_DICTIONARY and d.has("start"):
			return rel
	return ""

func _fill_start() -> void:
	start_map.clear()
	var rel := _start_file()
	start_map.disabled = rel == ""
	start_spot.disabled = rel == ""
	if rel == "":
		return
	var st: Dictionary = JSON.parse_string(doc.read_text(rel)).start
	for mid in doc.map_ids():
		start_map.add_item(mid)
		if mid == str(st.get("map", "")):
			start_map.select(start_map.item_count - 1)
	_fill_spots(str(st.get("spawn", "start")))

func _fill_spots(cur := "") -> void:
	start_spot.clear()
	if start_map.item_count == 0:
		return
	var m: Dictionary = doc.get_map(start_map.get_item_text(start_map.selected))
	for s in m.get("spawns", {}):
		start_spot.add_item(s)
		if s == cur:
			start_spot.select(start_spot.item_count - 1)

func _save_start() -> void:
	var rel := _start_file()
	if rel == "" or start_map.item_count == 0 or start_spot.item_count == 0:
		return
	var d: Dictionary = JSON.parse_string(doc.read_text(rel))
	d.start.map = start_map.get_item_text(start_map.selected)
	d.start.spawn = start_spot.get_item_text(start_spot.selected)
	doc.set_text(rel, doc.dump(d) + "\n")
	Mods.start["map"] = d.start.map
	Mods.start["spawn"] = d.start.spawn
	dirty_changed.emit()
	status.emit("New games now start on %s at '%s'." % [d.start.map, d.start.spawn])

## Where a new game starts (the map editor's "New games start here" button).
func set_start(mid: String, spot: String) -> void:
	var rel := _start_file()
	if rel == "":
		status.emit("This story pack has no start section.")
		return
	var d: Dictionary = JSON.parse_string(doc.read_text(rel))
	d.start.map = mid
	d.start.spawn = spot
	doc.set_text(rel, doc.dump(d) + "\n")
	Mods.start["map"] = mid
	Mods.start["spawn"] = spot
	_fill_start()
	dirty_changed.emit()
	status.emit("New games now start on %s at '%s'." % [mid, spot])
