extends RefCounted
## Keeps a baked map looking baked while you change it in the Toolkit.
##
## The baked ground picture (ground.jpg) has EVERYTHING painted into it: the ground, every house, tree,
## fence and prop, with their shadows. The tall things are also cut out as separate picture pieces
## (sprite entities: trees_3.png, house1.png, decor_7.png...) so people can walk behind them.
## So when something moves, its old copy would stay painted in the ground. Instead of throwing the
## whole picture away, the game and the Toolkit draw the baked picture and then cover just the spots that
## changed with plain tiles (a "patch"), and hide or trim the pieces that no longer match:
##   - "baked_tiles" on the map: the tiles as they were at the last bake (the Toolkit saves it on the first
##     change). Any tile that differs from it is patched.
##   - "patch" on the map: [x, y, w, h] tile boxes to cover, where a baked prop or piece of furniture was
##     picked up (moved, copied over or deleted).
##   - a house piece moved with its cottage carries "moved": [dx, dy] tiles.
## Baking again (bake.py) throws all of this away and paints everything properly, shadows included.

const Palette := preload("res://scripts/palette.gd")
const T := 32.0
const HOUSE := ["r", "h", "w", "d", "m"]
const TREE_TILES := ["T", "R", "A", "n"]
const TALL := ["f", "j", "W", "Y", "C", "O", "G", "#"]   # fences and walls: cut out of their row piece
## Plain tiles are bright; over the baked picture they are toned down so a patch doesn't shout.
const PATCH_TINT := Color(0.6, 0.54, 0.5)
const PATCH_TINT_INSIDE := Color(0.72, 0.66, 0.6)
const COVERED := 0.22       # how much of a tile a piece must cover for the tile to count as under it

## image path -> {"img": Image of alpha at 8 game px a cell, "cell": game px per cell}
static var _alpha := {}

## Which layer a baked picture piece belongs to (as the Toolkit's Show row names them).
static func piece_layer(e: Dictionary) -> String:
	var n: String = str(e.get("image", "")).get_file()
	for pre in ["trees", "rocks", "outcrop", "slope"]:
		if n.begins_with(pre):
			return "trees"
	for pre in ["house", "castle", "walls", "tower", "gate", "fence"]:
		if n.begins_with(pre):
			return "buildings"
	return "props"

static func is_piece(e: Dictionary, map_id: String) -> bool:
	return e.get("type", "") == "sprite" and str(e.get("image", "")).begins_with("art/%s/" % map_id)

## Lies flat on the floor (rugs, runners, hatches): things stand on it.
static func is_flat(e: Dictionary) -> bool:
	return e.get("flat", false) or Palette.info(str(e.get("art", ""))).get("flat", false)

static func _alpha_of(mod_id: String, e: Dictionary) -> Dictionary:
	var path := str(e.get("image", ""))
	if _alpha.has(path):
		return _alpha[path]
	return _alpha_tex(path, Mods.texture(mod_id, path), float(e.get("scale", 0.5)))

static func _alpha_tex(path: String, tex: Texture2D, sc: float) -> Dictionary:
	if _alpha.has(path):
		return _alpha[path]
	var res := {}
	if tex:
		var img: Image = tex.get_image()
		if img.has_mipmaps():
			img.clear_mipmaps()
		if img.is_compressed():
			img.decompress()
		var w := float(img.get_width()) * sc
		var h := float(img.get_height()) * sc
		var cw := maxi(1, ceili(w / 8.0))
		var ch := maxi(1, ceili(h / 8.0))
		# halve with averaging (a box filter) while it's still twice the size, then the last small step
		while img.get_width() >= cw * 2 and img.get_height() >= ch * 2:
			img.shrink_x2()
		img.resize(cw, ch, Image.INTERPOLATE_BILINEAR)
		res = {"img": img, "cell": Vector2(w / cw, h / ch)}
	_alpha[path] = res
	return res

## The tiles a picture piece covers, if its top-left were at (px, py) game pixels.
static func coverage(mod_id: String, e: Dictionary, px: float, py: float) -> Dictionary:
	return _cover(_alpha_of(mod_id, e), px, py)

## The tiles a palette piece (a prop, a piece of furniture) covers when it stands at tile (x, y).
static func palette_coverage(art: String, x: float, y: float) -> Dictionary:
	var r := Palette.rect(art, x, y)
	return _cover(_alpha_tex("palette:" + art, Palette.texture(art), 0.5), r.position.x, r.position.y, 0.06)

static func _cover(a: Dictionary, px: float, py: float, need := COVERED) -> Dictionary:
	var out := {}
	if a.is_empty():
		return out
	var img: Image = a.img
	var cell: Vector2 = a.cell
	var per_tile := (T / cell.x) * (T / cell.y)
	var sums := {}
	for cy in img.get_height():
		for cx in img.get_width():
			var al := img.get_pixel(cx, cy).a
			if al < 0.05:
				continue
			var t := Vector2i(floori((px + (cx + 0.5) * cell.x) / T), floori((py + (cy + 0.5) * cell.y) / T))
			sums[t] = sums.get(t, 0.0) + al
	for t in sums:
		if sums[t] / per_tile >= need:
			out[t] = true
	return out

## Can this map show its baked picture with patches? (It has a picture, and if it has been changed
## since, the Toolkit kept a note of what it looked like.)
static func usable(map: Dictionary) -> bool:
	if not map.has("backdrop"):
		return false
	if map.get("draft", false):
		return map.has("baked_tiles")
	return true

## Works out what to cover and what to hide. layers: the Toolkit's Show row (all shown in the game).
## Returns {} when there is nothing to do.
## "patch": tile -> true, covered with plain tiles. "hide": entity index -> true, pieces not drawn.
## "clip": entity index -> [[x0, x1], ...] game-pixel columns cut out of a row of trees or a fence.
## "trees": tiles that need a palette tree or boulder (new ones). "ground_only": patched tiles drawn as
## plain ground because a house piece stands on them.
static func plan(map: Dictionary, map_id: String, mod_id: String, layers := {}) -> Dictionary:
	var out := {"patch": {}, "hide": {}, "clip": {}, "trees": [], "ground_only": {}}
	if not usable(map):
		return out
	var tiles: Array = map.get("tiles", [])
	if tiles.is_empty():
		return out
	var w: int = (tiles[0] as String).length()
	var h: int = tiles.size()
	var base: Array = map.get("baked_tiles", tiles)
	var ba: Array = map.get("baked_at", [0, 0])
	var at := Vector2i(int(ba[0]), int(ba[1]))
	var changed := {}
	for y in h:
		for x in w:
			if _base(base, at, Vector2i(x, y)) != str(tiles[y][x]):
				changed[Vector2i(x, y)] = true
	var patch: Dictionary = out.patch
	for t in changed:
		patch[t] = true
	for r in map.get("patch", []):
		for y in range(int(r[1]), int(r[1]) + int(r[3])):
			for x in range(int(r[0]), int(r[0]) + int(r[2])):
				patch[Vector2i(x, y)] = true
	var ents: Array = map.get("entities", [])
	var house_spots := {}     # tiles where a house piece still stands, now
	for i in ents.size():
		var e: Dictionary = ents[i]
		if not is_piece(e, map_id) or e.get("hidden", false):
			continue
		var layer := piece_layer(e)
		var px := float(e.get("x", 0))
		var py := float(e.get("y", 0))
		var mv: Array = e.get("moved", [0, 0])
		var off := Vector2i(int(mv[0]), int(mv[1]))
		if not layers.get(layer, true):
			out.hide[i] = true
			for t in coverage(mod_id, e, px - off.x * T, py - off.y * T):
				patch[t] = true
			continue
		var name := str(e.image).get_file()
		if name.begins_with("house"):
			# the cottage still matches its picture if every one of its tiles is still there (moved or not)
			var old := coverage(mod_id, e, px - off.x * T, py - off.y * T)
			var stale := false
			for t in old:
				var was := _base(base, at, t)
				if was in HOUSE:
					var n: Vector2i = t + off
					if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h or str(tiles[n.y][n.x]) != was:
						stale = true
						break
			if stale:
				out.hide[i] = true
				for t in old:
					patch[t] = true
			elif off != Vector2i.ZERO:
				for t in old:
					patch[t] = true
				for t in coverage(mod_id, e, px, py):
					house_spots[t] = true
			else:
				for t in old:
					house_spots[t] = true
			continue
		if name.begins_with("decor_"):
			continue   # props: picking one up hides its piece and patches its old spot (the Toolkit's lift)
		# a row of trees, rocks or a fence: cut out the columns where its row changed
		var row := floori(float(e.get("base_y", py)) / T)
		var cuts: Array = []
		for x in w:
			if changed.has(Vector2i(x, row)):
				var was := _base(base, at, Vector2i(x, row))
				if was in TREE_TILES or was in TALL:
					cuts.append([x * T, (x + 1) * T])
					for k in [1, 2]:
						if row - k >= 0:
							patch[Vector2i(x, row - k)] = true
		if not cuts.is_empty():
			out.clip[i] = cuts
	for t in patch.keys():
		if t.x < 0 or t.y < 0 or t.x >= w or t.y >= h:
			patch.erase(t)
			continue
		var ch: String = tiles[t.y][t.x]
		if ch in HOUSE and house_spots.has(t):
			out.ground_only[t] = true
		if ch in TREE_TILES and changed.has(t) and layers.get("trees", true):
			out.trees.append(t)
	# a house piece standing where its tiles are now doesn't need a patch under it
	for t in changed:
		if house_spots.has(t) and str(tiles[t.y][t.x]) in HOUSE:
			patch.erase(t)
	_find_sources(map, map_id, mod_id, out, base, at)
	_apply_stamps(map, out, base, at)
	return out

## Ground copied with the Toolkit's Copy & stamp tool: "stamps" [[x, y, w, h, from_x, from_y, rows], ...]
## (rows: the ground letters that were copied).
## Each stamped tile shows the baked picture of the tile it was copied from, for as long as it
## still holds the same ground (paint over it and it's an ordinary changed tile again). Later stamps win.
static func _apply_stamps(map: Dictionary, out: Dictionary, base: Array, at: Vector2i) -> void:
	var stamps: Array = map.get("stamps", [])
	if stamps.is_empty():
		return
	var tiles: Array = map.tiles
	var w: int = (tiles[0] as String).length()
	var h: int = tiles.size()
	var src: Dictionary = out.source
	var orig := {}
	var orig_patch := {}
	var group = null
	var stamped := {}
	for st in stamps:
		# each stamp copies the ground as it looks just before it (so a copy of a copy works); stamps of
		# one group (a swap of two screens) all copy from how things looked before the group
		var g = st[7] if st.size() > 7 else null
		if g == null or g != group:
			orig = src.duplicate()
			orig_patch = out.patch.duplicate()
		group = g
		var to := Vector2i(int(st[0]), int(st[1]))
		var from := Vector2i(int(st[4]), int(st[5]))
		var rows: Array = st[6] if st.size() > 6 else []
		for dy in int(st[3]):
			for dx in int(st[2]):
				var t := to + Vector2i(dx, dy)
				var s := from + Vector2i(dx, dy)
				if t.x < 0 or t.y < 0 or t.x >= w or t.y >= h:
					continue
				var was := str(rows[dy])[dx] if dy < rows.size() and dx < str(rows[dy]).length() else _base(base, at, s)
				if str(tiles[t.y][t.x]) != was:
					continue
				if st.size() > 8:
					# where each copied tile's look came from, worked out when it was copied
					var k: int = dy * int(st[2]) + dx
					var ss = st[8][k] if k < (st[8] as Array).size() else null
					if ss == null:
						continue
					src[t] = Vector2i(int(ss[0]), int(ss[1]))
				elif orig.has(s):
					src[t] = orig[s]    # copying a patched tile copies its patch
				elif orig_patch.has(s) or _base(base, at, s) == "?":
					continue   # copied from a spot that's only plain tiles now
				else:
					src[t] = s
				out.patch[t] = true
				out.ground_only.erase(t)
				stamped[t] = true
	if not stamped.is_empty():
		out.trees = out.trees.filter(func(t): return not stamped.has(t))

## Where the look of each tile of r comes from in the baked picture right now ([x, y], or null where
## it's only plain tiles), row by row: what a copy of r has to show.
static func looks_of(map: Dictionary, map_id: String, mod_id: String, r: Rect2i) -> Array:
	var out: Array = []
	if not usable(map):
		return out
	var pl := plan(map, map_id, mod_id)
	var base: Array = map.get("baked_tiles", map.tiles)
	var ba: Array = map.get("baked_at", [0, 0])
	var at := Vector2i(int(ba[0]), int(ba[1]))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, y)
			if pl.source.has(t):
				var s: Vector2i = pl.source[t]
				out.append([s.x, s.y])
			elif pl.patch.has(t) or _base(base, at, t) == "?":
				out.append(null)
			else:
				out.append([x, y])
	return out

## Fills a patch with real baked ground where it can: the nearest tile of the same ground (grass,
## road, floor...) that has nothing standing on it, copied over. Only what has no such tile nearby
## (a new cottage's roof, odd tiles) is drawn with the plain tile art.
static func _find_sources(map: Dictionary, map_id: String, mod_id: String, out: Dictionary, base: Array, at: Vector2i) -> void:
	var patch: Dictionary = out.patch
	out.source = {}
	if patch.is_empty():
		return
	var tiles: Array = map.tiles
	var w: int = (tiles[0] as String).length()
	var h: int = tiles.size()
	var busy := {}   # tiles of the picture with something painted on them
	var under := {}  # tiles of the picture lying under a baked rug or runner: tile -> which one
	var ents: Array = map.get("entities", [])
	for i in ents.size():
		var e: Dictionary = ents[i]
		var kind: String = e.get("type", "")
		if is_piece(e, map_id):
			var mv: Array = e.get("moved", [0, 0])
			busy.merge(coverage(mod_id, e, float(e.x) - int(mv[0]) * T, float(e.y) - int(mv[1]) * T))
		elif kind in ["decor", "sign"] and Palette.has(str(e.get("art", kind))) and Palette.texture(str(e.get("art", kind))) != null:
			var cov := palette_coverage(str(e.get("art", kind)), float(e.get("x", 0)), float(e.get("y", 0)))
			if e.get("baked", false) and is_flat(e):
				# a patch here is copied from elsewhere on the same rug, so the rug stays whole
				# (a runner can be laid longer than its picture: "w" tiles, all of them in the bake)
				var rows := {}
				for t in cov:
					under[t] = i
					rows[t.y] = true
				var x0 := floori(float(e.get("x", 0)))
				for ry in rows:
					for cx in range(x0, x0 + int(e.get("w", 1))):
						under[Vector2i(cx, ry)] = i
			else:
				busy.merge(cov)
	var col := _tile_colors(map, mod_id, base)
	var used := {}   # each ground tile copied so far: spread the copies so a big patch doesn't repeat one tile
	for t in patch:
		# the light it should have: the untouched ground round it
		var want := Color(0, 0, 0, 0)
		var n := 0
		for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var c: Vector2i = t + d
			if not patch.has(c) and not busy.has(c) and under.get(c, -1) == under.get(t, -1):
				var cc := _col(col, c - at)
				if cc.a > 0:
					want += cc
					n += 1
		if n > 0:
			want /= n
		var ch: String = tiles[t.y][t.x]
		if out.ground_only.has(t) or ch in TREE_TILES or ch == "o":   # (o: floor under furniture)
			ch = "."
		elif ch in HOUSE or ch in TALL:
			continue
		var best := Vector2i(-1, -1)
		var best_d := 1e9
		for r in range(1, 9):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if maxi(absi(dx), absi(dy)) != r:
						continue
					var c := Vector2i(t.x + dx, t.y + dy)
					if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h or patch.has(c) or busy.has(c):
						continue
					if under.get(c, -1) != under.get(t, -1):
						continue
					var bc := _base(base, at, c)
					if bc != ch and not (ch == "." and bc == "o"):
						continue
					var d := dx * dx + dy * dy * (60.0 if under.has(t) else 2.0)   # the same row keeps the same light (and the same stripe of a rug)
					if n > 0:
						var cc := _col(col, c - at)
						d += 400.0 * (absf(cc.r - want.r) + absf(cc.g - want.g) + absf(cc.b - want.b))   # sun or shade like round it
					d += 6.0 * used.get(c, 0)
					if d < best_d:
						best_d = d
						best = c
			if best.x >= 0:
				break
		if best.x >= 0:
			out.source[t] = best
			used[best] = used.get(best, 0) + 1

## The baked picture shrunk to one pixel a tile: the colour and light of each tile.
static var _colors := {}

static func _tile_colors(map: Dictionary, mod_id: String, base: Array) -> Image:
	var path := mod_id + ":" + str(map.get("backdrop", ""))
	if _colors.has(path):
		return _colors[path]
	var img: Image = null
	var tex: Texture2D = Mods.texture(mod_id, str(map.get("backdrop", "")))
	if tex:
		img = tex.get_image()
		if img.has_mipmaps():
			img.clear_mipmaps()
		if img.is_compressed():
			img.decompress()
		var bw: int = (base[0] as String).length()
		var bh: int = base.size()
		while img.get_width() >= bw * 2 and img.get_height() >= bh * 2:
			img.shrink_x2()
		img.resize(bw, bh, Image.INTERPOLATE_BILINEAR)
	_colors[path] = img
	return img

static func _col(img: Image, b: Vector2i) -> Color:
	if img == null or b.x < 0 or b.y < 0 or b.x >= img.get_width() or b.y >= img.get_height():
		return Color(0, 0, 0, 0)
	return img.get_pixelv(b)

## Where tile s of the map is in the baked picture (its pixels).
static func source_rect(map: Dictionary, backdrop: Texture2D, s: Vector2i) -> Rect2:
	var base: Array = map.get("baked_tiles", map.tiles)
	var sc := float((base[0] as String).length() * T) / float(backdrop.get_width())
	var ba: Array = map.get("baked_at", [0, 0])
	return Rect2((Vector2(s) - Vector2(float(ba[0]), float(ba[1]))) * T / sc, Vector2(T, T) / sc)

## What a tile was at the last bake ("?" outside the baked picture).
static func _base(base: Array, at: Vector2i, t: Vector2i) -> String:
	var b := t - at
	if b.x < 0 or b.y < 0 or b.y >= base.size() or b.x >= (base[b.y] as String).length():
		return "?"
	return str(base[b.y][b.x])

## The game pixel columns of a piece left to draw once the cuts are taken out: [[x0, x1], ...].
static func keep_columns(px: float, width: float, cuts: Array) -> Array:
	var spans := [[px, px + width]]
	for c in cuts:
		var next: Array = []
		for s in spans:
			if c[1] <= s[0] or c[0] >= s[1]:
				next.append(s)
				continue
			if c[0] > s[0]:
				next.append([s[0], c[0]])
			if c[1] < s[1]:
				next.append([c[1], s[1]])
		spans = next
	return spans

## Notes on a map the tiles that something baked stood on (its picture, not its empty margins).
static func add_patch_tiles(map: Dictionary, cover: Dictionary) -> void:
	for t in cover:
		add_patch(map, Rect2i(t, Vector2i.ONE))

## Notes on a map that something baked was picked up from (x, y, w, h) tiles: cover it until the next bake.
static func add_patch(map: Dictionary, r: Rect2i) -> void:
	if not map.has("backdrop") or r.size.x <= 0 or r.size.y <= 0:
		return
	if not map.has("patch"):
		map.patch = []
	for p in map.patch:
		if int(p[0]) == r.position.x and int(p[1]) == r.position.y and int(p[2]) == r.size.x and int(p[3]) == r.size.y:
			return
	map.patch.append([r.position.x, r.position.y, r.size.x, r.size.y])

## The tiles a game-pixel picture rect lands on (for a palette piece's rect).
static func tiles_of(r: Rect2) -> Rect2i:
	var a := Vector2i(floori(r.position.x / T), floori(r.position.y / T))
	var b := Vector2i(ceili(r.end.x / T), ceili(r.end.y / T))
	return Rect2i(a, b - a)

## Draws the baked picture where it belongs: shifted if screens were added on the left or top since the
## bake ("baked_at", in tiles), and cut to the map if screens were taken off.
static func draw_backdrop(ci: CanvasItem, map: Dictionary, backdrop: Texture2D) -> void:
	var tiles: Array = map.get("tiles", [])
	if tiles.is_empty() or backdrop == null:
		return
	var base: Array = map.get("baked_tiles", tiles)
	var sc := float((base[0] as String).length() * T) / float(backdrop.get_width())
	var at: Array = map.get("baked_at", [0, 0])
	var full := Rect2(Vector2(float(at[0]), float(at[1])) * T, backdrop.get_size() * sc)
	var shown := full.intersection(Rect2(Vector2.ZERO, Vector2((tiles[0] as String).length(), tiles.size()) * T))
	if shown.size.x <= 0 or shown.size.y <= 0:
		return
	if shown == full:
		ci.draw_texture_rect(backdrop, full, false)
	else:
		ci.draw_texture_rect_region(backdrop, shown, Rect2((shown.position - full.position) / sc, shown.size / sc))
