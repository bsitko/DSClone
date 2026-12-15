extends RefCounted
## The pre-rendered asset palette (tools/render/palette.py): one picture per house, tree, prop and
## piece of furniture, in the game's look. The toolkit shows them; the game uses them to draw
## decorations on maps that were changed in the toolkit but not baked again yet.

const DIR := "res://toolkit/palette"

static var _meta = null
static var _tex := {}

static func meta() -> Dictionary:
	if _meta == null:
		_meta = {}
		var path := DIR + "/palette.json"
		if FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(d) == TYPE_DICTIONARY:
				_meta = d
	return _meta

static func has(name: String) -> bool:
	return meta().has(name)

static func info(name: String) -> Dictionary:
	return meta().get(name, {})

## The picture at full render size (2x: 64 px per tile). Draw it at half size.
static func texture(name: String) -> Texture2D:
	if _tex.has(name):
		return _tex[name]
	var tex: Texture2D = null
	var path := DIR + "/" + name + ".png"
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_tex[name] = tex
	return tex

## Where the picture goes, in game pixels (32 per tile), for something whose top-left tile is (x, y).
static func rect(name: String, x: float, y: float) -> Rect2:
	var tex := texture(name)
	var m := info(name)
	if tex == null:
		return Rect2(x * 32.0, y * 32.0, 32, 32)
	return Rect2(x * 32.0 + float(m.get("ox", 0)) / 2.0, y * 32.0 + float(m.get("oy", 0)) / 2.0,
		tex.get_width() / 2.0, tex.get_height() / 2.0)

## Tiles that are drawn as a pre-rendered piece in plain-art maps: trees and boulders.
static func tile_piece(ch: String, x: int, y: int) -> String:
	if ch == "T":
		var h := (x * 31 + y * 17) % 20
		var n := "tree_oak" if h < 9 else ("tree_beech" if h < 16 else "tree_birch")
		return n if has(n) else ""
	if ch == "R":
		return "boulder" if has("boulder") else ""
	if ch == "A":
		return "outcrop" if has("outcrop") else ""
	return ""
