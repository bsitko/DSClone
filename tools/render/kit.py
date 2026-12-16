"""Bramblemoor's 3D asset kit: builders for cottages, trees, fences, wells, rocks and village clutter,
all in the realistic, weathered look. Every builder takes tile coordinates (x right, y down; an object
stands on its tile's base) and returns a list of Blender objects.
"""
import math, random
import bpy
from common import *

GREENS = ["#2f5e1f", "#3f7a28", "#56962f", "#77b23e", "#9fcd55"]
DARK_GREENS = ["#2c5a2a", "#3b7432", "#4f8e3a", "#6aa846", "#8cc25a"]
STONES = ["#a8a196", "#8f887c", "#b9b0a0", "#958a78", "#7f7a72"]
FLOWERS = ["#f4d03f", "#ef6f8e", "#fbf7ee", "#9b72d6", "#f08a3c", "#e0403a"]


def W_(tx, ty, z=0.0):
    return tile_to_world(tx, ty, z)


# ---------------------------------------------------------------- materials (created once, by name)
def M(name):
    return {
        "thatch": lambda: tex_mat("thatch", "#e6b85c", "#7a5420", scale=140, grain='X', bump=1.6, bump_scale=120),
        "thatch_dark": lambda: tex_mat("thatch_dark", "#c99a48", "#664418", scale=140, grain='X', bump=1.6, bump_scale=120),
        "stone": lambda: tex_mat("stone", "#a39d92", "#6d675e", scale=5, var=0.7, bump=1.2, bump_scale=6),
        "found": lambda: brick_mat("foundation", "#9c968c", "#7c766c", "#5a554e", scale=1.0, brick_w=0.55, row_h=0.22, mortar_size=0.02, bump=1.0),
        "fieldstone": lambda: brick_mat("fieldstone", "#a89c88", "#857a6a", "#4e463c", scale=1.0, brick_w=0.42, row_h=0.2,
                                        mortar_size=0.025, bump=1.4, irregular=0.12),
        "chimney": lambda: brick_mat("chimney", "#9c9282", "#7a7064", "#4a443c", scale=1.0, brick_w=0.36, row_h=0.18,
                                     mortar_size=0.025, bump=1.2, irregular=0.1),
        "plaster": lambda: tex_mat("plaster", "#e9dcc0", "#bfa98a", scale=4, var=0.55, bump=0.4, bump_scale=25),
        "beam": lambda: tex_mat("beam", "#5e3c22", "#33200f", scale=22, grain='X', bump=0.45),
        "wood": lambda: tex_mat("wood", "#9a6a3e", "#5a3a1e", scale=18, grain='X', bump=0.5),
        "oak": lambda: tex_mat("oak", "#8a6a48", "#4e3a26", scale=16, grain='X', bump=0.6),
        "door": lambda: tex_mat("door", "#8a6440", "#4a321c", scale=14, grain='Z', bump=0.6),
        "shutter": lambda: tex_mat("shutter", "#6f8396", "#3e4c5a", scale=14, grain='Z', bump=0.5),
        "shutter2": lambda: tex_mat("shutter2", "#7a8a5a", "#465232", scale=14, grain='Z', bump=0.5),
        "shutter3": lambda: tex_mat("shutter3", "#94523a", "#5a2e1e", scale=14, grain='Z', bump=0.5),
        "iron": lambda: tex_mat("iron", "#3a3633", "#1c1a18", rough=0.5, var=0.4, bump=0.1),
        "glass": lambda: tex_mat("glass", "#2a3c4a", "#141c24", rough=0.15, var=0.4, bump=0),
        "bark": lambda: tex_mat("bark", "#7a5233", "#3e2716", scale=12, grain='Z', bump=0.9),
        "red": lambda: tex_mat("red", "#c8322c", "#8a1e1a", rough=0.45, var=0.3, bump=0.05),
        "brass": lambda: tex_mat("brass", "#f0c24a", "#a87a20", rough=0.3, metal=1.0, scale=3, var=0.3, bump=0),
        "cloth": lambda: tex_mat("cloth", "#e2d6bc", "#b3a07e", rough=0.95, scale=8, var=0.4, bump=0.3, bump_scale=60),
        "canvas_red": lambda: tex_mat("canvas_red", "#b5452f", "#7a2a1a", rough=0.95, scale=9, var=0.4, bump=0.3, grain='X'),
        "hay": lambda: tex_mat("hay", "#e0bb62", "#8e6a28", scale=120, grain='Z', bump=1.2, bump_scale=90),
        "soil": lambda: tex_mat("soil", "#6b4426", "#3a2312", scale=6, var=0.7, bump=0.8, grain='Y'),
        "pot": lambda: tex_mat("pot", "#b8653a", "#7a3a1e", rough=0.7, scale=6, var=0.4, bump=0.2),
        "rope": lambda: tex_mat("rope", "#c9a96a", var=0.3, bump=0),
        "staves": lambda: tex_mat("staves", "#8a6238", "#4e341c", scale=30, grain='X', bump=0.7),
        "pumpkin": lambda: tex_mat("pumpkin", "#e0802e", "#a24e16", rough=0.6, scale=4, var=0.4, bump=0.3, grain='Z'),
        "flame": lambda: _emit("flame", "#ffb347", 6.0),
    }[name]()


def _emit(name, color, strength):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = (*lin(color), 1)
    b.inputs["Base Color"].default_value = (*lin(color), 1)   # not white under the glow: the sun lit it white
    b.inputs["Emission Strength"].default_value = strength
    return m


def bevel(o, w=0.03):
    o.modifiers.new("bev", 'BEVEL').width = w
    return o


# ---------------------------------------------------------------- roofs and buildings
def thatch_roof(cx, cy, length, half, z0, ridge, courses=7):
    """Two slopes of overlapping straw courses with combed straw on top."""
    out = []
    ang = math.atan2(ridge - z0, half)
    slope = math.hypot(half, ridge - z0)
    lump = bpy.data.textures.get("straw") or bpy.data.textures.new("straw", 'CLOUDS')
    lump.noise_scale = 0.22
    rag = bpy.data.textures.get("rag") or bpy.data.textures.new("rag", 'STUCCI')
    rag.noise_scale = 0.12
    for sgn in (1, -1):
        for c in range(courses):
            t = (c + 0.5) / courses
            yy = cy + sgn * half * (1 - t)
            zz = z0 + (ridge - z0) * t
            r = box((cx, yy, zz + 0.14), (length - c * 0.03, slope / courses + 0.32, 0.3),
                    M("thatch") if c % 2 == 0 else M("thatch_dark"), rot=(sgn * -ang, 0, 0))
            bev = r.modifiers.new("bev", 'BEVEL'); bev.width = 0.12; bev.segments = 3
            sub = r.modifiers.new("sub", 'SUBSURF'); sub.levels = sub.render_levels = 3
            sub.subdivision_type = 'SIMPLE'
            d = r.modifiers.new("disp", 'DISPLACE'); d.texture = lump; d.strength = 0.12; d.mid_level = 0.5
            d2 = r.modifiers.new("rag", 'DISPLACE'); d2.texture = rag; d2.strength = 0.08; d2.direction = 'Y'
            out.append(r)
        bpy.ops.mesh.primitive_plane_add(size=1)
        pl = bpy.context.object
        pl.scale = (length, slope, 1)
        bpy.ops.object.transform_apply(scale=True)
        pl.location = (cx, cy + sgn * half / 2, (z0 + ridge) / 2 + 0.3)
        pl.rotation_euler = (sgn * -ang, 0, 0)
        assign(pl, M("thatch"))
        straw_hair(pl, int(length * slope * 2600), 0.14, comb=(0, sgn * 0.17, 0), lift=0.15)
        out.append(pl)
    out.append(cyl((cx, cy, ridge + 0.1), 0.1 + 0.03 * courses, length, M("thatch_dark"), rot=(0, math.pi / 2, 0)))
    return out


def house(x0, x1, y_back, y_front, doors=(), windows=(), style=0, chimney=True, seed=0, shops=()):
    """A cottage occupying tiles x0..x1 (right edge), with its front wall standing on row y_front.
    doors/windows/shops: tile x positions (centers) along the front. style 0 fieldstone, 1 timber and
    plaster. shops: open shop counters (castle.shop_front), and a hanging sign at the corner."""
    rng = random.Random(seed)
    parts = []
    wh = 3.0
    cx = (x0 + x1) / 2
    cy = -(y_back + y_front) / 2 * K
    depth = (y_front - y_back) * K
    fy = -y_front * K - 0.02
    if style == 1:
        w_ = box((cx, cy, wh / 2), (x1 - x0, depth, wh), M("plaster"))
        parts.append(w_)
        parts.append(box((cx, cy, 0.22), (x1 - x0 + 0.1, depth + 0.1, 0.44), M("found")))
        posts = [x0 + 0.08, x1 - 0.08] + [x for x in [x0 + (x1 - x0) * k / 4 for k in (1, 2, 3)]
                                          if all(abs(x - d) > 0.75 for d in doors) and all(abs(x - w) > 0.6 for w in list(windows) + list(shops))]
        for bx in posts:
            parts.append(box((bx, fy, wh / 2 + 0.2), (0.18, 0.1, wh - 0.4), M("beam")))
        parts.append(box((cx, fy, 0.5), (x1 - x0 + 0.1, 0.12, 0.15), M("beam")))
        parts.append(box((cx, fy, wh - 0.08), (x1 - x0 + 0.1, 0.12, 0.17), M("beam")))
    else:
        w_ = box((cx, cy, wh / 2), (x1 - x0, depth, wh), M("fieldstone"))
        bev = w_.modifiers.new("bev", 'BEVEL'); bev.width = 0.12; bev.segments = 3
        parts.append(w_)
        for bx in (x0, x1):
            for k in range(5):
                parts.append(bevel(box((bx + (0.05 if bx == x0 else -0.05), fy + 0.18, 0.25 + k * 0.45),
                                       (0.5 if k % 2 else 0.35, 0.4, 0.42), M("found")), 0.06))
    for dx in doors:
        parts.append(box((dx, fy, 1.0), (1.0, 0.1, 2.0), M("door")))
        for zz in (0.45, 1.55):
            parts.append(box((dx, fy - 0.06, zz), (0.9, 0.03, 0.08), M("iron")))
        parts.append(ball((dx + 0.32, fy - 0.08, 1.0), 0.045, M("iron"), subdiv=2))
        parts.append(box((dx, fy - 0.06, 2.1), (1.4, 0.22, 0.22), M("oak")))
        parts.append(box((dx, fy - 0.35, 0.08), (1.2, 0.55, 0.16), M("found")))
    sh = M(["shutter", "shutter2", "shutter3"][seed % 3])
    for wx in windows:
        parts.append(box((wx, fy, 1.45), (0.8, 0.06, 0.8), M("glass")))
        parts.append(box((wx, fy - 0.05, 1.45), (0.06, 0.05, 0.8), M("oak")))
        parts.append(box((wx, fy - 0.06, 1.93), (1.05, 0.2, 0.16), M("oak")))
        parts.append(box((wx, fy - 0.1, 0.99), (1.0, 0.25, 0.1), M("found")))
        for sx in (-1, 1):
            parts.append(box((wx + sx * 0.6, fy - 0.07, 1.45), (0.38, 0.05, 0.85), sh))
        if rng.random() < 0.6:
            parts.append(box((wx, fy - 0.22, 0.85), (0.9, 0.32, 0.2), M("wood")))
            parts += foliage("wbox%d_%d" % (seed, int(wx * 10)), [((wx, fy - 0.22, 1.0), (0.45, 0.16, 0.12))], GREENS,
                             leaf=0.14, density=160, seed=int(wx * 7) + seed,
                             extra=[(rng.choice(FLOWERS), 0.2), (rng.choice(FLOWERS), 0.12)])
    if shops:
        import castle
        for i, sx_ in enumerate(shops):
            parts += castle.shop_front(sx_, fy, seed * 7 + i)
        corner = x1 - 0.15 if (seed % 2 == 0 or not doors or min(doors) < (x0 + x1) / 2) else x0 + 0.15
        parts += castle.shop_sign(corner, fy, seed)
    ov = 0.5
    ridge = wh + 1.2 + depth * 0.15
    half = depth / 2 + ov
    parts += thatch_roof(cx, cy, x1 - x0 + 2 * ov, half, wh, ridge, courses=6)
    if chimney:
        chx = x1 - 1.0 if seed % 2 else x0 + 1.0
        parts.append(box((chx, cy + 0.5, ridge - 0.1), (0.7, 0.7, 1.7), M("chimney")))
        parts.append(box((chx, cy + 0.5, ridge + 0.78), (0.85, 0.85, 0.12), M("found")))
    return parts


# ---------------------------------------------------------------- nature
def tree(name, tx, ty, size=1.0, seed=0, extra=None, palette=GREENS, density=120):
    rng = random.Random(seed)
    bx, by, _ = W_(tx, ty)
    o = [cyl((bx, by, 1.5 * size), 0.34 * size, 3.0 * size, M("bark"), r2=0.2 * size, verts=12)]
    for i in range(6):
        a = i / 6 * math.tau + rng.uniform(-0.3, 0.3)
        L = rng.uniform(0.42, 0.6) * size
        o.append(limb((bx + math.cos(a) * 0.1 * size, by + math.sin(a) * 0.1 * size, 0.38 * size),
                      (bx + math.cos(a) * L, by + math.sin(a) * L, -0.04), 0.17 * size, 0.07, M("bark")))
    blobs = [((bx, by, 3.9 * size), (1.55 * size, 1.4 * size, 1.15 * size))]
    for i in range(5):
        a = rng.uniform(0, math.tau) if i else -1.2
        r = rng.uniform(0.7, 1.15) * size
        c = (bx + math.cos(a) * r, by + math.sin(a) * r * 0.8, (3.5 + rng.uniform(-0.4, 0.8)) * size)
        blobs.append((c, tuple(rng.uniform(0.75, 1.0) * size for _ in range(3))))
        o.append(limb((bx, by, 2.4 * size), c, 0.11 * size, 0.05 * size, M("bark")))
    o += foliage(name, blobs, palette, leaf=0.24, density=density, seed=seed, extra=extra)
    return o


def conifer(name, tx, ty, size=1.0, seed=0):
    """A dark spruce: stacked tiers of needles around a straight trunk."""
    rng = random.Random(seed)
    bx, by, _ = W_(tx, ty)
    o = [cyl((bx, by, 1.0 * size), 0.22 * size, 2.0 * size, M("bark"), r2=0.12 * size, verts=10)]
    blobs = []
    for k in range(5):
        z = (1.4 + k * 0.85) * size
        r = (1.3 - k * 0.22) * size
        blobs.append(((bx + rng.uniform(-0.05, 0.05), by, z), (r, r * 0.95, 0.55 * size)))
    o += foliage(name, blobs, ["#1f3d22", "#2a5230", "#35643a", "#4a7a46"], leaf=0.2, density=110, seed=seed)
    return o


def bush(name, tx, ty, size=1.0, seed=0, flowers=None):
    bx, by, _ = W_(tx, ty)
    rng = random.Random(seed)
    blobs = [((bx + rng.uniform(-0.2, 0.2), by + rng.uniform(-0.1, 0.1), 0.45 * size), (0.55 * size, 0.5 * size, 0.45 * size))
             for _ in range(2)]
    return foliage(name, blobs, GREENS, leaf=0.17, density=170, seed=seed, extra=flowers)


def rock(tx, ty, size=0.5, seed=0):
    bx, by, _ = W_(tx, ty)
    return [ball((bx, by, size * 0.3), size, M("stone"), scale=(1.2, 1, 0.75), subdiv=3, displace=0.18 * size / 0.5, seed=seed)]


def crag(loc, size, m, scale=(1, 1, 1), seed=0, facets=0.3, rot=(0, 0, 0)):
    """A broken, angular rock: a lumpy ball cut down to big flat facets with sharp edges, so it reads
    as split stone rather than clay. The material's bump adds the grit on each face."""
    bpy.ops.mesh.primitive_ico_sphere_add(location=loc, radius=size, subdivisions=4)
    o = bpy.context.object
    o.scale = scale
    o.rotation_euler = rot
    for k, (ns, st) in enumerate(((size * 1.1, size * 0.7), (size * 0.35, size * 0.22), (size * 0.12, size * 0.06))):
        t = bpy.data.textures.new("crag%d_%d" % (seed, k), 'CLOUDS')
        t.noise_scale = ns
        t.noise_basis = 'VORONOI_F1' if k == 0 else ('VORONOI_CRACKLE' if k == 2 else 'BLENDER_ORIGINAL')
        d = o.modifiers.new("lump%d" % k, 'DISPLACE')
        d.texture = t
        d.strength = st
        d.mid_level = 0.5
        d.texture_coords = 'GLOBAL'
    dec = o.modifiers.new("facets", 'DECIMATE')
    dec.ratio = facets
    o.data.materials.clear()
    o.data.materials.append(m)
    # soften the small facets, keep the big breaks sharp
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    for mod in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(24))
    return o


def cave_rock_mat():
    """Cold grey-brown stone with sediment layers, damp dark creases and pale dusty tops."""
    m = bpy.data.materials.get("caverock2")
    if m:
        return m
    m = tex_mat("caverock2", "#8a8378", "#2a2622", rough=0.88, scale=2.6, var=0.95, bump=2.4, bump_scale=30)
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    # strata: thin horizontal bands, bumped into the normal and tinting the color
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.bands_direction = 'Z'
    wave.inputs["Scale"].default_value = 3.4
    wave.inputs["Distortion"].default_value = 9
    wave.inputs["Detail"].default_value = 6
    nt.links.new(geo.outputs["Position"], wave.inputs["Vector"])
    b = nt.nodes.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = 0.5
    nt.links.new(wave.outputs["Fac"], b.inputs["Height"])
    old_n = bsdf.inputs["Normal"].links[0].from_socket if bsdf.inputs["Normal"].links else None
    if old_n is not None:
        nt.links.new(old_n, b.inputs["Normal"])
    nt.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    col_src = bsdf.inputs["Base Color"].links[0].from_socket
    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["To Min"].default_value = 0.0; mr.inputs["To Max"].default_value = 0.22
    nt.links.new(wave.outputs["Fac"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], mix.inputs["Factor"])
    nt.links.new(col_src, mix.inputs[6]); mix.inputs[7].default_value = (*lin("#5a4c3c"), 1)
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    return m


def cave_wall(x, y, prng):
    """One tile of cave wall: tall broken slabs of stone leaning together, plus fallen rubble."""
    m = cave_rock_mat()
    o = []
    for k in range(prng.choice((2, 3, 3))):
        cx, cy = x + 0.1 + k * 0.4 + prng.uniform(-0.15, 0.15), y + 0.5 + prng.uniform(-0.3, 0.2)
        h = prng.uniform(1.4, 2.4)
        o.append(crag(W_(cx, cy, 0)[:2] + (prng.uniform(0.2, 0.55),), prng.uniform(0.4, 0.58), m,
                      scale=(prng.uniform(0.7, 1.15), prng.uniform(0.8, 1.1), h), seed=x * 13 + y * 5 + k,
                      rot=(prng.uniform(-0.15, 0.15), prng.uniform(-0.2, 0.2), prng.uniform(0, 3.1))))
    for k in range(prng.randint(1, 4)):
        cx, cy = x + prng.uniform(0.05, 0.95), y + prng.uniform(0.9, 1.3)
        r = prng.uniform(0.05, 0.17)
        o.append(crag(W_(cx, cy, 0)[:2] + (r * 0.35,), r, m, scale=(1.2, 1.0, 0.7), seed=x * 31 + y * 7 + k + 100,
                      facets=0.25, rot=(0, 0, prng.uniform(0, 3))))
    return o


# ---------------------------------------------------------------- fences and yards
def fence_line(a, b, seed=0):
    rng = random.Random(seed)
    objs = []
    n = max(1, int(round(math.hypot(b[0] - a[0], b[1] - a[1]) / 1.3)))
    pts = [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n + 1)]
    for (px_, py_) in pts:
        lean = (rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), rng.uniform(0, 3))
        objs.append(cyl(W_(px_, py_, 0.7), 0.09, 1.4, M("wood"), rot=lean, verts=7))
    for (p, q) in zip(pts, pts[1:]):
        mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        dx = q[0] - p[0]; dy = -(q[1] - p[1]) * K
        L = math.hypot(dx, dy) + 0.25
        yaw = math.atan2(dy, dx)
        for h in (0.5, 1.05):
            objs.append(cyl(W_(mid[0], mid[1], h + rng.uniform(-0.05, 0.05)), 0.06, L, M("wood"), rot=(0, math.pi / 2, yaw), verts=7))
    return objs


# ---------------------------------------------------------------- village clutter
def well(tx, ty):
    wx, wy, _ = W_(tx, ty)
    p = stone_ring(wx, wy, 0.0, 0.68, 4, 14, 0.26, STONES, seed=5)
    p.append(cyl((wx, wy, 0.5), 0.6, 1.0, tex_mat("wellin", "#4a453f", "#1e1b18", var=0.5, bump=0.3), verts=20))
    p.append(cyl((wx, wy, 0.86), 0.52, 0.02, tex_mat("water", "#2b6a8a", "#123448", rough=0.05, var=0.5, bump=0.05), verts=20))
    for dx in (-0.72, 0.72):
        p.append(box((wx + dx, wy, 1.55), (0.14, 0.14, 2.1), M("wood")))
    p += thatch_roof(wx, wy, 2.0, 0.65, 2.45, 2.85, courses=3)
    p.append(cyl((wx, wy, 2.05), 0.07, 1.5, M("wood"), rot=(0, math.pi / 2, 0)))
    p.append(cyl((wx + 0.05, wy, 1.6), 0.012, 0.9, M("rope")))
    p.append(cyl((wx + 0.05, wy, 1.1), 0.17, 0.26, M("wood"), r2=0.21))
    return p


def barrel(tx, ty, z=0.0):
    bx, by, _ = W_(tx, ty)
    prof = [(0.27, 0.0), (0.31, 0.15), (0.34, 0.4), (0.31, 0.65), (0.27, 0.8)]
    o = [lathe((bx, by, z), prof, M("staves"))]
    for zz in (0.1, 0.7):
        bpy.ops.mesh.primitive_torus_add(location=(bx, by, z + zz), major_radius=0.3, minor_radius=0.018)
        o.append(assign(bpy.context.object, M("iron")))
    o.append(cyl((bx, by, z + 0.8), 0.26, 0.02, M("oak")))
    return o


def crate(tx, ty, z=0.0, size=0.6, rot=0.0):
    bx, by, _ = W_(tx, ty)
    o = [bevel(box((bx, by, z + size / 2), (size, size, size), tex_mat("crate", "#a07a4c", "#5c4224", scale=18, grain='X', bump=0.6),
                   rot=(0, 0, rot)))]
    for zz in (z + 0.05, z + size - 0.05):
        o.append(box((bx, by, zz), (size + 0.03, size + 0.03, 0.08), M("oak"), rot=(0, 0, rot)))
    return o


def lantern_post(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [box((bx, by, 1.1), (0.14, 0.14, 2.2), M("oak")), box((bx + 0.25, by, 2.1), (0.55, 0.08, 0.08), M("oak"))]
    o.append(cyl((bx + 0.45, by, 1.88), 0.1, 0.24, M("iron"), r2=0.08, verts=6))
    o.append(cyl((bx + 0.45, by, 1.86), 0.07, 0.16, _emit("lamp", "#ffd890", 2.0), verts=6))
    o.append(cyl((bx + 0.45, by, 2.05), 0.12, 0.1, M("iron"), r2=0.02, verts=6))
    return o


def cart(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [bevel(box((bx, by, 0.75), (1.6, 1.0, 0.12), M("wood")))]
    for sy in (-1, 1):
        o.append(box((bx, by + sy * 0.5, 0.95), (1.6, 0.06, 0.35), M("wood")))
    o.append(box((bx - 0.8, by, 0.95), (0.06, 1.0, 0.35), M("wood")))
    for sy in (-1, 1):
        o.append(cyl((bx + 0.1, by + sy * 0.58, 0.45), 0.45, 0.08, M("oak"), rot=(math.pi / 2, 0, 0), verts=16))
        bpy.ops.mesh.primitive_torus_add(location=(bx + 0.1, by + sy * 0.6, 0.45), major_radius=0.45, minor_radius=0.03,
                                         rotation=(math.pi / 2, 0, 0))
        o.append(assign(bpy.context.object, M("iron")))
    for sy in (-1, 1):
        o.append(limb((bx + 0.8, by + sy * 0.35, 0.75), (bx + 1.9, by + sy * 0.3, 0.45), 0.04, 0.035, M("oak")))
    for i in range(3):
        o.append(bevel(box((bx - 0.3 + i * 0.35, by - 0.1 + (i % 2) * 0.2, 0.95), (0.3, 0.35, 0.3), M("cloth"))))
    return o


def stall(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [bevel(box((bx, by, 0.85), (1.9, 0.8, 0.1), M("wood")))]
    o.append(box((bx, by - 0.38, 0.45), (1.9, 0.06, 0.8), M("wood")))
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(box((bx + sx * 0.9, by + sy * 0.38, 1.1), (0.08, 0.08, 2.2), M("oak")))
    o.append(box((bx, by, 2.2), (2.1, 1.1, 0.05), M("canvas_red"), rot=(0.25, 0, 0)))
    rng = random.Random(3)
    for i in range(7):   # produce on the counter
        c = rng.choice(["#d8322a", "#e0802e", "#f4d03f", "#6aa63a"])
        o.append(ball((bx - 0.7 + i * 0.23, by + rng.uniform(-0.2, 0.2), 0.97), 0.09, tex_mat("fruit" + c, c, rough=0.4, var=0.2, bump=0), subdiv=2))
    return o


def bench(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [bevel(box((bx, by, 0.45), (1.3, 0.38, 0.08), M("oak")))]
    for sx in (-1, 1):
        o.append(box((bx + sx * 0.5, by, 0.22), (0.08, 0.32, 0.44), M("oak")))
    return o


def table(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [bevel(box((bx, by, 0.75), (1.2, 0.8, 0.07), M("oak")))]
    for sx in (-1, 1):
        for sy in (-1, 1):
            o.append(box((bx + sx * 0.5, by + sy * 0.3, 0.37), (0.07, 0.07, 0.74), M("oak")))
    o.append(cyl((bx - 0.2, by, 0.85), 0.08, 0.14, M("pot"), verts=10))
    o.append(cyl((bx + 0.25, by + 0.05, 0.8), 0.15, 0.03, tex_mat("bread", "#c98a44", "#8a5a24", var=0.4, bump=0.3), verts=12))
    return o


def anvil(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [cyl((bx, by, 0.3), 0.3, 0.6, M("bark"), verts=12)]
    o.append(bevel(box((bx, by, 0.72), (0.65, 0.25, 0.22), M("iron"))))
    o.append(limb((bx + 0.32, by, 0.78), (bx + 0.55, by, 0.74), 0.09, 0.02, M("iron")))
    return o


def hay(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = []
    for i, (dx, dz) in enumerate(((-0.35, 0), (0.35, 0), (0, 0.5))):
        o.append(bevel(box((bx + dx, by, 0.26 + dz), (0.7, 0.5, 0.5), M("hay")), 0.08))
        for k in (-0.15, 0.15):
            o.append(box((bx + dx + k, by - 0.26, 0.26 + dz), (0.03, 0.02, 0.5), M("rope")))
    return o


def pumpkins(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = []
    rng = random.Random(5)
    for i in range(4):
        x, y = bx + rng.uniform(-0.45, 0.45), by + rng.uniform(-0.3, 0.3)
        r = rng.uniform(0.18, 0.28)
        o.append(ball((x, y, r * 0.8), r, M("pumpkin"), scale=(1, 1, 0.75), subdiv=3))
        o.append(cyl((x, y, r * 1.5), 0.025, 0.1, M("bark"), verts=6))
    o += foliage("pumpleaves%d" % int(tx * 10), [((bx, by, 0.15), (0.7, 0.45, 0.15))], GREENS, leaf=0.2, density=60, seed=2)
    return o


def scarecrow(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [box((bx, by, 1.0), (0.08, 0.08, 2.0), M("oak")), box((bx, by, 1.45), (1.3, 0.07, 0.07), M("oak"))]
    o.append(bevel(box((bx, by, 1.25), (0.5, 0.3, 0.6), tex_mat("sackcloth", "#8a7a5a", "#5a4a32", scale=40, grain='X', bump=0.6)), 0.08))
    o.append(ball((bx, by, 1.8), 0.2, tex_mat("sack", "#c8b08a", "#8a7454", scale=30, var=0.5, bump=0.5), subdiv=3))
    o.append(cyl((bx, by, 1.95), 0.32, 0.04, M("hay"), verts=16))
    o.append(cyl((bx, by, 2.05), 0.16, 0.18, M("hay"), r2=0.08, verts=16))
    for sx in (-1, 1):
        o.append(limb((bx + sx * 0.6, by, 1.45), (bx + sx * 0.75, by - 0.05, 1.3), 0.06, 0.01, M("hay")))
    return o


def laundry(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [box((bx - 0.9, by, 0.9), (0.08, 0.08, 1.8), M("oak")), box((bx + 0.9, by, 0.9), (0.08, 0.08, 1.8), M("oak"))]
    o.append(cyl((bx, by, 1.7), 0.01, 1.8, M("rope"), rot=(0, math.pi / 2, 0)))
    for i, c in enumerate(["#e9e2d0", "#8a5a6a", "#5d7389", "#e9e2d0"]):
        o.append(box((bx - 0.6 + i * 0.4, by, 1.4), (0.32, 0.02, 0.55 - (i % 2) * 0.15),
                     tex_mat("linen" + c, c, rough=0.95, scale=8, var=0.3, bump=0.2)))
    return o


def banner(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [box((bx, by, 1.2), (0.09, 0.09, 2.4), M("oak")), box((bx + 0.3, by, 2.3), (0.6, 0.05, 0.05), M("oak"))]
    o.append(box((bx + 0.3, by - 0.02, 1.85), (0.5, 0.02, 0.85), tex_mat("bannercloth", "#3f5a8a", "#24365a", rough=0.95, var=0.4, bump=0.2)))
    o.append(cyl((bx + 0.3, by - 0.04, 1.95), 0.12, 0.01, M("brass"), rot=(math.pi / 2, 0, 0), verts=16))
    return o


def post_box(tx, ty):
    bx, by, _ = W_(tx, ty)
    return [box((bx, by, 0.55), (0.14, 0.14, 1.1), M("oak")), box((bx, by, 1.3), (0.5, 0.45, 0.42), M("oak")),
            box((bx, by - 0.12, 1.6), (0.62, 0.32, 0.06), M("wood"), rot=(0.45, 0, 0)),
            box((bx, by + 0.12, 1.6), (0.62, 0.32, 0.06), M("wood"), rot=(-0.45, 0, 0)),
            box((bx, by - 0.235, 1.4), (0.26, 0.02, 0.05), M("iron")),
            cyl((bx, by - 0.235, 1.22), 0.06, 0.02, M("red"), rot=(math.pi / 2, 0, 0))]


def signpost(tx, ty):
    bx, by, _ = W_(tx, ty)
    return [box((bx, by, 0.6), (0.12, 0.12, 1.2), M("oak")),
            bevel(box((bx, by - 0.08, 1.15), (0.85, 0.06, 0.42), M("wood")))]


def flower_pot(tx, ty, seed=0):
    bx, by, _ = W_(tx, ty)
    o = [lathe((bx, by, 0), [(0.16, 0), (0.2, 0.15), (0.24, 0.32), (0.25, 0.36)], M("pot"))]
    o += foliage("pot%d" % seed, [((bx, by, 0.5), (0.25, 0.25, 0.2))], GREENS, leaf=0.13, density=220, seed=seed,
                 extra=[(FLOWERS[seed % len(FLOWERS)], 0.3)])
    return o


def flower_box(tx, ty, seed=0):
    bx, by, _ = W_(tx, ty)
    o = [box((bx, by, 0.15), (0.95, 0.35, 0.3), M("wood"))]
    o += foliage("fbox%d" % seed, [((bx, by, 0.35), (0.45, 0.16, 0.14))], GREENS, leaf=0.13, density=180, seed=seed,
                 extra=[(FLOWERS[seed % len(FLOWERS)], 0.25), (FLOWERS[(seed + 2) % len(FLOWERS)], 0.15)])
    return o


def sunflower(tx, ty, seed=0):
    bx, by, _ = W_(tx, ty)
    rng = random.Random(seed)
    o = []
    for i in range(3):
        x, y = bx + rng.uniform(-0.25, 0.25), by + rng.uniform(-0.15, 0.15)
        h = rng.uniform(1.4, 1.9)
        o.append(cyl((x, y, h / 2), 0.025, h, tex_mat("stalk", "#4f8a2e", var=0.3, bump=0)))
        o.append(cyl((x, y - 0.05, h), 0.18, 0.04, tex_mat("petals", "#f4c430", "#c8901a", var=0.3, bump=0.1), rot=(1.2, 0, 0), verts=16))
        o.append(cyl((x, y - 0.07, h), 0.09, 0.05, tex_mat("seedhead", "#5a3a1a", var=0.4, bump=0.3), rot=(1.2, 0, 0), verts=12))
    return o


def stump(tx, ty):
    bx, by, _ = W_(tx, ty)
    return [cyl((bx, by, 0.2), 0.32, 0.4, M("bark"), r2=0.28, verts=12),
            cyl((bx, by, 0.405), 0.27, 0.01, tex_mat("endgrain", "#c8a070", "#7a5a34", scale=30, bump=0.3), verts=12)]


def chest(tx, ty):
    bx, by, _ = W_(tx, ty)
    return [bevel(box((bx, by, 0.25), (0.7, 0.45, 0.5), M("oak"))), box((bx, by - 0.23, 0.35), (0.72, 0.02, 0.06), M("iron"))]


def cauldron(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = []
    for k in range(3):   # tripod of sticks over a fire ring
        a = k * math.tau / 3 + 0.3
        o.append(limb((bx + math.cos(a) * 0.45, by + math.sin(a) * 0.4, 0.0), (bx, by, 1.05), 0.03, 0.025, M("bark")))
    o.append(ball((bx, by, 0.42), 0.3, M("iron"), scale=(1, 1, 0.85), subdiv=3))
    o.append(cyl((bx, by, 0.62), 0.24, 0.03, tex_mat("soup", "#5a6a2a", "#2e3a14", rough=0.3, scale=12, var=0.6, bump=0.2), verts=16))
    for k in range(7):
        a = k * math.tau / 7
        o.append(ball((bx + math.cos(a) * 0.42, by + math.sin(a) * 0.36, 0.06), 0.09, M("stone"), subdiv=1, displace=0.03, seed=k))
    return o


def log_(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [cyl((bx, by, 0.2), 0.2, 1.5, M("bark"), rot=(0, math.pi / 2, 0.15), verts=14)]
    for sx in (-1, 1):
        o.append(cyl((bx + sx * 0.75, by + sx * 0.11, 0.2), 0.18, 0.02, tex_mat("endgrain", "#c8a070", "#7a5a34", scale=30, bump=0.3),
                     rot=(0, math.pi / 2, 0.15), verts=14))
    o += mushrooms(tx + 0.25, ty + 0.15, few=True)
    return o


def mushrooms(tx, ty, few=False):
    bx, by, _ = W_(tx, ty)
    cap = tex_mat("mushcap", "#b8562e", "#6e2e16", rough=0.5, scale=8, var=0.4, bump=0.2)
    stem = tex_mat("mushstem", "#efe4cc", "#c8b896", rough=0.7, var=0.2, bump=0.1)
    o = []
    rnd = random.Random(int(tx * 13 + ty))
    for k in range(2 if few else 5):
        x, y, h = bx + rnd.uniform(-0.25, 0.25), by + rnd.uniform(-0.15, 0.15), rnd.uniform(0.08, 0.18)
        o.append(cyl((x, y, h / 2), 0.025, h, stem, verts=8))
        o.append(ball((x, y, h), rnd.uniform(0.05, 0.09), cap, scale=(1, 1, 0.55), subdiv=2))
    return o


def _rigid(objs, loc, rot):
    """Moves and turns a group of parts built around the origin as one rigid piece."""
    bpy.ops.object.empty_add(location=(0, 0, 0))
    root = bpy.context.object
    for o in objs:
        o.parent = root
    root.location = loc
    root.rotation_euler = rot
    bpy.context.view_layer.update()
    for o in objs:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    bpy.data.objects.remove(root, do_unlink=True)
    return objs


def spoked_wheel(r=0.5, spokes=10, axis='Y'):
    """A cart wheel at the origin: felloe, iron tyre, hub and spokes, turning about the Y axis."""
    o = []
    rot = (math.pi / 2, 0, 0)
    bpy.ops.mesh.primitive_torus_add(location=(0, 0, 0), major_radius=r - 0.03, minor_radius=0.045, rotation=rot,
                                     major_segments=40, minor_segments=8)
    o.append(assign(bpy.context.object, M("oak")))
    bpy.ops.mesh.primitive_torus_add(location=(0, 0, 0), major_radius=r, minor_radius=0.022, rotation=rot,
                                     major_segments=40, minor_segments=6)
    o.append(assign(bpy.context.object, M("iron")))
    o.append(cyl((0, 0, 0), 0.09, 0.2, M("oak"), rot=rot, verts=14))
    o.append(cyl((0, 0, 0), 0.1, 0.06, M("iron"), rot=rot, verts=14))
    for k in range(spokes):
        a = k * math.tau / spokes
        o.append(limb((math.cos(a) * 0.08, 0, math.sin(a) * 0.08), (math.cos(a) * (r - 0.05), 0, math.sin(a) * (r - 0.05)),
                      0.022, 0.018, M("oak"), verts=6))
    return o


def letters(cx, cy, n, spread, seed=0, z=0.012):
    """Letters scattered on the ground: folded paper, some with red wax seals, at odd angles."""
    rng = random.Random(seed)
    paper = tex_mat("paper", "#efe6d2", "#c8b896", rough=0.9, scale=20, var=0.3, bump=0.1)
    wax = tex_mat("wax", "#9a1e1a", "#5a0e0c", rough=0.35, var=0.3, bump=0.1)
    o = []
    for k in range(n):
        x, y = cx + rng.gauss(0, spread[0]), cy + rng.gauss(0, spread[1])
        a = rng.uniform(0, math.pi)
        tilt = (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), a)
        w, h = rng.uniform(0.16, 0.24), rng.uniform(0.11, 0.15)
        o.append(box((x, y, z + k * 0.0015), (w, h, 0.006), paper, rot=tilt))
        if rng.random() < 0.5:
            o.append(cyl((x, y, z + 0.006 + k * 0.0015), 0.025, 0.008, wax, verts=10))
    return o


def dead_horse(ox, oy):
    """The courier's grey horse, down in the road on its side with its back to us, legs folded away,
    head flat in the dirt, still in harness, a crossbow bolt in its neck."""
    # Kit's dapple grey (the courier's horse in the story), shot first so the wagon couldn't run
    coat = tex_mat("dapple", "#8a857c", "#3e3a36", rough=0.6, scale=11, var=0.85, bump=0.35, bump_scale=80)
    mane = tex_mat("mane", "#3a3634", "#1a1816", rough=0.75, scale=60, grain='X', bump=0.8, bump_scale=120)
    hoof = tex_mat("hoof", "#2a2420", rough=0.5, var=0.2, bump=0.1)
    leather = tex_mat("harness", "#3a2414", "#1e120a", rough=0.6, scale=20, var=0.3, bump=0.3)
    o = []
    z = 0.3
    o.append(ball((ox, oy, z), 0.36, coat, scale=(2.05, 1.0, 0.85), subdiv=3, displace=0.02, seed=5))   # barrel
    o.append(ball((ox - 0.62, oy + 0.02, z + 0.02), 0.32, coat, scale=(1.05, 1.0, 0.9), subdiv=3, displace=0.02, seed=6))   # haunch
    o.append(ball((ox + 0.55, oy, z + 0.02), 0.3, coat, scale=(1.0, 1.0, 0.95), subdiv=3, displace=0.02, seed=7))   # shoulder
    # neck stretched out along the road, head flat in the dirt
    o.append(limb((ox + 0.7, oy - 0.02, z + 0.05), (ox + 1.25, oy - 0.2, 0.16), 0.19, 0.12, coat, verts=14))
    o.append(ball((ox + 1.5, oy - 0.28, 0.12), 0.13, coat, scale=(2.1, 0.95, 0.85), subdiv=3, displace=0.01, seed=8))
    o.append(ball((ox + 1.76, oy - 0.33, 0.1), 0.08, tex_mat("muzzle", "#3a3430", rough=0.5, var=0.2), scale=(1.0, 1.0, 0.8), subdiv=2))
    o.append(limb((ox + 0.92, oy - 0.25, 0.22), (ox + 1.0, oy - 0.45, 0.45), 0.012, 0.01, M("oak"), verts=5))   # the bolt
    o.append(ball((ox + 1.005, oy - 0.46, 0.46), 0.022, tex_mat("fletch", "#3a3430", rough=0.8), scale=(0.4, 1.0, 1.6), subdiv=1))
    for k in range(8):   # mane fallen over the near side of the neck
        t = k / 7
        o.append(ball((ox + 0.6 + t * 0.7, oy - 0.12 - t * 0.12, z + 0.08 - t * 0.12), 0.07, mane, scale=(1.5, 0.9, 0.45), subdiv=2))
    for k in range(6):   # tail spread on the road
        o.append(limb((ox - 0.95, oy, z - 0.05), (ox - 1.45 - k * 0.03, oy + 0.15 - k * 0.09, 0.02), 0.05, 0.02, mane, verts=6))
    # legs folded away from us (north), the way a horse lies when it goes down
    for i, (lx, reach, bend) in enumerate(((-0.75, 0.75, 0.25), (-0.5, 0.6, -0.2), (0.5, 0.7, 0.3), (0.7, 0.55, -0.1))):
        top = (ox + lx, oy + 0.2, z - 0.05)
        knee = (ox + lx + bend * 0.5, oy + 0.2 + reach * 0.55, 0.12)
        foot = (ox + lx + bend, oy + 0.2 + reach, 0.07)
        o.append(limb(top, knee, 0.09, 0.06, coat))
        o.append(limb(knee, foot, 0.05, 0.045, coat))
        o.append(cyl(foot, 0.055, 0.08, hoof, rot=(math.pi / 2, 0, 0.3), verts=10))
    # collar, saddle pad and traces back to the wagon
    bpy.ops.mesh.primitive_torus_add(location=(ox + 0.78, oy - 0.03, z + 0.02), major_radius=0.25, minor_radius=0.055,
                                     rotation=(0, math.pi / 2 - 0.4, 0))
    o.append(assign(bpy.context.object, leather))
    o.append(limb((ox + 0.7, oy - 0.3, 0.22), (ox - 1.0, oy - 0.42, 0.1), 0.02, 0.02, leather, verts=6))
    o.append(limb((ox + 1.55, oy - 0.38, 0.14), (ox + 0.85, oy - 0.3, 0.24), 0.012, 0.012, leather, verts=6))   # rein
    return o


def cart_wrecked(tx, ty):
    """The royal post wagon, tipped onto its side across the road with its load spilled toward us:
    blue-painted planking, spoked iron-shod wheels in the air, a torn canvas tilt, the lockbox broken
    open, mail sacks and letters everywhere, and the courier's horse dead in its traces."""
    bx, by, _ = W_(tx, ty)
    blue = tex_mat("royal_blue", "#2f4a7a", "#1a2a48", rough=0.6, scale=10, var=0.4, bump=0.3, grain='X')
    plank = M("wood")
    canvas = tex_mat("canvas", "#a89a7c", "#5e5240", rough=0.95, scale=10, var=0.6, bump=0.6, bump_scale=70)
    o = []
    # the wagon, built upright around the origin: long axis X, 2.3 long, 1.2 wide
    w = []
    for k in range(5):   # bed planks with gaps
        w.append(bevel(box((0, -0.48 + k * 0.24, 0.62), (2.3, 0.22, 0.06), plank), 0.01))
    for sy in (-1, 1):   # sides: painted boards on stakes
        for zz in (0.78, 0.98):
            w.append(bevel(box((0, sy * 0.6, zz), (2.3, 0.05, 0.19), blue), 0.01))
        for sx in (-1.1, -0.55, 0.0, 0.55, 1.1):
            w.append(box((sx, sy * 0.63, 0.82), (0.07, 0.06, 0.48), M("oak")))
        w.append(box((0, sy * 0.64, 0.89), (2.32, 0.03, 0.04), M("brass")))   # gilt trim
    for sx in (-1, 1):
        w.append(bevel(box((sx * 1.15, 0, 0.88), (0.05, 1.2, 0.44), blue), 0.01))
    w.append(cyl((0.05, -0.645, 0.88), 0.16, 0.02, M("brass"), rot=(math.pi / 2, 0, 0), verts=24))   # the crown roundel
    w.append(cyl((0.05, -0.66, 0.88), 0.1, 0.012, M("red"), rot=(math.pi / 2, 0, 0), verts=20))
    for sy in (-1, 1):   # axles and wheels
        for sx in (-0.7, 0.75):
            if sx > 0 and sy < 0:
                continue   # this one came off
            for p in spoked_wheel(0.5):
                p.location = (p.location[0] + sx, p.location[1] + sy * 0.72, p.location[2] + 0.5)
                w.append(p)
    for sx in (-0.7, 0.75):
        w.append(cyl((sx, 0, 0.5), 0.05, 1.5, M("iron"), rot=(math.pi / 2, 0, 0), verts=8))
    # tip it over onto its north side, open bed toward us, and sink it into the mud a little
    _rigid(w, (bx, by + 0.15, 0.62), (math.radians(88), math.radians(4), math.radians(-6)))
    o += w
    # the wheel that came off, flat in the road, and the snapped shaft
    wheel = spoked_wheel(0.5)
    o += _rigid(wheel, (bx + 1.2, by - 1.05, 0.06), (math.pi / 2, 0, 0.4))
    o.append(limb((bx + 1.0, by - 0.15, 0.25), (bx + 2.1, by - 0.35, 0.08), 0.05, 0.045, M("oak")))
    o.append(limb((bx + 1.0, by + 0.25, 0.3), (bx + 1.75, by + 0.35, 0.2), 0.05, 0.045, M("oak")))
    # the canvas tilt, torn off and trampled into the road
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=24, y_subdivisions=16, size=1, location=(bx + 0.9, by - 1.15, 0.04))
    sheet = bpy.context.object
    sheet.scale = (1.5, 0.9, 1)
    sheet.rotation_euler = (0, 0, 0.25)
    t = bpy.data.textures.new("tilt", 'CLOUDS'); t.noise_scale = 0.18
    d = sheet.modifiers.new("rumple", 'DISPLACE'); d.texture = t; d.strength = 0.09
    sol = sheet.modifiers.new("thin", 'SOLIDIFY'); sol.thickness = 0.012
    o.append(smooth(assign(sheet, canvas)))
    # the lockbox, broken open, lid off
    lb = M("oak")
    o.append(bevel(box((bx - 1.05, by - 0.95, 0.16), (0.5, 0.36, 0.3), lb), 0.015))
    for sx in (-0.2, 0.2):
        o.append(box((bx - 1.05 + sx, by - 0.95, 0.16), (0.04, 0.38, 0.32), M("iron")))
    o.append(bevel(box((bx - 1.55, by - 1.25, 0.03), (0.5, 0.36, 0.05), lb, rot=(0.1, 0.05, 0.5)), 0.015))
    # spilled mail sacks and a pile of letters toward us
    sackm = tex_mat("mailsack", "#b8a27a", "#6e5a3a", rough=0.95, scale=12, var=0.5, bump=0.6, bump_scale=60)
    for k, (dx, dy, r) in enumerate(((-0.75, -0.7, 0.24), (-0.2, -1.35, 0.22), (0.9, -1.4, 0.2))):
        sk = ball((bx + dx, by + dy, r * 0.6), r, sackm, scale=(1.35, 0.95, 0.75), subdiv=3, displace=0.06, seed=40 + k)
        o.append(sk)
    o += letters(bx - 0.1, by - 1.1, 22, (0.8, 0.35), seed=3)
    o += letters(bx - 1.9, by - 0.6, 6, (0.4, 0.3), seed=8)
    o.append(ball((bx + 2.6, by - 1.2, 0.05), 0.08, tex_mat("bread", "#c08a48", "#7a4a20", rough=0.7, var=0.4),
                  scale=(1.6, 1.0, 0.8), subdiv=2))
    # the courier's horse, down in its traces east of the wagon
    o += dead_horse(bx + 3.0, by - 0.45)
    return o


def sacks(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = []
    for k, (dx, dy, r) in enumerate(((-0.25, 0, 0.3), (0.25, 0.05, 0.27), (0.0, -0.3, 0.24))):
        o.append(ball((bx + dx, by + dy, r * 0.8), r, M("cloth"), scale=(1, 0.9, 1.1), subdiv=3, displace=0.04, seed=k))
        o.append(cyl((bx + dx, by + dy, r * 1.7), r * 0.35, 0.12, M("cloth"), verts=10))
    return o


def torch(tx, ty):
    bx, by, _ = W_(tx, ty)
    return [limb((bx, by, 0.0), (bx, by, 1.1), 0.04, 0.035, M("bark")),
            cyl((bx, by, 1.12), 0.07, 0.12, M("rope"), verts=10),
            ball((bx, by, 1.25), 0.08, M("flame"), scale=(1, 1, 1.8), subdiv=2)]


def campfire(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = []
    for k in range(8):
        a = k * math.tau / 8
        o.append(ball((bx + math.cos(a) * 0.4, by + math.sin(a) * 0.34, 0.06), 0.1, M("stone"), subdiv=1, displace=0.03, seed=k))
    for k in range(4):
        a = k * math.tau / 4 + 0.4
        o.append(limb((bx + math.cos(a) * 0.3, by + math.sin(a) * 0.25, 0.05), (bx, by, 0.3), 0.04, 0.03, M("bark")))
    o.append(ball((bx, by, 0.2), 0.14, M("flame"), scale=(1, 1, 1.6), subdiv=2))
    return o


def bones(tx, ty):
    bx, by, _ = W_(tx, ty)
    bone = tex_mat("bone", "#e8dfc8", "#b0a283", rough=0.6, var=0.3, bump=0.2)
    o = [ball((bx, by, 0.1), 0.12, bone, scale=(1, 1.1, 0.9), subdiv=2)]
    for k in range(3):
        a = k * 1.3
        o.append(limb((bx + 0.2 + math.cos(a) * 0.1, by + math.sin(a) * 0.2, 0.03),
                      (bx + 0.2 + math.cos(a) * 0.45, by + math.sin(a) * 0.3, 0.03), 0.025, 0.025, bone))
    return o


def crystal(tx, ty):
    bx, by, _ = W_(tx, ty)
    cm = _emit("crystal", "#8fc7e8", 1.2)
    o = []
    for k, (dx, h, lean) in enumerate(((0, 0.6, 0), (0.15, 0.4, 0.4), (-0.14, 0.35, -0.45))):
        c = cyl((bx + dx, by, h / 2), 0.08, h, cm, r2=0.0, verts=6)
        c.rotation_euler = (0, lean, 0)
        o.append(c)
    return o



# ---------------------------------------------------------------- Mossbury landmarks
def tavern_sign(tx, ty):
    """The Tipsy Turnip's sign: a leaning post with an iron arm, a weathered board hanging crooked on
    two chains, and a fat carved turnip nailed on the front (purple shoulders, cream root, leafy top)."""
    bx, by, _ = W_(tx, ty)
    lean = math.radians(4)
    o = [bevel(box((bx, by, 1.2), (0.16, 0.16, 2.4), M("oak"), rot=(0, lean, 0)), 0.02)]
    ax = bx + 0.09
    o.append(box((ax - 0.42, by, 2.28), (0.9, 0.06, 0.06), M("iron")))       # the arm, out toward the lane
    o.append(limb((bx - 0.05, by, 1.85), (ax - 0.45, by, 2.27), 0.025, 0.02, M("iron")))   # brace
    cx, top = ax - 0.6, 2.24
    tilt = math.radians(-7)          # hangs crooked: one chain has stretched
    for dx, drop in ((-0.26, 0.2), (0.26, 0.12)):
        o.append(limb((cx + dx, by, top), (cx + dx, by, top - drop), 0.012, 0.012, M("iron")))
    bz = top - 0.16 - 0.3
    board = tex_mat("signboard", "#7a5634", "#3e2812", scale=16, grain='X', bump=0.8)
    o.append(bevel(box((cx, by, bz), (0.62, 0.06, 0.52), board, rot=(0, tilt, 0)), 0.03))
    o.append(box((cx, by - 0.035, bz), (0.66, 0.02, 0.56), M("beam"), rot=(0, tilt, 0)))   # dark rim
    o.append(box((cx, by - 0.04, bz), (0.58, 0.022, 0.48), board, rot=(0, tilt, 0)))
    tz = bz - 0.03
    tm = tex_mat("turnip_top", "#8a4a7a", "#5a2a50", rough=0.5, scale=5, var=0.4, bump=0.2)
    tr = tex_mat("turnip_root", "#e8dcc0", "#b8a080", rough=0.55, scale=5, var=0.3, bump=0.2)
    o.append(ball((cx + 0.01, by - 0.08, tz + 0.04), 0.15, tm, scale=(1, 0.45, 0.8), subdiv=3))
    o.append(ball((cx + 0.0, by - 0.08, tz - 0.06), 0.13, tr, scale=(1, 0.45, 0.75), subdiv=3))
    o.append(limb((cx - 0.01, by - 0.08, tz - 0.12), (cx - 0.04, by - 0.08, tz - 0.24), 0.04, 0.008, tr))
    leaf = tex_mat("turnip_leaf", "#5a7a2e", "#33501a", rough=0.6, scale=6, var=0.4, bump=0.2)
    for a in (-0.5, -0.1, 0.35):
        o.append(limb((cx, by - 0.08, tz + 0.12), (cx + math.sin(a) * 0.17, by - 0.09, tz + 0.12 + math.cos(a) * 0.16), 0.035, 0.012, leaf))
    return o


def charcoal(tx, ty, w=1.0):
    """A smith's charcoal heap: a slumped mound of black, faceted lumps with a sooty skirt, a filthy
    split sack leaning on it, and a shovel stuck in the top."""
    bx, by, _ = W_(tx, ty)
    rng = random.Random(int(tx * 13 + ty))
    coal = tex_mat("charcoal", "#2e2a26", "#0c0b0a", rough=0.45, scale=40, var=0.7, bump=1.4, bump_scale=80)
    dust = tex_mat("coal_dust", "#3a3632", "#1a1816", rough=0.95, scale=12, var=0.5, bump=0.3)
    cx = bx + (w - 1) * 0.5
    o = [ball((cx, by + 0.05, 0.0), 0.5, dust, scale=(1.1 * w, 0.85, 0.12), subdiv=3, displace=0.06, seed=3)]
    o.append(ball((cx, by, 0.05), 0.5, coal, scale=(0.95 * w, 0.72, 0.62), subdiv=3, displace=0.12, seed=5))
    for i in range(int(55 * w)):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0, 1) ** 0.7
        x = cx + math.cos(a) * r * 0.46 * w
        y = by + math.sin(a) * r * 0.36
        z = 0.05 + 0.3 * math.sqrt(max(0.0, 1 - r * r))
        o.append(crag((x, y, z), rng.uniform(0.06, 0.12), coal, scale=(1.2, 1, 0.8), seed=i, facets=0.45,
                      rot=(rng.uniform(0, 3), rng.uniform(0, 3), rng.uniform(0, 3))))
    sack = tex_mat("coal_sack", "#6e604a", "#2e261c", rough=0.95, scale=8, var=0.6, bump=0.4, bump_scale=60)
    o.append(ball((cx + 0.5 * w, by + 0.12, 0.24), 0.24, sack, scale=(0.8, 0.9, 1.1), subdiv=3, displace=0.05, seed=9))
    o.append(limb((cx - 0.1, by, 0.3), (cx - 0.28, by + 0.08, 1.05), 0.025, 0.022, M("oak")))
    o.append(box((cx - 0.06, by - 0.01, 0.26), (0.22, 0.03, 0.26), M("iron"), rot=(0, math.radians(12), 0)))
    return o


def ironwork(tx, ty):
    """Scattered smith's work: hoops and bars leaning on a stump, horseshoes in the dirt, a quench tub."""
    bx, by, _ = W_(tx, ty)
    rng = random.Random(int(tx * 7 + ty * 3))
    rust = tex_mat("rust_iron", "#5a3e2e", "#2a1e18", rough=0.7, scale=10, var=0.7, bump=0.4)
    o = [cyl((bx - 0.2, by, 0.2), 0.26, 0.4, M("bark"), verts=12)]
    for k in range(3):
        bpy.ops.mesh.primitive_torus_add(location=(bx + 0.18 + k * 0.05, by + 0.12, 0.34), major_radius=0.32 - k * 0.04,
                                         minor_radius=0.02, rotation=(math.radians(80), math.radians(-14 + k * 8), 0))
        o.append(assign(bpy.context.object, rust if k % 2 else M("iron")))
    for k in range(3):
        o.append(limb((bx - 0.4 + k * 0.08, by - 0.05, 0.02), (bx - 0.32 + k * 0.1, by + 0.1, 0.7 - k * 0.07), 0.018, 0.016, M("iron")))
    for k in range(3):
        a = rng.uniform(0, math.tau)
        bpy.ops.mesh.primitive_torus_add(location=(bx + rng.uniform(-0.4, 0.4), by - 0.3 + rng.uniform(-0.1, 0.1), 0.015),
                                         major_radius=0.08, minor_radius=0.016, rotation=(0, 0, a))
        o.append(assign(bpy.context.object, rust))
    tub = lathe((bx + 0.55, by - 0.15, 0), [(0.22, 0), (0.25, 0.3), (0.26, 0.36)], M("staves"))
    o.append(tub)
    o.append(cyl((bx + 0.55, by - 0.15, 0.31), 0.23, 0.01, M("glass"), verts=20))
    return o


def forge(tx, ty):
    """Brannoc's open-air forge: a squat fieldstone hearth with a bed of glowing coals, a leather
    bellows on a frame beside it, and soot blackening the stones. The game adds the smoke and glow."""
    bx, by, _ = W_(tx, ty)
    rng = random.Random(int(tx * 11 + ty))
    soot = tex_mat("soot_stone", "#5a544c", "#1e1b18", scale=5, var=0.8, bump=1.2, bump_scale=6)
    o = []
    for k in range(4):          # rough stones stacked in courses, blackened toward the top
        for j in range(3):
            o.append(crag((bx - 0.32 + j * 0.32 + rng.uniform(-0.03, 0.03), by - 0.3, 0.12 + k * 0.2), 0.17,
                          soot if k >= 2 else M("stone"), scale=(1.1, 0.8, 0.7), seed=k * 3 + j, facets=0.4))
    o.append(box((bx, by + 0.05, 0.4), (0.9, 0.7, 0.8), soot))
    o.append(bevel(box((bx, by, 0.83), (1.0, 0.85, 0.1), soot), 0.03))
    o.append(box((bx, by, 0.87), (0.62, 0.5, 0.04), tex_mat("coal_bed", "#1a1614", "#0a0808", rough=0.6, scale=40, var=0.6, bump=1.0)))
    for i in range(22):
        hot = _emit("embers%d" % (i % 3), ["#a82a08", "#c84410", "#e86a20"][i % 3], 0.5 + i % 3 * 0.35)
        o.append(ball((bx + rng.uniform(-0.25, 0.25), by + rng.uniform(-0.18, 0.18), 0.89), rng.uniform(0.025, 0.05), hot, subdiv=1))
    leather = tex_mat("bellows", "#6a4a30", "#3a2618", rough=0.8, scale=10, var=0.5, bump=0.5)
    o.append(box((bx + 0.72, by + 0.05, 0.55), (0.06, 0.06, 1.1), M("oak")))
    o.append(ball((bx + 0.72, by + 0.05, 0.9), 0.22, leather, scale=(1.0, 1.4, 0.45), subdiv=3))
    o.append(limb((bx + 0.72, by - 0.25, 0.9), (bx + 0.5, by - 0.05, 0.86), 0.03, 0.02, M("iron")))
    o.append(limb((bx + 0.72, by + 0.3, 0.95), (bx + 0.72, by + 0.6, 1.25), 0.025, 0.02, M("oak")))
    return o


DECOR = {
    "well": well, "barrel": barrel, "crate": crate, "lantern": lantern_post, "cart": cart, "stall": stall,
    "bench": bench, "table": table, "anvil": anvil, "hay": hay, "pumpkins": pumpkins, "scarecrow": scarecrow,
    "laundry": laundry, "banner": banner, "mailbox": post_box, "stump": stump,
    "crate_stack": lambda x, y: crate(x, y, 0, 0.62, 0.1) + crate(x + 0.1, y, 0.62, 0.52, -0.2),
    "bush_small": lambda x, y: bush("bush%d_%d" % (x * 10, y * 10), x, y, 0.75, seed=int(x * 3 + y)),
    "flower_pot": lambda x, y: flower_pot(x, y, seed=int(x * 7 + y)),
    "flower_box": lambda x, y: flower_box(x, y, seed=int(x * 7 + y)),
    "sunflower": lambda x, y: sunflower(x, y, seed=int(x * 7 + y)),
    "sign": signpost,
    "cauldron": cauldron, "log": log_, "mushrooms": mushrooms, "rock": lambda x, y: rock(x, y, 0.4, seed=int(x * 5 + y)),
    "cart_wrecked": cart_wrecked, "sacks": sacks, "mail_sacks": sacks, "torch": torch, "campfire": campfire,
    "bones": bones, "crystal": crystal,
}

# The one list of pieces that are painted into the ground picture (things you walk on or past, and
# things flat on the back wall) instead of being cut out as sprites. map3d.py uses it, and palette.py
# copies it into toolkit/palette/palette.json ("flat"), where the Toolkit reads it.
FLAT = {"stairs", "stairs_down", "trapdoor", "hatch", "bottles", "fountain", "guest_door", "wall_candle", "woven_runner"}
# Pieces the Toolkit places as walk-through ("walk"): rugs, a stairwell, a candle on the wall.
WALK = {"stairs_down", "woven_runner", "wall_candle"}
# Pieces that cut a hole in an interior's floor where they stand.
HOLES = {"stairs_down"}


# ---------------------------------------------------------------- by the water
def waterwheel(tx, ty):
    """An old undershot mill wheel standing in the stream, its axle running back into the mill wall:
    two rims, spokes and paddles, dark and slick where the water reaches."""
    cx, cy, _ = W_(tx, ty - 0.2)
    r = 0.95
    zc = r - 0.22                      # the bottom paddles dip into the water
    wood, oak, iron = M("wood"), M("oak"), M("iron")
    objs = []
    for side in (-0.22, 0.22):
        rim = cyl((cx, cy + side, zc), r, 0.07, oak, rot=(math.pi / 2, 0, 0), verts=40)
        hole = cyl((cx, cy + side, zc), r - 0.1, 0.2, oak, rot=(math.pi / 2, 0, 0), verts=40)
        bm = rim.modifiers.new("ring", 'BOOLEAN'); bm.object = hole; bm.operation = 'DIFFERENCE'
        hole.hide_render = True; hole.hide_viewport = True
        objs.append(rim)
        for k in range(8):
            a = k * math.tau / 8 + 0.2
            objs.append(box((cx + math.cos(a) * r * 0.48, cy + side, zc + math.sin(a) * r * 0.48), (r * 0.95, 0.06, 0.07), wood,
                            rot=(0, -a, 0)))
    for k in range(16):
        a = k * math.tau / 16
        objs.append(box((cx + math.cos(a) * (r - 0.05), cy, zc + math.sin(a) * (r - 0.05)), (0.05, 0.52, 0.24), wood, rot=(0, -a, 0)))
    objs.append(cyl((cx, cy - 0.1, zc), 0.08, 1.3, iron, rot=(math.pi / 2, 0, 0), verts=10))
    objs.append(box((cx, cy + 0.6, zc * 0.5), (0.3, 0.25, zc + 0.15), M("fieldstone")))   # the pier the axle rests on
    return objs


def cave_mouth(tx, ty, w=1.2):
    """A low dark opening at the foot of a cliff face, ringed with fallen stone."""
    cx, cy, _ = W_(tx, ty - 0.55)
    rr = random.Random(int(tx * 13 + ty))
    m = tex_mat("cavehole", "#0c0a08", "#050403", rough=1.0, var=0.2, bump=0)
    hole = ball((cx, cy - 0.02, 0.05), 0.55 * w, m, scale=(1.0, 0.2, 1.25), subdiv=3)
    objs = [hole]
    for k in range(7):
        a = math.pi * (k / 6)
        objs.extend(rock(tx + math.cos(a) * 0.62 * w, ty - 0.45 + rr.uniform(-0.05, 0.1), rr.uniform(0.12, 0.2), seed=k + int(tx)))
    return objs


DECOR.update({"waterwheel": waterwheel, "cave_mouth": cave_mouth})
DECOR.update({"tavern_sign": tavern_sign, "charcoal": charcoal, "ironwork": ironwork, "forge": forge})


# ---------------------------------------------------------------- cellars (outside)
def _rubble_run(o, p0, p1, z0, z1, rng, m, size=0.13):
    """A run of rough, mortared fieldstones from p0 to p1 (x, y), stacked from z0 up to z1."""
    L = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    n = max(2, int(L / (size * 1.7)))
    rows = max(1, int(round((z1 - z0) / (size * 1.4))))
    mortar = tex_mat("rubble_mortar", "#5a5248", "#2e2a24", rough=0.95, scale=14, var=0.6, bump=0.6)
    dx, dy = (p1[0] - p0[0]) / L, (p1[1] - p0[1]) / L
    o.append(box(((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2, (z0 + z1) / 2 - 0.02),
                 (abs(p1[0] - p0[0]) + size * 1.4, abs(p1[1] - p0[1]) + size * 1.4, z1 - z0 - 0.04), mortar))
    for r in range(rows):
        zz = z0 + (r + 0.5) * (z1 - z0) / rows
        off = 0.5 * (r % 2)
        for i in range(n):
            t = (i + off + rng.uniform(-0.15, 0.15)) / n
            if t > 1.0:
                continue
            o.append(crag((p0[0] + dx * L * t, p0[1] + dy * L * t, zz), size * rng.uniform(0.85, 1.15), m,
                          scale=(1.25, 1.0, 0.72), seed=int(rng.random() * 900), facets=0.35,
                          rot=(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0, 3))))


def cellar_doors(tx, ty, w=2, h=2):
    """A cellar way beside a house: two plank doors laid on a slope between low rubble-stone cheeks,
    the west leaf thrown back open onto the dirt, the east one shut and gnawed through at the foot.
    Worn steps drop north into the dark. (The ground picture has no hole, so the cellar way sits in a
    low stone collar and the depth is painted with dark, falling steps.)"""
    x0, y0, _ = W_(tx - 0.5, ty - 0.75)          # north-west corner of the footprint
    cx, depth = x0 + w / 2, h * K * 0.78
    yn, ys = y0 - 0.12, y0 - 0.12 - depth        # north (high) and south (low) ends of the slope
    zn, zs = 0.5, 0.24
    ang = math.atan2(zn - zs, depth)
    inner = w - 0.62                             # the opening between the cheeks
    rng = random.Random(int(tx * 11 + ty))
    stone = tex_mat("cellar_rubble", "#8a8072", "#4e463c", rough=0.9, scale=9, var=0.8, bump=1.3, bump_scale=30)
    hole = tex_mat("cellar_dark", "#090706", "#030202", rough=1.0, var=0.1, bump=0)
    o = []
    # the cheeks, the back and the south lip: rough fieldstone in dark mortar, an oak sill on each cheek
    for sx in (-1, 1):
        xc = cx + sx * (w / 2 - 0.16)
        _rubble_run(o, (xc, ys), (xc, yn), 0.0, (zn + zs) / 2 + 0.02, rng, stone)
        o.append(box((xc, (yn + ys) / 2, (zn + zs) / 2 + 0.07), (0.22, depth / math.cos(ang) + 0.06, 0.07), M("beam"), rot=(-ang, 0, 0)))
    _rubble_run(o, (x0 + 0.1, yn + 0.06), (x0 + w - 0.1, yn + 0.06), 0.0, zn + 0.04, rng, stone)
    _rubble_run(o, (x0 + 0.1, ys - 0.06), (x0 + w - 0.1, ys - 0.06), 0.0, zs - 0.04, rng, stone, size=0.11)
    # the dark well, and steps falling away north, darker as they go down
    o.append(box((cx, (yn + ys) / 2, 0.01), (inner + 0.04, depth, 0.02), hole))
    for i in range(3):
        sy = ys + 0.1 + (i + 0.5) * depth / 5.2
        top = zs - 0.05 - i * 0.075
        c = ("#6e665a", "#4a443c", "#2e2a24")[i]
        st = tex_mat("cellar_step%d" % i, c, "#1a1612", rough=0.9, scale=7, var=0.6, bump=0.9)
        o.append(bevel(box((cx - 0.01, sy, top / 2), (inner - 0.02, depth / 5.2, top), st), 0.025))
    # the shut east leaf: three boards on the slope, two iron straps, a ring, and a rat hole at the foot
    lw = inner / 2
    ex = cx + lw / 2
    my, mz = (yn + ys) / 2, (zn + zs) / 2 + 0.05
    for k in range(3):
        bx_ = ex - lw / 2 + (k + 0.5) * lw / 3
        o.append(bevel(box((bx_, my, mz + rng.uniform(-0.008, 0.008)), (lw / 3 - 0.025, depth / math.cos(ang), 0.05), M("door"),
                           rot=(-ang, 0, rng.uniform(-0.012, 0.012))), 0.012))
    for f in (0.2, 0.8):
        yy = ys + f * depth
        zz = zs + f * (zn - zs) + 0.08
        o.append(box((ex, yy, zz), (lw - 0.03, 0.06, 0.015), M("iron"), rot=(-ang, 0, 0)))
    bpy.ops.mesh.primitive_torus_add(location=(ex - lw / 2 + 0.1, my, mz + 0.04), major_radius=0.06, minor_radius=0.012,
                                     rotation=(-ang, 0, 0))
    o.append(assign(bpy.context.object, M("iron")))
    o.append(ball((ex + 0.06, ys + 0.06, zs + 0.03), 0.08, hole, scale=(1.3, 0.6, 0.6), subdiv=2))   # gnawed through
    # the west leaf, thrown back over its hinge onto the dirt, underside up with its battens
    wx = cx - w / 2 - lw / 2 + 0.02
    for k in range(3):
        bx_ = wx - lw / 2 + (k + 0.5) * lw / 3
        o.append(bevel(box((bx_, my - 0.02, 0.05), (lw / 3 - 0.025, depth * 0.96, 0.045), M("door"),
                           rot=(0, rng.uniform(-0.03, 0.03), 0.03)), 0.012))
    for f in (0.18, 0.82):
        o.append(box((wx, ys + f * depth, 0.09), (lw - 0.02, 0.12, 0.035), M("oak"), rot=(0, 0, 0.03)))
    o.append(box((wx, my, 0.09), (0.07, depth * 0.68, 0.03), M("oak"), rot=(0, 0, 0.42)))   # brace batten
    # scuffed mud, droppings and gnawed straw spilling out over the lip
    dirt = tex_mat("cellar_scuff", "#4e4030", "#2a2016", rough=0.95, scale=10, var=0.6, bump=0.4)
    o.append(ball((cx + 0.1, ys - 0.25, 0.0), 0.5, dirt, scale=(1.5 * w / 2, 0.55, 0.05), subdiv=3, displace=0.03, seed=7))
    straw = tex_mat("cellar_straw", "#b89650", "#6a4e20", scale=60, grain='X', bump=0.8)
    for i in range(16):
        o.append(box((cx + rng.uniform(-0.7, 0.7), ys - rng.uniform(0.1, 0.5), 0.025), (rng.uniform(0.1, 0.24), 0.012, 0.008), straw,
                     rot=(0, 0, rng.uniform(0, math.pi))))
    for i in range(10):
        o.append(ball((cx + rng.uniform(-0.5, 0.7), ys - rng.uniform(0.12, 0.45), 0.015), 0.014, M("iron"), scale=(1.7, 1, 0.8), subdiv=1))
    return o


DECOR.update({"cellar_doors": cellar_doors})
FLAT.add("cellar_doors")   # you walk onto it: part of the ground picture
WALK.add("cellar_doors")
