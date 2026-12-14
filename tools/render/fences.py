"""Medieval fences and field walls for map3d.py, painted as tiles like the old rail fence:

    f  post-and-rail   split posts with two rails (the village fence)
    j  split-rail      a zig-zag "worm" fence of stacked split logs, no posts dug in
    W  wattle          woven hazel hurdles between stakes, for gardens, pens and yards
    Y  dry-stone wall  field stones stacked without mortar, a row of upright stones on top

Runs go along rows and down columns; corners join up by themselves. A gap in a run, with a breakable
"weak" section (see breakable()) dropped into it in the Toolkit, makes a fence you can smash through.
"""
import math, random
import bpy
from common import *
import kit

KINDS = "fjWY"
SOLID = KINDS


def _mats():
    return {
        "post": kit.M("wood"),
        "grey": tex_mat("splitrail", "#8e8676", "#4a4236", scale=18, grain='X', var=0.7, bump=1.4, bump_scale=60),
        "hazel": tex_mat("hazel", "#7a5a3a", "#3e2c1c", scale=60, grain='X', var=0.6, bump=0.8, bump_scale=80),
        "stake": tex_mat("stake", "#6a5038", "#3a2a1c", scale=20, grain='Z', var=0.6, bump=1.0, bump_scale=40),
    }


def _seg(p, q, r, m, z, wob=0.0, verts=7, rad=0.06):
    """A pole from tile point p to q at height z (a rail, a rod). r: the piece's random source."""
    ax, ay, _ = kit.W_(*p)
    bx, by, _ = kit.W_(*q)
    L = math.hypot(bx - ax, by - ay)
    yaw = math.atan2(by - ay, bx - ax)
    return cyl(((ax + bx) / 2, (ay + by) / 2, z), rad * r.uniform(0.85, 1.15), L, m, rot=(0, math.pi / 2 + wob, yaw), verts=verts)


# ---------------------------------------------------------------- one straight piece of each kind
def post_rail(a, b, seed, ends=(True, True), broken=False):
    """Posts and two rails (the village fence). broken: a rotten post leaning, one rail snapped and hanging."""
    r = random.Random(seed)
    m = kit.M("wood")
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    n = max(1, int(round(L / 1.3)))
    pts = [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n + 1)]
    objs = []
    for i, p in enumerate(pts):
        if (i == 0 and not ends[0]) or (i == n and not ends[1]):
            continue
        lean = (r.uniform(-0.08, 0.08), r.uniform(-0.08, 0.08), r.uniform(0, 3))
        if broken and i == n:
            lean = (0.35, -0.25, 0.4)
        objs.append(cyl(kit.W_(p[0], p[1], 0.7), 0.09, 1.4, m, rot=lean, verts=7))
    for p, q in zip(pts, pts[1:]):
        for k, h in enumerate((0.5, 1.05)):
            if broken and k == 1:
                # the top rail snapped: one half still on its post, the other end down in the grass
                mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
                objs.append(_seg(p, mid, r, m, h, 0.12))
                objs.append(_seg((mid[0] + 0.05, mid[1] + 0.05), (q[0], q[1] + 0.12), r, m, 0.35, -0.5))
                continue
            dx = (q[0] - p[0]) * 0.1; dy = (q[1] - p[1]) * 0.1
            objs.append(_seg((p[0] - dx, p[1] - dy), (q[0] + dx, q[1] + dy), r, m, h + r.uniform(-0.05, 0.05)))
    return objs


def split_rail(a, b, seed, ends=(True, True), broken=False):
    """A worm fence: split logs laid zig-zag, three courses, each log resting on the crossing below, with a
    rider log on top. No posts dug in. Grey, weathered, rough-split (three-sided). The zig-zag is fixed to
    the map grid (a joint every tile, at the tile middle), so pieces and corners always line up."""
    r = random.Random(seed)
    m = _mats()["grey"]
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    ux, uy = (b[0] - a[0]) / max(L, 1e-6), (b[1] - a[1]) / max(L, 1e-6)
    nx, ny = -uy, ux
    along = abs(ux) > abs(uy)
    u0 = a[0] if along else a[1]
    u1 = b[0] if along else b[1]
    amp = 0.13

    def side(u):          # a triangle wave: +amp on even tile middles, -amp on odd ones
        t = (u - 0.5) % 2.0
        return amp * (1 - 2 * t) if t <= 1 else amp * (2 * t - 3)
    us = [u0] + [k + 0.5 for k in range(int(math.floor(u0)), int(math.ceil(u1)) + 1) if u0 + 0.05 < k + 0.5 < u1 - 0.05] + [u1]
    pts = []
    for u in us:
        t = (u - u0) / max(u1 - u0, 1e-6)
        sd = side(u)
        pts.append((a[0] + (b[0] - a[0]) * t + nx * sd, a[1] + (b[1] - a[1]) * t + ny * sd * 0.7, u))
    objs = []
    for k, (p, q) in enumerate(zip(pts, pts[1:])):
        par = int(math.floor(p[2] - 0.5 + 1e-6)) % 2       # which way this bay runs: the logs overlap alternately
        for c in range(3):
            if broken and c >= 1:
                continue          # the upper logs lie tumbled at the foot
            z = 0.1 + c * 0.22 + (0.11 if par else 0)
            ext = 0.06
            pp = (p[0] - (q[0] - p[0]) * ext, p[1] - (q[1] - p[1]) * ext)
            qq = (q[0] + (q[0] - p[0]) * ext, q[1] + (q[1] - p[1]) * ext)
            o = _seg(pp, qq, r, m, z, r.uniform(-0.03, 0.03), verts=3, rad=0.075)
            o.rotation_euler[0] += r.uniform(0, 3.1)    # split face turned any which way
            objs.append(o)
        if broken:
            for c in range(2):
                mx, my = (p[0] + q[0]) / 2 + r.uniform(-0.15, 0.15), (p[1] + q[1]) / 2 + 0.3 + c * 0.18
                objs.append(_seg((mx - 0.4, my - 0.08), (mx + 0.42, my + 0.1), r, m, 0.07, 0.0, verts=3, rad=0.075))
    # rider logs: laid across the top from joint to joint, a little higher
    if not broken:
        for p, q in zip(pts, pts[1:]):
            objs.append(_seg(p[:2], q[:2], r, m, 0.86, r.uniform(-0.05, 0.05), verts=3, rad=0.06))
    return objs


def wattle(a, b, seed, ends=(True, True), broken=False):
    """Hazel rods woven in and out of stakes. broken: rods sprung loose and a hole low down."""
    r = random.Random(seed)
    M_ = _mats()
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    ux, uy = (b[0] - a[0]) / max(L, 1e-6), (b[1] - a[1]) / max(L, 1e-6)
    nx, ny = -uy, ux
    n = max(2, int(round(L / 0.33)))
    stakes = [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n + 1)]
    objs = []
    for i, p in enumerate(stakes):
        if (i == 0 and not ends[0]) or (i == n and not ends[1]):
            continue
        h = r.uniform(1.0, 1.15)
        objs.append(cyl(kit.W_(p[0], p[1], h / 2), 0.035, h, M_["stake"], rot=(r.uniform(-0.04, 0.04), r.uniform(-0.04, 0.04), 0), verts=6))
    rows = 11
    for j in range(rows):
        z = 0.08 + j * 0.075
        verts, faces = [], []
        steps = n * 6
        for s in range(steps + 1):
            t = s / steps
            ph = (t * n + j) * math.pi
            off = 0.035 * math.cos(ph)
            x, y = a[0] + (b[0] - a[0]) * t + nx * off, a[1] + (b[1] - a[1]) * t + ny * off * 0.7
            wx, wy, _ = kit.W_(x, y)
            zz = z + 0.012 * math.sin(t * 9 + j)
            if broken and 1 <= j <= 5 and abs(t - 0.5) < 0.22:
                continue          # a hole pushed through low down
            if broken and j >= 9:
                zz += 0.08 * math.sin(t * math.pi) + (j - 9) * 0.05 * t   # top rods sprung loose
            verts.append((wx, wy, zz))
        if len(verts) < 2:
            continue
        cu = bpy.data.curves.new("wattle%d_%d" % (seed, j), 'CURVE')
        cu.dimensions = '3D'; cu.bevel_depth = 0.022; cu.bevel_resolution = 1
        # one spline per unbroken stretch
        chunks, cur, last = [], [], None
        for v in verts:
            if last is not None and math.hypot(v[0] - last[0], v[1] - last[1]) > 0.2:
                chunks.append(cur); cur = []
            cur.append(v); last = v
        chunks.append(cur)
        for ch in chunks:
            if len(ch) < 2:
                continue
            sp = cu.splines.new('POLY'); sp.points.add(len(ch) - 1)
            for k, v in enumerate(ch):
                sp.points[k].co = (*v, 1)
        o = bpy.data.objects.new("wattle%d_%d" % (seed, j), cu)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(M_["hazel"])
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True); bpy.context.view_layer.objects.active = o
        bpy.ops.object.convert(target='MESH')
        objs.append(bpy.context.object)
    return objs


_STONES = []


def _wall_stones():
    try:
        [o.name for o in _STONES]
    except ReferenceError:
        _STONES.clear()      # a new scene (the palette renders one piece per scene)
    if not _STONES:
        ms = [tex_mat("wallstone", "#a09884", "#5a5244", rough=0.9, scale=5, var=0.8, bump=1.6, bump_scale=14),
              tex_mat("wallstone2", "#8a8274", "#4a443a", rough=0.9, scale=6, var=0.8, bump=1.6, bump_scale=14),
              tex_mat("wallstone3", "#b0a68e", "#6a604e", rough=0.9, scale=4, var=0.7, bump=1.6, bump_scale=14)]
        for i in range(12):
            o = kit.crag((0, 0, -90 - i * 2), 0.2, ms[i % 3], scale=(1.6, 1.1, 0.42), seed=8100 + i, facets=0.12)
            _STONES.append(o)
    return _STONES


def drystone(a, b, seed, ends=(True, True), broken=False):
    """Courses of flat field stones, wider at the foot, a row of stones set on edge along the top, moss in
    the joints. broken: the middle has slumped into a heap you could clamber over or clear."""
    r = random.Random(seed)
    protos = _wall_stones()
    L = math.hypot(b[0] - a[0], b[1] - a[1])
    ux, uy = (b[0] - a[0]) / max(L, 1e-6), (b[1] - a[1]) / max(L, 1e-6)
    nx, ny = -uy, ux
    yaw = math.atan2(-(b[1] - a[1]) * K, b[0] - a[0])
    objs = []

    def put(px, py, z, s, tilt=0.12, extra_yaw=0.0):
        o = r.choice(protos).copy()
        bpy.context.collection.objects.link(o)
        wx, wy, _ = kit.W_(px, py)
        o.location = (wx, wy, z)
        o.rotation_euler = (r.uniform(-tilt, tilt), r.uniform(-tilt, tilt), yaw + extra_yaw + r.uniform(-0.25, 0.25))
        o.scale = (s * r.uniform(0.85, 1.2), s * r.uniform(0.8, 1.1), s * r.uniform(0.8, 1.15))
        objs.append(o)
    courses = 5
    for c in range(courses):
        z = 0.06 + c * 0.13
        width = 0.26 - c * 0.04
        step = 0.3
        k = int(L / step) + 1
        off = (c % 2) * step / 2
        for i in range(k + 1):
            t = (i * step + off) / max(L, 1e-6)
            if t > 1.02 or (t < -0.02):
                continue
            if broken and abs(t - 0.5) < 0.3 and c >= 1:
                continue
            for side in (-1, 1):
                px = a[0] + (b[0] - a[0]) * t + nx * side * width * 0.5
                py = a[1] + (b[1] - a[1]) * t + ny * side * width * 0.5 * 0.7
                put(px, py, z, r.uniform(0.75, 1.0))
    # coping: stones on edge along the top
    if not broken:
        n = int(L / 0.17) + 1
        for i in range(n + 1):
            t = i / max(n, 1)
            px = a[0] + (b[0] - a[0]) * t
            py = a[1] + (b[1] - a[1]) * t
            put(px, py, 0.76, r.uniform(0.55, 0.75), tilt=0.15, extra_yaw=0.0)
            objs[-1].rotation_euler[1] += math.pi / 2 * 0.85
    else:
        # the tumbled stones spread out on both sides of the gap
        for i in range(14):
            t = 0.5 + r.uniform(-0.35, 0.35)
            d = r.uniform(-0.6, 0.6)
            put(a[0] + (b[0] - a[0]) * t + nx * d, a[1] + (b[1] - a[1]) * t + ny * d * 0.7, 0.05, r.uniform(0.6, 1.0), tilt=0.5)
    return objs


STYLE = {"f": post_rail, "j": split_rail, "W": wattle, "Y": drystone}


# ---------------------------------------------------------------- whole map
def build(tiles, add):
    """Every fence and wall tile on the map. Runs along a row become one long piece (one sprite);
    runs down a column are cut into one piece per row, so people sort in front and behind properly."""
    H, W = len(tiles), len(tiles[0])

    def at(x, y):
        return tiles[y][x] if 0 <= x < W and 0 <= y < H else ""
    for ch, fn in STYLE.items():
        horiz = set()
        for y in range(H):
            x = 0
            while x < W:
                if tiles[y][x] != ch:
                    x += 1
                    continue
                x2 = x
                while x2 + 1 < W and tiles[y][x2 + 1] == ch:
                    x2 += 1
                lone = x2 == x and at(x, y - 1) != ch and at(x, y + 1) != ch
                if x2 > x or lone:
                    # a run ending at a corner reaches the corner post; a free end stops short of the tile edge
                    xa = x + 0.5 if at(x, y - 1) == ch or at(x, y + 1) == ch else x + 0.1
                    xb = x2 + 0.5 if at(x2, y - 1) == ch or at(x2, y + 1) == ch else x2 + 0.9
                    if lone:
                        xa, xb = x + 0.1, x + 0.9
                    add("fence_%d_%d" % (x, y), fn((xa, y + 0.6), (xb, y + 0.6), seed=x * 7 + y * 13), y + 0.75)
                    horiz.update((xx, y) for xx in range(x, x2 + 1))
                x = x2 + 1
        for x in range(W):
            y = 0
            while y < H:
                if tiles[y][x] != ch:
                    y += 1
                    continue
                y2 = y
                while y2 + 1 < H and tiles[y2 + 1][x] == ch:
                    y2 += 1
                if y2 > y:
                    top = y + 0.6 if (x, y) in horiz else y + 0.1
                    bot = y2 + 0.6 if (x, y2) in horiz else y2 + 0.95
                    for yy in range(y, y2 + 1):
                        ya, yb = max(top, yy - 0.4), min(bot, yy + 0.6)
                        if yb - ya < 0.05:
                            continue
                        first = ya <= top + 1e-6 and (x, y) not in horiz
                        add("fencev_%d" % yy, fn((x + 0.5, ya), (x + 0.5, yb), seed=x * 7 + yy * 13 + 1, ends=(first, True)), yy + 0.75)
                y = y2 + 1


# ---------------------------------------------------------------- breakable sections
WEAK = {"weak_fence": "f", "weak_split_rail": "j", "weak_wattle": "W", "weak_wall": "Y"}


def breakable(name, tx, ty):
    """One tile of rotten or tumbled fence, for a gap in a run: a "crack" thing in the story pack that a
    swing breaks. tx, ty: the tile's top-left. Lined up with fences painted on that row."""
    return STYLE[WEAK[name]]((tx + 0.02, ty + 0.6), (tx + 0.98, ty + 0.6), seed=hash(name) % 997, broken=True)
