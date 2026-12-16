extends RefCounted
## Placeholder pixel art, drawn in code with a warm, cozy palette.
## Every texture here can later be swapped for hand-made art: maps and packs only refer to names.

const T := 32
const KINDS := [".", "=", "~", "T", "h", "r", "w", "d", "f", "#", "_", "b", "R", "F", "p", "-", ",", "^", "v", "C", "O", "G", ":", "m",
	"k", "%", "L", "A", "n", "j", "W", "Y", "M", "S", "u"]
# X: interior wall, o: furniture; - flowing water, ^ cliff, v waterfall (a ford "," is walkable)
# C castle wall, O castle tower, G gate (walk through), : paving, m shop window
# rocks: k stony ground, % scree, L bare rock (all walkable), A outcrop, n rocky slope (solid)
# fences: f rail, j split-rail, W wattle, Y dry-stone wall; open ground: M meadow, S sand, u mud
const SOLID := ["~", "T", "h", "r", "w", "d", "f", "#", "R", "X", "o", "-", "^", "v", "C", "O", "m", "A", "n", "j", "W", "Y"]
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
				"h", "w", "d", "m":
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
					if KINDS[k] == "m":  # shop window: an open counter under an awning
						_fill(img, ox + 3, oy + 8, 26, 14, C.bark_d)
						_fill(img, ox + 1, oy + 4, 30, 5, C.roof)
						_fill(img, ox + 2, oy + 20, 28, 4, C.wood_l)
						for i in 4:
							_fill(img, ox + 5 + i * 6, oy + 16, 4, 4, [C.flower1, C.roof_l, C.glass, C.leaf_l][i])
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
				"C", "O", "G":  # castle wall, tower, gate: big grey ashlar
					_fill(img, ox, oy, T, T, C.stone_d)
					for row in 3:
						var off := (row % 2) * 10
						for col in range(-1, 2):
							var bx := ox + col * 20 + off
							var x0: int = max(bx + 1, ox)
							var x1: int = min(bx + 19, ox + T)
							if x1 > x0:
								_fill(img, x0, oy + row * 11 + 1, x1 - x0, 9, C.stone if KINDS[k] != "O" else C.stone_l)
								_fill(img, x0, oy + row * 11 + 1, x1 - x0, 1, C.stone_l)
					_speckle(img, r, C.stone_d, 14, ox, oy)
					if KINDS[k] == "G":  # an arched way through
						_fill(img, ox + 6, oy + 10, 20, 22, C.outline)
						_fill(img, ox + 9, oy + 6, 14, 4, C.outline)
						_fill(img, ox + 6, oy + 28, 20, 4, C.path_d)
				":":  # paving: flagstones in rough courses
					_fill(img, ox, oy, T, T, C.stone_d)
					for row in 4:
						var off := r.randi_range(0, 9)
						var x := ox - off
						while x < ox + T:
							var w := r.randi_range(7, 12)
							var x0: int = max(x + 1, ox)
							var x1: int = min(x + w, ox + T)
							if x1 > x0:
								_fill(img, x0, oy + row * 8 + 1, x1 - x0, 6, C.stone if r.randf() < 0.6 else C.stone_l)
							x += w
					_speckle(img, r, C.stone_d, 16, ox, oy)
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
				"-":  # flowing water: current streaks
					_fill(img, ox, oy, T, T, C.water_d)
					_speckle(img, r, C.water, 40, ox, oy)
					for i in 5:
						var y := oy + r.randi_range(2, T - 3)
						_fill(img, ox + r.randi_range(0, 8), y, r.randi_range(10, 20), 1, C.water_l)
				",":  # ford: shallow water over gravel
					_fill(img, ox, oy, T, T, C.path_d)
					_speckle(img, r, C.stone, 50, ox, oy)
					_speckle(img, r, C.water, 120, ox, oy)
					for i in 3:
						_fill(img, ox + r.randi_range(2, 16), oy + r.randi_range(3, T - 3), r.randi_range(6, 12), 1, C.water_l)
				"^", "v":  # cliff face (v: with a waterfall)
					_fill(img, ox, oy, T, T, C.stone_d)
					for y in range(4, T, 7):
						_fill(img, ox, oy + y, T, 2, C.stone)
						_fill(img, ox, oy + y, T, 1, C.stone_l)
					_speckle(img, r, C.cave_d, 30, ox, oy)
					_fill(img, ox, oy, T, 3, C.grass_d)
					if KINDS[k] == "v":
						_fill(img, ox + 6, oy + 1, 20, T - 1, C.water_l)
						for i in 8:
							_fill(img, ox + r.randi_range(6, 24), oy + r.randi_range(0, 20), 1, r.randi_range(6, 12), C.water)
				"k":  # stony ground: brown earth, stones poking through
					_fill(img, ox, oy, T, T, Color("7a6448"))
					_speckle(img, r, Color("5c4a34"), 60, ox, oy)
					for i in 6:
						var x := ox + r.randi_range(2, T - 6)
						var y := oy + r.randi_range(2, T - 5)
						_fill(img, x, y, 4, 3, C.stone)
						_fill(img, x, y, 3, 1, C.stone_l)
						_fill(img, x, y + 2, 4, 1, C.stone_d)
					_speckle(img, r, C.grass_d, 8, ox, oy)
				"%":  # scree: loose grey chips
					_fill(img, ox, oy, T, T, Color("6c665c"))
					for i in 40:
						var x := ox + r.randi_range(0, T - 3)
						var y := oy + r.randi_range(0, T - 3)
						var col: Color = [C.stone, C.stone_l, Color("857a68"), C.stone_d][r.randi_range(0, 3)]
						_fill(img, x, y, r.randi_range(2, 3), 2, col)
				"L":  # bare rock: big pale slabs, dark joints, a little moss
					_fill(img, ox, oy, T, T, Color("a39c8c"))
					_speckle(img, r, Color("8e877a"), 50, ox, oy)
					_speckle(img, r, Color("c2baa6"), 20, ox, oy)
					var jx := r.randi_range(8, 22)
					for y in T:
						img.set_pixel(ox + clampi(jx + int(sin(y * 0.4 + v) * 2.0), 0, T - 1), oy + y, Color("3e382c"))
					var jy := r.randi_range(8, 22)
					for x in T:
						img.set_pixel(ox + x, oy + clampi(jy + int(cos(x * 0.3 + v) * 2.0), 0, T - 1), Color("4c6a2a"))
				"A", "n":  # rock outcrop / rocky slope: piled grey blocks over scree
					_fill(img, ox, oy, T, T, Color("6c665c"))
					_speckle(img, r, C.stone_d, 40, ox, oy)
					for i in (4 if KINDS[k] == "A" else 7):
						var w := r.randi_range(9, 15) if KINDS[k] == "A" else r.randi_range(5, 9)
						var x := ox + r.randi_range(0, T - w)
						var y := oy + r.randi_range(0, T - 10)
						_fill(img, x, y, w, 9, C.stone)
						_fill(img, x, y, w, 2, C.stone_l)
						_fill(img, x, y + 7, w, 2, C.stone_d)
					if KINDS[k] == "n":
						_fill(img, ox, oy, T, 3, C.grass_d)
				"j", "W", "Y":  # split-rail, wattle, dry-stone wall
					_grass(img, ox, oy, r, 1)
					match KINDS[k]:
						"j":
							for i in 4:
								var y := oy + 10 + i * 4
								for x in T:
									img.set_pixel(ox + x, y + int((x % 16) / 4) * (1 if i % 2 == 0 else -1) / 2, Color("8e8676") if i % 2 == 0 else Color("6a6254"))
						"W":
							_fill(img, ox, oy + 9, T, 17, Color("6a4e32"))
							for y in range(9, 26, 2):
								for x in range(((y / 2) % 2) * 3, T, 6):
									_fill(img, ox + x, oy + y, 3, 1, Color("8e6c48"))
							for x in range(1, T, 6):
								_fill(img, ox + x, oy + 6, 2, 21, Color("4a3624"))
						"Y":
							_fill(img, ox, oy + 8, T, 19, C.stone_d)
							for row in 3:
								var off := (row % 2) * 5
								for x in range(-off, T, 10):
									var x0: int = max(x + 1, 0)
									var x1: int = min(x + 9, T)
									if x1 > x0:
										_fill(img, ox + x0, oy + 9 + row * 6, x1 - x0, 5, C.stone)
										_fill(img, ox + x0, oy + 9 + row * 6, x1 - x0, 1, C.stone_l)
							_speckle(img, r, C.grass_d, 6, ox, oy + 8, T, 4)
				"M":  # meadow: long grass and flowers
					_grass(img, ox, oy, r, 3)
					for i in 14:
						var x := ox + r.randi_range(0, T - 1)
						var y := oy + r.randi_range(4, T - 1)
						_fill(img, x, y - 4, 1, 4, C.grass_l if i % 2 else Color("b8b05a"))
					_speckle(img, r, C.flower1, 4, ox, oy)
					_speckle(img, r, C.flower4, 3, ox, oy)
					_speckle(img, r, C.flower3, 3, ox, oy)
				"S":  # sandy ground
					_fill(img, ox, oy, T, T, Color("cdb88e"))
					_speckle(img, r, Color("b09a70"), 60, ox, oy)
					_speckle(img, r, Color("e2d2aa"), 40, ox, oy)
					_speckle(img, r, C.grass_d, 5, ox, oy)
				"u":  # mud: wet, trodden earth with puddles
					_fill(img, ox, oy, T, T, Color("5e4630"))
					_speckle(img, r, Color("3e2e1e"), 70, ox, oy)
					_speckle(img, r, Color("7a6040"), 30, ox, oy)
					if v % 2 == 0:
						_fill(img, ox + r.randi_range(4, 16), oy + r.randi_range(6, 20), 9, 4, Color("4a5a5a"))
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
## look keys: skin, hair, hair_style (short|long|bun|bald), beard, shirt, pants, boots,
## outfit (tunic|dress|robe), apron, cloak, belt, hat (color, a flat cap) or hat_style (cap|brim|hood|coif)
## with hat_color, helmet, ears, big, bag.
static func make_character(look: Dictionary) -> ImageTexture:
	var W := 24
	var H := 32
	var img := Image.create(W * 3, H * 4, false, Image.FORMAT_RGBA8)
	var skin := Color(look.get("skin", "e8bf96"))
	var hair := Color(look.get("hair", "6b3e26"))
	var shirt := _mute(Color(look.get("shirt", "6a7f8f")))
	var pants := _mute(Color(look.get("pants", "5a4636")))
	var boots := Color(look.get("boots", "4a3426"))
	var outfit: String = look.get("outfit", "tunic")
	var belt = look.get("belt", "5c3d24")
	var apron = look.get("apron", null)
	var cloak = look.get("cloak", null)
	var hat_style: String = look.get("hat_style", "cap" if look.has("hat") else "")
	var hat_col := _mute(Color(look.get("hat_color", look.get("hat", "5a4a3a"))))
	var style: String = look.get("hair_style", "short")
	var eye := Color("3a2a20")
	var skin_d := skin.darkened(0.14)
	var hair_l := hair.lightened(0.18)
	var hand := Color(look.gloves) if look.has("gloves") else skin
	for dir in 4:
		for f in 3:
			var ox := f * W
			var oy := dir * H
			var step := 0 if f == 0 else (1 if f == 1 else -1)
			var side := dir >= 2
			var right := dir == 3
			# ---- cloak behind the body (seen from the back, edges from the front)
			if cloak != null and dir == 1:
				var cc := _mute(Color(cloak))
				_fill(img, ox + 5, oy + 13, 14, 15, cc)
				_fill(img, ox + 5, oy + 27, 14, 1, cc.darkened(0.25))
			# ---- legs and boots
			if outfit == "tunic":
				if not side:
					_fill(img, ox + 8, oy + 24 + max(0, step), 3, 5 - max(0, step), pants)
					_fill(img, ox + 13, oy + 24 + max(0, -step), 3, 5 - max(0, -step), pants)
					_fill(img, ox + 8, oy + 28, 3, 3, boots)
					_fill(img, ox + 13, oy + 28, 3, 3, boots)
				else:
					_fill(img, ox + 10 + step, oy + 24, 3, 5, pants)
					_fill(img, ox + 11 - step, oy + 24, 3, 5, pants.darkened(0.15))
					_fill(img, ox + 10 + step + (1 if right else -1), oy + 28, 4, 3, boots)
					_fill(img, ox + 11 - step, oy + 28, 3, 3, boots.darkened(0.15))
			else:
				# long skirt or robe, boots peeking out when walking
				for y in range(19, 30):
					var half := 6 + (y - 19) / 4
					_fill(img, ox + 12 - half, oy + y, half * 2, 1, shirt if outfit == "robe" else pants)
				_fill(img, ox + 12 + (3 if not side else 1), oy + 19, 1, 11, (shirt if outfit == "robe" else pants).darkened(0.12))
				_fill(img, ox + 8 + max(0, step) * 2, oy + 30, 3, 1, boots)
				_fill(img, ox + 13 - max(0, -step) * 2, oy + 30, 3, 1, boots)
			# ---- torso
			var bw := 12 if not look.get("big", false) else 14
			var bx := ox + (W - bw) / 2
			var torso_h := 11 if outfit == "tunic" else 6
			if side:
				bw -= 3
				bx += 1 if right else 2
			_fill(img, bx, oy + 13, bw, torso_h, shirt)
			_fill(img, bx, oy + 13, bw, 1, shirt.lightened(0.12))
			_fill(img, bx + bw - 1, oy + 14, 1, torso_h - 1, shirt.darkened(0.18))  # side shading
			if outfit == "tunic":
				_fill(img, bx, oy + 23, bw, 1, shirt.darkened(0.25))  # hem
			if not side and dir == 0:
				_fill(img, ox + 11, oy + 13, 2, 2, shirt.lightened(0.25))  # neckline
				_p(img, ox + 12, oy + 15, shirt.darkened(0.3))  # lacing
				_p(img, ox + 11, oy + 16, shirt.darkened(0.3))
			# apron (front only)
			if apron != null and dir == 0:
				var ac := Color(apron)
				_fill(img, ox + 8, oy + 17, 8, 10, ac)
				_fill(img, ox + 8, oy + 26, 8, 1, ac.darkened(0.2))
				_fill(img, ox + 9, oy + 14, 1, 3, ac.darkened(0.1))
				_fill(img, ox + 14, oy + 14, 1, 3, ac.darkened(0.1))
			elif apron != null and side:
				_fill(img, bx + (bw - 2 if right else 0), oy + 17, 2, 10, Color(apron))
			# belt with a small brass buckle
			if belt != null and outfit != "robe":
				var bc := Color(belt)
				_fill(img, bx, oy + 19, bw, 2, bc)
				if dir == 0:
					_fill(img, ox + 11, oy + 19, 2, 2, Color("c9a54a"))
				if look.has("bag"):
					var pc := Color(look.bag)
					var px := bx + (bw if right else -3) if side else bx + bw - 2
					_fill(img, px, oy + 19, 3, 5, pc)
					_fill(img, px, oy + 19, 3, 1, pc.lightened(0.15))
			# tabard: a cloth panel over the tunic with a simple device
			if look.has("tabard") and not side:
				var tc := _mute(Color(look.tabard))
				_fill(img, ox + 9, oy + 13, 6, 13, tc)
				_fill(img, ox + 9, oy + 25, 6, 1, tc.darkened(0.25))
				_fill(img, ox + 14, oy + 14, 1, 11, tc.darkened(0.15))
				if dir == 0:
					_fill(img, ox + 11, oy + 16, 2, 3, Color(look.get("mark", "d9b44a")))
			# rags: patched cloth and a torn, uneven hem
			if look.get("rags", false):
				var patch := Color(look.get("patch", "8a7a5a"))
				_fill(img, bx + 1, oy + 15, 3, 3, patch)
				_p(img, bx + 1, oy + 15, patch.darkened(0.3))
				_p(img, bx + 3, oy + 17, patch.darkened(0.3))
				if not side:
					_fill(img, bx + bw - 4, oy + 21, 3, 2, patch.lightened(0.1))
				var hem_y := oy + 23 if outfit == "tunic" else oy + 29
				for k in range(0, bw, 2):
					if (k / 2 + dir) % 3 == 0:
						_p(img, bx + k, hem_y + 1, shirt.darkened(0.2) if outfit == "tunic" else pants.darkened(0.2))
					elif (k / 2 + dir) % 3 == 1:
						_p(img, bx + k, hem_y, Color(0, 0, 0, 0))
				_p(img, bx - 2, oy + 19, Color(0, 0, 0, 0))  # frayed sleeve
			# scarf
			if look.has("scarf"):
				var sc := _mute(Color(look.scarf))
				_fill(img, ox + 8, oy + 12, 8, 2, sc)
				if dir == 0:
					_fill(img, ox + 13, oy + 14, 2, 5, sc.darkened(0.1))
				elif side:
					_fill(img, (ox + 8 if right else ox + 14), oy + 14, 2, 4, sc.darkened(0.15))
			# cloak edges and clasp from the front
			if cloak != null and dir != 1:
				var cc := _mute(Color(cloak))
				if dir == 0:
					_fill(img, bx - 1, oy + 13, 2, 13, cc)
					_fill(img, bx + bw - 1, oy + 13, 2, 13, cc.darkened(0.15))
					_p(img, ox + 12, oy + 13, Color("c9a54a"))
				else:
					_fill(img, bx + (0 if right else bw - 3), oy + 13, 3, 14, cc)
			# ---- arms: sleeves plus hands
			var sleeve := shirt.darkened(0.08)
			if not side:
				_fill(img, bx - 2, oy + 14 + step, 2, 6, sleeve)
				_fill(img, bx - 2, oy + 20 + step, 2, 2, hand)
				_fill(img, bx + bw, oy + 14 - step, 2, 6, sleeve.darkened(0.1))
				_fill(img, bx + bw, oy + 20 - step, 2, 2, hand.darkened(0.14))
			else:
				var ax := ox + 11 + step * 2
				_fill(img, ax, oy + 14, 3, 6, sleeve.darkened(0.12))
				_fill(img, ax, oy + 20, 3, 2, hand)
			# ---- head: 10 x 9, a little shading on one side
			var hx := ox + 7
			var hy := oy + 4
			_fill(img, hx, hy, 10, 9, skin)
			_fill(img, hx + 9 if not (side and not right) else hx, hy + 1, 1, 8, skin_d)
			_fill(img, hx + 1, hy + 8, 8, 1, skin_d)
			_fill(img, ox + 10, oy + 12, 4, 1, skin_d)  # neck
			match dir:
				0:
					_p(img, hx + 3, hy + 4, eye)
					_p(img, hx + 6, hy + 4, eye)
					_p(img, hx + 3, hy + 3, hair.darkened(0.2))  # brows
					_p(img, hx + 6, hy + 3, hair.darkened(0.2))
					_p(img, hx + 5, hy + 5, skin_d)  # nose
					_fill(img, hx + 4, hy + 7, 2, 1, skin.darkened(0.25))  # mouth
				2:
					_p(img, hx + 2, hy + 4, eye)
					_p(img, hx - 1, hy + 5, skin)  # nose
					_p(img, hx + 1, hy + 7, skin.darkened(0.25))
				3:
					_p(img, hx + 7, hy + 4, eye)
					_p(img, hx + 10, hy + 5, skin)
					_p(img, hx + 8, hy + 7, skin.darkened(0.25))
			if look.has("ears"):
				var ec := skin.darkened(0.1)
				_fill(img, hx - 3, hy + 3, 3, 2, ec)
				_fill(img, hx + 10, hy + 3, 3, 2, ec)
			# beard
			if look.has("beard"):
				var bc2 := Color(look.beard)
				match dir:
					0:
						_fill(img, hx, hy + 6, 10, 4, bc2)
						_fill(img, hx + 4, hy + 6, 2, 1, skin.darkened(0.25))
						_fill(img, hx + 2, hy + 10, 6, 2, bc2.darkened(0.1))
					2:
						_fill(img, hx, hy + 6, 5, 4, bc2)
					3:
						_fill(img, hx + 5, hy + 6, 5, 4, bc2)
			# hair
			if style != "bald" or dir == 1:
				match dir:
					0:
						_fill(img, hx, hy - 1, 10, 3, hair)
						_fill(img, hx - 1, hy, 1, 5, hair)
						_fill(img, hx + 10, hy, 1, 5, hair)
						_fill(img, hx + 2, hy - 1, 3, 1, hair_l)
						if style == "long":
							_fill(img, hx - 1, hy + 4, 2, 8, hair)
							_fill(img, hx + 9, hy + 4, 2, 8, hair.darkened(0.1))
					1:
						_fill(img, hx - 1, hy - 1, 12, 8 if style != "long" else 12, hair)
						_fill(img, hx + 2, hy, 4, 1, hair_l)
						if style == "bun":
							_fill(img, hx + 3, hy + 1, 4, 3, hair.darkened(0.12))
					2, 3:
						var back := hx + 4 if dir == 2 else hx - 1
						_fill(img, hx - (0 if dir == 2 else 1), hy - 1, 11, 3, hair)
						_fill(img, back, hy, 7, 6 if style != "long" else 11, hair)
						_fill(img, hx + 3, hy - 1, 3, 1, hair_l)
				if style == "bun" and dir != 1:
					_fill(img, hx + 3, hy - 3, 4, 3, hair)
				if style == "bald" and dir == 1:
					_fill(img, hx, hy, 10, 3, skin)
			# headwear
			match hat_style:
				"cap":  # soft flat cap
					_fill(img, hx - 1, hy - 2, 12, 3, hat_col)
					_fill(img, hx - 1, hy - 2, 12, 1, hat_col.lightened(0.12))
					if dir == 0:
						_fill(img, hx, hy + 1, 10, 1, hat_col.darkened(0.3))
					elif side:
						_fill(img, (hx + 9 if right else hx - 3), hy, 4, 1, hat_col.darkened(0.25))
				"brim":  # wide-brimmed traveller's hat
					_fill(img, hx - 4, hy, 18, 2, hat_col.darkened(0.15))
					_fill(img, hx, hy - 4, 10, 4, hat_col)
					_fill(img, hx, hy - 1, 10, 1, Color("5c3d24"))
				"hood":
					_fill(img, hx - 2, hy - 2, 14, 3, hat_col)
					if dir == 1:
						_fill(img, hx - 2, hy - 2, 14, 11, hat_col)
					elif dir == 0:
						_fill(img, hx - 2, hy, 2, 9, hat_col)
						_fill(img, hx + 10, hy, 2, 9, hat_col.darkened(0.15))
					else:
						_fill(img, (hx - 2 if right else hx + 5), hy - 2, 7, 11, hat_col)
				"coif":  # linen cap
					var lc := Color("efe6d2")
					_fill(img, hx - 1, hy - 2, 12, 4, lc)
					_fill(img, hx - 1, hy + 1, 12, 1, lc.darkened(0.12))
				"tall":  # wizard's soft pointed hat
					_fill(img, hx - 3, hy, 16, 2, hat_col.darkened(0.15))
					for k in 7:
						_fill(img, hx + 1 + k / 2 + (1 if k > 4 else 0), hy - 1 - k, 8 - k, 1, hat_col)
			if look.has("shield"):
				_shield(img, ox, oy, dir, bx, bw, Color(look.shield), Color(look.get("shield_mark", "d9b44a")))
			if look.has("helmet"):
				var mc := Color(look.helmet)
				_fill(img, hx - 1, hy - 3, 12, 6, mc)
				_fill(img, hx - 1, hy - 3, 12, 1, mc.lightened(0.3))
				if dir == 0:
					_fill(img, hx + 4, hy + 2, 2, 5, mc.darkened(0.2))
	_outline_soft(img)
	return ImageTexture.create_from_image(img)

## A small wooden heater shield with an iron rim, worn on the arm or slung on the back.
static func _shield(img: Image, ox: int, oy: int, dir: int, bx: int, bw: int, col: Color, mark: Color) -> void:
	var sx := bx + bw - 1
	var sy := oy + 15
	match dir:
		1:
			sx = ox + 8
			sy = oy + 14
		2:
			sx = ox + 3
		3:
			sx = bx - 4
			sy = oy + 15
	var rim := Color("6c655f")
	for y in 10:
		var inset := 0 if y < 6 else (y - 5)
		_fill(img, sx + inset, sy + y, 8 - inset * 2, 1, rim)
		if y > 0 and y < 9:
			_fill(img, sx + inset + 1, sy + y, 6 - inset * 2, 1, col if y < 5 else col.darkened(0.12))
	if dir != 3:
		_fill(img, sx + 3, sy + 2, 2, 5, mark)
		_fill(img, sx + 2, sy + 3, 4, 1, mark)
	_fill(img, sx + 1, sy + 1, 6, 1, col.lightened(0.18))

## Clothes look better slightly faded: pull bright colors toward a warm grey-brown.
static func _mute(c: Color) -> Color:
	return c.lerp(Color("85766a"), 0.22)

## Outline each sprite with a darker shade of its own edge color instead of black.
static func _outline_soft(img: Image) -> void:
	var src := img.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.1:
				continue
			for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.1:
					var n: Color = src.get_pixel(nx, ny)
					img.set_pixel(x, y, Color(n.darkened(0.6), 0.9))
					break

static func _p(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)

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
