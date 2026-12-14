extends Node
## Story engine: finds story packs (mods), reads their data and merges it into one registry.
## Built-in packs live in res://mods, player-installed packs in user://mods, and packs made or edited
## with the Bramblemoor Toolkit in a plain "mods" folder next to the game (see overlay_root()).
## Each pack is a folder with mod.json plus any number of .json and .quill files.
## A folder whose name matches a pack that is already found is an overlay: its files replace the
## pack's files of the same name (maps/village.json, story/chapter1.quill, art/...), and every other
## file still comes from the original. That is how the toolkit edits the main story without a rebuild.

const CATEGORIES := ["items", "spells", "enemies", "quests", "dialogue", "maps", "shops", "map_patches", "events", "sounds", "music"]
const Quill := preload("res://scripts/quill.gd")
const CONFIG_PATH := "user://mods.cfg"

var available: Array = []       # [{id, name, author, version, description, path, requires, is_story}]
var enabled: Dictionary = {}    # id -> bool
var data: Dictionary = {}       # category -> {id -> definition}
var start: Dictionary = {}      # start settings from the active story pack
var start_mod := ""
var _tex_cache: Dictionary = {}
var errors: Array = []

func _ready() -> void:
	scan()
	_load_config()

## Where the toolkit saves: the "mods" folder next to the game's .exe in a release build. Running
## from source it edits res://mods directly. "--mods=<folder>" (after "--") picks another folder.
static func overlay_root() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mods="):
			return a.substr(7).replace("\\", "/")
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir() + "/mods"
	return "res://mods"

func roots() -> Array:
	var out := ["res://mods", "user://mods"]
	var o := overlay_root()
	if not out.has(o):
		out.append(o)
	return out

func scan() -> void:
	available.clear()
	var by_folder := {}
	for root in roots():
		var dir := DirAccess.open(root)
		if dir == null:
			continue
		for folder in dir.get_directories():
			var path: String = root + "/" + folder
			var manifest = _read_json(path + "/mod.json")
			if by_folder.has(folder):
				# an overlay of a pack found earlier: its files win
				var base: Dictionary = by_folder[folder]
				base.layers.append(path)
				base["edited"] = true
				if typeof(manifest) == TYPE_DICTIONARY:
					for k in manifest:
						if k != "id":
							base[k] = manifest[k]
				continue
			if typeof(manifest) != TYPE_DICTIONARY:
				errors.append("%s: missing or broken mod.json" % path)
				continue
			manifest["path"] = path
			manifest["layers"] = [path]
			manifest["id"] = manifest.get("id", folder)
			if not manifest.has("requires"):
				manifest["requires"] = []
			by_folder[folder] = manifest
			available.append(manifest)
	available.sort_custom(func(a, b): return int(a.get("load_order", 100)) < int(b.get("load_order", 100)))

func _load_config() -> void:
	var cfg := ConfigFile.new()
	cfg.load(CONFIG_PATH)
	for m in available:
		enabled[m.id] = cfg.get_value("enabled", m.id, bool(m.get("enabled_by_default", true)))

func save_config() -> void:
	var cfg := ConfigFile.new()
	for id in enabled:
		cfg.set_value("enabled", id, enabled[id])
	cfg.save(CONFIG_PATH)

func get_manifest(id: String) -> Dictionary:
	for m in available:
		if m.id == id:
			return m
	return {}

## Merge every enabled pack, in load order. Later packs override earlier ones by id.
func build(active_ids: Array = []) -> void:
	errors.clear()
	data.clear()
	start = {}
	for c in CATEGORIES:
		data[c] = {}
	var ids: Array = active_ids
	if ids.is_empty():
		for m in available:
			if enabled.get(m.id, false):
				ids.append(m.id)
	for m in available:
		if not ids.has(m.id):
			continue
		var missing := false
		for req in m.requires:
			if not ids.has(req):
				errors.append("%s needs %s, which is not enabled" % [m.get("name", m.id), req])
				missing = true
		if missing:
			continue
		_load_pack(m)
	_apply_patches()
	if start.is_empty():
		errors.append("No story pack with a start section is enabled")

func active_ids() -> Array:
	var ids: Array = []
	for m in available:
		if enabled.get(m.id, false):
			ids.append(m.id)
	return ids

## The full path of a file inside a pack, taking overlays into account ("" if no layer has it).
func pack_file(mod_id: String, rel: String) -> String:
	var m := get_manifest(mod_id)
	var layers: Array = m.get("layers", ["res://mods/" + mod_id])
	for i in range(layers.size() - 1, -1, -1):
		var p: String = layers[i] + "/" + rel
		if FileAccess.file_exists(p):
			return p
	return layers[0] + "/" + rel

## Every story file of a pack as relative path -> full path, overlays replacing originals.
func pack_files(m: Dictionary) -> Dictionary:
	var out := {}
	for layer in m.get("layers", [m.path]):
		for file in _json_files(layer):
			out[file.substr(layer.length() + 1)] = file
	return out

func _load_pack(m: Dictionary) -> void:
	var files := pack_files(m)
	var rels := files.keys()
	rels.sort()
	for rel in rels:
		var file: String = files[rel]
		if rel == "mod.json":
			continue
		var d
		if file.ends_with(".quill"):
			var q = Quill.new()
			d = q.parse(FileAccess.get_file_as_string(file), file)
			errors.append_array(q.errors)
		else:
			d = _read_json(file)
		if typeof(d) != TYPE_DICTIONARY:
			errors.append("%s: not valid JSON" % file)
			continue
		for key in d:
			if key == "start":
				start = d.start
				start_mod = m.id
			elif key == "events":
				for ev in d[key]:
					if not data.events.has(ev):
						data.events[ev] = []
					data.events[ev].append_array(d[key][ev])
			elif key == "map_patches":
				for map_id in d[key]:
					if not data.map_patches.has(map_id):
						data.map_patches[map_id] = []
					data.map_patches[map_id].append(d[key][map_id])
			elif CATEGORIES.has(key):
				for id in d[key]:
					var def = d[key][id]
					if typeof(def) == TYPE_STRING and (key == "sounds" or key == "music"):
						def = {"file": def}
					if typeof(def) == TYPE_DICTIONARY:
						def["_mod"] = m.id
					data[key][id] = def
			else:
				errors.append("%s: unknown section '%s'" % [file, key])

func _apply_patches() -> void:
	for map_id in data.map_patches:
		if not data.maps.has(map_id):
			errors.append("Patch for unknown map '%s'" % map_id)
			continue
		for patch in data.map_patches[map_id]:
			for e in patch.get("entities", []):
				data.maps[map_id].entities.append(e)

func clear_caches() -> void:
	_tex_cache.clear()
	_audio_cache.clear()

func _json_files(path: String) -> Array:
	var out: Array = []
	var dir := DirAccess.open(path)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".json") or f.ends_with(".quill"):
			out.append(path + "/" + f)
	for sub in dir.get_directories():
		out.append_array(_json_files(path + "/" + sub))
	return out

func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if json.parse(text) != OK:
		errors.append("%s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data

func item(id: String) -> Dictionary:
	return data.items.get(id, {})

func spell(id: String) -> Dictionary:
	return data.spells.get(id, {})

## Loads a picture that ships inside a story pack, e.g. texture("art_test", "art/wren.png").
var _audio_cache := {}

## A sound or music track by name ("sounds" / "music" in a pack's JSON: name -> file, .ogg or .mp3).
## Later packs override earlier ones, so a mod can replace any of the main story's sounds.
func audio(kind: String, id: String) -> AudioStream:
	var def = data.get(kind, {}).get(id)
	if typeof(def) != TYPE_DICTIONARY:
		return null
	var path: String = pack_file(str(def.get("_mod", "")), str(def.file))
	if _audio_cache.has(path):
		return _audio_cache[path]
	var stream: AudioStream = null
	if path.get_extension().to_lower() == "ogg":
		stream = AudioStreamOggVorbis.load_from_file(path)
		if stream:
			stream.loop = kind == "music" or def.get("loop", false)
	elif path.get_extension().to_lower() == "mp3":
		var mp3 := AudioStreamMP3.new()
		mp3.data = FileAccess.get_file_as_bytes(path)
		mp3.loop = kind == "music" or def.get("loop", false)
		stream = mp3 if mp3.data.size() > 0 else null
	if stream == null:
		errors.append("Missing sound: " + path + " (use .ogg or .mp3)")
	_audio_cache[path] = stream
	return stream

func texture(mod_id: String, rel: String) -> Texture2D:
	var path: String = pack_file(mod_id, rel)
	if _tex_cache.has(path):
		return _tex_cache[path]
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		errors.append("Missing picture: " + path)
		return null
	# mipmaps let high-resolution renders shrink cleanly to the window size (see world.gd's filter)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	return tex

## Sets up a pre-rendered character sheet: square frames, 4 rows (down, up, left, right).
## Sheets can be rendered at any size; a 160 px frame (2x) is drawn at half size, a 240 px frame (3x)
## at a third, so characters always stand the same size in the game. Feet sit 24/160 of a frame up.
func apply_sheet(sprite: Sprite2D, tex: Texture2D, scale_mul := 1.0) -> void:
	sprite.texture = tex
	var fh := float(tex.get_height()) / 4.0
	sprite.vframes = 4
	sprite.hframes = max(1, int(round(float(tex.get_width()) / fh)))
	sprite.scale = Vector2.ONE * (80.0 / fh) * scale_mul
	sprite.offset = Vector2(0, -fh * 56.0 / 160.0)
