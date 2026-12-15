extends RefCounted
## Decoration art: village clutter, forest details, cave dressing, and the small
## ground details that get scattered over every map. Placeholder pixel art, drawn in code.

const C := {
	"o": Color("2b1f1a"),
	"wood": Color("b98250"), "wood_d": Color("8d5c34"), "wood_l": Color("d39e68"),
	"bark": Color("6e4527"), "bark_d": Color("4c2f1b"), "ring": Color("e2b67c"),
	"leaf": Color("3f8a3f"), "leaf_d": Color("2b6431"), "leaf_l": Color("6cb653"),
	"grass": Color("6db14f"), "grass_d": Color("4f8f3c"), "grass_l": Color("93cc63"),
	"stone": Color("948c85"), "stone_d": Color("6c655f"), "stone_l": Color("b8b0a8"),
	"hay": Color("e3c565"), "hay_d": Color("b8973d"), "hay_l": Color("f3e19a"),
	"red": Color("c8473a"), "red_d": Color("8c2f27"), "cream": Color("f4e8d0"),
	"blue": Color("4f7cac"), "gold": Color("e9c95a"), "orange": Color("e8873a"),
	"pumpkin": Color("e8873a"), "pumpkin_d": Color("b85f22"),
	"crystal": Color("7fd6e8"), "crystal_d": Color("3b8fb0"), "crystal_l": Color("d8f6ff"),
	"bone": Color("ece3cf"), "bone_d": Color("b8ac94"),
	"water": Color("4ba6cf"), "lily": Color("4f9a4a"), "lily_l": Color("74c063"),
	"pink": Color("f2a3b8"), "purple": Color("b78ce0"), "yellow": Color("f6d55c"), "white": Color("f7f3ea"),
	"cloth": Color("d9c7a6"), "cloth_d": Color("b3a07e"), "flame": Color("ffb347"), "flame_l": Color("fff1a8"),
}

## Size of each decoration in pixels. Anything not listed is 32 x 32.
const SIZES := {
	"stall": Vector2i(64, 48), "cart": Vector2i(48, 32), "laundry": Vector2i(64, 40),
	"sunflower": Vector2i(16, 40), "scarecrow": Vector2i(32, 44), "lantern": Vector2i(16, 40),
	"log": Vector2i(48, 24), "bench": Vector2i(40, 24), "banner": Vector2i(20, 44),
	"torch": Vector2i(16, 32), "crystal": Vector2i(24, 32), "campfire": Vector2i(32, 24),
	"mailbox": Vector2i(16, 32), "anvil": Vector2i(32, 24), "cauldron": Vector2i(32, 28),
	"flower_box": Vector2i(32, 20), "hay": Vector2i(32, 28), "crate_stack": Vector2i(32, 44),
	"mail_sacks": Vector2i(40, 24), "table": Vector2i(40, 28),
}
## Decorations you can walk through (no collision).
## pieces that breathe smoke in the game (the bake can't draw moving smoke)
const SMOKE := ["forge"]
const WALKABLE := ["flowers", "tall_grass", "mushrooms", "lily", "bones", "fern", "pebbles", "leaves", "puddle"]
## Decorations that give off light, and its color.
const LIGHTS := {"lantern": Color("ffcf7a"), "torch": Color("ff9a3c"), "crystal": Color("8fe6ff"), "campfire": Color("ff8a3c"), "forge": Color("ff7a30")}

static func _img(w: int, h: int) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)

static func _f(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	var r := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.size.x > 0 and r.size.y > 0:
		img.fill_rect(r, col)

static func _p(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)

static func _oval(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color, shade: Color = Color(0, 0, 0, 0), light: Color = Color(0, 0, 0, 0)) -> void:
	for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var d := Vector2((x - cx) / rx, (y - cy) / ry)
			if d.length() <= 1.0:
				var c := col
				if shade.a > 0 and (d.y > 0.35 or d.length() > 0.85):
					c = shade
				elif light.a > 0 and d.y < -0.3 and d.x < 0.1 and d.length() < 0.7:
					c = light
				_p(img, x, y, c)

static func _flower(img: Image, x: int, y: int, col: Color) -> void:
	_p(img, x, y + 2, C.leaf_d)
	_p(img, x, y + 3, C.leaf_d)
	_p(img, x - 1, y, col); _p(img, x + 1, y, col); _p(img, x, y - 1, col); _p(img, x, y + 1, col)
	_p(img, x, y, C.yellow if col != C.yellow else C.orange)

static func _outline(img: Image) -> void:
	var src := img.duplicate()
	for y in img.get_height():
		for x in img.get_width():
			if src.get_pixel(x, y).a > 0.1:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < img.get_width() and ny < img.get_height() and src.get_pixel(nx, ny).a > 0.1:
					img.set_pixel(x, y, Color(C.o, 0.85))
					break

static func size_of(kind: String) -> Vector2i:
	return SIZES.get(kind, Vector2i(32, 32))

static func make(kind: String, variant: int = 0) -> ImageTexture:
	var s := size_of(kind)
	var img := _img(s.x, s.y)
	var r := RandomNumberGenerator.new()
	r.seed = kind.hash() + variant * 31
	var w := s.x
	var h := s.y
	match kind:
		"crate":
			_f(img, 6, 10, 20, 20, C.wood_d); _f(img, 7, 11, 18, 18, C.wood)
			_f(img, 7, 11, 18, 2, C.wood_l); _f(img, 7, 19, 18, 1, C.wood_d)
			for i in 16:
				_p(img, 8 + i, 12 + i, C.wood_d)
		"crate_stack":
			for o in [[2, 24], [18, 24], [9, 6]]:
				_f(img, o[0], o[1], 14, 14 if o[1] == 24 else 18, C.wood_d)
				_f(img, o[0] + 1, o[1] + 1, 12, 12 if o[1] == 24 else 16, C.wood)
				_f(img, o[0] + 1, o[1] + 1, 12, 2, C.wood_l)
			_f(img, 12, 12, 8, 4, C.cream)  # a letter sticking out
		"barrel":
			_f(img, 9, 8, 14, 22, C.wood); _f(img, 9, 11, 14, 2, C.stone_d)
			_f(img, 9, 25, 14, 2, C.stone_d); _f(img, 11, 8, 2, 22, C.wood_l)
			_oval(img, 16, 8, 7, 2, C.wood_d)
			_oval(img, 15, 7, 3, 1, C.orange)  # turnips? apples.
		"hay":
			_f(img, 2, 6, 28, 20, C.hay); _f(img, 2, 20, 28, 6, C.hay_d)
			for i in 30:
				_p(img, r.randi_range(3, 28), r.randi_range(7, 24), C.hay_l if i % 2 else C.hay_d)
			_f(img, 9, 6, 2, 20, C.bark); _f(img, 21, 6, 2, 20, C.bark)
		"pumpkins":
			for o in [[10, 22, 7], [22, 24, 6], [16, 16, 5]]:
				_oval(img, o[0], o[1], o[2], o[2] - 1, C.pumpkin, C.pumpkin_d)
				_f(img, o[0] - 1, o[1] - o[2], 2, 3, C.leaf_d)
		"stump":
			_f(img, 7, 14, 18, 14, C.bark); _f(img, 7, 22, 18, 6, C.bark_d)
			_oval(img, 16, 14, 9, 4, C.ring)
			_oval(img, 16, 14, 5, 2, C.wood_l)
			_p(img, 16, 14, C.wood_d)
			_f(img, 4, 26, 4, 2, C.bark_d); _f(img, 24, 26, 5, 2, C.bark_d)
		"log":
			_f(img, 4, 8, 40, 12, C.bark); _f(img, 4, 15, 40, 5, C.bark_d)
			for i in 8:
				_f(img, 6 + i * 5, 9 + (i % 2) * 3, 3, 1, C.bark_d)
			_oval(img, 42, 14, 4, 6, C.ring, C.wood)
			_p(img, 42, 14, C.wood_d)
			_f(img, 14, 6, 3, 3, C.leaf_l); _f(img, 30, 6, 2, 3, C.leaf)
		"rock":
			_oval(img, 16, 20, 12, 9, C.stone, C.stone_d, C.stone_l)
			_f(img, 9, 23, 3, 2, C.leaf_l)
		"flower_pot":
			_f(img, 10, 20, 12, 10, C.red_d); _f(img, 9, 18, 14, 3, C.red)
			_oval(img, 16, 13, 8, 6, C.leaf, C.leaf_d)
			for i in 4:
				_flower(img, 11 + i * 3 + (i % 2), 10 + (i % 2) * 4, [C.pink, C.yellow, C.white, C.purple][(i + variant) % 4])
		"flower_box":
			_f(img, 2, 10, 28, 9, C.wood_d); _f(img, 3, 11, 26, 7, C.wood)
			_oval(img, 16, 8, 13, 4, C.leaf, C.leaf_d)
			for i in 6:
				_flower(img, 5 + i * 4, 5 + (i % 2) * 3, [C.red, C.yellow, C.pink][i % 3])
		"lantern":
			_f(img, 7, 10, 2, 30, C.bark_d)
			_f(img, 4, 2, 8, 10, C.bark_d); _f(img, 5, 3, 6, 8, C.flame_l)
			_f(img, 3, 1, 10, 2, C.o)
		"torch":
			_f(img, 7, 14, 3, 16, C.bark)
			_oval(img, 8, 9, 4, 6, C.flame); _oval(img, 8, 10, 2, 3, C.flame_l)
		"campfire":
			for i in 7:
				var a := i * TAU / 7.0
				_oval(img, 16 + cos(a) * 11, 17 + sin(a) * 4, 3, 2, C.stone, C.stone_d)
			_f(img, 9, 15, 14, 3, C.bark); _f(img, 12, 13, 8, 3, C.bark_d)
			_oval(img, 16, 10, 5, 7, C.flame); _oval(img, 16, 12, 2, 4, C.flame_l)
		"mailbox":
			_f(img, 7, 14, 3, 18, C.bark)
			_f(img, 2, 4, 13, 11, C.blue); _f(img, 2, 4, 13, 2, Color("7aa3cf"))
			_f(img, 12, 1, 2, 7, C.red); _f(img, 12, 1, 4, 3, C.red)
			_f(img, 4, 9, 6, 1, Color("2f4f7a"))
		"stall":
			_f(img, 4, 16, 3, 30, C.bark); _f(img, 57, 16, 3, 30, C.bark)
			for i in 8:
				_f(img, 2 + i * 8, 6, 8, 12, C.red if i % 2 == 0 else C.cream)
				_f(img, 2 + i * 8, 17, 8, 3, (C.red if i % 2 == 0 else C.cream).darkened(0.2))
			_f(img, 6, 32, 52, 12, C.wood_d); _f(img, 6, 30, 52, 4, C.wood)
			for i in 6:
				_oval(img, 12 + i * 8, 28, 3, 3, [C.pumpkin, C.red, C.yellow, C.leaf_l, C.purple, C.red][i])
		"cart":
			_f(img, 4, 8, 34, 14, C.wood); _f(img, 4, 8, 34, 2, C.wood_l); _f(img, 4, 19, 34, 3, C.wood_d)
			_f(img, 8, 2, 12, 8, C.cream); _f(img, 20, 4, 10, 6, C.cloth)
			_f(img, 38, 15, 10, 2, C.bark)
			_oval(img, 12, 24, 6, 6, C.bark_d); _oval(img, 12, 24, 2, 2, C.wood_l)
			_oval(img, 30, 24, 6, 6, C.bark_d); _oval(img, 30, 24, 2, 2, C.wood_l)
		"laundry":
			_f(img, 2, 4, 2, 34, C.bark); _f(img, 60, 4, 2, 34, C.bark)
			for x in range(3, 61):
				_p(img, x, 6 + int(abs(x - 32) < 20) * 2, C.o)
			_f(img, 10, 8, 10, 14, C.blue); _f(img, 13, 8, 4, 3, C.blue.darkened(0.2))
			_f(img, 24, 10, 8, 12, C.white)
			_f(img, 36, 10, 12, 8, C.red); _f(img, 36, 18, 4, 6, C.red); _f(img, 44, 18, 4, 6, C.red)
			_f(img, 51, 8, 6, 9, C.yellow)
		"sunflower":
			_f(img, 7, 16, 2, 24, C.leaf_d)
			_f(img, 3, 24, 4, 3, C.leaf); _f(img, 9, 30, 4, 3, C.leaf)
			_oval(img, 8, 9, 7, 7, C.yellow, Color("e9b949"))
			_oval(img, 8, 9, 3, 3, C.bark)
		"scarecrow":
			_f(img, 15, 14, 2, 30, C.bark)
			_f(img, 4, 18, 24, 3, C.bark)
			_f(img, 10, 16, 12, 14, C.blue); _f(img, 13, 18, 2, 10, C.red)
			_oval(img, 16, 10, 6, 6, C.cloth, C.cloth_d)
			_p(img, 14, 9, C.o); _p(img, 18, 9, C.o); _f(img, 14, 12, 5, 1, C.o)
			_f(img, 8, 3, 16, 3, C.hay_d); _f(img, 11, 0, 10, 4, C.hay)
			_f(img, 3, 20, 3, 3, C.hay); _f(img, 26, 20, 3, 3, C.hay)
		"bench":
			_f(img, 2, 8, 36, 5, C.wood); _f(img, 2, 8, 36, 1, C.wood_l)
			_f(img, 2, 14, 36, 3, C.wood_d)
			_f(img, 5, 16, 3, 7, C.bark_d); _f(img, 32, 16, 3, 7, C.bark_d)
		"table":
			_f(img, 2, 6, 36, 10, C.wood); _f(img, 2, 6, 36, 2, C.wood_l); _f(img, 2, 15, 36, 2, C.wood_d)
			_f(img, 5, 16, 3, 10, C.bark_d); _f(img, 32, 16, 3, 10, C.bark_d)
			_f(img, 10, 2, 5, 6, C.cream); _f(img, 24, 3, 6, 4, C.gold)
		"banner":
			_f(img, 2, 0, 2, 44, C.bark_d)
			_f(img, 4, 2, 14, 24, C.red); _f(img, 4, 26, 6, 6, C.red); _f(img, 12, 26, 6, 6, C.red)
			_f(img, 8, 8, 6, 6, C.gold)
		"anvil":
			_f(img, 4, 4, 24, 7, C.stone_d); _f(img, 4, 4, 24, 2, C.stone_l); _f(img, 26, 6, 5, 3, C.stone_d)
			_f(img, 11, 11, 10, 6, C.stone_d); _f(img, 7, 17, 18, 6, C.bark)
		"cauldron":
			_oval(img, 16, 16, 12, 10, Color("3a3540"), Color("26222b"))
			_oval(img, 16, 9, 10, 3, Color("7fd06a"), Color("5aa84a"))
			_p(img, 12, 7, C.lily_l); _p(img, 19, 8, C.lily_l)
			_f(img, 6, 24, 3, 4, Color("26222b")); _f(img, 23, 24, 3, 4, Color("26222b"))
		"well":
			_oval(img, 16, 20, 12, 9, C.stone, C.stone_d)
			_oval(img, 16, 18, 8, 5, Color("2f82ab"))
			_f(img, 5, 2, 2, 16, C.bark); _f(img, 25, 2, 2, 16, C.bark); _f(img, 3, 1, 26, 3, C.red)
		"crystal":
			for o in [[12, 6, 5, 24], [6, 16, 4, 14], [18, 14, 4, 16]]:
				for y in o[3]:
					var half: int = max(1, int(o[2] * min(1.0, float(y) / 5.0)))
					_f(img, o[0] - half + 2, o[1] + y, half * 2, 1, C.crystal if y % 6 < 4 else C.crystal_d)
				_f(img, o[0] + 1, o[1] + 2, 1, o[3] - 4, C.crystal_l)
		"mail_sacks":
			for o in [[10, 14, 9], [26, 15, 8], [18, 8, 7]]:
				_oval(img, o[0], o[1], o[2], o[2] - 1, C.cloth, C.cloth_d)
				_f(img, o[0] - 2, o[1] - o[2], 4, 2, C.bark)
			_f(img, 14, 12, 6, 4, C.white); _p(img, 16, 13, C.red)
		"bush_small":
			_oval(img, 16, 19, 12, 9, C.leaf, C.leaf_d, C.leaf_l)
			for i in 5:
				_p(img, r.randi_range(8, 24), r.randi_range(13, 24), [C.red, C.pink, C.white][i % 3])
		"bones":
			_f(img, 6, 18, 14, 2, C.bone); _oval(img, 6, 19, 2, 2, C.bone); _oval(img, 20, 19, 2, 2, C.bone)
			_oval(img, 23, 12, 5, 4, C.bone, C.bone_d); _p(img, 22, 12, C.o); _p(img, 25, 12, C.o)
		_:
			return null
	_outline(img)
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- scattered ground details

const DETAILS := ["flowers", "flowers2", "tall_grass", "clover", "pebbles", "mushrooms", "fern", "leaves",
	"cave_pebbles", "cave_crystal", "puddle", "lily", "path_stones", "flowers3"]

## One row of 32x32 cells, one per detail in DETAILS order. Drawn straight onto the ground.
static func make_detail_atlas() -> ImageTexture:
	var img := _img(32 * DETAILS.size(), 32)
	for i in DETAILS.size():
		var r := RandomNumberGenerator.new()
		r.seed = i * 977 + 3
		var ox := i * 32
		match DETAILS[i]:
			"flowers", "flowers2", "flowers3":
				var cols: Array = [[C.white, C.yellow], [C.pink, C.red], [C.purple, C.white]][DETAILS.find(DETAILS[i]) % 3 if DETAILS[i] != "flowers3" else 2]
				for k in 5:
					_flower(img, ox + r.randi_range(4, 27), r.randi_range(5, 26), cols[k % 2])
			"tall_grass":
				for k in 9:
					var x := ox + r.randi_range(4, 27)
					var y := r.randi_range(12, 28)
					for t in r.randi_range(3, 6):
						_p(img, x + (1 if t > 3 else 0), y - t, C.grass_l if t > 2 else C.grass_d)
			"clover":
				for k in 6:
					var x := ox + r.randi_range(4, 27)
					var y := r.randi_range(4, 27)
					_p(img, x, y, C.leaf_l); _p(img, x + 1, y, C.leaf); _p(img, x, y + 1, C.leaf)
			"pebbles", "cave_pebbles":
				for k in 4:
					var x := ox + r.randi_range(4, 26)
					var y := r.randi_range(6, 26)
					var base: Color = C.stone if DETAILS[i] == "pebbles" else Color("7a6a5e")
					_f(img, x, y, 3, 2, base); _p(img, x, y, base.lightened(0.3)); _f(img, x, y + 2, 3, 1, base.darkened(0.35))
			"mushrooms":
				for k in 3:
					var x := ox + r.randi_range(6, 24)
					var y := r.randi_range(10, 24)
					_f(img, x, y + 2, 2, 3, C.cream)
					_f(img, x - 2, y, 6, 3, C.red); _p(img, x - 1, y, C.white); _p(img, x + 2, y + 1, C.white)
			"fern":
				for k in 7:
					var a := -PI / 2 + (k - 3) * 0.35
					for t in 10:
						_p(img, ox + 16 + int(cos(a) * t), 26 + int(sin(a) * t), C.leaf if t % 3 else C.leaf_l)
			"leaves":
				for k in 7:
					_f(img, ox + r.randi_range(3, 27), r.randi_range(3, 27), 2, 1, [C.orange, C.hay_d, C.red_d][k % 3])
			"cave_crystal":
				for k in 2:
					var x := ox + r.randi_range(8, 22)
					var y := r.randi_range(10, 22)
					_f(img, x, y, 2, 5, C.crystal); _p(img, x, y, C.crystal_l); _f(img, x + 3, y + 2, 2, 3, C.crystal_d)
			"puddle":
				_oval(img, ox + 16, 18, 8, 3, Color(0.3, 0.45, 0.55, 0.7))
				_p(img, ox + 13, 17, Color(0.7, 0.85, 0.95, 0.8))
			"lily":
				for k in 2:
					var x := ox + r.randi_range(8, 22)
					var y := r.randi_range(8, 22)
					_oval(img, x, y, 4, 3, C.lily, C.lily.darkened(0.2))
					_p(img, x, y, C.water)
					if k == 0:
						_flower(img, x + 1, y - 1, C.pink)
			"path_stones":
				for k in 3:
					var x := ox + r.randi_range(4, 24)
					var y := r.randi_range(5, 24)
					_f(img, x, y, 4, 3, Color("bfa074")); _f(img, x, y + 3, 4, 1, Color("8a6a42"))
	return ImageTexture.create_from_image(img)
