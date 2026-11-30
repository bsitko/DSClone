extends AcceptDialog
## Bakes a map into the game's look with Blender on this computer (tools/render/bake.py), showing
## the render's progress. Blender is free: blender.org. The toolkit finds it on its own, or you can
## point it at blender.exe once and it remembers.

const CFG := "user://toolkit.cfg"

signal baked(map_id: String)

var tk
var map_id := ""
var map_file := ""
var pack_dir := ""
var blender_edit: LineEdit
var quick: CheckBox
var log_box: TextEdit
var start_btn: Button
var stop_btn: Button
var state: Label
var pid := -1
var pipe: FileAccess
var thread: Thread
var _lines: Array = []
var _mutex := Mutex.new()

func _ready() -> void:
	title = "Bake map"
	ok_button_text = "Close"
	min_size = Vector2i(820, 560)
	var box := VBoxContainer.new()
	add_child(box)
	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD
	intro.custom_minimum_size = Vector2(780, 0)
	intro.text = "Baking renders the map in 3D with Blender (free, from blender.org) and saves the pictures with your edits, so it plays in the full look. A one-screen room takes a few minutes; a big outdoor map can take half an hour or more on an ordinary PC. You can keep editing other maps meanwhile."
	box.add_child(intro)
	var row := HBoxContainer.new()
	box.add_child(row)
	var l := Label.new()
	l.text = "Blender:"
	row.add_child(l)
	blender_edit = LineEdit.new()
	blender_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blender_edit.placeholder_text = "Path to blender.exe (Blender 4.2 or newer)"
	blender_edit.text = _saved_blender()
	row.add_child(blender_edit)
	var browse := Button.new()
	browse.text = "Browse…"
	browse.pressed.connect(_browse)
	row.add_child(browse)
	var get := Button.new()
	get.text = "Get Blender"
	get.pressed.connect(func(): OS.shell_open("https://www.blender.org/download/"))
	row.add_child(get)
	quick = CheckBox.new()
	quick.text = "Quick bake (about 3x faster, a bit grainier: good for trying a layout)"
	box.add_child(quick)
	var row2 := HBoxContainer.new()
	box.add_child(row2)
	start_btn = Button.new()
	start_btn.text = "Start baking"
	start_btn.pressed.connect(start)
	row2.add_child(start_btn)
	stop_btn = Button.new()
	stop_btn.text = "Stop"
	stop_btn.disabled = true
	stop_btn.pressed.connect(stop)
	row2.add_child(stop_btn)
	state = Label.new()
	row2.add_child(state)
	log_box = TextEdit.new()
	log_box.editable = false
	log_box.custom_minimum_size = Vector2(780, 340)
	log_box.add_theme_font_size_override("font_size", 12)
	box.add_child(log_box)
	close_requested.connect(hide)

func setup(mid: String, file: String, pack: String) -> void:
	map_id = mid
	map_file = file
	pack_dir = pack
	title = "Bake map: " + mid
	if pid < 0:
		state.text = "Ready to bake '%s'." % mid
		log_box.text = ""

func _saved_blender() -> String:
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	var p: String = cfg.get_value("bake", "blender", "")
	if p != "" and FileAccess.file_exists(p):
		return p
	return find_blender()

static func find_blender() -> String:
	var candidates: Array = []
	if OS.get_name() == "Windows":
		for root in ["C:/Program Files/Blender Foundation", "C:/Program Files (x86)/Blender Foundation"]:
			var d := DirAccess.open(root)
			if d:
				var subs := d.get_directories()
				subs.sort()
				subs.reverse()   # newest version first
				for s in subs:
					candidates.append(root + "/" + s + "/blender.exe")
		var steam := "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe"
		candidates.append(steam)
	elif OS.get_name() == "macOS":
		candidates.append("/Applications/Blender.app/Contents/MacOS/Blender")
	else:
		candidates += ["/usr/bin/blender", "/usr/local/bin/blender", "/snap/bin/blender"]
	for c in candidates:
		if FileAccess.file_exists(c):
			return c
	return ""

func _browse() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.filters = PackedStringArray(["blender.exe, blender, Blender ; Blender"]) if OS.get_name() == "Windows" else PackedStringArray()
	fd.file_selected.connect(func(p):
		blender_edit.text = p
		fd.queue_free())
	fd.canceled.connect(fd.queue_free)
	add_child(fd)
	fd.popup_centered(Vector2i(800, 500))

## Where the render scripts are: a "render" folder next to the toolkit, or tools/render in the source.
static func render_dir() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir() + "/render"
	return ProjectSettings.globalize_path("res://tools/render")

func start() -> void:
	if pid >= 0:
		return
	var exe := blender_edit.text.strip_edges()
	var script := render_dir() + "/bake.py"
	var args: Array = []
	# BRAMBLEMOOR_BPY_PYTHON: a Python with the bpy module instead of Blender (how the cloud bakes)
	var py := OS.get_environment("BRAMBLEMOOR_BPY_PYTHON")
	if exe == "" and py != "":
		exe = py
		args = [script, pack_dir, map_file, map_id]
	else:
		if exe == "" or not FileAccess.file_exists(exe):
			state.text = "Blender wasn't found. Install it from blender.org, or Browse to blender.exe."
			return
		args = ["-b", "--python-exit-code", "1", "-P", script, "--", pack_dir, map_file, map_id]
	if quick.button_pressed:
		args.append("--quick")
	if not FileAccess.file_exists(script):
		state.text = "The render scripts are missing (%s)." % script
		return
	var cfg := ConfigFile.new()
	cfg.load(CFG)
	cfg.set_value("bake", "blender", blender_edit.text.strip_edges())
	cfg.save(CFG)
	log_box.text = "%s %s\n" % [exe, " ".join(args)]
	var r := OS.execute_with_pipe(exe, PackedStringArray(args))
	if r.is_empty():
		state.text = "Couldn't start Blender."
		return
	pid = int(r.pid)
	pipe = r.stdio
	thread = Thread.new()
	thread.start(_read_pipe.bind(r.stdio, r.stderr))
	start_btn.disabled = true
	stop_btn.disabled = false
	state.text = "Baking '%s'…" % map_id

func _read_pipe(out: FileAccess, err: FileAccess) -> void:
	while true:
		var line := out.get_line()
		if out.get_error() != OK and line == "":
			break
		_mutex.lock()
		_lines.append(line)
		_mutex.unlock()
	var rest := err.get_as_text()
	_mutex.lock()
	for l in rest.split("\n"):
		if l.strip_edges() != "":
			_lines.append(l)
	_mutex.unlock()

func _process(_d: float) -> void:
	_mutex.lock()
	var got := _lines.duplicate()
	_lines.clear()
	_mutex.unlock()
	for l in got:
		# Blender prints a line per render tile: keep the log to the parts that say something
		if l.begins_with("Fra:") or l.strip_edges() == "":
			continue
		log_box.text += l + "\n"
		if l.begins_with("BAKE") or l.begins_with("[") or l.begins_with("rendered") or l.begins_with("RENDERED"):
			state.text = l.substr(0, 90)
	if got.size() > 0:
		log_box.scroll_vertical = log_box.get_line_count()
	if pid >= 0 and not OS.is_process_running(pid):
		var code := OS.get_process_exit_code(pid)
		pid = -1
		if thread and thread.is_started():
			thread.wait_to_finish()
		start_btn.disabled = false
		stop_btn.disabled = true
		if code == 0 and "BAKE" in log_box.text and "DONE" in log_box.text:
			state.text = "Done! '%s' now plays in the full look." % map_id
			baked.emit(map_id)
		else:
			state.text = "The bake stopped with an error (code %d). The log above says why." % code

func stop() -> void:
	if pid >= 0:
		OS.kill(pid)
		state.text = "Stopped."
