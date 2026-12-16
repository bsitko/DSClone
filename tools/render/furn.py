"""Interiors and the odd outdoor extra: room shells (floor, walls, windows, ceiling that only casts
shadows), tavern and cottage furniture, the water trough, and the lights that make indoor scenes moody.

A map becomes an interior when its JSON has "interior": {...}. Tiles: X wall, . floor, o furniture
footprint (solid, drawn by the decor on it), s stairs (walkable), d doorway in a wall (a warp makes it
walkable). Furniture comes from decor entities like outdoors; wide pieces take "w" (and "h") in tiles.
Importing this module registers its builders in kit.DECOR.
"""
import math, random
import bpy
from mathutils import Vector
from common import *
import kit
from kit import W_, M, bevel, FLOWERS

NOCAM = []   # objects that cast shadows but never show (the ceiling)


def _mats():
    return {
        "plank": [tex_mat("plank%d" % i, c, d, scale=7, grain='X', bump=0.7, var=0.6)
                  for i, (c, d) in enumerate((("#8e6e4c", "#5a4228"), ("#86664a", "#523c24"), ("#927250", "#5e462a"),
                                              ("#7e6044", "#4a3620")))],
        "wallplaster": tex_mat("wallplaster", "#d9cbac", "#9c8a6a", scale=3, var=0.7, bump=0.5, bump_scale=18),
        "wallplank": tex_mat("wallplank", "#7a5a3a", "#3e2a18", scale=12, grain='Z', bump=0.7, var=0.6),
        "hearthstone": tex_mat("hearthstone", "#8e8678", "#4a443c", scale=5, var=0.8, bump=1.2, bump_scale=7),
        "soot": tex_mat("soot", "#2a2420", "#0e0c0a", scale=4, var=0.6, bump=0.4),
        "straw": tex_mat("straw", "#d4b062", "#8a6a2a", scale=90, grain='X', bump=1.0, bump_scale=80),
        "wool": tex_mat("wool", "#8a3a2a", "#4a1e16", scale=10, var=0.5, bump=0.5, bump_scale=50),
        "linen": tex_mat("linen", "#d8ccb0", "#9a8a6c", scale=10, var=0.4, bump=0.3, bump_scale=60),
        "pewter": tex_mat("pewter", "#8a8a86", "#4a4a48", rough=0.35, metal=0.8, var=0.4, bump=0.05),
        "clay": tex_mat("clay", "#a8683e", "#6a3a1e", rough=0.6, scale=5, var=0.4, bump=0.2),
        "bottle": tex_mat("bottle", "#3a5a3a", "#1a2a1a", rough=0.2, var=0.4, bump=0),
        "water": tex_mat("troughwater", "#3a5a4e", "#16241e", rough=0.06, var=0.5, bump=0.05),
    }


def _light(kind, loc, energy, color, size=0.1, rot=None, name="l"):
    bpy.ops.object.light_add(type=kind, location=loc)
    l = bpy.context.object
    l.name = name
    l.data.energy = energy
    l.data.color = color
    if kind == 'AREA':
        l.data.size = size
    else:
        l.data.shadow_soft_size = size
    if rot is not None:
        l.rotation_euler = rot
    return l


def candle_light(x, y, z, energy=12.0):
    _light('POINT', (x, y, z), energy, (1.0, 0.62, 0.3), 0.03, name="candle")


# ---------------------------------------------------------------- the room shell
def room(tiles, cfg):
    """Floor boards, walls (tall at the back, sides; a knee wall at the front so we see in), window
    holes the sun shines through, a doorway, and a ceiling that casts shadow but is never drawn."""
    H, W = len(tiles), len(tiles[0])
    mats = _mats()
    wh = float(cfg.get("wall_h", 2.6))
    CELLAR = cfg.get("walls", "plaster") == "cellar"   # below ground: damp rubble walls, earth and broken flags
    STONE = cfg.get("walls", "plaster") == "stone" or CELLAR   # castle halls, cellars, stone shops
    if CELLAR:
        wallm = cellar_stone()
    elif STONE:
        import castle
        wallm = castle.stone()
    else:
        wallm = mats["wallplank"] if cfg.get("walls", "plaster") == "plank" else mats["wallplaster"]
    rng = random.Random(5)
    parts = []
    at = lambda x, y: tiles[y][x] if 0 <= x < W and 0 <= y < H else 'X'
    floor = lambda c: c in ".osd"
    # stairwells (stairs_down) cut holes in the floor: no boards or straw there, the stairs go down
    holes = [tuple(h) for h in cfg.get("holes", [])]
    in_hole = lambda x, y: any(hx <= x < hx + hw and hy <= y < hy + hh for hx, hy, hw, hh in holes)
    # floor boards: east-west planks, each slightly different, with gaps and the odd sunken one
    if CELLAR:
        parts.extend(cellar_floor(tiles, floor, in_hole, rng))
    elif STONE:
        # flagstone floor instead of boards
        import castle
        fl_ = [(x, y) for y in range(H) for x in range(W) if floor(at(x, y)) and at(x, y) != 'd' and not in_hole(x, y)]
        for (x, y) in fl_:
            bx, by, _ = W_(x + 0.5, y + 0.5)
            parts.append(box((bx, by, 0.015), (1.0, K, 0.03), castle.paving_stone()))
    for y in range(0 if not STONE else H, H):
        x = 0
        while x < W:
            if not floor(at(x, y)) or at(x, y) == 'd' or in_hole(x, y):
                x += 1
                continue
            x2 = x
            while x2 + 1 < W and floor(at(x2 + 1, y)) and at(x2 + 1, y) != 'd' and not in_hole(x2 + 1, y):
                x2 += 1
            for k in range(5):
                yy = y + 0.1 + k * 0.2
                cx = x - rng.uniform(0, 3.0)
                while cx < x2 + 1:
                    ln = rng.uniform(3.0, 7.0)
                    a, b = max(cx, x), min(cx + ln, x2 + 1)
                    if b - a > 0.05:
                        bx, by, _ = W_((a + b) / 2, yy)
                        parts.append(box((bx, by, 0.02 + rng.uniform(-0.006, 0.006)), (b - a - 0.015, 0.2 * K - 0.02, 0.05),
                                         rng.choice(mats["plank"]), rot=(rng.uniform(-0.004, 0.004), 0, 0)))
                    cx += ln
            x = x2 + 1
    # rushes and straw strewn on the floor, thicker along walls (medieval floors were never bare)
    for i in range(int(W * H * (0.5 if CELLAR else 1.6))):
        fx, fy = rng.uniform(0, W), rng.uniform(0, H)
        if not floor(at(int(fx), int(fy))) or in_hole(int(fx), int(fy)):
            continue
        near_wall = any(at(int(fx) + dx, int(fy) + dy) == 'X' for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if not near_wall and rng.random() < 0.6:
            continue
        bx, by, _ = W_(fx, fy)
        a = rng.uniform(0, math.pi)
        parts.append(box((bx, by, 0.055), (rng.uniform(0.15, 0.35), 0.012, 0.008), mats["straw"], rot=(0, 0, a)))
    # walls
    windows = set(cfg.get("windows", []))
    for y in range(H):
        for x in range(W):
            if at(x, y) not in "Xd":
                continue
            nb = [at(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)]
            if not any(floor(at(x + dx, y + dy)) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                continue   # deep wall or a corner: leave it black
            cx, cy, _ = W_(x + 0.5, y + 0.5)
            south_open = floor(at(x, y + 1))
            north_open = floor(at(x, y - 1)) and not south_open
            if at(x, y) == 'd':
                # doorway: a worn stone threshold and daylight spilling in from outside
                parts.append(bevel(box((cx, cy, 0.04), (0.9, K * 0.9, 0.08), M("found")), 0.03))
                for sx in (-1, 1):
                    parts.append(box((cx + sx * 0.5, cy, 0.25), (0.14, K, 0.5), M("beam")))
                _light('AREA', (cx, cy - 0.3, 1.8), 180.0, (1.0, 0.93, 0.8), size=1.0, rot=(math.radians(60), 0, 0), name="doorday")
                continue
            if north_open:
                # the front wall is cut down to a knee wall with a beam on top so we can see in
                parts.append(box((cx, cy, 0.25), (1.0, K, 0.5), wallm))
                parts.append(box((cx, cy, 0.54), (1.04, K * 0.6, 0.1), M("beam")))
                continue
            T_ = 0.3   # back walls are thin, standing on the south edge of their tile
            wy = cy - K / 2 + T_ / 2
            if south_open and x in windows:
                # a window hole with an oak frame, a cross and the shutters folded open inside
                fy = cy - K / 2
                parts.append(box((cx, wy, 0.5), (1.0, T_, 1.0), wallm))
                parts.append(box((cx, wy, (1.9 + wh) / 2), (1.0, T_, wh - 1.9), wallm))
                for sx in (-1, 1):
                    parts.append(box((cx + sx * 0.44, wy, 1.45), (0.12, T_, 0.9), wallm))
                    parts.append(box((cx + sx * 0.66, fy - 0.08, 1.45), (0.38, 0.04, 0.85), M("door"), rot=(0, 0, sx * 0.5)))
                parts.append(box((cx, fy - 0.04, 0.97), (0.98, 0.14, 0.07), M("oak")))
                parts.append(box((cx, fy - 0.02, 1.93), (0.98, 0.1, 0.1), M("oak")))
                parts.append(box((cx, fy + 0.02, 1.45), (0.05, 0.05, 0.9), M("oak")))
                parts.append(box((cx, fy + 0.02, 1.45), (0.8, 0.05, 0.05), M("oak")))
                continue
            if south_open:
                parts.append(box((cx, wy, wh / 2), (1.0, T_, wh), wallm))
            else:
                parts.append(box((cx, cy, wh / 2), (1.0, K, wh), wallm))
            if south_open:
                fy = cy - K / 2
                parts.append(box((cx, fy - 0.03, 0.1), (1.02, 0.06, 0.2), M("beam")))       # skirting
                parts.append(box((cx, fy - 0.04, wh - 0.1), (1.02, 0.1, 0.2), M("beam")))   # wall plate
                if CELLAR and x % 5 == 3 and at(x, y + 1) == '.':
                    # an old timber prop under the taproom's floor beams, a stone pad at its foot
                    parts.append(bevel(box((cx - 0.3, fy - 0.12, wh / 2), (0.2, 0.2, wh), _wood("cellar_post", "#4e3a26", "#241a10")), 0.03))
                    parts.append(bevel(box((cx - 0.3, fy - 0.12, 0.06), (0.34, 0.32, 0.12), M("found")), 0.03))
                if x % 3 == 0 and not STONE:
                    parts.append(box((cx - 0.45, fy - 0.05, wh / 2), (0.16, 0.1, wh), M("beam")))   # timber post
                    if cfg.get("joinery"):
                        parts.append(bevel(box((cx - 0.45, fy - 0.09, wh - 0.28),
                                               (0.36, 0.21, 0.2), M("oak")), 0.025))
                        parts.append(limb((cx - 0.45, fy - 0.11, wh - 0.85),
                                          (cx + 0.23, fy - 0.11, wh - 0.14), 0.08, 0.08, M("beam")))
                if x % 6 == 1 and not STONE:
                    parts.append(limb((cx - 0.4, fy - 0.04, 0.3), (cx + 0.6, fy - 0.04, wh - 0.3), 0.06, 0.06, M("beam")))  # brace
            if south_open:
                parts.append(box((cx, wy, wh + 0.02), (1.0, T_, 0.04), mats["soot"]))
            else:
                parts.append(box((cx, cy, wh + 0.02), (1.0, K, 0.04), mats["soot"]))   # dark top so walls read
    # the ceiling: shadow only, so light comes in through windows and the door, and from fires
    # over the room only, so the low sun can reach the back windows from outside
    fl = [(x, y) for y in range(H) for x in range(W) if floor(at(x, y))]
    y0 = min(p[1] for p in fl) - 0.3 / K
    y1 = H + 1
    bpy.ops.mesh.primitive_plane_add(size=1, location=(W / 2, -(y0 + y1) / 2 * K, wh + 0.05))
    c = bpy.context.object
    c.scale = (W + 2, (y1 - y0) * K, 1)
    c.visible_camera = False
    c["nocam"] = True
    NOCAM.append(c)
    fill = float(cfg.get("room_fill", 90.0))
    if fill > 0:
        l = _light('AREA', (W / 2, -H / 2 * K, wh - 0.1), fill, tuple(cfg.get("fill_color", (1.0, 0.8, 0.6))), name="roomfill")
        l.data.shape = 'RECTANGLE'; l.data.size = W * 0.8; l.data.size_y = H * K * 0.7
    g = bpy.data.objects.get("ground")
    if g:
        g.visible_camera = False
        g["nocam"] = True
    return parts


def interior_lights(cfg):
    """Daylight as a low sun through the back windows, a dim warm fill, and dark beyond."""
    s = bpy.context.scene
    for o in list(s.objects):
        if o.type == 'LIGHT' and o.data.type == 'SUN':
            d = Vector(cfg.get("sun_dir", (0.35, -0.8, -0.55))).normalized()
            o.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
            o.data.energy = float(cfg.get("sun", 10.0))
            o.data.angle = math.radians(1.0)
            o.data.color = (1.0, 0.9, 0.72)
    bg = s.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (1.0, 0.82, 0.6, 1)
    bg.inputs[1].default_value = float(cfg.get("fill", 0.05))
    s.world.cycles_visibility.camera = False   # outside the room is black, not sky
    s.view_settings.exposure = float(cfg.get("exposure", 0.8))


# ---------------------------------------------------------------- furniture
def _center(tx, ty, w, h=1):
    """Builders get the base of the entity's first tile; wide pieces are centered on their footprint."""
    return W_(tx - 0.5 + w / 2, ty - 0.75 + h / 2)


def hearth(tx, ty, w=3):
    """A big stone fireplace built into the back wall, fire burning, a pot hanging over it."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    by += 0.15
    o = []
    hs = mats["hearthstone"]
    o.append(bevel(box((bx - w / 2 + 0.3, by, 1.3), (0.6, 0.8, 2.6), hs), 0.05))
    o.append(bevel(box((bx + w / 2 - 0.3, by, 1.3), (0.6, 0.8, 2.6), hs), 0.05))
    o.append(bevel(box((bx, by, 1.9), (w, 0.8, 0.5), hs), 0.05))
    o.append(box((bx, by - 0.38, 1.66), (w + 0.2, 0.2, 0.12), M("beam")))   # mantel
    o.append(box((bx, by + 0.3, 0.9), (w - 1.2, 0.2, 1.8), mats["soot"]))
    o.append(bevel(box((bx, by - 0.1, 0.06), (w + 0.4, 1.2, 0.12), hs), 0.03))
    for k in range(3):   # logs
        o.append(cyl((bx - 0.2 + k * 0.2, by - 0.05 + k * 0.08, 0.2 + (k % 2) * 0.1), 0.09, 0.9, M("bark"), rot=(0, math.pi / 2, 0.3 - k * 0.3), verts=10))
    for k in range(5):   # flames
        o.append(ball((bx - 0.3 + k * 0.15, by - 0.05, 0.45), 0.1 + 0.03 * (k % 2), M("flame"), scale=(0.8, 0.8, 2.2 - abs(k - 2) * 0.4), subdiv=2))
    o.append(limb((bx, by, 1.5), (bx, by - 0.05, 0.95), 0.012, 0.012, M("iron")))
    o.append(ball((bx, by - 0.05, 0.8), 0.22, M("iron"), scale=(1, 1, 0.8), subdiv=3))
    for k in range(4):   # things on the mantel
        o.append(cyl((bx - 1.0 + k * 0.6, by - 0.38, 1.82), 0.06, 0.2 if k % 2 else 0.14, mats["clay"] if k % 2 else mats["pewter"], verts=10))
    _light('POINT', (bx, by - 0.3, 0.5), 220.0, (1.0, 0.5, 0.2), 0.12, name="fire")
    _light('POINT', (bx, by - 0.9, 0.35), 60.0, (1.0, 0.55, 0.25), 0.3, name="embers")
    return o


def bar_counter(tx, ty, w=5):
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    o = [bevel(box((bx, by, 0.55), (w, 0.6, 1.1), M("wood")), 0.03)]
    o.append(bevel(box((bx, by + 0.02, 1.13), (w + 0.1, 0.75, 0.07), M("oak")), 0.02))
    for k in range(int(w) + 1):
        o.append(box((bx - w / 2 + k * w / int(w), by - 0.31, 0.55), (0.08, 0.04, 1.1), M("beam")))
    r = random.Random(int(tx * 7 + ty))
    for k in range(int(w * 1.4)):
        x = bx - w / 2 + 0.3 + r.uniform(0, w - 0.6)
        if r.random() < 0.6:
            o.append(cyl((x, by + r.uniform(-0.15, 0.15), 1.25), 0.06, 0.17, mats["pewter"] if r.random() < 0.5 else M("staves"), verts=10))
        else:
            o.append(cyl((x, by + r.uniform(-0.15, 0.15), 1.17), 0.1, 0.01, tex_mat("spill", "#4a3418", rough=0.05, var=0.2, bump=0), verts=12))
    candle(bx + w / 2 - 0.4, by, 1.17, o)
    return o


def candle(x, y, z, o, energy=10.0):
    o.append(cyl((x, y, z + 0.02), 0.07, 0.04, M("iron"), verts=10))
    o.append(cyl((x, y, z + 0.11), 0.03, 0.16, tex_mat("wax", "#efe2c0", rough=0.5, var=0.2, bump=0), verts=8))
    o.append(ball((x, y, z + 0.22), 0.022, M("flame"), scale=(1, 1, 2), subdiv=1))
    candle_light(x, y - 0.05, z + 0.3, energy)


def shelves(tx, ty, w=5):
    """Shelves against the back wall: jugs, bottles, cups, and a rack of kegs on their sides."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    by += 0.2
    o = []
    r = random.Random(int(tx * 3 + ty))
    for z in (1.1, 1.6, 2.1):
        o.append(box((bx, by, z), (w - 0.2, 0.45, 0.05), M("oak")))
        x = bx - w / 2 + 0.3
        while x < bx + w / 2 - 0.3:
            kind = r.random()
            if kind < 0.35:
                o.append(lathe((x, by, z + 0.025), [(0.06, 0), (0.1, 0.08), (0.08, 0.2), (0.035, 0.26), (0.04, 0.3)], mats["clay"], 12))
            elif kind < 0.6:
                o.append(cyl((x, by, z + 0.15), 0.045, 0.26, mats["bottle"], verts=10))
            elif kind < 0.85:
                o.append(cyl((x, by, z + 0.09), 0.06, 0.14, mats["pewter"], verts=10))
            x += r.uniform(0.18, 0.35)
    for sx in (-1, 1):
        o.append(box((bx + sx * (w / 2 - 0.1), by, 1.1), (0.08, 0.45, 2.2), M("beam")))
    for k in range(int(w // 1.2)):   # kegs below
        kx = bx - w / 2 + 0.6 + k * 1.2
        o.append(cyl((kx, by - 0.05, 0.38), 0.32, 0.7, M("staves"), rot=(math.pi / 2, 0, 0), verts=18))
        for dy in (-0.25, 0.25):
            bpy.ops.mesh.primitive_torus_add(location=(kx, by - 0.05 + dy, 0.38), major_radius=0.33, minor_radius=0.015, rotation=(math.pi / 2, 0, 0))
            o.append(assign(bpy.context.object, M("iron")))
        o.append(cyl((kx, by - 0.42, 0.25), 0.03, 0.12, M("oak"), rot=(math.pi / 2, 0, 0), verts=8))
    return o


def trestle_table(tx, ty, w=3):
    """A long rough table with a bench on each side, cups, a trencher of bread, a candle stub."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    o = [bevel(box((bx, by, 0.76), (w - 0.2, 0.9, 0.08), M("oak")), 0.02)]
    for sx in (-1, 1):
        o.append(box((bx + sx * (w / 2 - 0.45), by, 0.37), (0.1, 0.7, 0.74), M("oak")))
        o.append(box((bx + sx * (w / 2 - 0.45), by, 0.06), (0.14, 0.85, 0.1), M("oak")))
    o.append(box((bx, by, 0.2), (w - 0.9, 0.08, 0.08), M("oak")))
    for sy in (-1, 1):   # benches
        o.append(bevel(box((bx, by + sy * 0.72, 0.42), (w - 0.4, 0.3, 0.06), M("oak")), 0.02))
        for sx in (-1, 1):
            o.append(box((bx + sx * (w / 2 - 0.5), by + sy * 0.72, 0.2), (0.07, 0.26, 0.4), M("oak")))
    r = random.Random(int(tx * 5 + ty * 3))
    for k in range(int(w * 1.5)):
        x = bx - w / 2 + 0.4 + r.uniform(0, w - 0.8)
        y = by + r.uniform(-0.3, 0.3)
        if r.random() < 0.7:
            o.append(cyl((x, y, 0.88), 0.055, 0.16, mats["pewter"] if r.random() < 0.5 else M("staves"), verts=10))
        else:
            o.append(cyl((x, y, 0.81), 0.16, 0.02, M("wood"), verts=14))
            o.append(ball((x, y, 0.86), 0.09, tex_mat("bread", "#c98a44", "#8a5a24", var=0.4, bump=0.3), scale=(1.3, 1, 0.6), subdiv=2))
    candle(bx + r.uniform(-0.3, 0.3), by, 0.8, o, 8.0)
    return o


def stool(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [cyl((bx, by, 0.48), 0.2, 0.06, M("oak"), verts=14)]
    for k in range(3):
        a = k * math.tau / 3
        o.append(limb((bx + math.cos(a) * 0.13, by + math.sin(a) * 0.13, 0.46), (bx + math.cos(a) * 0.2, by + math.sin(a) * 0.2, 0.0), 0.025, 0.025, M("oak")))
    return o


def stairs(tx, ty, w=2, h=3):
    """Open wooden stairs climbing north into a hatch in the ceiling, with a hand rail."""
    bx, by, _ = _center(tx, ty, w, h)
    o = []
    n = 9
    depth = h * K
    _light('POINT', (bx + w / 2 + 0.3, by, 1.8), 25.0, (1.0, 0.62, 0.3), 0.05, name="stairlamp")
    o.append(box((bx + w / 2 + 0.15, by, 1.75), (0.1, 0.15, 0.25), M("iron")))
    o.append(ball((bx + w / 2 + 0.2, by, 1.9), 0.03, M("flame"), scale=(1, 1, 2), subdiv=1))
    for k in range(n):
        y = by - depth / 2 + (k + 0.5) * depth / n
        z = (k + 1) * 2.4 / n
        o.append(bevel(box((bx, y, z - 0.04), (w - 0.1, depth / n + 0.04, 0.07), M("oak")), 0.01))
        o.append(box((bx, y - depth / n / 2, z - 0.15), (w - 0.1, 0.03, 0.22), M("wood")))
    for sx in (-1, 1):
        o.append(limb((bx + sx * (w / 2 - 0.03), by - depth / 2, 0.0), (bx + sx * (w / 2 - 0.03), by + depth / 2, 2.4), 0.05, 0.05, M("beam")))
    o.append(limb((bx + w / 2, by - depth / 2, 0.95), (bx + w / 2, by + depth / 2, 3.2), 0.03, 0.03, M("oak")))
    for k in range(4):
        yy = by - depth / 2 + k * depth / 3
        zz = k * 2.4 / 3
        o.append(limb((bx + w / 2, yy, zz), (bx + w / 2, yy, zz + 0.95), 0.025, 0.025, M("oak")))
    return o


def bed(tx, ty, w=2, h=2, slept=True):
    """A plank bed with a straw mattress, a rumpled wool blanket thrown half off, one flat pillow."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w, h)
    o = []
    L, Wd = h * K * 0.92, w * 0.62
    o.append(bevel(box((bx, by, 0.25), (Wd, L, 0.12), M("oak")), 0.02))
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(box((bx + sx * (Wd / 2 - 0.04), by + sy * (L / 2 - 0.04), 0.28 + (0.2 if sy > 0 else 0)), (0.09, 0.09, 0.56 + (0.4 if sy > 0 else 0)), M("oak")))
    o.append(box((bx, by + L / 2 - 0.04, 0.6), (Wd, 0.06, 0.4), M("oak")))   # headboard
    o.append(bevel(box((bx, by, 0.4), (Wd - 0.08, L - 0.1, 0.18), mats["linen"]), 0.07))
    o.append(ball((bx, by + L / 2 - 0.3, 0.55), 0.2, mats["linen"], scale=(1.4, 0.8, 0.45), subdiv=2, displace=0.03, seed=3))
    # blanket: lumpy, crooked, dragged off one side
    bl = box((bx + 0.04, by - 0.2, 0.52), (Wd + 0.02, L * 0.62, 0.1), mats["wool"], rot=(0, 0, 0.06))
    sd = bl.modifiers.new("sub", 'SUBSURF'); sd.subdivision_type = 'SIMPLE'; sd.levels = sd.render_levels = 4
    tex = bpy.data.textures.new("rumple", 'CLOUDS'); tex.noise_scale = 0.25
    dm = bl.modifiers.new("rumple", 'DISPLACE'); dm.texture = tex; dm.strength = 0.12
    o.append(smooth(bl))
    o.append(box((bx + Wd / 2 + 0.05, by - 0.35, 0.28), (0.06, 0.7, 0.5), mats["wool"], rot=(0, 0.2, 0.05)))
    if slept:
        o.append(ball((bx - Wd / 2 - 0.3, by - L / 2 + 0.2, 0.08), 0.12, M("staves"), scale=(1.6, 0.8, 0.6), subdiv=2))  # a boot
    return o


def chamber_pot(tx, ty):
    mats = _mats()
    bx, by, _ = W_(tx, ty)
    o = [lathe((bx, by, 0), [(0.12, 0), (0.17, 0.06), (0.18, 0.15), (0.2, 0.2), (0.17, 0.21)], mats["clay"], 16)]
    o.append(cyl((bx, by - 0.05, 0.25), 0.06, 0.16, M("staves"), rot=(0.3, 0, 0), verts=10))   # a boot in it
    return o


def bottles(tx, ty):
    mats = _mats()
    bx, by, _ = W_(tx, ty)
    o = []
    for k, (dx, dy, down) in enumerate(((0, 0, False), (0.35, 0.1, True), (-0.3, 0.2, True))):
        if down:
            o.append(cyl((bx + dx, by + dy, 0.08), 0.075, 0.36, mats["bottle"], rot=(0, math.pi / 2, k), verts=12))
        else:
            o.append(cyl((bx + dx, by + dy, 0.18), 0.075, 0.36, mats["bottle"], verts=12))
            o.append(cyl((bx + dx, by + dy, 0.42), 0.03, 0.12, mats["bottle"], verts=8))
    return o


def trapdoor(tx, ty):
    bx, by, _ = W_(tx, ty - 0.25)
    o = [bevel(box((bx, by, 0.05), (0.95, 0.95 * K, 0.04), M("door")), 0.01)]
    for dy in (-0.3, 0.3):
        o.append(box((bx, by + dy, 0.075), (0.95, 0.08, 0.015), M("iron")))
    bpy.ops.mesh.primitive_torus_add(location=(bx + 0.3, by, 0.08), major_radius=0.07, minor_radius=0.012)
    o.append(assign(bpy.context.object, M("iron")))
    return o


def hatch(tx, ty):
    """A hole in the attic floor with a ladder going down."""
    bx, by, _ = W_(tx, ty - 0.25)
    o = [box((bx, by, 0.0), (0.9, 0.9 * K, 0.12), tex_mat("hole", "#0c0806", rough=1.0, var=0.1, bump=0))]
    for sx in (-1, 1):
        o.append(box((bx + sx * 0.5, by, 0.06), (0.1, 0.9 * K + 0.2, 0.08), M("beam")))
        o.append(limb((bx + sx * 0.28, by + 0.3, -0.6), (bx + sx * 0.28, by + 0.35, 0.7), 0.035, 0.035, M("oak")))
    o.append(box((bx, by + 0.36, 0.5), (0.6, 0.04, 0.04), M("oak")))
    return o


def clothes_chest(tx, ty):
    mats = _mats()
    o = kit.chest(tx, ty)
    bx, by, _ = W_(tx, ty)
    o.append(box((bx + 0.1, by - 0.1, 0.52), (0.5, 0.4, 0.04), mats["linen"], rot=(0.1, 0.05, 0.3)))
    return o


def trough(tx, ty, w=2):
    """A plank water trough on two trestles. Full or not, it has moss in it."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    L = w - 0.3
    o = [box((bx, by, 0.32), (L, 0.6, 0.06), M("staves"))]
    for sy in (-1, 1):
        o.append(bevel(box((bx, by + sy * 0.28, 0.48), (L, 0.06, 0.38), M("staves")), 0.01))
    for sx in (-1, 1):
        o.append(bevel(box((bx + sx * L / 2, by, 0.48), (0.06, 0.62, 0.38), M("staves")), 0.01))
        o.append(box((bx + sx * (L / 2 - 0.3), by, 0.15), (0.1, 0.7, 0.3), M("oak")))
    o.append(box((bx, by, 0.55), (L - 0.06, 0.5, 0.02), mats["water"]))
    for k in range(4):   # iron bands
        o.append(box((bx - L / 2 + 0.3 + k * (L - 0.6) / 3, by - 0.32, 0.48), (0.04, 0.01, 0.4), M("iron")))
    o.append(cyl((bx + L / 2 + 0.3, by - 0.1, 0.15), 0.17, 0.3, M("staves"), r2=0.2, verts=14))   # a bucket beside it
    return o


def window_light(tx, ty):
    return []


kit.DECOR.update({
    "hearth": hearth, "bar_counter": bar_counter, "shelves": shelves, "trestle_table": trestle_table,
    "stool": stool, "stairs": stairs, "bed": bed, "chamber_pot": chamber_pot, "bottles": bottles,
    "trapdoor": trapdoor, "hatch": hatch, "clothes_chest": clothes_chest, "trough": trough,
})

def pigeonholes(tx, ty, w=4):
    """The post station's sorting rack against the back wall: a grid of cubbies, letters in most."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    by += 0.2
    o = [box((bx, by + 0.18, 1.25), (w - 0.2, 0.05, 2.1), M("oak"))]
    cols, rows = int(w * 2.5), 6
    cw, rh = (w - 0.3) / cols, 1.9 / rows
    r = random.Random(int(tx * 11 + ty))
    for k in range(cols + 1):
        o.append(box((bx - (w - 0.3) / 2 + k * cw, by, 1.25), (0.03, 0.4, 1.95), M("oak")))
    for k in range(rows + 1):
        o.append(box((bx, by, 0.3 + k * rh), (w - 0.25, 0.4, 0.03), M("oak")))
    paper = tex_mat("paper", "#e6dcc2", "#b8a888", rough=0.9, scale=20, var=0.3, bump=0.1)
    seal = tex_mat("seal", "#a02a22", "#5a1410", rough=0.4, var=0.3, bump=0)
    for c in range(cols):
        for rr in range(rows):
            if r.random() < 0.65:
                x = bx - (w - 0.3) / 2 + (c + 0.5) * cw
                z = 0.3 + rr * rh + 0.02
                for j in range(r.randint(1, 3)):
                    o.append(box((x + r.uniform(-0.03, 0.03), by - 0.05, z + 0.08 + j * 0.02), (cw * 0.75, 0.25, 0.015), paper,
                                 rot=(r.uniform(-0.3, 0.1), r.uniform(-0.1, 0.1), 0)))
                if r.random() < 0.3:
                    o.append(cyl((x, by - 0.17, z + 0.1), 0.025, 0.01, seal, rot=(math.pi / 2, 0, 0), verts=8))
    return o


def post_counter(tx, ty, w=4):
    """A counter with a pair of scales, an ink pot and quill, a stamp, and stacks of letters."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    o = [bevel(box((bx, by, 0.55), (w, 0.6, 1.1), M("wood")), 0.03)]
    o.append(bevel(box((bx, by + 0.02, 1.13), (w + 0.1, 0.75, 0.07), M("oak")), 0.02))
    for k in range(int(w) + 1):
        o.append(box((bx - w / 2 + k * w / int(w), by - 0.31, 0.55), (0.08, 0.04, 1.1), M("beam")))
    paper = tex_mat("paper", "#e6dcc2", "#b8a888", rough=0.9, scale=20, var=0.3, bump=0.1)
    # scales
    sx = bx - w / 2 + 0.6
    o.append(cyl((sx, by, 1.2), 0.08, 0.06, M("brass"), verts=12))
    o.append(cyl((sx, by, 1.42), 0.015, 0.4, M("brass"), verts=8))
    o.append(box((sx, by, 1.62), (0.5, 0.03, 0.03), M("brass")))
    for d in (-0.24, 0.24):
        o.append(cyl((sx + d, by, 1.42), 0.09, 0.02, M("brass"), verts=12))
    # ink and quill, stamp, letters
    o.append(cyl((bx + 0.2, by + 0.1, 1.21), 0.05, 0.09, mats["bottle"], verts=10))
    o.append(limb((bx + 0.2, by + 0.1, 1.25), (bx + 0.35, by + 0.2, 1.5), 0.008, 0.003, tex_mat("quill", "#f0ece0", rough=0.6, var=0.2, bump=0)))
    o.append(cyl((bx - 0.3, by + 0.05, 1.24), 0.045, 0.14, M("oak"), verts=10))
    r = random.Random(4)
    for k in range(3):
        x = bx + w / 2 - 0.5 - k * 0.35
        for j in range(r.randint(3, 7)):
            o.append(box((x + r.uniform(-0.02, 0.02), by + r.uniform(-0.05, 0.05), 1.18 + j * 0.018), (0.3, 0.2, 0.015), paper, rot=(0, 0, r.uniform(-0.2, 0.2))))
    candle(bx + 0.8, by + 0.15, 1.17, o, 8.0)
    return o


def turnips(tx, ty):
    """A wicker basket heaped with turnips, a couple rolled out onto the floor."""
    bx, by, _ = W_(tx, ty)
    wick = tex_mat("wicker", "#a8844e", "#5e4422", scale=60, grain='Z', bump=0.9, bump_scale=70)
    o = [lathe((bx, by, 0), [(0.25, 0), (0.32, 0.1), (0.36, 0.35), (0.37, 0.38)], wick, 18)]
    tw = tex_mat("turnip", "#e8dccc", "#b090a8", rough=0.5, scale=3, var=0.6, bump=0.2)
    tp = tex_mat("turnip_top", "#8a4a8a", "#4a2a4a", rough=0.5, var=0.4, bump=0.1)
    leaf = tex_mat("turnip_leaf", "#5a7a2a", "#2e4416", rough=0.7, var=0.4, bump=0.2)
    r = random.Random(int(tx * 9 + ty))
    pts = [(r.uniform(-0.2, 0.2), r.uniform(-0.2, 0.2), 0.42 + r.uniform(0, 0.12)) for _ in range(7)]
    pts += [(0.5, -0.2, 0.08), (-0.45, -0.3, 0.08)]
    for (dx, dy, dz) in pts:
        o.append(ball((bx + dx, by + dy, dz), 0.09, tw, scale=(1, 1, 0.9), subdiv=2))
        o.append(ball((bx + dx, by + dy, dz + 0.05), 0.07, tp, scale=(1, 1, 0.6), subdiv=2))
        o.append(limb((bx + dx, by + dy, dz + 0.08), (bx + dx + r.uniform(-0.1, 0.1), by + dy + r.uniform(-0.1, 0.1), dz + 0.25), 0.02, 0.005, leaf))
    return o


def loom(tx, ty, w=2):
    """A wooden upright loom with a half-woven blanket, and a basket of wool. (Goat has been at it.)"""
    bx, by, _ = _center(tx, ty, w)
    by += 0.1
    o = []
    for sx in (-1, 1):
        o.append(box((bx + sx * (w / 2 - 0.2), by, 1.0), (0.1, 0.1, 2.0), M("oak")))
        o.append(box((bx + sx * (w / 2 - 0.2), by - 0.25, 0.05), (0.1, 0.6, 0.1), M("oak")))
    for z in (0.35, 1.9):
        o.append(cyl((bx, by, z), 0.05, w - 0.3, M("oak"), rot=(0, math.pi / 2, 0), verts=10))
    cloth = tex_mat("weave", "#6a7a5a", "#3a4630", rough=0.95, scale=40, grain='Z', var=0.5, bump=0.5, bump_scale=120)
    o.append(box((bx, by - 0.02, 1.4), (w - 0.5, 0.02, 0.9), cloth))
    for k in range(int((w - 0.5) / 0.04)):   # loose warp threads below the woven part
        o.append(box((bx - (w - 0.5) / 2 + k * 0.04, by - 0.02, 0.65), (0.005, 0.005, 0.6), M("rope")))
    wick = tex_mat("wicker", "#a8844e", "#5e4422", scale=60, grain='Z', bump=0.9, bump_scale=70)
    o.append(lathe((bx + w / 2 + 0.2, by - 0.5, 0), [(0.18, 0), (0.24, 0.25)], wick, 14))
    for k in range(3):
        o.append(ball((bx + w / 2 + 0.2 + (k - 1) * 0.1, by - 0.5, 0.28), 0.1, tex_mat("wool_ball", "#d8cfb8", "#9a8e74", rough=1.0, scale=30, bump=0.4), subdiv=2, displace=0.02, seed=k))
    return o


def portrait(tx, ty):
    """A small dark portrait hung on the back wall."""
    bx, by, _ = W_(tx, ty - 0.75)
    paint = tex_mat("oilpaint", "#4a3a2a", "#1e1610", rough=0.4, scale=8, var=0.8, bump=0.2)
    return [box((bx, by - 0.03, 1.7), (0.5, 0.04, 0.6), M("beam")),
            box((bx, by - 0.055, 1.7), (0.4, 0.02, 0.5), paint),
            ball((bx, by - 0.07, 1.75), 0.09, tex_mat("face_paint", "#a07a5a", "#5a3e2a", rough=0.4, var=0.4, bump=0), scale=(0.8, 0.2, 1))]


def soup_pot(tx, ty):
    """A pot of turnip soup on a little hearth stand, steaming in spirit."""
    mats = _mats()
    bx, by, _ = W_(tx, ty)
    o = [ball((bx, by, 0.3), 0.3, M("iron"), scale=(1, 1, 0.8), subdiv=3)]
    o.append(cyl((bx, by, 0.5), 0.25, 0.02, tex_mat("soup2", "#b8a878", "#7a6a3a", rough=0.3, scale=10, var=0.5, bump=0.1), verts=16))
    o.append(limb((bx, by, 0.5), (bx + 0.35, by - 0.1, 0.85), 0.02, 0.02, M("oak")))
    return o


kit.DECOR.update({"pigeonholes": pigeonholes, "post_counter": post_counter, "turnips": turnips, "loom": loom,
                  "portrait": portrait, "soup_pot": soup_pot})


# ---------------------------------------------------------------- Tipsy Turnip pieces
# Rougher, dirtier versions of the shared furniture. They are separate pieces (bed_draped, hearth_rough,
# ...) so the cottages, post office and castle keep their own look; any map can use them in the Toolkit.

def _wood(name, color, dark, scale=11.0):
    """Old, used timber: fine dark grain, a little greasy sheen where hands go (no moss indoors)."""
    return tex_mat(name, color, dark, rough=0.62, scale=scale, grain='X', bump=0.9, bump_scale=45)


def _iron():
    """Tarnished iron: dark, a hint of rust, restrained highlights."""
    return tex_mat("iron_tarnish", "#4a3f36", "#1e1a17", rough=0.55, scale=9, var=0.7, bump=0.25, metal=0.6)


def _stains(o, r, x0, x1, y0, y1, z, n):
    """Rings and spills soaked into a wooden top."""
    for _ in range(n):
        x, y = r.uniform(x0, x1), r.uniform(y0, y1)
        bpy.ops.mesh.primitive_torus_add(location=(x, y, z - 0.001), major_radius=r.uniform(0.04, 0.07), minor_radius=0.006)
        o.append(assign(bpy.context.object, tex_mat("old_stain", "#4a3220", "#2e1e10", rough=0.4, scale=14, var=0.5, bump=0)))
        bpy.context.object.scale.z = 0.15


def _plank_top(x, y, z, width, depth, boards, mats, r, thick=0.09):
    """A top made of a few wide boards with gaps, not quite level, edges worn round."""
    o = []
    bd = depth / boards
    for i in range(boards):
        yy = y - depth / 2 + bd * (i + 0.5)
        o.append(bevel(box((x + r.uniform(-0.03, 0.03), yy, z + r.uniform(-0.006, 0.006)),
                           (width + r.uniform(-0.04, 0.02), bd - 0.018, thick), mats[i % len(mats)],
                           rot=(r.uniform(-0.01, 0.01), 0, r.uniform(-0.004, 0.004))), 0.022))
    return o


def trestle_table_planked(tx, ty, w=3):
    """The trestle table in old, dark, stained boards: two wide planks and a plank bench each side."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    r = random.Random(int(tx * 5 + ty * 3))
    tops = [_wood("tabletop_a", "#7c5a3a", "#3a2614"), _wood("tabletop_b", "#6e4e30", "#33210f")]
    o = _plank_top(bx, by, 0.755, w - 0.2, 0.9, 2, tops, r)
    _stains(o, r, bx - w / 2 + 0.3, bx + w / 2 - 0.3, by - 0.3, by + 0.3, 0.803, 3)
    for sx in (-1, 1):
        o.append(box((bx + sx * (w / 2 - 0.45), by, 0.37), (0.1, 0.7, 0.74), M("oak")))
        o.append(box((bx + sx * (w / 2 - 0.45), by, 0.06), (0.14, 0.85, 0.1), M("oak")))
    o.append(box((bx, by, 0.2), (w - 0.9, 0.08, 0.08), M("oak")))
    for sy in (-1, 1):   # benches: one thick plank on two legs, a little askew
        o.extend(_plank_top(bx, by + sy * 0.72, 0.42, w - 0.4, 0.3, 1, [tops[(sy + 1) // 2]], r, thick=0.08))
        for sx in (-1, 1):
            o.append(box((bx + sx * (w / 2 - 0.5), by + sy * 0.72, 0.2), (0.07, 0.26, 0.4), M("oak")))
    for k in range(int(w * 1.5)):
        x = bx - w / 2 + 0.4 + r.uniform(0, w - 0.8)
        y = by + r.uniform(-0.3, 0.3)
        if r.random() < 0.7:
            o.append(cyl((x, y, 0.88), 0.055, 0.16, mats["pewter"] if r.random() < 0.5 else M("staves"), verts=10))
        else:
            o.append(cyl((x, y, 0.81), 0.16, 0.02, M("wood"), verts=14))
            o.append(ball((x, y, 0.86), 0.09, tex_mat("bread", "#c98a44", "#8a5a24", var=0.4, bump=0.3), scale=(1.3, 1, 0.6), subdiv=2))
    candle(bx + r.uniform(-0.3, 0.3), by, 0.8, o, 8.0)
    return o


def bar_counter_planked(tx, ty, w=5):
    """The bar with a top of two wide, dark, ring-marked boards and a foot rail."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    r = random.Random(int(tx * 7 + ty))
    tops = [_wood("tabletop_a", "#7c5a3a", "#3a2614"), _wood("tabletop_b", "#6e4e30", "#33210f")]
    o = [bevel(box((bx, by, 0.55), (w, 0.6, 1.1), M("wood")), 0.03)]
    o.extend(_plank_top(bx, by + 0.02, 1.13, w + 0.12, 0.8, 2, tops, r, thick=0.07))
    _stains(o, r, bx - w / 2 + 0.3, bx + w / 2 - 0.3, by - 0.25, by + 0.25, 1.168, 4)
    o.append(bevel(box((bx, by - 0.36, 0.16), (w + 0.04, 0.09, 0.09), M("oak")), 0.02))   # foot rail
    for k in range(int(w) + 1):
        o.append(box((bx - w / 2 + k * w / int(w), by - 0.31, 0.55), (0.08, 0.04, 1.1), M("beam")))
    for k in range(int(w * 1.4)):
        x = bx - w / 2 + 0.3 + r.uniform(0, w - 0.6)
        if r.random() < 0.6:
            o.append(cyl((x, by + r.uniform(-0.15, 0.15), 1.25), 0.06, 0.17, mats["pewter"] if r.random() < 0.5 else M("staves"), verts=10))
        else:
            o.append(cyl((x, by + r.uniform(-0.15, 0.15), 1.17), 0.1, 0.01, tex_mat("spill", "#4a3418", rough=0.05, var=0.2, bump=0), verts=12))
    candle(bx + w / 2 - 0.4, by, 1.17, o)
    return o


def hearth_rough(tx, ty, w=3):
    """The fireplace in rough-dressed stone: uneven courses, deep mortar joints, chipped corners,
    a lintel of several stones, and soot climbing the face above the fire."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    by += 0.15
    r = random.Random(int(tx * 13 + ty * 7))
    o = []
    stone = tex_mat("hearth_rough", "#8c8374", "#4e473e", rough=0.68, scale=6, var=0.8, bump=1.3, bump_scale=9)
    stone2 = tex_mat("hearth_rough2", "#7d7466", "#433d35", rough=0.68, scale=6, var=0.8, bump=1.3, bump_scale=9)
    mortar = tex_mat("hearth_mortar", "#9a8f7c", "#625948", rough=0.69, scale=22, var=0.6, bump=0.6, bump_scale=40)
    sooty = tex_mat("hearth_soot_stone", "#4a423a", "#1c1814", rough=0.69, scale=6, var=0.8, bump=1.2, bump_scale=9)
    D = 0.8

    def chip(ob):
        # knock a corner off: a tilted cutter subtracted from the stone
        bpy.ops.mesh.primitive_cube_add(size=1)
        cut = bpy.context.object
        cut.scale = (0.12, 0.12, 0.12)
        sx, sz = r.choice((-1, 1)), r.choice((-1, 1))
        cut.location = (ob.location.x + sx * ob.dimensions.x / 2, ob.location.y - ob.dimensions.y / 2, ob.location.z + sz * ob.dimensions.z / 2)
        cut.rotation_euler = (r.uniform(0, 1), r.uniform(0, 1), r.uniform(0, 1))
        cut.hide_render = True
        cut.hide_viewport = True
        b = ob.modifiers.new("chip", 'BOOLEAN'); b.operation = 'DIFFERENCE'; b.object = cut; b.solver = 'EXACT'

    def stone_box(x, y, z, sx, sy, sz, m):
        ob = box((x, y, z), (sx, sy, sz), m, rot=(r.uniform(-0.02, 0.02), r.uniform(-0.03, 0.03), r.uniform(-0.02, 0.02)))
        if r.random() < 0.35:
            chip(ob)
        bevel(ob, r.uniform(0.02, 0.05))
        return ob

    def wall_of_stones(x0, x1, z0, z1, m_low=stone):
        """Courses of rough stones across [x0, x1] from z0 to z1, joints showing the mortar behind."""
        z = z0
        while z < z1 - 0.05:
            ch = min(r.uniform(0.26, 0.4), z1 - z)
            x = x0
            while x < x1 - 0.05:
                cw = min(r.uniform(0.28, 0.6), x1 - x)
                if x1 - (x + cw) < 0.14:
                    cw = x1 - x
                m = m_low if r.random() < 0.55 else stone2
                o.append(stone_box(x + cw / 2, by - 0.02, z + ch / 2, cw - 0.035, D, ch - 0.035, m))
                x += cw
            z += ch

    # mortar cores behind the stones, so the joints read as deep, pale lines
    for side in (-1, 1):
        cx = bx + side * (w / 2 - 0.3)
        o.append(box((cx, by + 0.02, 1.3), (0.54, D - 0.06, 2.58), mortar))
        wall_of_stones(cx - 0.3, cx + 0.3, 0.0, 2.6)
    o.append(box((bx, by + 0.02, 2.0), (w - 1.1, D - 0.06, 0.6), mortar))
    # lintel: five wedge-ish stones, the middle (key) one standing a little proud
    n = 5
    span = w - 1.2
    for k in range(n):
        cw = span / n
        x = bx - span / 2 + cw * (k + 0.5)
        tall = 0.52 if k == n // 2 else 0.44
        o.append(stone_box(x, by - 0.02 - (0.03 if k == n // 2 else 0), 1.9, cw - 0.035, D, tall, sooty if k == n // 2 else (stone, stone2)[k % 2]))
    wall_of_stones(bx - span / 2, bx + span / 2, 2.14, 2.6)
    o.append(box((bx, by - 0.38, 1.66), (w + 0.2, 0.2, 0.12), M("beam")))   # mantel
    o.append(box((bx, by + 0.3, 0.9), (w - 1.2, 0.2, 1.8), mats["soot"]))
    # hearth floor: three cracked flags instead of one slab
    for k, fw in enumerate((1.25, 1.1, w + 0.4 - 2.35)):
        fx = bx - (w + 0.4) / 2 + sum((1.25, 1.1, w + 0.4 - 2.35)[:k]) + fw / 2
        o.append(stone_box(fx, by - 0.1 + r.uniform(-0.02, 0.02), 0.055, fw - 0.03, 1.2, 0.11, stone2 if k % 2 else stone))
    for k in range(3):   # logs
        o.append(cyl((bx - 0.2 + k * 0.2, by - 0.05 + k * 0.08, 0.2 + (k % 2) * 0.1), 0.09, 0.9, M("bark"), rot=(0, math.pi / 2, 0.3 - k * 0.3), verts=10))
    for k in range(5):   # flames
        o.append(ball((bx - 0.3 + k * 0.15, by - 0.05, 0.45), 0.1 + 0.03 * (k % 2), M("flame"), scale=(0.8, 0.8, 2.2 - abs(k - 2) * 0.4), subdiv=2))
    o.append(limb((bx, by, 1.5), (bx, by - 0.05, 0.95), 0.012, 0.012, _iron()))
    o.append(ball((bx, by - 0.05, 0.8), 0.22, _iron(), scale=(1, 1, 0.8), subdiv=3))
    for k in range(4):   # things on the mantel
        o.append(cyl((bx - 1.0 + k * 0.6, by - 0.38, 1.82), 0.06, 0.2 if k % 2 else 0.14, mats["clay"] if k % 2 else mats["pewter"], verts=10))
    _light('POINT', (bx, by - 0.3, 0.5), 220.0, (1.0, 0.5, 0.2), 0.12, name="fire")
    _light('POINT', (bx, by - 0.9, 0.35), 60.0, (1.0, 0.55, 0.25), 0.3, name="embers")
    return o


def bed_draped(tx, ty, w=2, h=2, slept=True):
    """Wren's bed: the plank bed with side rails and a quilt that sags over the rail, lining turned back."""
    mats = _mats()
    bx, by, _ = _center(tx, ty, w, h)
    o = []
    L, Wd = h * K * 0.92, w * 0.62
    o.append(bevel(box((bx, by, 0.25), (Wd, L, 0.12), M("oak")), 0.02))
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(box((bx + sx * (Wd / 2 - 0.04), by + sy * (L / 2 - 0.04), 0.28 + (0.2 if sy > 0 else 0)), (0.09, 0.09, 0.56 + (0.4 if sy > 0 else 0)), M("oak")))
    o.append(box((bx, by + L / 2 - 0.04, 0.6), (Wd, 0.06, 0.4), M("oak")))   # headboard
    o.append(bevel(box((bx, by + L / 2 - 0.04, 0.84), (Wd + 0.1, 0.15, 0.1), M("beam")), 0.025))
    for sx in (-1, 1):
        o.append(bevel(box((bx + sx * Wd / 2, by, 0.3), (0.09, L, 0.19), M("oak")), 0.02))
    o.append(bevel(box((bx, by, 0.4), (Wd - 0.08, L - 0.1, 0.18), mats["linen"]), 0.07))
    o.append(ball((bx, by + L / 2 - 0.3, 0.55), 0.2, mats["linen"], scale=(1.4, 0.8, 0.45), subdiv=2, displace=0.03, seed=3))
    # one continuous quilt that curls over the right rail; the top edge is turned back to show linen
    verts, faces = [], []
    for row in range(25):
        v = row / 24
        for col in range(33):
            u = col / 32
            x = bx + Wd * (min(u, 0.78) / 0.78 - 0.46) + 0.04 * math.sin(9 * v)
            y = by + L * (-0.44 + v * (0.81 - 0.2 * u)) + 0.04 * math.cos(12 * u)
            z = 0.59 + 0.045 * math.sin(19 * u + 7 * v) + 0.026 * math.sin(24 * v - 5 * u)
            z += 0.09 * math.exp(-((v - 0.9) / 0.06) ** 2)
            verts.append((x, y, z - max(0, u - 0.78) * 1.9))
            if row and col:
                i = len(verts) - 1
                faces.append((i - 34, i - 33, i, i - 1))
    mesh = bpy.data.meshes.new("Coverlet")
    mesh.from_pydata(verts, [], faces)
    bl = bpy.data.objects.new("Coverlet", mesh)
    bpy.context.collection.objects.link(bl)
    mesh.materials.append(mats["wool"])
    mesh.materials.append(mats["linen"])
    for face in mesh.polygons:
        face.material_index = int(face.index >= 22 * 32)
    bl.modifiers.new("Hem", 'SOLIDIFY').thickness = 0.035
    o.append(smooth(bl))
    if slept:
        o.append(ball((bx - Wd / 2 - 0.3, by - L / 2 + 0.2, 0.08), 0.12, M("staves"), scale=(1.6, 0.8, 0.6), subdiv=2))  # a boot
    return o


def barrel_banded(tx, ty, z=0.0):
    """An old barrel: flat, tarnished iron bands (one set, not doubled) and a bung in the lid."""
    bx, by, _ = W_(tx, ty)
    prof = [(0.27, 0.0), (0.31, 0.15), (0.34, 0.4), (0.31, 0.65), (0.27, 0.8)]
    o = [lathe((bx, by, z), prof, M("staves"))]
    for zz, rr in ((0.1, 0.302), (0.7, 0.302)):
        o.append(cyl((bx, by, z + zz), rr + 0.008, 0.06, _iron(), verts=28))
    o.append(cyl((bx, by, z + 0.8), 0.26, 0.02, M("oak")))
    o.append(cyl((bx + 0.12, by + 0.03, z + 0.82), 0.045, 0.03, M("wood"), verts=10))   # bung
    return o


def clothes_chest_strapped(tx, ty):
    """A chest with a proper lid (one, overhanging the body), iron straps over it and a hasp."""
    mats = _mats()
    bx, by, _ = W_(tx, ty)
    o = [bevel(box((bx, by, 0.21), (0.7, 0.45, 0.42), M("oak")), 0.02),
         bevel(box((bx, by, 0.47), (0.75, 0.5, 0.1), M("wood")), 0.025)]
    for side in (-1, 1):
        o.append(box((bx + side * 0.24, by, 0.524), (0.055, 0.51, 0.012), _iron()))          # strap over the lid
        o.append(box((bx + side * 0.24, by - 0.253, 0.33), (0.055, 0.012, 0.36), _iron()))   # and down the front
    o.append(bevel(box((bx, by - 0.258, 0.42), (0.1, 0.02, 0.14), _iron()), 0.01))             # hasp
    o.append(box((bx + 0.1, by - 0.08, 0.545), (0.5, 0.4, 0.04), mats["linen"], rot=(0.1, 0.05, 0.3)))
    return o


def _wall_face(tx, ty):
    """The face of the back wall behind a piece standing in the first floor row under it."""
    return W_(tx, ty - 0.75)[1] - 0.005


def guest_door(tx, ty):
    """A plank door in the back wall of a corridor, with strap hinges and a ring pull."""
    x, y, _ = W_(tx, ty - 0.62)
    o = []
    for side in (-1, 1):
        o.append(bevel(box((x + side * 0.53, y, 1), (0.14, 0.2, 2), M("beam")), 0.02))
    o.append(bevel(box((x, y, 2), (1.28, 0.24, 0.16), M("oak")), 0.02))
    for i in range(5):
        o.append(bevel(box((x + (i - 2) * 0.19, y, 1), (0.187, 0.12, 1.9), M("door")), 0.009))
    for z in (0.38, 1.58):
        o.append(box((x - 0.23, y - 0.08, z), (0.5, 0.04, 0.075), _iron()))
    o.append(ball((x + 0.32, y - 0.12, 0.91), 0.07, _iron(), subdiv=2))
    return o


def wall_candle(tx, ty):
    """A candle on an iron bracket fixed to the wall: a tall backplate, an arm and a drip pan."""
    x, _, _ = W_(tx, ty)
    wy = _wall_face(tx, ty)
    ir = _iron()
    o = [bevel(box((x, wy - 0.015, 1.25), (0.2, 0.03, 0.5), ir), 0.012),                          # backplate
         limb((x, wy - 0.03, 1.08), (x, wy - 0.3, 1.2), 0.022, 0.018, ir),                        # arm
         cyl((x, wy - 0.3, 1.215), 0.1, 0.018, ir, verts=16)]                                      # drip pan
    candle(x, wy - 0.3, 1.23, o, energy=22)
    return o


def leak_bucket(tx, ty):
    """A bucket catching a drip from the roof: falling drops, a ring on the water and a wet,
    dark patch on the boards round it."""
    x, y, _ = W_(tx, ty)
    water = _mats()["water"]
    o = [lathe((x, y, 0.05), [(0.19, 0), (0.26, 0.45), (0.22, 0.45), (0.2, 0.3)], M("staves")),
         cyl((x, y, 0.415), 0.21, 0.01, water)]
    for z, rr in ((0.14, 0.207), (0.43, 0.25)):
        bpy.ops.mesh.primitive_torus_add(location=(x, y, z), major_radius=rr, minor_radius=0.012)
        o.append(assign(bpy.context.object, _iron()))
    bpy.ops.mesh.primitive_torus_add(location=(x + 0.03, y, 0.425), major_radius=0.09, minor_radius=0.006)
    o.append(assign(bpy.context.object, water))                                                    # ripple
    drop = tex_mat("drop", "#c8dce0", "#6a8a90", rough=0.05, var=0.3, bump=0)
    o.append(ball((x + 0.03, y, 0.95), 0.045, drop, scale=(1, 1, 2.0), subdiv=2))
    o.append(ball((x + 0.03, y, 1.55), 0.035, drop, scale=(1, 1, 1.6), subdiv=2))
    # wet boards: a dark, glossy, ragged patch around the bucket
    wet = tex_mat("wet_boards", "#2e2216", "#17110a", rough=0.12, scale=7, var=0.6, bump=0.1)
    r = random.Random(int(tx * 3 + ty))
    pts = [(x + math.cos(a) * (0.42 + r.uniform(-0.1, 0.14)) + 0.05, y + math.sin(a) * (0.36 + r.uniform(-0.08, 0.1)) - 0.06, 0.047)
           for a in [k / 18 * math.tau for k in range(18)]]
    o.append(mesh_from("wetpatch", [(x + 0.05, y - 0.06, 0.047)] + pts,
                       [(0, 1 + k, 1 + (k + 1) % 18) for k in range(18)], m=wet))
    return o


def _rug_mat():
    m = bpy.data.materials.get("rug")
    if m:
        return m
    m = vcol_mat("rug", rough=0.95)
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    import common
    co = common._coords(nt)
    # the weave: warp and weft ridges, felt in the bump only
    h = None
    for axis in ('X', 'Y'):
        wv = nt.nodes.new("ShaderNodeTexWave"); wv.bands_direction = axis
        wv.inputs["Scale"].default_value = 160; wv.inputs["Distortion"].default_value = 0.6
        nt.links.new(co, wv.inputs["Vector"])
        if h is None:
            h = wv.outputs["Fac"]
        else:
            add = nt.nodes.new("ShaderNodeMath"); add.operation = 'ADD'
            nt.links.new(h, add.inputs[0]); nt.links.new(wv.outputs["Fac"], add.inputs[1]); h = add.outputs[0]
    b = nt.nodes.new("ShaderNodeBump"); b.inputs["Strength"].default_value = 0.35
    nt.links.new(h, b.inputs["Height"]); nt.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def _vnoise(seed):
    """Smooth value noise in 2D, a few octaves: 0..1."""
    rr = random.Random(seed)
    table = [rr.random() for _ in range(1024)]
    def n1(x, y):
        xi, yi = math.floor(x), math.floor(y)
        fx, fy = x - xi, y - yi
        fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
        def h(i, j):
            return table[(i * 73 + j * 151) & 1023]
        a = h(xi, yi) + (h(xi + 1, yi) - h(xi, yi)) * fx
        c = h(xi, yi + 1) + (h(xi + 1, yi + 1) - h(xi, yi + 1)) * fx
        return a + (c - a) * fy
    def n(x, y):
        return (n1(x, y) * 0.55 + n1(x * 2.1 + 5, y * 2.1 + 3) * 0.3 + n1(x * 4.3 + 9, y * 4.3 + 1) * 0.15)
    return n


def woven_runner(tx, ty, w=4):
    """One long runner rug down a corridor: faded madder red with flax borders and lozenges, the
    middle walked pale and grey, dirt worked in, frayed fringes at both ends and a ruck across it."""
    x0, y0, _ = _center(tx, ty, w)
    L, Wd = w - 0.2, 1.1
    r = random.Random(int(tx * 11 + ty))
    noise = _vnoise(int(tx * 7 + ty * 3))
    C = {k: lin(v) for k, v in {"red": "#7a4436", "red2": "#6a3a30", "flax": "#a89470", "dark": "#3e2620",
                                 "worn": "#7e6a58", "dirt": "#3a2e22"}.items()}
    mix = lambda a, b, t: tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
    step = 0.03
    nx, ny = int(L / step), int(Wd / step)
    ruck_x = r.uniform(0.25, 0.4) * L
    verts, faces, cols = [], [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            u, v = i * step, j * step                 # metres along / across
            yv = (v / Wd - 0.5)
            z = 0.075 + 0.045 * math.exp(-((u - ruck_x - 0.18 * yv) / 0.11) ** 2) + 0.008 * (abs(yv) > 0.46)
            verts.append((x0 - L / 2 + u, y0 + (v - Wd / 2), z))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
            u, v = (i + 0.5) * step, (j + 0.5) * step
            de = min(v, Wd - v)                      # distance to the long edges
            dn = min(u, L - u)                       # distance to the ends
            c = C["red"] if (i + j) % 2 else C["red2"]
            if 0.06 < de < 0.1 or 0.13 < de < 0.15 or 0.08 < dn < 0.13:
                c = C["flax"]
            lu = (u % 1.1) - 0.55
            dd = abs(lu) + abs(v - Wd / 2) * 1.2
            if de > 0.16 and dn > 0.2:
                if dd < 0.16:
                    c = C["flax"] if dd > 0.07 else C["dark"]
            # walked pale down the middle, patchy
            wear = math.exp(-((v - Wd / 2) / 0.26) ** 2) * (0.35 + 0.65 * noise(u * 1.3, v * 3.0))
            c = mix(c, C["worn"], min(0.75, wear * 0.9))
            # dirt worked in, darker towards the ends and edges
            dirt = noise(u * 0.7 + 30, v * 1.8) * 0.5 + 0.25 * math.exp(-dn / 0.4) + 0.15 * math.exp(-de / 0.12)
            c = mix(c, C["dirt"], max(0.0, min(0.6, dirt - 0.25)))
            c = tuple(ch * r.uniform(0.92, 1.06) for ch in c)
            cols.append(c)
    rug = mesh_from("runner", verts, faces, cols, _rug_mat())
    rug.modifiers.new("thick", 'SOLIDIFY').thickness = 0.012
    o = [rug]
    flax = tex_mat("fringe", "#b8a27a", "#7a6646", rough=0.95, scale=40, var=0.4, bump=0.2)
    for end in (-1, 1):
        ex = x0 + end * L / 2
        k = 0
        while k * 0.028 < Wd:
            if r.random() > 0.15:   # a few strands are gone
                ln = r.uniform(0.04, 0.11)
                a = r.uniform(-0.35, 0.35)
                o.append(box((ex + end * ln / 2, y0 - Wd / 2 + 0.014 + k * 0.028, 0.072), (ln, 0.007, 0.004), flax, rot=(0, 0, a)))
            k += 1
    return o


def stairs_down(tx, ty, w=2, h=2):
    """A stairwell cut in the floor: steps going down to the west into the dark, an oak rim round the
    opening and one handrail. The map's floor gets a hole here (map3d passes it to room())."""
    x0, y0, _ = W_(tx - 0.5, ty - 0.75)          # north-west corner of the footprint
    depth = h * K
    yc = y0 - depth / 2
    mats = _mats()
    o = []
    n, rise = 6, 0.2
    tread = w / n
    dark = tex_mat("well_wall", "#3a2e22", "#16110c", rough=0.69, scale=12, grain='Z', bump=0.5)
    # lamplight coming up the stairs from the taproom below, so the steps read in the dark well
    _light('POINT', (x0 + 0.35, yc, -1.05), 140.0, (1.0, 0.62, 0.3), 0.25, name="stairglow")
    _light('POINT', (x0 + w * 0.6, yc, -0.35), 40.0, (1.0, 0.7, 0.4), 0.3, name="stairglow_top")   # spill on the upper steps
    for i in range(n):                               # step 0 at the east edge, just below the floor
        top = 0.045 - rise * (i + 1)
        xs = x0 + w - tread * (i + 0.5)
        o.append(bevel(box((xs, yc, (top - 1.4) / 2), (tread + 0.004, depth - 0.08, top + 1.4), mats["plank"][i % 4]), 0.012))
        o.append(box((xs + tread / 2 - 0.02, yc, top + 0.006), (0.04, depth - 0.08, 0.02), M("oak")))   # worn nosing
    for sy in (-1, 1):                               # the well's side walls
        o.append(box((x0 + w / 2, yc + sy * (depth / 2 - 0.02), -0.7), (w, 0.04, 1.5), dark))
    o.append(box((x0 + 0.02, yc, -0.7), (0.04, depth, 1.5), dark))
    for sy in (-1, 1):                               # oak rim boards on the floor round the opening
        o.append(bevel(box((x0 + w / 2, yc + sy * (depth / 2 + 0.04), 0.055), (w + 0.1, 0.09, 0.04), M("oak")), 0.01))
    o.append(bevel(box((x0 - 0.04, yc, 0.055), (0.09, depth + 0.16, 0.04), M("oak")), 0.01))
    # one handrail along the north side, newel post at the top, sloping down with the stairs
    ny_ = y0 - 0.06
    o.append(bevel(box((x0 + w - 0.06, ny_, 0.5), (0.1, 0.1, 1.0), M("beam")), 0.015))
    o.append(limb((x0 + w - 0.06, ny_, 0.95), (x0 + 0.1, ny_, 0.95 - rise * (n - 1)), 0.035, 0.035, M("oak")))
    for k in range(1, 4):
        bx_ = x0 + w - 0.06 - k * (w - 0.16) / 4
        zt = 0.95 - rise * (n - 1) * k / 4
        o.append(box((bx_, ny_, (zt + (0.045 - rise * (k * n / 4))) / 2), (0.04, 0.04, zt - (0.045 - rise * (k * n / 4))), M("beam")))
    return o


kit.DECOR.update({"guest_door": guest_door, "wall_candle": wall_candle, "leak_bucket": leak_bucket,
                  "woven_runner": woven_runner, "stairs_down": stairs_down,
                  "trestle_table_planked": trestle_table_planked, "bar_counter_planked": bar_counter_planked,
                  "hearth_rough": hearth_rough, "bed_draped": bed_draped, "barrel_banded": barrel_banded,
                  "clothes_chest_strapped": clothes_chest_strapped})


# ---------------------------------------------------------------- the cellar set
# A room with "walls": "cellar" gets damp rubble walls and an earth floor with broken flagstones and
# puddles. The pieces below furnish any cellar or store room: steps up to the outside, cask racks,
# root bins, a bottle rack, hams on a beam, cobwebs, rat holes and a rats' nest.
def cellar_stone():
    """Rough, small rubble courses in dark mortar, damp and stained low down."""
    m = bpy.data.materials.get("cellar_stone")
    if m:
        return m
    import castle
    m = bpy.data.materials.new("cellar_stone"); m.use_nodes = True
    return castle._stone_nodes(m, "#958c7c", "#615a4e", "#2a2620", 0.52, 0.26, irregular=0.4, top_flags=False)


def _earth():
    return tex_mat("cellar_earth", "#5a4c3a", "#2c2419", rough=0.95, scale=9, var=0.7, bump=0.8, bump_scale=40)


def _flag(i):
    c = ("#7a7266", "#5e5850", "#86796a", "#6a6258")[i % 4]
    return tex_mat("cellar_flag%d" % i, c, "#36322c", rough=0.85, scale=4, var=0.7, bump=1.1, bump_scale=12)


def cellar_floor(tiles, floor, in_hole, rng):
    """Packed earth, with old flagstones laid over most of it: cracked, sunk, tipped, some missing,
    and dark puddles where the damp comes up."""
    H, W = len(tiles), len(tiles[0])
    o = []
    cells = [(x, y) for y in range(H) for x in range(W) if floor(tiles[y][x]) and tiles[y][x] != 'd' and not in_hole(x, y)]
    earth = _earth()
    for (x, y) in cells:
        bx, by, _ = W_(x + 0.5, y + 0.5)
        o.append(box((bx, by, 0.005), (1.0, K, 0.01), earth))
    # flags in ragged courses across the room, of uneven widths and depths, some missing or sunk
    cellset = set(cells)
    ys_ = sorted({y for _, y in cells})
    xs_ = sorted({x for x, _ in cells})
    fy = min(ys_)
    while fy < max(ys_) + 1:
        rh = rng.uniform(0.5, 0.8)
        fx = min(xs_) - rng.uniform(0, 0.6)
        while fx < max(xs_) + 1:
            sw = rng.uniform(0.55, 1.05)
            cx_, cy_ = fx + sw / 2, fy + rh / 2
            if (int(cx_), int(cy_)) in cellset and rng.random() > 0.1:
                a_, b_ = max(fx, int(cx_)), min(fx + sw, int(cx_) + 1)   # keep inside its tile's column edge
                bx, by, _ = W_((a_ + b_) / 2, cy_)
                sunk = rng.random() < 0.15
                o.append(bevel(box((bx + rng.uniform(-0.02, 0.02), by, 0.022 - (0.018 if sunk else 0) + rng.uniform(-0.008, 0.008)),
                                   (b_ - a_ - rng.uniform(0.025, 0.06), rh * K - rng.uniform(0.03, 0.07), 0.05), _flag(rng.randrange(4)),
                                   rot=(rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(-0.05, 0.05))), 0.018))
            fx += sw
        fy += rh
    wet = tex_mat("cellar_damp", "#2a2018", "#140e0a", rough=0.85, scale=6, var=0.5, bump=0.2)   # damp coming up
    for k in range(max(2, len(cells) // 25)):
        x, y = rng.choice(cells)
        bx, by, _ = W_(x + rng.uniform(0.2, 0.8), y + rng.uniform(0.2, 0.8))
        n = 14
        pts = [(bx + math.cos(a) * rng.uniform(0.25, 0.45), by + math.sin(a) * rng.uniform(0.18, 0.32), 0.012)
               for a in [q / n * math.tau for q in range(n)]]
        o.append(mesh_from("puddle%d" % k, [(bx, by, 0.012)] + pts, [(0, 1 + q, 1 + (q + 1) % n) for q in range(n)], m=wet))
    return o


def cellar_steps(tx, ty, w=2, h=3):
    """Worn stone steps climbing north out of the cellar to the doors, daylight falling down them."""
    bx, by, _ = _center(tx, ty, w, h)
    depth = h * K
    n = 7
    o = []
    for k in range(n):
        y = by - depth / 2 + (k + 0.5) * depth / n
        z = (k + 1) * 2.1 / n
        st = _flag(k)
        o.append(bevel(box((bx, y, z / 2), (w - 0.5, depth / n + 0.02, z), st), 0.03))
        o.append(box((bx + 0.15 * ((k % 3) - 1), y - depth / n / 2 + 0.06, z + 0.003), (0.5, 0.1, 0.01), _earth()))   # trodden mud
    side = cellar_stone()
    for sx in (-1, 1):   # rubble cheek walls each side of the flight
        o.append(box((bx + sx * (w / 2 - 0.12), by, 1.2), (0.24, depth, 2.4), side))
    # daylight from the open doors at the top: a pale sky patch and a cool light pouring down the flight
    sky = tex_mat("cellar_daylight", "#e8eef0", "#c8d4d8", rough=1.0, var=0.05, bump=0)
    sky_m = bpy.data.materials["cellar_daylight"]
    b = sky_m.node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = (*lin("#dfe8ec"), 1)
    b.inputs["Emission Strength"].default_value = 1.2
    o.append(box((bx, by + depth / 2 + 0.02, 2.35), (w - 0.6, 0.04, 0.3), sky))
    _light('AREA', (bx, by + depth / 2 - 0.4, 2.7), 90.0, (0.85, 0.92, 1.0), size=1.0, rot=(math.radians(-30), 0, 0), name="cellar_day")
    return o


def _cask(o, x, y, zc, L, mats, rng, spigot=False):
    """A big cask on its side (axis zc above the floor), head toward us: staves, iron hoops, chalk
    tally marks on the head."""
    r = zc - 0.1
    c = lathe((0, 0, 0), [(r * 0.92, 0), (r, L * 0.25), (r * 1.04, L * 0.5), (r, L * 0.75), (r * 0.92, L)], M("staves"), 22)
    c.rotation_euler = (math.pi / 2, 0, 0)
    c.location = (x, y + L / 2, zc)
    o.append(c)
    for f in (0.08, 0.3, 0.7, 0.92):
        rr = r * (0.94 + 0.1 * math.sin(f * math.pi))
        bpy.ops.mesh.primitive_torus_add(location=(x, y + L / 2 - f * L, zc), major_radius=rr, minor_radius=0.018,
                                         rotation=(math.pi / 2, 0, 0))
        o.append(assign(bpy.context.object, _iron()))
    head = _wood("cask_head", "#6e5034", "#382614")
    o.append(cyl((x, y - L / 2 + 0.01, zc), r * 0.9, 0.03, head, rot=(math.pi / 2, 0, 0), verts=24))
    chalk = tex_mat("chalk", "#d8d4c8", "#a8a498", rough=0.9, var=0.3, bump=0)
    for k in range(rng.randint(2, 5)):
        o.append(box((x - 0.15 + k * 0.06, y - L / 2 - 0.006, zc + 0.12), (0.016, 0.004, 0.14), chalk, rot=(0, 0.1, 0)))
    if spigot:
        o.append(cyl((x, y - L / 2 - 0.06, zc - r * 0.55), 0.025, 0.12, M("oak"), rot=(math.pi / 2, 0, 0), verts=8))
        o.append(box((x, y - L / 2 - 0.12, zc - r * 0.55 + 0.04), (0.05, 0.03, 0.03), M("oak")))
        wet = tex_mat("ale_spill", "#2a1a0c", "#140c06", rough=0.06, var=0.4, bump=0)
        o.append(ball((x + 0.05, y - L / 2 - 0.35, 0.06), 0.3, wet, scale=(1.2, 0.8, 0.02), subdiv=2))


def cask_rack(tx, ty, w=3):
    """Two or three big ale casks lying on a timber cradle against the back wall, one tapped and
    dripping into a dark puddle of spilt ale."""
    bx, by, _ = _center(tx, ty, w)
    by += 0.15
    r = random.Random(int(tx * 13 + ty))
    o = []
    rad, L = 0.44, 1.0
    for sx in (-1, 1):   # cradle sleepers
        o.append(bevel(box((bx, by + sx * 0.32, 0.08), (w - 0.1, 0.16, 0.16), _wood("cradle", "#4e3a26", "#241a10")), 0.02))
    n = max(1, int(w // 1.0))
    for k in range(n):
        x = bx - w / 2 + (k + 0.5) * w / n
        for sx in (-1, 1):
            for cx in (-1, 1):
                o.append(box((x + cx * rad * 0.7, by + sx * 0.32, 0.2), (0.12, 0.14, 0.1), M("oak"), rot=(0, cx * 0.5, 0)))
        _cask(o, x, by, rad + 0.1, L, None, r, spigot=(k == n // 2))
    return o


def bottle_rack(tx, ty, w=2):
    """A lattice rack against the back wall full of dusty bottles lying neck-out, a few slots empty."""
    x0 = W_(tx - 0.5, ty)[0]
    wy = _wall_face(tx, ty)
    r = random.Random(int(tx * 5 + ty))
    o = []
    wood = _wood("rack", "#5a4230", "#2a1e12")
    d = 0.42
    H = 1.7
    for k in range(int(w * 3) + 1):
        x = x0 + 0.08 + k * (w - 0.16) / (w * 3)
        o.append(box((x, wy - d / 2, H / 2), (0.04, d, H), wood))
    rows = 6
    dust = tex_mat("dusty_bottle", "#3e4a34", "#1a2016", rough=0.55, scale=8, var=0.6, bump=0.1)
    for j in range(rows + 1):
        z = 0.08 + j * (H - 0.1) / rows
        o.append(box((x0 + w / 2, wy - d / 2, z), (w - 0.1, d, 0.03), wood))
        if j == rows:
            continue
        for k in range(int(w * 3)):
            if r.random() < 0.2:
                continue
            x = x0 + 0.08 + (k + 0.5) * (w - 0.16) / (w * 3)
            o.append(cyl((x, wy - d / 2 + 0.02, z + 0.1), 0.065, 0.3, dust, rot=(math.pi / 2, 0, 0), verts=10))
            o.append(cyl((x, wy - d - 0.02, z + 0.1), 0.026, 0.12, dust, rot=(math.pi / 2, 0, 0), verts=8))
    _cobweb(o, x0 + w - 0.05, wy - 0.02, H + 0.1, 0.5, r)
    return o


def _cobweb(o, x, y, z, size, r, flip=1):
    """A sagging fan of grey threads in a corner."""
    silk = tex_mat("cobweb", "#cfcbc2", "#8a867e", rough=0.9, var=0.2, bump=0)
    spokes = 6
    for k in range(spokes):
        a = math.radians(180 + 90 * k / (spokes - 1))
        o.append(limb((x, y, z), (x + flip * math.cos(a) * size * -1, y - 0.02, z + math.sin(a) * size), 0.004, 0.003, silk))
    for ring in (0.3, 0.55, 0.8):
        pts = []
        for k in range(spokes):
            a = math.radians(180 + 90 * k / (spokes - 1))
            sag = 0.03 * ring
            pts.append((x - flip * math.cos(a) * size * ring, y - 0.02, z + math.sin(a) * size * ring - sag))
        for p, q in zip(pts, pts[1:]):
            o.append(limb(p, q, 0.003, 0.003, silk))


def cobweb(tx, ty):
    """Cobwebs hanging in the top of the back wall."""
    x, _, _ = W_(tx, ty)
    wy = _wall_face(tx, ty)
    r = random.Random(int(tx * 3 + ty))
    o = []
    _cobweb(o, x + 0.45, wy - 0.02, 2.0, 0.55, r)
    _cobweb(o, x - 0.2, wy - 0.02, 1.95, 0.3, r, flip=-1)
    return o


def hanging_hams(tx, ty, w=2):
    """A beam on iron brackets against the back wall with hams, a string of sausages and onions
    hanging from it. One ham has been gnawed at the bottom, by something small and greedy."""
    x0 = W_(tx - 0.5, ty)[0]
    wy = _wall_face(tx, ty)
    r = random.Random(int(tx * 7 + ty))
    o = []
    z = 1.95
    o.append(bevel(box((x0 + w / 2, wy - 0.3, z), (w - 0.1, 0.12, 0.12), _wood("ham_beam", "#4e3a26", "#241a10")), 0.02))
    for sx in (0.15, w - 0.15):
        o.append(box((x0 + sx, wy - 0.15, z - 0.12), (0.04, 0.3, 0.04), _iron()))
    ham = tex_mat("smoked_ham", "#7a3e22", "#3e1c0c", rough=0.55, scale=6, var=0.6, bump=0.5)
    fat = tex_mat("ham_rind", "#c8a074", "#8a6038", rough=0.5, var=0.4, bump=0.2)
    bite = tex_mat("ham_bite", "#b8584a", "#6a2a20", rough=0.6, var=0.4, bump=0.3)
    xs = [x0 + 0.3 + k * (w - 0.6) / 3 for k in range(4)]
    for k, x in enumerate(xs):
        o.append(limb((x, wy - 0.3, z - 0.05), (x, wy - 0.3, z - 0.35), 0.008, 0.008, M("rope")))
        if k in (0, 2):
            o.append(ball((x, wy - 0.3, z - 0.7), 0.17, ham, scale=(1, 0.85, 1.9), subdiv=3, displace=0.02, seed=k))
            o.append(cyl((x, wy - 0.3, z - 0.36), 0.05, 0.12, fat, verts=10))
            if k == 2:
                o.append(ball((x + 0.05, wy - 0.42, z - 0.95), 0.08, bite, scale=(1.2, 0.6, 0.8), subdiv=2))
        elif k == 1:
            for q in range(5):
                o.append(ball((x + 0.03 * math.sin(q), wy - 0.3, z - 0.42 - q * 0.13), 0.05, ham, scale=(1, 1, 1.4), subdiv=2))
        else:
            onion = tex_mat("onion", "#b8803e", "#6a4018", rough=0.5, var=0.5, bump=0.2)
            for q in range(6):
                o.append(ball((x + r.uniform(-0.07, 0.07), wy - 0.3 + r.uniform(-0.05, 0.05), z - 0.45 - q * 0.09), 0.065, onion,
                              scale=(1, 1, 0.9), subdiv=2))
    return o


def root_bins(tx, ty, w=2):
    """Slatted plank bins of turnips and potatoes; a few have rolled out, one gnawed to the core."""
    bx, by, _ = _center(tx, ty, w)
    r = random.Random(int(tx * 9 + ty))
    wood = _wood("bin_board", "#6e5236", "#34241a")
    o = []
    bw = w / 2
    tw = tex_mat("turnip", "#e8dccc", "#b090a8", rough=0.5, scale=3, var=0.6, bump=0.2)
    tp = tex_mat("turnip_top", "#8a4a8a", "#4a2a4a", rough=0.5, var=0.4, bump=0.1)
    pot = tex_mat("potato", "#a88458", "#6a4e2e", rough=0.8, scale=8, var=0.6, bump=0.6)
    for b in range(2):
        cx = bx - w / 2 + (b + 0.5) * bw
        for sy in (-1, 1):
            for k in range(3):
                o.append(bevel(box((cx, by + sy * 0.3, 0.12 + k * 0.2), (bw - 0.06, 0.04, 0.15), wood), 0.01))
        for sx in (-1, 1):
            o.append(box((cx + sx * (bw / 2 - 0.04), by, 0.32), (0.06, 0.66, 0.64), wood))
        for k in range(16):
            px, py = cx + r.uniform(-bw / 2 + 0.15, bw / 2 - 0.15), by + r.uniform(-0.2, 0.2)
            pz = 0.45 + r.uniform(0, 0.12)
            if b == 0:
                o.append(ball((px, py, pz), 0.09, tw, scale=(1, 1, 0.9), subdiv=2))
                o.append(ball((px, py, pz + 0.05), 0.07, tp, scale=(1, 1, 0.6), subdiv=2))
            else:
                o.append(ball((px, py, pz), 0.08, pot, scale=(1.3, 1, 0.8), subdiv=2, displace=0.01, seed=k))
    for k in range(4):   # rolled out on the floor
        px, py = bx + r.uniform(-w / 2, w / 2), by - 0.5 - r.uniform(0, 0.3)
        o.append(ball((px, py, 0.08), 0.08, pot if k % 2 else tw, scale=(1.2, 1, 0.8), subdiv=2))
    core = tex_mat("gnawed", "#f0e8d8", "#c8b8a0", rough=0.6, var=0.3, bump=0.3)
    o.append(ball((bx + 0.35, by - 0.62, 0.06), 0.05, core, scale=(0.8, 0.8, 1.4), subdiv=2))
    return o


def rat_hole(tx, ty):
    """A hole gnawed and scraped through the foot of the back wall: crumbled mortar, droppings."""
    x, _, _ = W_(tx, ty)
    wy = _wall_face(tx, ty)
    r = random.Random(int(tx * 17 + ty))
    hole = tex_mat("rathole", "#070504", "#020101", rough=1.0, var=0.1, bump=0)
    o = [ball((x, wy - 0.01, 0.02), 0.17, hole, scale=(1.1, 0.25, 1.1), subdiv=3)]
    crumb = tex_mat("crumbled_mortar", "#8a8274", "#4e483e", rough=0.95, scale=10, var=0.6, bump=0.6)
    for k in range(10):
        o.append(kit.crag((x + r.uniform(-0.35, 0.35), wy - r.uniform(0.08, 0.35), 0.02), r.uniform(0.02, 0.05), crumb, seed=k + 300, facets=0.4))
    for k in range(12):
        o.append(ball((x + r.uniform(-0.4, 0.4), wy - r.uniform(0.1, 0.5), 0.012), 0.013, _iron(), scale=(1.7, 1, 0.8), subdiv=1))
    return o


def rat_nest(tx, ty):
    """The rats' nest: a split grain sack spilling into a heap, shredded straw and rag, droppings,
    and a stolen turnip half eaten."""
    x, y, _ = W_(tx, ty)
    r = random.Random(int(tx * 19 + ty))
    sack = tex_mat("nest_sack", "#a89474", "#5a4a32", rough=0.95, scale=8, var=0.6, bump=0.5, bump_scale=60)
    grain = tex_mat("grain", "#c8a860", "#8a6a30", rough=0.8, scale=40, var=0.6, bump=1.2, bump_scale=120)
    o = [ball((x - 0.2, y + 0.15, 0.2), 0.26, sack, scale=(1.2, 0.9, 0.8), subdiv=3, displace=0.05, seed=11),
         ball((x + 0.1, y - 0.05, 0.0), 0.35, grain, scale=(1.1, 0.8, 0.22), subdiv=3, displace=0.02, seed=12)]
    straw = tex_mat("nest_straw", "#a88a4c", "#5e4620", scale=60, grain='X', bump=0.8)
    rag = tex_mat("nest_rag", "#7a6a5a", "#3e342a", rough=0.95, var=0.5, bump=0.3)
    for k in range(40):
        a = r.uniform(0, math.tau)
        d = r.uniform(0, 0.3)
        o.append(box((x + 0.25 + math.cos(a) * d, y - 0.1 + math.sin(a) * d * 0.8, 0.04 + r.uniform(0, 0.08)),
                      (r.uniform(0.08, 0.2), 0.012, 0.008), straw if k % 4 else rag, rot=(r.uniform(-0.4, 0.4), 0, r.uniform(0, math.pi))))
    tw = tex_mat("turnip", "#e8dccc", "#b090a8", rough=0.5, scale=3, var=0.6, bump=0.2)
    core = tex_mat("gnawed", "#f0e8d8", "#c8b8a0", rough=0.6, var=0.3, bump=0.3)
    o.append(ball((x + 0.35, y - 0.3, 0.07), 0.08, tw, scale=(1, 1, 0.8), subdiv=2))
    o.append(ball((x + 0.4, y - 0.34, 0.08), 0.06, core, scale=(1, 0.6, 0.8), subdiv=2))
    for k in range(14):
        o.append(ball((x + r.uniform(-0.4, 0.5), y + r.uniform(-0.4, 0.3), 0.012), 0.013, _iron(), scale=(1.7, 1, 0.8), subdiv=1))
    return o


kit.DECOR.update({"cellar_steps": cellar_steps, "cask_rack": cask_rack, "bottle_rack": bottle_rack, "cobweb": cobweb,
                  "hanging_hams": hanging_hams, "root_bins": root_bins, "rat_hole": rat_hole, "rat_nest": rat_nest})
kit.FLAT.update({"cellar_steps", "cobweb", "rat_hole", "rat_nest"})
kit.WALK.update({"cobweb", "rat_hole", "rat_nest"})


def cellar_lantern(tx, ty):
    """An iron lantern left standing on the floor, horn panes, a fat candle: a warm pool of light."""
    x, y, _ = W_(tx, ty)
    ir = _iron()
    horn = tex_mat("lantern_horn", "#e8c890", "#a8803e", rough=0.4, var=0.3, bump=0)
    hm = bpy.data.materials["lantern_horn"]
    hb = hm.node_tree.nodes["Principled BSDF"]
    hb.inputs["Emission Color"].default_value = (*lin("#ffb060"), 1)
    hb.inputs["Emission Strength"].default_value = 3.0
    o = [cyl((x, y, 0.03), 0.13, 0.06, ir, verts=8), cyl((x, y, 0.36), 0.14, 0.05, ir, verts=8),
         cyl((x, y, 0.42), 0.09, 0.08, ir, r2=0.03, verts=8), cyl((x, y, 0.2), 0.11, 0.28, horn, verts=8)]
    for k in range(4):
        a = k * math.tau / 4 + 0.4
        o.append(limb((x + math.cos(a) * 0.12, y + math.sin(a) * 0.12, 0.05), (x + math.cos(a) * 0.12, y + math.sin(a) * 0.12, 0.35), 0.01, 0.01, ir))
    bpy.ops.mesh.primitive_torus_add(location=(x, y, 0.52), major_radius=0.06, minor_radius=0.01, rotation=(math.pi / 2, 0, 0))
    o.append(assign(bpy.context.object, ir))
    _light('POINT', (x, y - 0.22, 0.5), 160.0, (1.0, 0.6, 0.28), 0.06, name="lantern")   # just outside the panes, or they'd swallow it
    return o


kit.DECOR.update({"cellar_lantern": cellar_lantern})
