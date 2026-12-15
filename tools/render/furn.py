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
    STONE = cfg.get("walls", "plaster") == "stone"     # castle halls, cellars, stone shops
    if STONE:
        import castle
        wallm = castle.stone()
    else:
        wallm = mats["wallplank"] if cfg.get("walls", "plaster") == "plank" else mats["wallplaster"]
    rng = random.Random(5)
    parts = []
    at = lambda x, y: tiles[y][x] if 0 <= x < W and 0 <= y < H else 'X'
    floor = lambda c: c in ".osd"
    # floor boards: east-west planks, each slightly different, with gaps and the odd sunken one
    if STONE:
        # flagstone floor instead of boards
        import castle
        fl_ = [(x, y) for y in range(H) for x in range(W) if floor(at(x, y)) and at(x, y) != 'd']
        for (x, y) in fl_:
            bx, by, _ = W_(x + 0.5, y + 0.5)
            parts.append(box((bx, by, 0.015), (1.0, K, 0.03), castle.paving_stone()))
    for y in range(0 if not STONE else H, H):
        x = 0
        while x < W:
            if not floor(at(x, y)) or at(x, y) == 'd':
                x += 1
                continue
            x2 = x
            while x2 + 1 < W and floor(at(x2 + 1, y)) and at(x2 + 1, y) != 'd':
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
    for i in range(int(W * H * 1.6)):
        fx, fy = rng.uniform(0, W), rng.uniform(0, H)
        if not floor(at(int(fx), int(fy))):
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
        l = _light('AREA', (W / 2, -H / 2 * K, wh - 0.1), fill, (1.0, 0.8, 0.6), name="roomfill")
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
    for side in (-1, 1):
        for course in range(6):
            width = 0.62 + 0.07 * ((course + side) % 3)
            x = bx + side * (w - width) / 2
            o.append(bevel(box((x, by, (course + 0.5) * 0.42),
                               (width, 0.79 + 0.04 * (course % 2), 0.41), hs), 0.045))
    o.append(bevel(box((bx, by, 1.92), (w - 1.26, 0.81, 0.47), hs), 0.045))
    o.append(bevel(box((bx, by, 2.36), (w - 1.26, 0.74, 0.38), hs), 0.04))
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


def oak_top(x, y, z, width, depth):
    boards = _mats()["plank"]
    return [bevel(box((x, y + i * depth / 3, z), (width, depth / 3 - 0.012, 0.09),
                      boards[i + 1]), 0.014) for i in (-1, 0, 1)]


def bar_counter(tx, ty, w=5):
    mats = _mats()
    bx, by, _ = _center(tx, ty, w)
    o = [bevel(box((bx, by, 0.55), (w, 0.6, 1.1), M("wood")), 0.03)]
    o.extend(oak_top(bx, by, 1.125, w + 0.14, 0.82))
    for z in (0.16, 0.98):
        o.append(bevel(box((bx, by - 0.34, z), (w + 0.08, 0.1, 0.12), M("oak")), 0.018))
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
    o = oak_top(bx, by, 0.755, w - 0.2, 0.9)
    for sx in (-1, 1):
        o.append(box((bx + sx * (w / 2 - 0.45), by, 0.37), (0.1, 0.7, 0.74), M("oak")))
        o.append(box((bx + sx * (w / 2 - 0.45), by, 0.06), (0.14, 0.85, 0.1), M("oak")))
    o.append(box((bx, by, 0.2), (w - 0.9, 0.08, 0.08), M("oak")))
    for sy in (-1, 1):   # benches
        o.append(bevel(box((bx, by + sy * 0.72, 0.42), (w - 0.4, 0.31, 0.1), mats["plank"][2]), 0.02))
        o.append(box((bx, by + sy * 0.72, 0.22), (w - 0.85, 0.08, 0.09), M("beam")))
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
    o.append(bevel(box((bx, by + L / 2 - 0.04, 0.84), (Wd + 0.1, 0.15, 0.1), M("beam")), 0.025))
    for sx in (-1, 1):
        o.append(bevel(box((bx + sx * Wd / 2, by, 0.3), (0.09, L, 0.19), M("oak")), 0.02))
    # blanket: lumpy, crooked, dragged off one side
    # A continuous quilt surface curls over the right rail. Gather the top
    # edge diagonally and turn back a narrow band of the linen lining.
    verts, faces = [], []
    for row in range(25):
        v = row / 24
        for col in range(33):
            u = col / 32
            x = bx + Wd * (min(u, 0.78) / 0.78 - 0.46) + 0.04 * math.sin(9*v)
            y = by + L * (-0.44 + v * (0.81 - 0.2*u)) + 0.04 * math.cos(12*u)
            z = 0.59 + 0.045 * math.sin(19*u + 7*v) + 0.026 * math.sin(24*v - 5*u)
            z += 0.09 * math.exp(-((v - 0.9) / 0.06)**2)
            verts.append((x, y, z - max(0, u - 0.78) * 1.9))
            if row and col:
                i = len(verts) - 1
                faces.append((i-34, i-33, i, i-1))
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
    o.append(bevel(box((bx, by, 0.53), (0.76, 0.5, 0.1), M("wood")), 0.025))
    for side in (-1, 1):
        o.append(box((bx + side * 0.26, by, 0.586), (0.055, 0.51, 0.015), M("iron")))
    o.append(bevel(box((bx, by - 0.26, 0.41), (0.12, 0.05, 0.2), M("iron")), 0.015))
    o.append(box((bx + 0.1, by - 0.1, 0.61), (0.5, 0.4, 0.04), mats["linen"], rot=(0.1, 0.05, 0.3)))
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
    o.extend(oak_top(bx, by, 1.125, w + 0.14, 0.82))
    for z in (0.16, 0.98):
        o.append(bevel(box((bx, by - 0.34, z), (w + 0.08, 0.1, 0.12), M("oak")), 0.018))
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


def guest_door(tx, ty):
    x, y, _ = W_(tx, ty - 0.62)
    o = []
    for side in (-1, 1):
        o.append(bevel(box((x + side * 0.53, y, 1), (0.14, 0.2, 2), M("beam")), 0.02))
    o.append(bevel(box((x, y, 2), (1.28, 0.24, 0.16), M("oak")), 0.02))
    for i in range(5):
        o.append(bevel(box((x + (i - 2) * 0.19, y, 1), (0.187, 0.12, 1.9), M("door")), 0.009))
    for z in (0.38, 1.58):
        o.append(box((x - 0.23, y - 0.08, z), (0.5, 0.04, 0.075), M("iron")))
    o.append(ball((x + 0.32, y - 0.12, 0.91), 0.07, M("iron"), subdiv=2))
    return o


def wall_candle(tx, ty):
    x, y, _ = W_(tx, ty - 0.64)
    o = [box((x, y, 1.26), (0.14, 0.08, 0.42), M("iron")),
         box((x, y - 0.12, 1.22), (0.16, 0.3, 0.05), M("iron"))]
    candle(x, y - 0.22, 1.25, o, energy=22)
    return o


def leak_bucket(tx, ty):
    x, y, _ = W_(tx, ty)
    water = _mats()["water"]
    o = [lathe((x, y, 0.05), [(0.19, 0), (0.26, 0.45), (0.22, 0.45), (0.2, 0.3)], M("staves")),
         cyl((x, y, 0.415), 0.21, 0.01, water),
         ball((x, y, 0.76), 0.035, water, scale=(1, 1, 1.8), subdiv=2)]
    for z, r, mat in [(0.14, 0.207, M("iron")), (0.43, 0.25, M("iron")), (0.42, 0.11, _mats()["pewter"])]:
        bpy.ops.mesh.primitive_torus_add(location=(x, y, z), major_radius=r, minor_radius=0.012)
        o.append(assign(bpy.context.object, mat))
    return o


def woven_runner(tx, ty, w=4):
    x, y, _ = _center(tx, ty, w)
    dye = tex_mat("madder", "#944d39", "#552e25", scale=34, grain='X', bump=0.45)
    flax = tex_mat("flax", "#c4a477", "#87673f", scale=28, bump=0.3)
    o = [box((x, y, 0.077), (w, 1.3, 0.035), dye)]
    for side in (-1, 1):
        for offset, width in ((0.45, 0.025), (0.55, 0.065)):
            o.append(box((x, y + side * offset, 0.098), (w, width, 0.008), flax))
        o.append(box((x + side * (w / 2 - 0.14), y, 0.098), (0.065, 1.3, 0.008), flax))
    for i in range(int(w)):
        o.append(box((x - w / 2 + i + 0.5, y, 0.098), (0.18, 0.18, 0.008), flax,
                     rot=(0, 0, math.pi / 4)))
    return o


def stairs_down(tx, ty, w=2, h=2):
    # The floor is continuous. Compress the steps into shadow towards the cutaway.
    x, y, _ = _center(tx, ty, w, h)
    depth = h * K
    mats = _mats()
    o = [box((x, y, 0.07), (w, depth, 0.03), mats["soot"])]
    for i, mat in enumerate([M("oak"), mats["plank"][1], mats["plank"][3], M("beam"), mats["soot"]]):
        edge = y + depth * (0.5 - (i + 0.5) / 6)
        o.append(bevel(box((x, edge, 0.12), (w - 0.18, depth / 6 - 0.07, 0.06), mat), 0.015))
    for side in (-1, 1):
        px = x + side * (w / 2 - 0.07)
        o.append(box((px, y + depth * 0.43, 0.47), (0.14, 0.14, 0.94), M("beam")))
        o.append(limb((px, y + depth * 0.43, 0.9), (px, y - depth * 0.44, 0.14), 0.06, 0.06, M("oak")))
    return o


kit.DECOR.update({"guest_door": guest_door, "wall_candle": wall_candle, "leak_bucket": leak_bucket,
                  "woven_runner": woven_runner, "stairs_down": stairs_down})
