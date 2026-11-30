extends RefCounted
## The story pack open in the toolkit: its map files and story files. Files are read through any
## overlay (the newest copy wins) and always written to the overlay folder, Mods.overlay_root(),
## so the built-in pack inside the game is never touched and no rebuild is needed.

var manifest: Dictionary = {}
var id := ""
var folder := ""
var files: Dictionary = {}      # relative path -> full path it is read from
var map_files: Dictionary = {}  # relative path -> parsed JSON (with a "maps" section)
var maps: Dictionary = {}       # map id -> relative path of its file
var dirty: Dictionary = {}      # relative path -> true when it has unsaved changes
var texts: Dictionary = {}      # relative path -> edited story text not saved yet

func open(m: Dictionary) -> void:
	manifest = m
	id = m.id
	folder = str(m.layers[0]).get_file()
	files = Mods.pack_files(m)
	map_files.clear()
	maps.clear()
	dirty.clear()
	texts.clear()
	var rels := files.keys()
	rels.sort()
	for rel in rels:
		if not rel.ends_with(".json") or rel == "mod.json":
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(files[rel]))
		if typeof(d) == TYPE_DICTIONARY and d.has("maps"):
			map_files[rel] = d
			for mid in d.maps:
				maps[mid] = rel

func map_ids() -> Array:
	var out := maps.keys()
	out.sort()
	return out

func get_map(mid: String) -> Dictionary:
	return map_files[maps[mid]].maps[mid]

func touch_map(mid: String) -> void:
	dirty[maps[mid]] = true

func add_map(mid: String, m: Dictionary, rel := "") -> void:
	if rel == "":
		rel = "maps/%s.json" % mid
	if not map_files.has(rel):
		map_files[rel] = {"maps": {}}
	map_files[rel].maps[mid] = m
	maps[mid] = rel
	dirty[rel] = true

func story_files() -> Array:
	var out: Array = []
	for rel in files:
		if rel.ends_with(".quill"):
			out.append(rel)
	out.sort()
	return out

func data_files() -> Array:
	var out: Array = []
	for rel in files:
		if rel.ends_with(".json") and not map_files.has(rel):
			out.append(rel)
	out.sort()
	return out

func read_text(rel: String) -> String:
	if texts.has(rel):
		return texts[rel]
	if files.has(rel):
		return FileAccess.get_file_as_string(files[rel])
	return ""

func set_text(rel: String, text: String) -> void:
	texts[rel] = text
	dirty[rel] = true

func write_path(rel: String) -> String:
	return Mods.overlay_root() + "/" + folder + "/" + rel

## Is this file an edited copy (in the overlay folder) rather than the game's own?
func is_edited(rel: String) -> bool:
	return files.has(rel) and files[rel] == write_path(rel) and write_path(rel) != str(manifest.layers[0]) + "/" + rel

func save_all() -> Array:
	var errors: Array = []
	for rel in dirty.keys():
		var text: String
		if map_files.has(rel):
			text = dump(map_files[rel]) + "\n"
		elif texts.has(rel):
			text = texts[rel]
		else:
			continue
		var path := write_path(rel)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			errors.append("Couldn't write %s (%s)" % [path, error_string(FileAccess.get_open_error())])
			continue
		f.store_string(text)
		f.close()
		files[rel] = path
		texts.erase(rel)
	dirty.clear()
	return errors

## Re-read one map file from disk (after a bake rewrote it).
func reload_map_file(rel: String) -> void:
	var path := write_path(rel)
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(d) == TYPE_DICTIONARY and d.has("maps"):
		files[rel] = path
		map_files[rel] = d
		for mid in d.maps:
			maps[mid] = rel

## JSON the way the rest of the project writes it (one item per line, whole numbers without ".0",
## short lists of numbers kept on one line), so the files stay readable and diff nicely.
static func dump(v, level := 0) -> String:
	var pad := " ".repeat(level + 1)
	var end := " ".repeat(level)
	match typeof(v):
		TYPE_DICTIONARY:
			if v.is_empty():
				return "{}"
			var parts: Array = []
			for k in v:
				parts.append(pad + JSON.stringify(str(k)) + ": " + dump(v[k], level + 1))
			return "{\n" + ",\n".join(parts) + "\n" + end + "}"
		TYPE_ARRAY:
			if v.is_empty():
				return "[]"
			var simple: bool = v.size() <= 6
			for x in v:
				if not typeof(x) in [TYPE_INT, TYPE_FLOAT]:
					simple = false
			var parts: Array = []
			for x in v:
				parts.append(dump(x, level + 1))
			if simple:
				return "[" + ", ".join(parts) + "]"
			return "[\n" + pad + (",\n" + pad).join(parts) + "\n" + end + "]"
		TYPE_FLOAT:
			if is_finite(v) and v == floorf(v) and absf(v) < 1e15:
				return str(int(v))
			return str(snappedf(v, 0.0001))
		TYPE_INT:
			return str(v)
		TYPE_BOOL:
			return "true" if v else "false"
		TYPE_NIL:
			return "null"
		_:
			return JSON.stringify(str(v))
