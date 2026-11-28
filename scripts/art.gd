extends RefCounted
## Placeholder pixel art, drawn in code with a warm, cozy palette.
## Every texture here can later be swapped for hand-made art: maps and packs only refer to names.

const T := 32
const KINDS := [".", "=", "~", "T", "h", "r", "w", "d", "f", "#", "_", "b", "R", "F", "p"]
const SOLID := ["~", "T", "h", "r", "w", "d", "f", "#", "R"]
const VARIANTS := 4

const C := {
	"grass": Color("6db14f"), "grass_d": Color("4f8f3c"), "grass_l": Color("93cc63"),
	"path": Color("d2ab72"), "path_d": Color("b08a55"), "path_l": Color("e6c690"),
	"water": Color("4ba6cf"), "water_d": Color("2f82ab"), "water_l": Color("a4def0"),
	"leaf": Color("3f8a3f"), "leaf_d": Color("2b6431"), "leaf_l": Color("6cb653"),
	"bark": Color("6e4527"), "bark_d": Color("4c2f1b"),
	"wood": Color("b98250"), "wood_d": Color("8d5c34"), "wood_l": Color("d39e68"),
	"roof": Color("b8503d"), "roof_d": Color("8c372b"), "roof_l": Color("d8735a"),
	"glass": Color("f3d88a"), "stone": Color("948c85"), "stone_d": Color("6c655f"), "stone_l": Color("b8b0a8"),
	"cave": Color("5e5047"), "cave_d": Color("4a3f38"), "cave_l": Color("76665a"),
	"floor": Color("c48d5c"), "floor_d": Color("a07045"),
	"flower1": Color("f6d55c"), "flower2": Color("ef7b6a"), "flower3": Color("f4f1ea"), "flower4": Color("b78ce0"),
	"outline": Color("2b1f1a"),
}

static func _rng(seed_val: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	return r

static func _fill(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), col)

static func _speckle(img: Image, r: RandomNumberGenerator, col: Color, count: int, ox := 0, oy := 0, w := T, h := T) -> void:
	for i in count:
		img.set_pixel(ox + r.randi_range(0, w - 1), oy + r.randi_range(0, h - 1), col)

static func _grass(img: Image, ox: int, oy: int, r: RandomNumberGenerator, v: int) -> void:
	_fill(img, ox, oy, T, T, C.grass)
	_speckle(img, r, C.grass_d, 40, ox, oy)
	_speckle(img, r, C.grass_l, 25, ox, oy)
	for i in 5:  # little blades
		var x := ox + r.randi_range(1, T - 2)
		var y := oy + r.randi_range(2, T - 2)
		img.set_pixel(x, y, C.grass_d)
		img.set_pixel(x, y - 1, C.grass_l)
	if v == 3:
		for i in 3:
			var x := ox + r.randi_range(3, T - 4)
			var y := oy + r.randi_range(3, T - 4)
			var fc: Color = [C.flower1, C.flower2, C.flower3, C.flower4][r.randi_range(0, 3)]
			img.set_pixel(x, y, fc); img.set_pixel(x - 1, y, fc); img.set_pixel(x + 1, y, fc)
			img.set_pixel(x, y - 1, fc); img.set_pixel(x, y + 1, Color("e9b949"))

static func make_atlas() -> ImageTexture:
	var img := Image.create(T * VARIANTS, T * KINDS.size(), false, Image.FORMAT_RGBA8)
	for k in KINDS.size():
		for v in VARIANTS:
			var r := _rng(k * 97 + v * 13 + 5)
			var ox := v * T
			var oy := k * T
			match KINDS[k]:
				".":
					_grass(img, ox, oy, r, v)
				"=":
					_fill(img, ox, oy, T, T, C.path)
					_speckle(img, r, C.path_d, 45, ox, oy)
					_speckle(img, r, C.path_l, 30, ox, oy)
					for i in 3:
						var x := ox + r.randi_range(2, T - 4)
						var y := oy + r.randi_range(2, T - 4)
						_fill(img, x, y, 2, 2, C.path_d)
						img.set_pixel(x, y, C.path_l)
				"~":
					_fill(img, ox, oy, T, T, C.water)
					_speckle(img, r, C.water_d, 30, ox, oy)
					for i in 4:
						var x := ox + r.randi_range(2, T - 10)
						var y := oy + r.randi_range(3, T - 3)
						_fill(img, x, y, r.randi_range(4, 8), 1, C.water_l)
				"T":
					_grass(img, ox, oy, r, 0)
					# trunk + shadow
					_fill(img, ox + 6, oy + 26, 20, 4, C.grass_d)
					_fill(img, ox + 13, oy + 20, 6, 9, C.bark)
					_fill(img, ox + 13, oy + 20, 2, 9, C.bark_d)
					# round canopy
					var cx := ox + 16
					var cy := oy + 12
					for y in range(-12, 11):
						for x in range(-14, 15):
							var d := Vector2(x / 14.0, y / 11.5).length()
							if d <= 1.0:
								var col: Color = C.leaf
								if d > 0.85 or (y > 4 and x > -6):
									col = C.leaf_d
								elif y < -3 and x < 2 and d < 0.7:
									col = C.leaf_l
								img.set_pixel(cx + x, cy + y, col)
					_speckle(img, r, C.leaf_l, 14, ox + 6, oy + 2, 16, 10)
					_speckle(img, r, C.leaf_d, 14, ox + 4, oy + 10, 24, 10)
				"h", "w", "d":
					_fill(img, ox, oy, T, T, C.wood)
					for y in range(0, T, 6):
						_fill(img, ox, oy + y, T, 1, C.wood_d)
					_speckle(img, r, C.wood_l, 20, ox, oy)
					if KINDS[k] == "w":
						_fill(img, ox + 8, oy + 7, 16, 14, C.wood_d)
						_fill(img, ox + 10, oy + 9, 12, 10, C.glass)
						_fill(img, ox + 15, oy + 9, 2, 10, C.wood_d)
						_fill(img, ox + 10, oy + 13, 12, 1, C.wood_d)
						_fill(img, ox + 8, oy + 21, 16, 2, C.wood_l)
					if KINDS[k] == "d":
						_fill(img, ox + 7, oy + 4, 18, 28, C.bark_d)
						_fill(img, ox + 9, oy + 6, 14, 26, C.bark)
						_fill(img, ox + 19, oy + 18, 2, 2, C.glass)
				"r":
					_fill(img, ox, oy, T, T, C.roof)
					for y in range(0, T, 5):
						_fill(img, ox, oy + y, T, 1, C.roof_d)
						for x in range((y / 5) % 2 * 4, T, 8):
							_fill(img, ox + x, oy + y, 1, 5, C.roof_d)
					_speckle(img, r, C.roof_l, 16, ox, oy)
				"f":
					_grass(img, ox, oy, r, 1)
					_fill(img, ox, oy + 12, T, 3, C.wood)
					_fill(img, ox, oy + 20, T, 3, C.wood)
					_fill(img, ox, oy + 14, T, 1, C.wood_d)
					_fill(img, ox + 4, oy + 8, 4, 20, C.wood_l)
					_fill(img, ox + 24, oy + 8, 4, 20, C.wood_l)
					_fill(img, ox + 4, oy + 26, 4, 2, C.wood_d)
					_fill(img, ox + 24, oy + 26, 4, 2, C.wood_d)
				"#":
					_fill(img, ox, oy, T, T, C.stone_d)
					for row in 4:
						var off := (row % 2) * 8
						for col in range(-1, 3):
							var bx := ox + col * 16 + off
							var x0: int = max(bx + 1, ox)
							var x1: int = min(bx + 15, ox + T)
							if x1 > x0:
								_fill(img, x0, oy + row * 8 + 1, x1 - x0, 6, C.stone)
								_fill(img, x0, oy + row * 8 + 1, x1 - x0, 1, C.stone_l)
					_speckle(img, r, C.stone_d, 12, ox, oy)
				"_":
					_fill(img, ox, oy, T, T, C.cave)
					_speckle(img, r, C.cave_d, 60, ox, oy)
					_speckle(img, r, C.cave_l, 25, ox, oy)
				"b":
					_fill(img, ox, oy, T, T, C.water)
					_fill(img, ox, oy + 2, T, 28, C.wood_d)
					for x in range(0, T, 6):
						_fill(img, ox + x, oy + 3, 5, 26, C.wood)
						_fill(img, ox + x, oy + 3, 5, 1, C.wood_l)
				"R":
					_fill(img, ox, oy, T, T, C.cave)
					_speckle(img, r, C.cave_d, 40, ox, oy)
					for y in range(-12, 12):
						for x in range(-14, 15):
							var d := Vector2(x / 14.0, y / 12.0).length()
							if d <= 1.0:
								var col: Color = C.stone
								if d > 0.8 or y > 5:
									col = C.stone_d
								elif y < -4 and x < 0:
									col = C.stone_l
								img.set_pixel(ox + 16 + x, oy + 17 + y, col)
				"F":
					_fill(img, ox, oy, T, T, C.floor)
					for y in range(0, T, 8):
						_fill(img, ox, oy + y, T, 1, C.floor_d)
					_fill(img, ox + (v * 9) % 28, oy, 1, 8, C.floor_d)
				"p":  # flower bed
					_grass(img, ox, oy, r, 3)
					_speckle(img, r, C.flower2, 10, ox + 4, oy + 4, 24, 24)
					_speckle(img, r, C.flower1, 10, ox + 4, oy + 4, 24, 24)
	return ImageTexture.create_from_image(img)

static func kind_index(ch: String) -> int:
	var i := KINDS.find(ch)
	return i if i >= 0 else 0

# ---------------------------------------------------------------- characters

## Builds a 4-direction, 3-frame sprite sheet (24x32 per frame). Rows: down, up, left, right.
static func make_character(look: Dictionary) -> ImageTexture:
	var W := 24
	var H := 32
	var img := Image.create(W * 3, H * 4, false, Image.FORMAT_RGBA8)
	var skin := Color(look.get("skin", "f1c27d"))
	var hair := Color(look.get("hair", "6b3e26"))
	var shirt := Color(look.get("shirt", "4f7cac"))
	var pants := Color(look.get("pants", "5a4636"))
	var hat = look.get("hat", null)
	var big: bool = look.get("big", false)
	for dir in 4:
		for f in 3:
			var ox := f * W
			var oy := dir * H
			var step := 0 if f == 0 else (1 if f == 1 else -1)
			# legs
			if dir < 2:
				_fill(img, ox + 8, oy + 24 + max(0, step), 3, 6 - max(0, step), pants)
				_fill(img, ox + 13, oy + 24 + max(0, -step), 3, 6 - max(0, -step), pants)
				_fill(img, ox + 8, oy + 29, 3, 2, Color("3b2a20"))
				_fill(img, ox + 13, oy + 29, 3, 2, Color("3b2a20"))
			else:
				_fill(img, ox + 10 + step, oy + 24, 3, 6, pants)
				_fill(img, ox + 11 - step, oy + 24, 3, 6, pants.darkened(0.15))
				_fill(img, ox + 10 + step, oy + 29, 4, 2, Color("3b2a20"))
			# body
			var bw := 12 if not big else 14
			var bx := ox + (W - bw) / 2
			_fill(img, bx, oy + 15, bw, 10, shirt)
			_fill(img, bx, oy + 23, bw, 2, shirt.darkened(0.25))
			_fill(img, bx, oy + 15, bw, 1, shirt.lightened(0.2))
			if look.has("bag"):
				_fill(img, bx + (0 if dir != 3 else bw - 3), oy + 17, 3, 6, Color(look.bag))
				_fill(img, bx + 2, oy + 15, 1, 6, Color(look.bag).darkened(0.3))
			# arms
			if dir < 2:
				_fill(img, bx - 2, oy + 16 + step, 2, 7, skin)
				_fill(img, bx + bw, oy + 16 - step, 2, 7, skin)
			else:
				_fill(img, ox + 11 + step, oy + 17, 3, 6, skin)
			# head
			_fill(img, ox + 6, oy + 4, 12, 11, skin)
			_fill(img, ox + 6, oy + 14, 12, 1, skin.darkened(0.15))
			match dir:
				0:
					_fill(img, ox + 9, oy + 9, 2, 2, Color("2b1f1a"))
					_fill(img, ox + 13, oy + 9, 2, 2, Color("2b1f1a"))
					_fill(img, ox + 8, oy + 11, 2, 1, skin.darkened(0.1).lerp(Color("ef7b6a"), 0.4))
					_fill(img, ox + 14, oy + 11, 2, 1, skin.darkened(0.1).lerp(Color("ef7b6a"), 0.4))
					_fill(img, ox + 6, oy + 3, 12, 4, hair)
					_fill(img, ox + 5, oy + 4, 2, 6, hair)
					_fill(img, ox + 17, oy + 4, 2, 6, hair)
				1:
					_fill(img, ox + 5, oy + 3, 14, 11, hair)
				2:
					_fill(img, ox + 7, oy + 9, 2, 2, Color("2b1f1a"))
					_fill(img, ox + 6, oy + 3, 13, 4, hair)
					_fill(img, ox + 13, oy + 4, 6, 9, hair)
				3:
					_fill(img, ox + 15, oy + 9, 2, 2, Color("2b1f1a"))
					_fill(img, ox + 5, oy + 3, 13, 4, hair)
					_fill(img, ox + 5, oy + 4, 6, 9, hair)
			if look.has("ears"):  # goblins
				var ec := skin.darkened(0.1)
				_fill(img, ox + 2, oy + 7, 4, 2, ec)
				_fill(img, ox + 18, oy + 7, 4, 2, ec)
			if hat != null:
				var hc := Color(hat)
				_fill(img, ox + 4, oy + 3, 16, 2, hc.darkened(0.2))
				_fill(img, ox + 6, oy + 0, 12, 4, hc)
				_fill(img, ox + 6, oy + 0, 12, 1, hc.lightened(0.2))
			if look.has("helmet"):
				var mc := Color(look.helmet)
				_fill(img, ox + 5, oy + 1, 14, 6, mc)
				_fill(img, ox + 5, oy + 1, 14, 1, mc.lightened(0.3))
				_fill(img, ox + 11, oy + 0, 2, 9, mc.darkened(0.2))
	_outline(img)
	return ImageTexture.create_from_image(img)

## Small four-legged critter sheet (rats, boars). Same layout as characters.
static func make_critter(look: Dictionary) -> ImageTexture:
	var W := 24
	var H := 32
	var img := Image.create(W * 3, H * 4, false, Image.FORMAT_RGBA8)
	var body := Color(look.get("body", "8d8580"))
	var belly := body.lightened(0.25)
	for dir in 4:
		for f in 3:
			var ox := f * W
			var oy := dir * H
			var bob := 1 if f == 1 else 0
			if dir >= 2:
				var flip := dir == 3
				for y in range(-4, 5):
					for x in range(-8, 9):
						if Vector2(x / 8.0, y / 4.5).length() <= 1.0:
							img.set_pixel(ox + 12 + x, oy + 24 + y - bob, body if y < 2 else belly)
				var hx := ox + (19 if flip else 2)
				_fill(img, hx, oy + 20 - bob, 4, 4, body)
				img.set_pixel(hx + (3 if flip else 0), oy + 21 - bob, Color("2b1f1a"))
				_fill(img, ox + (2 if flip else 18), oy + 26, 4, 1, Color(look.get("tail", "e3a0a0")))
				_fill(img, ox + 8 + bob, oy + 28, 2, 2, body.darkened(0.3))
				_fill(img, ox + 15 - bob, oy + 28, 2, 2, body.darkened(0.3))
			else:
				for y in range(-6, 7):
					for x in range(-5, 6):
						if Vector2(x / 5.0, y / 6.5).length() <= 1.0:
							img.set_pixel(ox + 12 + x, oy + 23 + y - bob, body)
				_fill(img, ox + 8, oy + 15 - bob, 3, 3, body.darkened(0.2))
				_fill(img, ox + 13, oy + 15 - bob, 3, 3, body.darkened(0.2))
				if dir == 0:
					img.set_pixel(ox + 10, oy + 20 - bob, Color("2b1f1a"))
					img.set_pixel(ox + 14, oy + 20 - bob, Color("2b1f1a"))
					img.set_pixel(ox + 12, oy + 22 - bob, Color("e3a0a0"))
	_outline(img)
	return ImageTexture.create_from_image(img)

static func _outline(img: Image) -> void:
	var src := img.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.1:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.1:
					img.set_pixel(x, y, Color(C.outline, 0.85))
					break

# ---------------------------------------------------------------- props

static func make_prop(kind: String) -> ImageTexture:
	var img := Image.create(T, T, false, Image.FORMAT_RGBA8)
	var r := _rng(kind.hash())
	match kind:
		"chest", "chest_open":
			_fill(img, 5, 12, 22, 16, C.wood_d)
			_fill(img, 6, 13, 20, 14, C.wood)
			_fill(img, 6, 18, 20, 2, Color("d9b44a"))
			_fill(img, 14, 17, 4, 5, Color("e9c95a"))
			if kind == "chest_open":
				_fill(img, 6, 6, 20, 7, C.wood_d)
				_fill(img, 8, 13, 16, 4, Color("2b1f1a"))
		"crack":
			_fill(img, 0, 0, T, T, C.stone_d)
			for row in 4:
				var off := (row % 2) * 8
				for col in range(-1, 3):
					var x0: int = max(col * 16 + off + 1, 0)
					var x1: int = min(col * 16 + off + 15, T)
					if x1 > x0:
						_fill(img, x0, row * 8 + 1, x1 - x0, 6, C.stone)
			for i in 14:  # the tell: a zig-zag crack
				img.set_pixel(10 + i, 4 + i + (i % 3), C.outline)
				img.set_pixel(11 + i, 4 + i + (i % 3), C.stone_d)
		"crack_cave":
			_fill(img, 0, 0, T, T, C.cave_d)
			_speckle(img, r, C.cave, 80)
			for i in 16:
				img.set_pixel(8 + i, 6 + i + (i % 4) / 2, C.outline)
		"bush":
			for y in range(-11, 12):
				for x in range(-13, 14):
					var d := Vector2(x / 13.0, y / 11.0).length()
					if d <= 1.0:
						img.set_pixel(16 + x, 18 + y, C.leaf_d if d > 0.75 or y > 4 else C.leaf)
			_speckle(img, r, C.leaf_l, 18, 8, 9, 16, 8)
			_speckle(img, r, Color("c94f3d"), 6, 7, 10, 18, 14)
		"dig":
			_fill(img, 9, 14, 14, 8, C.path_d)
			_speckle(img, r, C.path, 20, 9, 14, 14, 8)
			img.set_pixel(15, 16, C.path_l)
			img.set_pixel(17, 18, C.path_l)
		"hole":
			_fill(img, 9, 14, 14, 8, Color("3b2a20"))
			_fill(img, 9, 14, 14, 2, C.path_d)
		"sign":
			_fill(img, 15, 16, 3, 14, C.bark)
			_fill(img, 6, 6, 21, 12, C.wood_d)
			_fill(img, 7, 7, 19, 10, C.wood)
			_fill(img, 9, 10, 14, 1, C.wood_d)
			_fill(img, 9, 13, 10, 1, C.wood_d)
		"well":
			for y in range(-10, 11):
				for x in range(-12, 13):
					var d := Vector2(x / 12.0, y / 10.0).length()
					if d <= 1.0:
						img.set_pixel(16 + x, 18 + y, C.stone if d > 0.7 else C.water_d)
			_fill(img, 5, 2, 2, 16, C.bark)
			_fill(img, 25, 2, 2, 16, C.bark)
			_fill(img, 3, 1, 26, 3, C.roof)
		"barrel":
			_fill(img, 9, 8, 14, 22, C.wood)
			_fill(img, 9, 11, 14, 2, C.stone_d)
			_fill(img, 9, 25, 14, 2, C.stone_d)
			_fill(img, 11, 8, 2, 22, C.wood_l)
	_outline(img)
	return ImageTexture.create_from_image(img)

static func radial_light(size: int = 256) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.92, 0.75, 1))
	g.set_color(1, Color(1, 0.85, 0.6, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = size
	t.height = size
	return t
