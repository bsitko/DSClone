"""Renders the Bramblemoor Toolkit's asset palette: every prop, piece of furniture, house, tree and rock
the map renderer knows, each on its own with its shadow, in the game's look. The toolkit shows these
in its palette and on the map canvas, and the game uses them for maps that are changed but not baked yet.

    python tools/render/palette.py OUT_DIR [name ...] [--quick]

Writes OUT_DIR/<name>.png (2x scale: 64 px per tile, like every render) and OUT_DIR/palette.json:
    name -> {"ox", "oy": where the picture's top-left sits relative to the tile's top-left, in px at 2x,
             "w", "h": the footprint in tiles, "group": palette section}
"""
import sys, os, json, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from common import *
import kit
import trees
import furn  # registers furniture in kit.DECOR
import castle
castle.register(kit.DECOR)
import rocks
import fences

args = [a for a in sys.argv[1:] if not a.endswith('.py')]
if "--" in sys.argv:
    args = sys.argv[sys.argv.index("--") + 1:]
QUICK = "--quick" in args
args = [a for a in args if not a.startswith("--")]
OUT = args[0]
ONLY = set(args[1:])
os.makedirs(OUT, exist_ok=True)

# footprint (w, h) in tiles for things that are bigger than one tile
SIZE = {"hearth": (3, 1), "bar_counter": (5, 1), "shelves": (5, 1), "trestle_table": (3, 1), "stairs": (2, 3),
        "bed": (2, 2), "trough": (2, 1), "pigeonholes": (4, 1), "post_counter": (4, 1), "loom": (2, 1),
        "stall": (2, 1), "waterwheel": (2, 2), "cave_mouth": (3, 2), "cart": (2, 1), "laundry": (2, 1), "cart_wrecked": (2, 1), "house": (6, 3),
        "house_shop": (4, 3), "castle_wall": (3, 1), "castle_tower": (2, 2), "castle_gate": (4, 1), "fountain": (3, 3),
        "fence_split_rail": (3, 1), "fence_wattle": (3, 1), "wall_drystone": (3, 1)}
# Tipsy Turnip pieces (furn.py): the rougher variants take the same footprint as the piece they vary
SIZE.update({"hearth_rough": (3, 1), "bar_counter_planked": (5, 1), "trestle_table_planked": (3, 1), "bed_draped": (2, 2),
             "woven_runner": (4, 1), "stairs_down": (2, 2)})
SIZE.update({"charcoal": (2, 1)})   # Mossbury landmarks (kit.py)
SIZE.update({"cellar_doors": (2, 2), "cellar_steps": (2, 3), "cask_rack": (3, 1), "bottle_rack": (2, 1), "hanging_hams": (2, 1),
             "root_bins": (2, 1)})   # the cellar set (kit.py outside, furn.py inside)
SIZED = {"hearth", "bar_counter", "shelves", "trestle_table", "stairs", "bed", "trough", "pigeonholes", "post_counter", "loom",
         "hearth_rough", "bar_counter_planked", "trestle_table_planked", "bed_draped", "woven_runner", "stairs_down", "charcoal", "cellar_doors", "cellar_steps", "cask_rack", "bottle_rack",
         "hanging_hams", "root_bins"}
TALL = {"stairs", "bed", "bed_draped", "stairs_down", "cellar_doors", "cellar_steps"}   # sized pieces that take a depth ("h") as well as a width
INDOOR = {"hearth", "bar_counter", "shelves", "trestle_table", "stool", "stairs", "bed",
          "chamber_pot", "bottles", "trapdoor", "hatch", "clothes_chest", "trough", "pigeonholes", "post_counter",
          "turnips", "loom", "portrait", "soup_pot",
          "hearth_rough", "bar_counter_planked", "trestle_table_planked", "bed_draped", "barrel_banded",
          "clothes_chest_strapped", "guest_door", "wall_candle", "leak_bucket", "woven_runner", "stairs_down",
          "cellar_steps", "cask_rack", "bottle_rack", "cobweb", "hanging_hams", "root_bins", "rat_hole", "rat_nest", "cellar_lantern"}

# the cellar set gets its own palette section in the Toolkit (the outside cellar doors stay in Props)
CELLAR = {"cellar_steps", "cask_rack", "bottle_rack", "cobweb", "hanging_hams", "root_bins", "rat_hole", "rat_nest", "cellar_lantern"}

# the canvas: 14 x 12 tiles, every asset stands with its top-left tile at (4, 7)
CW, CH, AX, AY = 14, 12, 4, 7


def build(name):
    if name == "house":
        w, h = SIZE["house"]
        return kit.house(AX + 0.05, AX + w - 0.05, AY - h + 1 + 1.3, AY + h - 1 + 0.85 - 2 + 0, [AX + 2.5], [AX + 0.5, AX + 4.5],
                         style=0, seed=1)
    if name == "house_timber":
        w, h = SIZE["house"]
        return kit.house(AX + 0.05, AX + w - 0.05, AY - h + 1 + 1.3, AY + h - 1 + 0.85 - 2 + 0, [AX + 2.5], [AX + 0.5, AX + 4.5],
                         style=1, seed=2)
    if name == "house_shop":
        w, h = SIZE["house_shop"]
        return kit.house(AX + 0.05, AX + w - 0.05, AY - h + 1 + 1.3, AY + 0.85, [AX + 2.5], [], style=1, seed=3,
                         shops=[AX + 1.5, AX + 3.5])
    if name in ("castle_wall", "castle_gate"):
        tiles = ["." * CW for _ in range(CH)]
        row = list(tiles[AY])
        for x in range(AX, AX + SIZE[name][0]):
            row[x] = "C"
        if name == "castle_gate":
            row[AX + 1] = row[AX + 2] = "G"
        tiles[AY] = "".join(row)
        out = castle.outside_mask(tiles)
        if name == "castle_gate":
            return castle.gatehouse(AX + 1, AX + 3, AY, tiles, 1)
        objs = []
        for x in range(AX, AX + 3):
            objs += castle.wall_tile(tiles, out, x, AY, x)
        return objs
    if name == "castle_tower":
        return castle.tower(AX, AY - 1, AX + 2, AY + 1, 2)
    if name.startswith("tree_"):
        return trees.make(name, AX + 0.5, AY + 0.7, name[5:], size=0.95, seed=AX * 31 + AY)
    if name == "boulder":
        return rocks.boulder(AX, AY, 3)
    if name == "outcrop":
        # one tile of outcrop, as drafts show each A tile: a plinth with a block or two on it
        objs = []
        rocks.outcrops(["." * 3, ".A.", "." * 3], lambda n, o, b: objs.extend(o))
        dx, dy = AX - 1, AY - 1
        for o in objs:
            o.location.x += dx
            o.location.y -= dy * K
        return objs
    if name in ("fence_split_rail", "fence_wattle", "wall_drystone"):
        fn = {"fence_split_rail": fences.split_rail, "fence_wattle": fences.wattle, "wall_drystone": fences.drystone}[name]
        return fn((AX + 0.1, AY + 0.6), (AX + 2.9, AY + 0.6), seed=4)
    if name in fences.WEAK:
        return fences.breakable(name, AX, AY)
    if name == "fence":
        return kit.fence_line((AX + 0.1, AY + 0.6), (AX + 2.9, AY + 0.6), seed=4)
    if name == "fountain":
        return kit.DECOR[name](AX + 0.5, AY + 0.75)
    kw = {}
    if name in SIZED:
        kw = {"w": SIZE[name][0]} if name not in TALL else {"w": SIZE[name][0], "h": SIZE[name][1]}
    return kit.DECOR[name](AX + 0.5, AY + 0.75, **kw)


def names():
    out = ["house", "house_timber", "house_shop", "castle_wall", "castle_tower", "castle_gate", "tree_oak", "tree_beech", "tree_birch", "boulder", "fence",
           "outcrop", "fence_split_rail", "fence_wattle", "wall_drystone"] + list(fences.WEAK)
    out += sorted(k for k in kit.DECOR if k not in ("sign",)) + ["sign"]
    return out


def group(name):
    if name.startswith("house"):
        return "Buildings"
    if name.startswith("castle_"):
        return "Castle"
    if name in ("outcrop",) or name.startswith("weak_") or name.startswith("fence_") or name == "wall_drystone":
        return "Rocks and fences"
    if name.startswith("tree_") or name in ("boulder", "fence", "bush_small", "stump", "log", "mushrooms", "rock",
                                             "sunflower", "flower_pot", "flower_box", "crystal", "bones", "waterwheel", "cave_mouth"):
        return "Nature"
    if name in CELLAR:
        return "Cellar"
    if name in INDOOR:
        return "Furniture"
    return "Props"


meta = {}
path = os.path.join(OUT, "palette.json")
if os.path.exists(path):
    meta = json.load(open(path))
for name in names():
    if ONLY and name not in ONLY:
        continue
    s = reset()
    sun()
    objs = build(name)
    if name in ("cellar_steps", "cellar_lantern"):
        # their lights are for the dark room; on the palette's open ground they only cast a big haze
        for o in [o for o in bpy.context.scene.objects if o.type == 'LIGHT' and o.data.type != 'SUN']:
            bpy.data.objects.remove(o, do_unlink=True)
    # a ground that only catches shadows, so each piece keeps its own shadow on a clear background
    gx, gy, _ = tile_to_world(CW / 2, CH / 2)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(gx, gy, 0))
    catcher = bpy.context.object
    catcher.is_shadow_catcher = True
    if name in kit.HOLES:
        # a stairwell: open the catcher over its footprint so the steps going down show
        w, h = SIZE.get(name, (1, 1))
        hx, hy, _ = tile_to_world(AX + w / 2, AY + h / 2)
        bpy.ops.mesh.primitive_cube_add(size=1, location=(hx, hy, 0))
        cutter = bpy.context.object
        cutter.scale = (w, h * K, 1)
        cutter.hide_render = True
        cut = catcher.modifiers.new("hole", 'BOOLEAN'); cut.operation = 'DIFFERENCE'; cut.object = cutter
    s.cycles.samples = 16 if QUICK else 48
    s.render.film_transparent = True
    camera(CW / 2, CH / 2, CW, CW * PX, CH * PX)
    out = os.path.join(OUT, name + "_full.png")
    s.render.filepath = out
    bpy.ops.render.render(write_still=True)
    from PIL import Image
    im = Image.open(out).convert("RGBA")
    os.remove(out)
    # the shadow catcher leaves a faint haze over the whole frame: drop it
    im.putalpha(im.getchannel("A").point(lambda a: 0 if a < 28 else a))
    box = im.getchannel("A").getbbox()
    if not box:
        print("EMPTY", name)
        continue
    try:
        from crisp import sharpen
        crop = sharpen(im.crop(box))
    except Exception:
        crop = im.crop(box)
    crop.save(os.path.join(OUT, name + ".png"), optimize=True)
    w, h = SIZE.get(name, (1, 1))
    top_tile = AY - (h - 1) if name.startswith("house") or name == "castle_tower" else AY
    meta[name] = {"ox": box[0] - AX * PX, "oy": box[1] - top_tile * PX, "w": w, "h": h, "group": group(name)}
    json.dump(meta, open(path, "w"), indent=1, sort_keys=True)
    print("rendered", name, flush=True)

# kit.FLAT and kit.WALK are the one place these lists live; the Toolkit reads them from palette.json
for name, m in meta.items():
    for flag, names in (("flat", kit.FLAT), ("walk", kit.WALK)):
        if name in names:
            m[flag] = True
        else:
            m.pop(flag, None)
json.dump(meta, open(path, "w"), indent=1, sort_keys=True)
