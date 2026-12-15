extends VBoxContainer
## The Story tab: where the game starts, the story files (Quill), an outline to jump around in, and
## a live check that points at mistakes as you type.

const Quill := preload("res://scripts/quill.gd")
const SpeechBubble := preload("res://scripts/speech_bubble.gd")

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
var speech_pick: OptionButton
var find_box: LineEdit
var _check_timer: Timer
var _loading := false

const KEYWORDS := ["dialogue", "quest", "on", "if", "else", "end", "stage", "reward", "give", "take", "set", "clear",
	"add", "start", "complete", "learn", "journal", "heal", "notify", "shop", "warp", "talk", "play", "stop", "save", "and", "or",
	"not", "has", "flag", "knows", "active", "done", "started", "item", "gold", "xp", "points", "spell", "sound",
	"music", "ambience", "enter", "enter_map", "kill", "level", "cutscene", "walk", "run", "to", "face", "turn",
	"wait", "pause", "fade", "out", "in", "time", "scene", "speech", "bubbles", "box", "meanwhile", "around", "through",
	"wander", "for", "at"]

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
	# ---- cut scenes: write the steps without remembering the words, and watch one play
	var cut := HBoxContainer.new()
	add_child(cut)
	cut.add_child(_lbl("Cut scenes:"))
	cut.add_child(_button("New cut scene…", _new_scene_dialog, "Write a new cut scene, and choose when it plays"))
	cut.add_child(_button("+ Walk…", _walk_dialog, "Someone walks (or runs) to a spot, a person, a thing or a tile"))
	cut.add_child(_button("+ Path…", _path_dialog, "Someone walks a path of stops and pauses, once or round and round"))
	cut.add_child(_button("+ Wander / stop…", _wander_dialog, "Let someone stroll about, stop them, or wait until they arrive"))
	cut.add_child(_button("+ Face…", func(): _who_dialog("face"), "Someone turns to face a direction or another person"))
	cut.add_child(_button("+ Wait", func(): insert_line("wait 1"), "A pause, in seconds"))
	cut.add_child(_button("+ Fade out", func(): insert_line("fade out 1"), "Fade to black (narration still shows)"))
	cut.add_child(_button("+ Fade in", func(): insert_line("fade in 1"), "Fade back from black"))
	cut.add_child(_button("+ Light…", _time_dialog, "Change the time of day (the light)"))
	cut.add_child(VSeparator.new())
	cut.add_child(_button("▶ Play this cut scene", _play_scene_dialog, "Start the game and play the 'on …' script the cursor is in"))
	# ---- speech: bubbles over people's heads, or the box at the bottom
	var talk := HBoxContainer.new()
	add_child(talk)
	talk.add_child(_lbl("Speech:  people talk in"))
	speech_pick = OptionButton.new()
	speech_pick.add_item("bubbles over their heads")
	speech_pick.add_item("the box at the bottom")
	speech_pick.tooltip_text = "How spoken lines show for the whole story. Narration (> lines), letters and Wren's reply choices always use the box at the bottom."
	speech_pick.item_selected.connect(func(_i): _save_speech())
	talk.add_child(speech_pick)
	talk.add_child(VSeparator.new())
	talk.add_child(_lbl("Change it for a scene:"))
	talk.add_child(_button("+ Bubbles from here", func(): insert_line("speech bubbles"), "From this line to the end of the scene or conversation, people talk in bubbles"))
	talk.add_child(_button("+ Box from here", func(): insert_line("speech box"), "From this line to the end of the scene or conversation, people talk in the bottom box"))
	talk.add_child(VSeparator.new())
	talk.add_child(_button("This line: say it from…", _say_from_dialog, "Hang the spoken line's bubble over a spot or a thing instead of the speaker (a voice from downstairs, behind a door…)"))
	talk.add_child(_button("This line: bubble / box", toggle_line_speech, "Put the spoken line the cursor is on in a bubble or in the box, whatever the rest of the scene does. Click again to switch, and once more to go back to normal"))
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
	_fill_speech()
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
	for p in _bubble_pages(Array(lines)):
		problems.add_item("Line %d: in a bubble this takes %d pages (Space for the next):  %s" % [p[0] + 1, p[1].size(), "  ▸  ".join(p[1].map(func(t): return "\"" + t + "\""))])
		problems.set_item_metadata(problems.item_count - 1, p[0])
		problems.set_item_custom_fg_color(problems.item_count - 1, Color("8fb8d8"))
		problems.set_item_tooltip(problems.item_count - 1, "Not a problem: a bubble holds about 3 lines, so longer lines go over several pages. Put a | in the line to choose where a page ends yourself.")
	status.emit("%s: %d problem%s." % [file.get_file(), q.errors.size(), "" if q.errors.size() == 1 else "s"] if not q.errors.is_empty() else "")

## Spoken lines too long for one speech bubble: [line index, pages]. Lines marked [box] are skipped.
func _bubble_pages(lines: Array) -> Array:
	var out: Array = []
	var re := RegEx.new()
	re.compile(Quill.SPEECH)
	for i in lines.size():
		var t: String = lines[i].strip_edges()
		if t.begins_with("#") or t.begins_with("notify") or t.begins_with("*"):
			continue
		var m := re.search(t)
		if m == null or m.get_string(2).split(" ", false).has("box"):
			continue
		var pages: Array = SpeechBubble.paginate(m.get_string(3))
		if pages.size() > 1:
			out.append([i, pages])
	return out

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
		["^\\s*journal (\\w+)", 1, d.get("items", {}), "There's no letter called '%s' (letters are items with \"type\": \"letter\")."],
		["^\\s*(start|complete) quest (\\w+)", 2, quests, "There's no quest called '%s'."],
		["^\\s*quest (\\w+) stage", 1, quests, "There's no quest called '%s'."],
		["\\bquest (\\w+) (active|done|not started|stage)", 1, quests, "There's no quest called '%s'.", true],
		["^\\s*warp (\\w+)", 1, doc.maps, "There's no map called '%s'."],
		["^\\s*talk (\\w+)", 1, dialogue, "There's no conversation called '%s'."],
		["^\\s*learn spell (\\w+)", 1, d.get("spells", {}), "There's no spell called '%s'."],
		["\\bknows (\\w+)", 1, d.get("spells", {}), "There's no spell called '%s'.", true],
		["^\\s*(?:meanwhile )?(walk|run|face|turn|wander|stop|wait for) (?!music\\b)(\\w+)", 2, _actor_ids(), "Nobody on any map has the id '%s' (cut scenes move people by their id, or 'wren')."],
		["^\\s*(?:meanwhile )?(walk|run) \\w+ to ([A-Za-z_]\\w*)\\s*$", 2, _spot_names(), "'%s' isn't an arrival spot, a person or a thing on any map."],
		["^\\s*play scene (\\w+)", 1, _event_names(parsed), "There's no 'on %s' script to play."],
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
	# walk kit around/through <stops>: every named stop has to be somewhere
	var path_re := RegEx.new()
	path_re.compile("^\\s*(?:meanwhile )?(?:walk|run) \\w+ (?:around|through) (.+)$")
	var places := _spot_names()
	for i in lines.size():
		var pm := path_re.search(lines[i])
		if pm == null:
			continue
		var pw := pm.get_string(1).split(" ", false)
		var k := 0
		while k < pw.size():
			var t := pw[k]
			if t in ["wait", "pause"]:
				k += 2
				continue
			if not (t.is_valid_int() or t.contains(",") or t in ["then", "and"] or places.has(t)):
				out.append([i, "'%s' isn't an arrival spot, a person, a thing or a tile (like 12,5) on any map." % t])
			k += 1
	# "Name [id]: ..." puts the bubble over that person (or thing): the id has to exist somewhere
	var ids := _actor_ids()
	for mid in doc.map_ids():
		for e in doc.get_map(mid).get("entities", []):
			if e.has("id"):
				ids[str(e.id)] = true
	var tag_re := RegEx.new()
	tag_re.compile("^\\s*[A-Za-z][A-Za-z0-9 '.\\-]{0,30}?\\s*\\[([A-Za-z0-9_ ]*)\\]:\\s")
	for i in lines.size():
		var tm := tag_re.search(lines[i])
		if tm == null:
			continue
		var tl := tm.get_string(1).split(" ", false)
		var k := 0
		while k < tl.size():
			var t := tl[k]
			if t == "at":
				var where := tl[k + 1] if k + 1 < tl.size() else ""
				if not _spot_names().has(where):
					out.append([i, "'%s' isn't an arrival spot, a person or a thing on any map ([at …] hangs the bubble over one)." % where])
				k += 2
				continue
			if not t in ["box", "bubble", "bubbles", "aside", "thinks", "self"] and not ids.has(t):
				out.append([i, "Nobody on any map has the id '%s' (write [box], [bubble], [aside], [at a spot], or a person's id)." % t])
			k += 1
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

## Ids that cut scenes can move: Wren, and every person on every map.
func _actor_ids() -> Dictionary:
	var out := {"wren": true, "player": true, "me": true, "hero": true}
	for mid in doc.map_ids():
		for e in doc.get_map(mid).get("entities", []):
			if e.get("type", "") == "npc" and e.has("id"):
				out[str(e.id)] = true
	return out

## Where a walk can go (and where a bubble can hang): any map's arrival spots, people and things.
func _spot_names() -> Dictionary:
	var out := _actor_ids()
	for mid in doc.map_ids():
		for sp in doc.get_map(mid).get("spawns", {}):
			out[sp] = true
		for t in _things(mid):
			out[t] = true
		for e in doc.get_map(mid).get("entities", []):
			if e.has("id"):
				out[str(e.id)] = true
	return out

func _event_names(parsed: Dictionary) -> Dictionary:
	var out := {}
	for k in Mods.data.get("events", {}):
		out[k] = true
	for k in parsed.get("events", {}):
		out[k] = true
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

# ---------------------------------------------------------------- speech: bubbles or the bottom box

func _fill_speech() -> void:
	var rel := _start_file()
	speech_pick.disabled = rel == ""
	if rel == "":
		return
	var st: Dictionary = JSON.parse_string(doc.read_text(rel)).start
	speech_pick.select(1 if str(st.get("speech", "bubbles")) == "box" else 0)

func _save_speech() -> void:
	var rel := _start_file()
	if rel == "":
		return
	var d: Dictionary = JSON.parse_string(doc.read_text(rel))
	d.start.speech = "box" if speech_pick.selected == 1 else "bubbles"
	doc.set_text(rel, doc.dump(d) + "\n")
	Mods.start["speech"] = d.start.speech
	dirty_changed.emit()
	status.emit("People now talk in %s. Narration, letters and Wren's choices stay in the box at the bottom." % speech_pick.get_item_text(speech_pick.selected))

## "Name: text" -> "Name [bubble]: text" -> "Name [box]: text" -> back to "Name: text". A person's id in
## the brackets (which person the bubble goes over, e.g. "Woman [isolde]:") is kept.
func toggle_line_speech() -> void:
	if file == "":
		status.emit("Open a story file first.")
		return
	var ln := code.get_caret_line()
	var line := code.get_line(ln)
	var re := RegEx.new()
	re.compile("^(\\s*)([A-Za-z][A-Za-z0-9 '.\\-]{0,30}?)\\s*(?:\\[([A-Za-z0-9_ ]*)\\])?:(\\s+.+)$")
	var m := re.search(line)
	if m == null or line.strip_edges().begins_with("notify") or line.strip_edges().begins_with("*"):
		status.emit("Put the cursor on a spoken line first (like  Marla: Hello.)")
		return
	var tags: Array = Array(m.get_string(3).split(" ", false))
	var now := "box" if tags.has("box") else ("bubble" if tags.has("bubble") or tags.has("bubbles") else "")
	tags = tags.filter(func(t): return not t in ["box", "bubble", "bubbles"])
	var nxt: String = {"": "bubble", "bubble": "box", "box": ""}[now]
	if nxt != "":
		tags.append(nxt)
	var tag := (" [%s]" % " ".join(tags)) if not tags.is_empty() else ""
	code.set_line(ln, m.get_string(1) + m.get_string(2) + tag + ":" + m.get_string(4))
	_on_text_changed()
	match nxt:
		"bubble":
			status.emit("This line is always in a bubble over %s." % m.get_string(2))
		"box":
			status.emit("This line is always in the box at the bottom.")
		_:
			status.emit("This line follows the scene and the story's setting again.")

# ---------------------------------------------------------------- cut scene helpers

## Put a line in at the cursor, indented like the line it follows.
func insert_line(text: String) -> void:
	if file == "":
		status.emit("Open a story file first.")
		return
	var ln := code.get_caret_line()
	var cur := code.get_line(ln)
	var ind := cur.length() - cur.strip_edges(true, false).length()
	if cur.strip_edges() == "":
		# a blank line: indent like the line above, or one step in under an 'on' line
		var above := code.get_line(ln - 1) if ln > 0 else ""
		ind = above.length() - above.strip_edges(true, false).length()
		var at := above.strip_edges()
		if above.begins_with("on ") or at.begins_with("if ") or at == "else" or at.begins_with("else if ") or at.begins_with("*"):
			ind += 4
		code.set_line(ln, " ".repeat(ind) + text)
		code.set_caret_column(code.get_line(ln).length())
	else:
		ind = max(ind, 4)
		code.insert_line_at(ln + 1, " ".repeat(ind) + text)
		code.set_caret_line(ln + 1)
		code.set_caret_column(code.get_line(ln + 1).length())
	code.grab_focus()
	_on_text_changed()

func _map_picker(box: VBoxContainer, on_change: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_lbl("Map:"))
	var ob := OptionButton.new()
	var cur: String = tk.maps.map_id if tk and tk.maps else ""
	for mid in doc.map_ids():
		ob.add_item(mid)
		if mid == cur:
			ob.select(ob.item_count - 1)
	if on_change.is_valid():
		ob.item_selected.connect(func(_i): on_change.call())
	row.add_child(ob)
	return ob

func _people(mid: String) -> Array:
	var out: Array = ["wren"]
	for e in doc.get_map(mid).get("entities", []):
		if e.get("type", "") == "npc" and e.has("id"):
			out.append(str(e.id))
	return out

func _fill(ob: OptionButton, items: Array) -> void:
	ob.clear()
	for it in items:
		ob.add_item(str(it))

## Things on a map a scene can walk people up to, or hang a bubble over: each prop, chest or sign by
## its id, its event, or what it is ("chamber_pot"). Names used by more than one thing pick the nearest.
func _things(mid: String) -> Array:
	var out: Array = []
	for e in doc.get_map(mid).get("entities", []):
		var t := str(e.get("type", ""))
		if t in ["npc", "warp", "trigger", "sprite", "enemy", ""]:
			continue
		for k in ["id", "event", "art"]:
			var v := str(e.get(k, ""))
			if v != "" and v != "none" and not out.has(v):
				out.append(v)
				break
	out.sort()
	return out

## Everything a walk can head for on a map, labelled so it's clear what's what.
func _places(mid: String, who := "") -> Array:
	var out: Array = []
	for s in doc.get_map(mid).get("spawns", {}):
		out.append(["⚑ " + s, s])
	for p in _people(mid):
		if p != who:
			out.append(["☺ " + p, p])
	for t in _things(mid):
		out.append(["▣ " + t, t])
	out.append(["✛ a tile (x, y)…", "@tile"])
	return out

func _fill_places(ob: OptionButton, items: Array) -> void:
	ob.clear()
	for it in items:
		ob.add_item(it[0])
		ob.set_item_metadata(ob.item_count - 1, it[1])

func _tile_row(box: Control) -> Array:
	var row := HBoxContainer.new()
	row.add_child(_lbl("Tile  x"))
	var tx := SpinBox.new()
	tx.max_value = 400
	row.add_child(tx)
	row.add_child(_lbl("y"))
	var ty := SpinBox.new()
	ty.max_value = 400
	row.add_child(ty)
	var tip := _lbl("(the Map tab shows the tile under the mouse)")
	tip.add_theme_color_override("font_color", Color("b8ad98"))
	row.add_child(tip)
	box.add_child(row)
	return [row, tx, ty]

func _tip(box: Control, t: String) -> void:
	var l := _lbl(t)
	l.add_theme_color_override("font_color", Color("b8ad98"))
	box.add_child(l)

## + Walk…: who walks (or runs) where, and whether the scene waits for them.
func _walk_dialog() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Walk someone somewhere"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	var maps_ob := _map_picker(box, Callable())
	var who := OptionButton.new()
	var to := OptionButton.new()
	var r1 := HBoxContainer.new()
	r1.add_child(_lbl("Who:"))
	r1.add_child(who)
	box.add_child(r1)
	var r2 := HBoxContainer.new()
	r2.add_child(_lbl("To:"))
	r2.add_child(to)
	box.add_child(r2)
	var tile: Array = _tile_row(box)
	var running := CheckBox.new()
	running.text = "Run instead of walk"
	box.add_child(running)
	var meanwhile := CheckBox.new()
	meanwhile.text = "Don't wait for them: the scene carries on while they walk (meanwhile)"
	box.add_child(meanwhile)
	_tip(box, "⚑ arrival spots are marks you place and drag on the Map tab. ☺ people and ▣ things:\nthey walk up to the nearest free side and turn to face it. Everyone finds their way round furniture.")
	var refill := func():
		if maps_ob.item_count == 0:
			return
		var mid := maps_ob.get_item_text(maps_ob.selected)
		_fill(who, _people(mid))
		_fill_places(to, _places(mid))
		tile[0].visible = to.get_item_metadata(to.selected) == "@tile"
	maps_ob.item_selected.connect(func(_i): refill.call())
	to.item_selected.connect(func(_i): tile[0].visible = to.get_item_metadata(to.selected) == "@tile")
	refill.call()
	dlg.confirmed.connect(func():
		if who.item_count > 0 and to.item_count > 0:
			var t: String = to.get_item_metadata(to.selected)
			if t == "@tile":
				t = "%d %d" % [int(tile[1].value), int(tile[2].value)]
			insert_line("%s%s %s to %s" % ["meanwhile " if meanwhile.button_pressed else "", "run" if running.button_pressed else "walk",
				who.get_item_text(who.selected), t])
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(560, 0))

## + Path…: a list of stops (marks, people, things, tiles) with pauses between, walked once or round
## and round. Like blocking an actor's moves for a film.
func _path_dialog() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Walk someone along a path"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	var maps_ob := _map_picker(box, Callable())
	var who := OptionButton.new()
	var r1 := HBoxContainer.new()
	r1.add_child(_lbl("Who:"))
	r1.add_child(who)
	box.add_child(r1)
	var stops := ItemList.new()
	stops.custom_minimum_size = Vector2(0, 150)
	box.add_child(_lbl("Stops, in order:"))
	box.add_child(stops)
	var add_row := HBoxContainer.new()
	box.add_child(add_row)
	var place := OptionButton.new()
	add_row.add_child(place)
	var tile: Array = _tile_row(box)
	var add_btn := _button("Add stop", func():
		if place.item_count == 0:
			return
		var t: String = place.get_item_metadata(place.selected)
		if t == "@tile":
			t = "%d,%d" % [int(tile[1].value), int(tile[2].value)]
		stops.add_item(t))
	add_row.add_child(add_btn)
	add_row.add_child(VSeparator.new())
	add_row.add_child(_lbl("Pause"))
	var secs := SpinBox.new()
	secs.min_value = 0.1
	secs.max_value = 60
	secs.step = 0.1
	secs.value = 2
	secs.suffix = "s"
	add_row.add_child(secs)
	add_row.add_child(_button("Add pause", func(): stops.add_item("wait %s" % str(snappedf(secs.value, 0.1)).trim_suffix(".0"))))
	add_row.add_child(_button("Remove", func():
		for i in stops.get_selected_items():
			stops.remove_item(i)))
	var mode := OptionButton.new()
	mode.add_item("Round and round until the scene says stop (around)")
	mode.add_item("Once, from the first stop to the last (through)")
	box.add_child(mode)
	var running := CheckBox.new()
	running.text = "Run instead of walk"
	box.add_child(running)
	var meanwhile := CheckBox.new()
	meanwhile.text = "Don't wait for them: the scene carries on while they walk (meanwhile)"
	box.add_child(meanwhile)
	mode.item_selected.connect(func(i): meanwhile.visible = i == 1)
	meanwhile.visible = false
	_tip(box, "A path round and round never holds the scene up: they keep at it while people talk,\nuntil 'stop <who>' or Wren leaves the map. Add a pause to have them stand a moment before moving on.")
	var refill := func():
		if maps_ob.item_count == 0:
			return
		var mid := maps_ob.get_item_text(maps_ob.selected)
		_fill(who, _people(mid))
		_fill_places(place, _places(mid))
		tile[0].visible = place.get_item_metadata(place.selected) == "@tile"
	maps_ob.item_selected.connect(func(_i): refill.call())
	place.item_selected.connect(func(_i): tile[0].visible = place.get_item_metadata(place.selected) == "@tile")
	refill.call()
	dlg.confirmed.connect(func():
		if who.item_count > 0 and stops.item_count > 0:
			var parts: Array = []
			for i in stops.item_count:
				parts.append(stops.get_item_text(i))
			var line := "%s %s %s %s" % ["run" if running.button_pressed else "walk", who.get_item_text(who.selected),
				"around" if mode.selected == 0 else "through", " ".join(parts)]
			if mode.selected == 1 and meanwhile.button_pressed:
				line = "meanwhile " + line
			insert_line(line)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(640, 0))

## + Wander / stop…: let someone stroll about, stop them, or wait until they get where they're going.
func _wander_dialog() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Wander, stop, or wait for someone"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	var maps_ob := _map_picker(box, Callable())
	var who := OptionButton.new()
	var r1 := HBoxContainer.new()
	r1.add_child(_lbl("Who:"))
	r1.add_child(who)
	box.add_child(r1)
	var what := OptionButton.new()
	what.add_item("Wander about, up to this many tiles from where they are")
	what.add_item("Stop: stand still (ends a path or wandering)")
	what.add_item("Wait for them: hold the scene until they get where they're going")
	box.add_child(what)
	var tiles := SpinBox.new()
	tiles.min_value = 1
	tiles.max_value = 10
	tiles.value = 2
	tiles.suffix = "tiles"
	box.add_child(tiles)
	what.item_selected.connect(func(i): tiles.visible = i == 0)
	var refill := func():
		if maps_ob.item_count > 0:
			_fill(who, _people(maps_ob.get_item_text(maps_ob.selected)))
	maps_ob.item_selected.connect(func(_i): refill.call())
	refill.call()
	dlg.confirmed.connect(func():
		if who.item_count > 0:
			var w := who.get_item_text(who.selected)
			match what.selected:
				0:
					insert_line("wander %s %d" % [w, int(tiles.value)])
				1:
					insert_line("stop " + w)
				2:
					insert_line("wait for " + w)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(480, 0))

## This line: say it from…: hang the spoken line's bubble over a spot or a thing instead of the
## speaker, e.g. Marla shouting up through the hatch from downstairs.
func _say_from_dialog() -> void:
	if file == "":
		status.emit("Open a story file first.")
		return
	var ln := code.get_caret_line()
	var line := code.get_line(ln)
	var re := RegEx.new()
	re.compile("^(\\s*)([A-Za-z][A-Za-z0-9 '.\\-]{0,30}?)\\s*(?:\\[([A-Za-z0-9_ ]*)\\])?:(\\s+.+)$")
	var m := re.search(line)
	if m == null or line.strip_edges().begins_with("notify") or line.strip_edges().begins_with("*"):
		status.emit("Put the cursor on a spoken line first (like  Marla: Wren! Get down here!)")
		return
	var dlg := ConfirmationDialog.new()
	dlg.title = "Where does %s's voice come from?" % m.get_string(2)
	var box := VBoxContainer.new()
	dlg.add_child(box)
	var maps_ob := _map_picker(box, Callable())
	var place := OptionButton.new()
	box.add_child(place)
	_tip(box, "The bubble hangs over this ⚑ spot or ▣ thing, with its tail pointing at it, even if the\nspeaker isn't on the screen. Pick 'over the speaker' to go back to normal.")
	var refill := func():
		var items: Array = [["over the speaker (normal)", ""]]
		if maps_ob.item_count > 0:
			var mid := maps_ob.get_item_text(maps_ob.selected)
			items.append_array(_places(mid).filter(func(p): return p[1] != "@tile"))
		_fill_places(place, items)
		var cur_tags := m.get_string(3).split(" ", false)
		var ai := cur_tags.find("at")
		var now: String = cur_tags[ai + 1] if ai >= 0 and ai + 1 < cur_tags.size() else ""
		for i in place.item_count:
			if now != "" and place.get_item_metadata(i) == now:
				place.select(i)
				return
		if place.item_count > 1:
			place.select(1)
	maps_ob.item_selected.connect(func(_i): refill.call())
	refill.call()
	dlg.confirmed.connect(func():
		var tags: Array = Array(m.get_string(3).split(" ", false))
		var i := tags.find("at")
		if i >= 0:
			tags.remove_at(i)
			if i < tags.size():
				tags.remove_at(i)
		var at: String = place.get_item_metadata(place.selected)
		if at != "":
			tags.push_front(at)
			tags.push_front("at")
		var tag := (" [%s]" % " ".join(tags)) if not tags.is_empty() else ""
		code.set_line(ln, m.get_string(1) + m.get_string(2) + tag + ":" + m.get_string(4))
		_on_text_changed()
		status.emit(("%s's bubble now hangs over %s." % [m.get_string(2), at]) if at != "" else "The bubble goes over the speaker again.")
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(520, 0))

## + Face…: pick who, and where to or which way, from the map.
func _who_dialog(kind: String) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Walk someone somewhere" if kind == "walk" else "Turn someone"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	var who := OptionButton.new()
	var to := OptionButton.new()
	var running := CheckBox.new()
	var maps_ob := _map_picker(box, Callable())
	var r1 := HBoxContainer.new()
	box.add_child(r1)
	r1.add_child(_lbl("Who:"))
	r1.add_child(who)
	var r2 := HBoxContainer.new()
	box.add_child(r2)
	r2.add_child(_lbl("To:" if kind == "walk" else "Facing:"))
	r2.add_child(to)
	if kind == "walk":
		running.text = "Run instead of walk"
		box.add_child(running)
		var tip := _lbl("Walk targets are the map's arrival spots (the ⚑ markers you can add and drag on the map)\nor another person. People walk straight there.")
		tip.add_theme_color_override("font_color", Color("b8ad98"))
		box.add_child(tip)
	var refill := func():
		if maps_ob.item_count == 0:
			return
		var mid := maps_ob.get_item_text(maps_ob.selected)
		var people := _people(mid)
		_fill(who, people)
		if kind == "walk":
			var spots: Array = doc.get_map(mid).get("spawns", {}).keys()
			_fill(to, spots + people)
		else:
			_fill(to, ["down", "up", "left", "right"] + people)
	maps_ob.item_selected.connect(func(_i): refill.call())
	refill.call()
	dlg.confirmed.connect(func():
		if who.item_count > 0 and to.item_count > 0:
			var w := who.get_item_text(who.selected)
			var t := to.get_item_text(to.selected)
			if kind == "walk":
				insert_line("%s %s to %s" % ["run" if running.button_pressed else "walk", w, t])
			else:
				insert_line("face %s %s" % [w, t])
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(460, 0))

func _time_dialog() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Change the time of day"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	box.add_child(_lbl("The light eases into the new time over a few seconds.\nTimes and their colors are in data.json, under start → times."))
	var ob := OptionButton.new()
	ob.add_item("morning (plain daylight)")
	for t in Mods.start.get("times", {}):
		ob.add_item(t)
	box.add_child(ob)
	dlg.confirmed.connect(func():
		var t := ob.get_item_text(ob.selected)
		insert_line("time " + ("morning" if t.begins_with("morning") else t))
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered()

## New cut scene…: a named scene with a starter script, and when it plays.
func _new_scene_dialog() -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "New cut scene"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	box.add_child(_lbl("Name (one word, e.g. stranger_arrives):"))
	var le := LineEdit.new()
	le.text = "my_scene"
	box.add_child(le)
	box.add_child(_lbl("When does it play?"))
	var when := OptionButton.new()
	when.add_item("The first time Wren walks onto a screen")
	when.add_item("When something calls it (a story trigger, a thing's script, or 'play scene')")
	box.add_child(when)
	var screens := OptionButton.new()
	var maps_ob := _map_picker(box, Callable())
	box.add_child(screens)
	_fill_screens(screens, maps_ob.get_item_text(maps_ob.selected) if maps_ob.item_count > 0 else "")
	maps_ob.item_selected.connect(func(i): _fill_screens(screens, maps_ob.get_item_text(i)))
	when.item_selected.connect(func(i): screens.visible = i == 0)
	dlg.confirmed.connect(func():
		var name := le.text.strip_edges().to_lower().replace(" ", "_")
		if name == "":
			return
		var txt := ""
		if when.selected == 0 and screens.item_count > 0:
			var scr := screens.get_item_text(screens.selected)
			txt += "on enter %s\n    if not flag %s_seen\n        play scene %s\n\n" % [scr, name, name]
		txt += "on %s\n    set %s_seen\n    cutscene\n    > Something happens. Write what the player sees.\n    wait 1\n    Wren: Well, that happened.\n" % [name, name]
		open_or_create("on " + name, txt)
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(460, 0))

func _fill_screens(ob: OptionButton, mid: String) -> void:
	ob.clear()
	if mid == "":
		return
	var m: Dictionary = doc.get_map(mid)
	var named: Dictionary = m.get("screens", {})
	var tiles: Array = m.get("tiles", [])
	var sw := int(ceil(float(tiles[0].length()) / 20.0)) if tiles.size() > 0 else 1
	var sh := int(ceil(float(tiles.size()) / 10.0)) if tiles.size() > 0 else 1
	for y in sh:
		for x in sw:
			ob.add_item(str(named.get("%d,%d" % [x, y], "%s_%d_%d" % [mid, x, y])))

## The 'on …' script the cursor is in.
func _scene_at_caret() -> String:
	var ln := code.get_caret_line()
	while ln >= 0:
		var l := code.get_line(ln)
		if l.begins_with("on "):
			return l.substr(3).strip_edges().replace(" ", ":")
		if l.begins_with("dialogue ") or l.begins_with("quest "):
			return ""
		ln -= 1
	return ""

func _play_scene_dialog() -> void:
	var ev := _scene_at_caret()
	if ev == "":
		status.emit("Put the cursor inside an 'on …' script (a cut scene) first.")
		return
	var dlg := ConfirmationDialog.new()
	dlg.title = "Play '%s'" % ev.replace(":", " ")
	dlg.ok_button_text = "▶ Play"
	var box := VBoxContainer.new()
	dlg.add_child(box)
	box.add_child(_lbl("Start a fresh game here, then play the scene straight away:"))
	var spot := OptionButton.new()
	var maps_ob := _map_picker(box, Callable())
	maps_ob.item_selected.connect(func(i): _fill(spot, doc.get_map(maps_ob.get_item_text(i)).get("spawns", {}).keys()))
	var r := HBoxContainer.new()
	r.add_child(_lbl("Arrival spot:"))
	r.add_child(spot)
	box.add_child(r)
	if maps_ob.item_count > 0:
		_fill(spot, doc.get_map(maps_ob.get_item_text(maps_ob.selected)).get("spawns", {}).keys())
	var tip := _lbl("It's a fresh game, so anything the scene checks (quests, flags) starts empty.")
	tip.add_theme_color_override("font_color", Color("b8ad98"))
	box.add_child(tip)
	dlg.confirmed.connect(func():
		if maps_ob.item_count > 0 and spot.item_count > 0:
			tk._launch(["--at=%s:%s" % [maps_ob.get_item_text(maps_ob.selected), spot.get_item_text(spot.selected)], "--scene=" + ev])
		dlg.queue_free())
	dlg.canceled.connect(dlg.queue_free)
	add_child(dlg)
	dlg.popup_centered(Vector2i(420, 0))
