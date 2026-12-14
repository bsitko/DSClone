"""Castles and town squares for map3d.py: curtain walls, round towers, gatehouses with a drawbridge,
paved squares, fountains, benches and small shop fronts, all in the weathered realistic look.

Tiles (painted in the Toolkit like fences and water):
    C  castle wall: a thick curtain wall with a walkway and battlements. Paint it in any shape; the
       battlements face outward (away from the enclosed courtyard), arrow slits show on the outside.
    O  tower: paint a 2 x 2 block (or bigger) where walls meet or end; it becomes one round tower
       with a shingle roof.
    G  gate: paint 1 to 3 tiles in a wall that runs east-west. It becomes a gatehouse with an arched
       passage you can walk through and a raised portcullis. Bridge tiles (b) across a moat right in
       front of a gate become a drawbridge hanging on chains.
    :  paving: flagstones for town squares, courtyards and market places.
    m  shop window: paint it into a house's front wall (like a window) for an open shop counter with
       goods, a propped-up shutter or awning, and a hanging sign.

Placed pieces (decor, see kit.DECOR): fountain (3 x 3, its water moves in the game), bench_stone,
bench_back. The walls' height reads as about 3 tiles on screen, towers and gates higher, so a small
person stands small against them.
"""
import math, random
import bpy
from common import *
import common

WALL_H = 4.6       # curtain wall
TOWER_H = 6.3      # round tower, to the top of its battlements
GATE_H = 5.7       # gatehouse
MERLON_STEP = 0.82


def W_(tx, ty, z=0.0):
    return tile_to_world(tx, ty, z)


def bevel(o, w=0.03):
    o.modifiers.new("bev", 'BEVEL').width = w
    return o


# ---------------------------------------------------------------- materials
def _stone_nodes(m, c1, c2, mortar, bw, rh, cyl_r=None, irregular=0.08, top_flags=True):
    """Big weathered ashlar: courses of grey blocks with uneven tones, sunk mortar, pitted faces,
    then the shared grime (creases, splash, rain streaks, stains, moss on tops). Coordinates come from
    the world position, so the courses line up from one wall piece to the next; round towers wrap
    the courses around their axis instead (cyl_r: the tower's radius)."""
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.88
    def node(t, **kw):
        n = nt.nodes.new(t)
        for k, v in kw.items():
            n.inputs[k].default_value = v
        return n
    def link(a, b):
        nt.links.new(a, b)
    geo = node("ShaderNodeNewGeometry")
    if cyl_r is None:
        sep = node("ShaderNodeSeparateXYZ"); link(geo.outputs["Position"], sep.inputs[0])
        along = node("ShaderNodeMath"); along.operation = 'ADD'
        link(sep.outputs["X"], along.inputs[0]); link(sep.outputs["Y"], along.inputs[1])
        side = node("ShaderNodeCombineXYZ"); link(along.outputs[0], side.inputs[0]); link(sep.outputs["Z"], side.inputs[1])
        top = node("ShaderNodeCombineXYZ"); link(sep.outputs["X"], top.inputs[0]); link(sep.outputs["Y"], top.inputs[1])
        nsep = node("ShaderNodeSeparateXYZ"); link(geo.outputs["Normal"], nsep.inputs[0])
        nz = node("ShaderNodeMath"); nz.operation = 'ABSOLUTE'; link(nsep.outputs["Z"], nz.inputs[0])
        st = node("ShaderNodeMath"); st.operation = 'GREATER_THAN'; st.inputs[1].default_value = 0.7
        link(nz.outputs[0], st.inputs[0])
        vm = node("ShaderNodeMix"); vm.data_type = 'VECTOR'
        link(st.outputs[0], vm.inputs["Factor"]); link(side.outputs[0], vm.inputs[4]); link(top.outputs[0], vm.inputs[5])
        vec = vm.outputs[1]
    else:
        tc = node("ShaderNodeTexCoord")
        sep = node("ShaderNodeSeparateXYZ"); link(tc.outputs["Object"], sep.inputs[0])
        ang = node("ShaderNodeMath"); ang.operation = 'ARCTAN2'
        link(sep.outputs["Y"], ang.inputs[0]); link(sep.outputs["X"], ang.inputs[1])
        arc = node("ShaderNodeMath"); arc.operation = 'MULTIPLY'; arc.inputs[1].default_value = cyl_r
        link(ang.outputs[0], arc.inputs[0])
        side = node("ShaderNodeCombineXYZ"); link(arc.outputs[0], side.inputs[0]); link(sep.outputs["Z"], side.inputs[1])
        vec = side.outputs[0]
    if irregular:
        wn = node("ShaderNodeTexNoise", Scale=2.2); link(vec, wn.inputs["Vector"])
        sc = node("ShaderNodeVectorMath"); sc.operation = 'SCALE'; sc.inputs[3].default_value = irregular
        link(wn.outputs["Color"], sc.inputs[0])
        ad = node("ShaderNodeVectorMath"); ad.operation = 'ADD'
        link(vec, ad.inputs[0]); link(sc.outputs[0], ad.inputs[1])
        vec = ad.outputs[0]
    br = nt.nodes.new("ShaderNodeTexBrick")
    br.offset = 0.5
    br.inputs["Color1"].default_value = (*lin(c1), 1)
    br.inputs["Color2"].default_value = (*lin(c2), 1)
    br.inputs["Mortar"].default_value = (*lin(mortar), 1)
    br.inputs["Scale"].default_value = 1.9
    br.inputs["Brick Width"].default_value = bw
    br.inputs["Row Height"].default_value = rh
    br.inputs["Mortar Size"].default_value = 0.028
    br.inputs["Mortar Smooth"].default_value = 0.45
    br.inputs["Bias"].default_value = 0.0
    link(vec, br.inputs["Vector"])
    # each block its own tone: a per-block value from a coarse noise sampled at the block grid
    tone = node("ShaderNodeTexNoise", Scale=1.3, Detail=3.0); link(geo.outputs["Position"], tone.inputs["Vector"])
    tr = nt.nodes.new("ShaderNodeValToRGB")
    tr.color_ramp.elements[0].position = 0.3; tr.color_ramp.elements[1].position = 0.7
    tr.color_ramp.elements[0].color = (*lin("#5e5a50"), 1); tr.color_ramp.elements[1].color = (*lin("#d0c8b4"), 1)
    link(tone.outputs["Fac"], tr.inputs[0])
    mix = node("ShaderNodeMix"); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'
    mix.inputs["Factor"].default_value = 0.55
    link(br.outputs["Color"], mix.inputs[6]); link(tr.outputs[0], mix.inputs[7])
    base = mix.outputs[2]
    # pitting and grit over the stone face
    pit = node("ShaderNodeTexNoise", Scale=38.0, Detail=10.0, Roughness=0.75); link(geo.outputs["Position"], pit.inputs["Vector"])
    pr = node("ShaderNodeMapRange")
    pr.inputs["From Min"].default_value = 0.3; pr.inputs["From Max"].default_value = 0.7
    pr.inputs["To Min"].default_value = 0.8; pr.inputs["To Max"].default_value = 1.12
    link(pit.outputs["Fac"], pr.inputs["Value"])
    mul = node("ShaderNodeMix"); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs["Factor"].default_value = 1.0
    link(base, mul.inputs[6]); link(pr.outputs["Result"], mul.inputs[7])
    base = mul.outputs[2]
    if common.GRIME:
        base = common._grime(nt, base, 0.88)
    link(base, bsdf.inputs["Base Color"])
    # sunk joints and chipped, pillowed block faces
    h = node("ShaderNodeMath"); h.operation = 'MULTIPLY_ADD'
    link(pit.outputs["Fac"], h.inputs[0]); h.inputs[1].default_value = 0.25
    inv = node("ShaderNodeMath"); inv.operation = 'SUBTRACT'; inv.inputs[0].default_value = 1.0
    link(br.outputs["Fac"], inv.inputs[1])
    link(inv.outputs[0], h.inputs[2])
    b = node("ShaderNodeBump"); b.inputs["Strength"].default_value = 1.2; b.inputs["Distance"].default_value = 0.05
    link(h.outputs[0], b.inputs["Height"]); link(b.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def stone(name="castle_stone"):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name); m.use_nodes = True
    return _stone_nodes(m, "#b4ad9c", "#7c766a", "#3e3a33", 0.78, 0.36, irregular=0.1)


def tower_stone(r):
    name = "tower_stone_%d" % int(r * 100)
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name); m.use_nodes = True
    return _stone_nodes(m, "#b0a998", "#7a7468", "#3e3a33", 0.72, 0.34, cyl_r=r, irregular=0.1)


def paving_stone():
    m = bpy.data.materials.get("pave_stone")
    if m:
        return m
    m = bpy.data.materials.new("pave_stone"); m.use_nodes = True
    return _stone_nodes(m, "#b8b0a0", "#8a8476", "#4a4538", 0.62, 0.48, irregular=0.12)


def _plain(name, color, dark, **kw):
    return tex_mat(name, color, dark, **kw)


def slit_mat():
    return _plain("slit", "#141210", "#060504", rough=0.9, var=0.2, bump=0)


def shingle_mat():
    return brick_mat("shingle", "#5a4a3e", "#463a30", "#241c16", scale=1.0, brick_w=0.24, row_h=0.2,
                     mortar_size=0.03, bump=1.2, irregular=0.06)


def oak():
    return _plain("castle_oak", "#6e5236", "#3a2818", scale=16, grain='X', bump=0.7)


def iron():
    return _plain("castle_iron", "#34302c", "#161412", rough=0.55, var=0.4, bump=0.2)


def cloth(name, color, dark):
    return _plain(name, color, dark, rough=0.95, scale=9, var=0.35, bump=0.25, grain='Z')


# ---------------------------------------------------------------- the castle from tiles
WALLS = "COG"


def outside_mask(tiles):
    """Tiles you can reach from the map's edge without crossing a wall, tower or gate: the outside.
    Everything else that is not wall is a courtyard (inside)."""
    H, W = len(tiles), len(tiles[0])
    out = [[False] * W for _ in range(H)]
    stack = [(x, y) for x in range(W) for y in (0, H - 1)] + [(x, y) for y in range(H) for x in (0, W - 1)]
    while stack:
        x, y = stack.pop()
        if not (0 <= x < W and 0 <= y < H) or out[y][x] or tiles[y][x] in WALLS:
            continue
        out[y][x] = True
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return out


def _merlons(objs, m, axis, a, b, fixed, z, outward, seed):
    """A row of battlements along one edge: a parapet with merlons on top, on the grid every
    MERLON_STEP so neighbouring tiles line up. axis 'x': the edge runs along x at world y=fixed."""
    r = random.Random(seed)
    th = 0.3
    L = b - a
    if axis == 'x':
        objs.append(box(((a + b) / 2, fixed - outward * 0.0, z + 0.25), (L + 0.002, th, 0.5), m))
    else:
        objs.append(box((fixed, (a + b) / 2, z + 0.25), (th, L + 0.002, 0.5), m))
    k0 = math.ceil((a - 0.25) / MERLON_STEP)
    k = k0
    while k * MERLON_STEP < b - 0.2:
        c = k * MERLON_STEP + 0.0
        k += 1
        if c - 0.24 < a - 0.001 or c + 0.24 > b + 0.001:
            continue
        hh = 0.6 + r.uniform(-0.04, 0.03)
        if axis == 'x':
            o = box((c, fixed, z + 0.5 + hh / 2), (0.46, th, hh), m)
        else:
            o = box((fixed, c, z + 0.5 + hh / 2), (th, 0.46, hh), m)
        o.rotation_euler = (r.uniform(-0.015, 0.015), r.uniform(-0.015, 0.015), 0)
        objs.append(bevel(o, 0.03))


def wall_tile(tiles, outside, x, y, seed):
    """One tile of curtain wall: the masonry block, a battered foot on open sides, the walkway on top,
    battlements on the outer sides (a low parapet on the courtyard side), arrow slits outside."""
    H, W = len(tiles), len(tiles[0])
    at = lambda xx, yy: tiles[yy][xx] if 0 <= xx < W and 0 <= yy < H else None
    m = stone()
    objs = []
    x0, x1 = x, x + 1
    yb, yf = -y * K, -(y + 1) * K       # world y of the back (north) and front (south) edges
    objs.append(box(((x0 + x1) / 2, (yb + yf) / 2, WALL_H / 2), (1.0, K, WALL_H), m))
    # walkway flags on top, a hair proud so the sun picks out the joints
    objs.append(box(((x0 + x1) / 2, (yb + yf) / 2, WALL_H + 0.01), (1.0, K, 0.03), paving_stone()))
    sides = {"n": (x, y - 1), "s": (x, y + 1), "w": (x - 1, y), "e": (x + 1, y)}
    r = random.Random(seed)
    for side, (nx, ny) in sides.items():
        c = at(nx, ny)
        if c is not None and c in WALLS:
            continue
        outer = c is None or (outside[ny][nx] if c is not None else True)
        d = 0.16
        # battered foot: a stepped plinth with a sloping top
        if side in "ns":
            fy = yb if side == "n" else yf
            sgn = 1 if side == "n" else -1
            objs.append(bevel(box(((x0 + x1) / 2, fy + sgn * d / 2, 0.45), (1.0, d * 2, 0.9), m), 0.05))
            pz = WALL_H
            py = fy - sgn * 0.15
            if outer:
                _merlons(objs, m, 'x', x0, x1, py, pz, sgn, seed)
            else:
                objs.append(box(((x0 + x1) / 2, py, pz + 0.2), (1.0, 0.26, 0.4), m))
            if outer and (x * 5 + y * 3) % 3 == 0:
                # an arrow slit in a dressed-stone frame
                objs.append(box(((x0 + x1) / 2, fy + sgn * 0.01, WALL_H * 0.62), (0.1, 0.04, 0.95), slit_mat()))
                objs.append(box(((x0 + x1) / 2, fy + sgn * 0.005, WALL_H * 0.62), (0.3, 0.03, 1.15), stone("castle_dressed")))
        else:
            fx = x0 if side == "w" else x1
            sgn = -1 if side == "w" else 1
            objs.append(bevel(box((fx + sgn * d / 2, (yb + yf) / 2, 0.45), (d * 2, K, 0.9), m), 0.05))
            px = fx - sgn * 0.15
            if outer:
                _merlons(objs, m, 'y', yf, yb, px, WALL_H, sgn, seed)
            else:
                objs.append(box((px, (yb + yf) / 2, WALL_H + 0.2), (0.26, K, 0.4), m))
            if outer and (x * 3 + y * 5) % 3 == 0:
                objs.append(box((fx + sgn * 0.01, (yb + yf) / 2, WALL_H * 0.62), (0.04, 0.1, 0.95), slit_mat()))
    # weeds and moss where the wall meets the ground
    return objs


def tower(x0, y0, x1, y1, seed):
    """A round tower over the tile block x0..x1, y0..y1 (exclusive ends): battered base, arrow
    slits, a corbelled ring of battlements, and a conical shingle roof with a finial."""
    r = random.Random(seed)
    cx = (x0 + x1) / 2
    cy = -(y0 + y1) / 2 * K
    rad = min(x1 - x0, (y1 - y0) * K) / 2 + 0.22
    m = tower_stone(rad)
    objs = []
    # base flare
    objs.append(lathe((cx, cy, 0), [(rad + 0.3, 0.0), (rad + 0.3, 0.35), (rad + 0.02, 1.4), (rad, 1.45)], m, verts=40))
    o = cyl((cx, cy, TOWER_H / 2), rad, TOWER_H, m, verts=40)
    objs.append(o)
    # string course and corbels under the battlements
    ring_z = TOWER_H - 0.1
    objs.append(cyl((cx, cy, ring_z - 0.55), rad + 0.06, 0.12, stone("castle_dressed"), verts=40))
    n = int(2 * math.pi * rad / 0.42)
    for i in range(n):
        a = i / n * math.tau
        objs.append(box((cx + math.cos(a) * (rad + 0.05), cy + math.sin(a) * (rad + 0.05), ring_z - 0.3), (0.18, 0.18, 0.4), m,
                        rot=(0, 0, a)))
    rr = rad + 0.16
    objs.append(lathe((cx, cy, ring_z - 0.1), [(rr, 0.0), (rr, 0.55), (rr - 0.28, 0.55), (rr - 0.28, 0.0)], m, verts=40))
    nm = int(2 * math.pi * rr / MERLON_STEP)
    for i in range(nm):
        a = (i + 0.5) / nm * math.tau
        objs.append(bevel(box((cx + math.cos(a) * (rr - 0.14), cy + math.sin(a) * (rr - 0.14), ring_z + 0.45 + 0.3),
                              (0.26, 0.46, 0.6), m, rot=(0, 0, a)), 0.03))
    # arrow slits around the front half, at two heights
    for k, (a, z) in enumerate([(-math.pi / 2 - 0.5, 2.0), (-math.pi / 2 + 0.6, 3.6), (-math.pi / 2 - 1.1, 4.4), (-math.pi / 2 + 1.2, 1.6)]):
        objs.append(box((cx + math.cos(a) * (rad + 0.01), cy + math.sin(a) * (rad + 0.01), z), (0.05, 0.1, 0.85), slit_mat(), rot=(0, 0, a)))
        objs.append(box((cx + math.cos(a) * (rad - 0.005), cy + math.sin(a) * (rad - 0.005), z), (0.05, 0.3, 1.05), stone("castle_dressed"), rot=(0, 0, a)))
    # roof: a steep cone of wooden shingles sitting inside the battlements
    rz = ring_z + 0.25
    roof_h = rad * 1.9
    objs.append(cyl((cx, cy, rz + roof_h / 2), rad + 0.02, roof_h, shingle_mat(), verts=40, r2=0.04))
    objs.append(cyl((cx, cy, rz + 0.05), rad + 0.06, 0.1, oak(), verts=40))
    objs.append(cyl((cx, cy, rz + roof_h + 0.25), 0.03, 0.6, iron(), verts=8))
    objs.append(ball((cx, cy, rz + roof_h + 0.05), 0.07, iron(), subdiv=2))
    # a pennant on the finial
    objs.append(box((cx + 0.16, cy, rz + roof_h + 0.45), (0.3, 0.01, 0.16), cloth("pennant", "#2f5a3a", "#1c3824")))
    return objs


def gatehouse(gx0, gx1, y, tiles, seed):
    """A gatehouse over G tiles gx0..gx1 (exclusive) on row y, standing on the wall tiles either side:
    a tall block with an arched passage right through it, a portcullis drawn up into the arch,
    the gate leaves swung open inside, battlements on corbels, banners and torches on the front."""
    m = stone()
    dressed = stone("castle_dressed")
    objs = []
    xa, xb = gx0 - 1, gx1 + 1
    yb, yf = -(y - 0.25) * K, -(y + 1.3) * K     # it stands a little proud of the wall, mostly forward
    cx, cyy = (xa + xb) / 2, (yb + yf) / 2
    depth = yb - yf
    body = box((cx, cyy, GATE_H / 2), (xb - xa, depth, GATE_H), m)
    ow = (gx1 - gx0) - 0.25
    spring = 2.25
    cut = box((cx, cyy, spring / 2 - 0.2), (ow, depth + 1.0, spring + 0.4), m)
    arch = cyl((cx, cyy, spring), ow / 2, depth + 1.0, m, rot=(math.pi / 2, 0, 0), verts=32)
    for c in (cut, arch):
        mod = body.modifiers.new("cut", 'BOOLEAN'); mod.operation = 'DIFFERENCE'; mod.object = c; mod.solver = 'EXACT'
        c.hide_render = True
        c["nocam"] = True
    objs.append(body)
    # voussoirs: a ring of dressed stones around the arch on the front face
    nv = 13
    for i in range(nv):
        a = math.pi * (i + 0.5) / nv
        rr = ow / 2 + 0.17
        objs.append(bevel(box((cx + math.cos(a) * rr, yf - 0.03, spring + math.sin(a) * rr), (0.2, 0.1, 0.36), dressed,
                              rot=(0, -(math.pi / 2 - a), 0)), 0.02))
    for sx in (-1, 1):
        for k in range(5):
            objs.append(bevel(box((cx + sx * (ow / 2 + 0.16), yf - 0.03, 0.25 + k * 0.45), (0.34 if k % 2 else 0.24, 0.1, 0.42), dressed), 0.02))
    # portcullis, drawn up: only its iron-shod teeth hang below the arch's crown
    bars = int(ow / 0.24)
    pz0 = spring + 0.35
    for i in range(bars + 1):
        bx = cx - ow / 2 + 0.1 + i * (ow - 0.2) / bars
        objs.append(box((bx, yf + 0.35, pz0 + 0.9), (0.07, 0.07, 1.8), oak()))
        objs.append(cyl((bx, yf + 0.35, pz0 - 0.07), 0.035, 0.14, iron(), r2=0.0, rot=(math.pi, 0, 0), verts=6))
    for k in range(4):
        objs.append(box((cx, yf + 0.35, pz0 + 0.1 + k * 0.4), (ow - 0.1, 0.07, 0.06), oak()))
    # the gate leaves, swung back against the passage walls
    for sx in (-1, 1):
        objs.append(box((cx + sx * (ow / 2 - 0.08), cyy + 0.4, 1.15), (0.09, ow / 2 * 0.95, 2.3), oak()))
        for zz in (0.5, 1.7):
            objs.append(box((cx + sx * (ow / 2 - 0.13), cyy + 0.4, zz), (0.02, ow / 2 * 0.9, 0.08), iron()))
    # corbelled battlements all round the top
    top = GATE_H
    for side in ("n", "s"):
        fy = yb if side == "n" else yf
        sgn = 1 if side == "n" else -1
        for k in range(int((xb - xa) / 0.36) + 1):
            objs.append(box((xa + 0.1 + k * 0.36, fy + sgn * 0.06, top - 0.25), (0.16, 0.16, 0.36), m))
        _merlons(objs, m, 'x', xa - 0.12, xb + 0.12, fy + sgn * 0.08, top, sgn, seed)
    for side in ("w", "e"):
        fx = xa if side == "w" else xb
        _merlons(objs, m, 'y', yf - 0.1, yb + 0.1, fx + (-0.08 if side == "w" else 0.08), top, 1, seed + 1)
    # a carved panel over the arch with a plain shield
    pz = spring + ow / 2 + 0.85
    objs.append(bevel(box((cx, yf - 0.04, pz), (0.95, 0.08, 1.0), dressed), 0.03))
    sh = cloth("shield_green", "#2c5236", "#173020")
    objs.append(box((cx, yf - 0.1, pz + 0.12), (0.56, 0.04, 0.46), sh))
    objs.append(cyl((cx, yf - 0.1, pz - 0.12), 0.28, 0.04, sh, rot=(math.pi / 2, 0, 0), verts=24))
    objs.append(box((cx, yf - 0.125, pz + 0.05), (0.08, 0.02, 0.55), cloth("shield_gold", "#c9a440", "#8a6c22")))
    objs.append(box((cx, yf - 0.125, pz + 0.12), (0.46, 0.02, 0.08), cloth("shield_gold", "#c9a440", "#8a6c22")))
    # banners on poles and torches either side of the arch
    for sx in (-1, 1):
        bx = cx + sx * (ow / 2 + 0.75)
        objs.append(cyl((bx, yf - 0.18, GATE_H - 1.05), 0.025, 0.6, iron(), rot=(0, math.pi / 2, 0), verts=6))
        bn = _banner(bx, yf - 0.2, GATE_H - 1.1, 0.5, 1.7, seed + sx)
        objs += bn
        objs.append(cyl((bx, yf - 0.12, 2.0), 0.03, 0.35, iron(), rot=(math.pi / 2 + 0.6, 0, 0), verts=6))
        objs.append(cyl((bx, yf - 0.3, 2.18), 0.06, 0.16, iron(), r2=0.08, verts=8))
        fl = ball((bx, yf - 0.3, 2.34), 0.07, _flame(), scale=(1, 1, 1.7), subdiv=2)
        objs.append(fl)
    return objs


def _flame():
    m = bpy.data.materials.get("castle_flame")
    if m:
        return m
    m = bpy.data.materials.new("castle_flame"); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Emission Color"].default_value = (*lin("#ffb347"), 1)
    b.inputs["Emission Strength"].default_value = 6.0
    return m


def _banner(x, y, ztop, w, h, seed):
    """A hanging cloth banner with a little sway: deep green with a gold border and a gold stripe."""
    r = random.Random(seed)
    nx, nz = 6, 14
    verts, faces = [], []
    for j in range(nz + 1):
        t = j / nz
        for i in range(nx + 1):
            u = i / nx
            sway = 0.04 * math.sin(t * 3.0 + u * 2 + seed) * t
            verts.append((x - w / 2 + w * u, y - sway, ztop - h * t + (0.12 * (1 - abs(u - 0.5) * 2) if j == nz else 0)))
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    o = mesh_from("banner%d" % seed, verts, faces, None, cloth("banner_green", "#2f5a3a", "#1a3322"))
    o.modifiers.new("solid", 'SOLIDIFY').thickness = 0.02
    stripe = box((x, y - 0.03, ztop - h * 0.45), (0.1, 0.01, h * 0.8), cloth("shield_gold", "#c9a440", "#8a6c22"))
    return [o, stripe]


def drawbridge(x0, x1, y0, y1, gate_front_y, seed):
    """A heavy plank drawbridge, let down across the moat, held by chains from the gatehouse."""
    objs = []
    ok = oak()
    ir = iron()
    a, b = min(gate_front_y, y0 - 0.2), y1 + 0.3      # tile rows the deck spans (north to south)
    n = int((x1 - x0 + 0.3) / 0.26)
    r = random.Random(seed)
    L = (b - a) * K
    mid_y = -(a + b) / 2 * K
    for k in range(n):
        px = x0 - 0.15 + (k + 0.5) * (x1 - x0 + 0.3) / n
        objs.append(box((px, mid_y, 0.24), (0.25, L, 0.12), ok, rot=(r.uniform(-0.01, 0.01), r.uniform(-0.02, 0.02), 0)))
    for t in (0.15, 0.5, 0.85):
        objs.append(box(((x0 + x1) / 2, -(a + (b - a) * t) * K, 0.31), (x1 - x0 + 0.34, 0.07, 0.02), ir))
    # chains: from the deck's far corners up to the gatehouse face
    gy = -(gate_front_y) * K
    for sx, ex in ((x0 - 0.1, x0 - 0.35), (x1 + 0.1, x1 + 0.35)):
        p0 = (sx, -(b - 0.1) * K, 0.32)
        p1 = (ex, gy - 0.05, 3.55)
        objs += _chain(p0, p1, seed)
        objs.append(ball((ex, gy - 0.05, 3.55), 0.09, ir, subdiv=2))
    return objs


def _chain(p0, p1, seed):
    import mathutils
    a, b = mathutils.Vector(p0), mathutils.Vector(p1)
    d = b - a
    sag = 0.12
    n = int(d.length / 0.085)
    objs = []
    for i in range(n):
        t = (i + 0.5) / n
        p = a + d * t
        p.z -= sag * math.sin(t * math.pi)
        bpy.ops.mesh.primitive_torus_add(location=p, major_radius=0.045, minor_radius=0.013, major_segments=8, minor_segments=4)
        o = bpy.context.object
        o.scale = (1.0, 1.0, 1.0)
        q = mathutils.Vector((0, 0, 1)).rotation_difference(d.normalized())
        o.rotation_mode = 'QUATERNION'
        rot90 = mathutils.Quaternion(d.normalized(), math.pi / 2 if i % 2 else 0)
        o.rotation_quaternion = rot90 @ q @ mathutils.Quaternion((1, 0, 0), math.pi / 2)
        assign(o, iron())
        objs.append(o)
    return objs


# ---------------------------------------------------------------- town square pieces
def fountain(tx, ty, **kw):
    """A three-tile town fountain: an octagonal stone basin, a pillar with an upper bowl, water
    spilling from the bowl's lip. tx, ty: the middle of the top-left tile's base (as decor gets)."""
    cx = tx - 0.5 + 1.5
    cy = -(ty - 0.75 + 1.5) * K
    st = _plain("fountain_stone", "#bdb4a2", "#8a8272", scale=5, var=0.5, bump=1.0, bump_scale=8)
    dressed = stone("castle_dressed")
    objs = []
    R0 = 1.42
    objs.append(lathe((cx, cy, 0), [(R0 + 0.12, 0.0), (R0 + 0.12, 0.12), (R0, 0.16), (R0, 0.58), (R0 + 0.06, 0.6),
                                    (R0 + 0.06, 0.7), (R0 - 0.2, 0.7), (R0 - 0.2, 0.12), (0.02, 0.12)], st, verts=8))
    water = _still_water()
    wd = cyl((cx, cy, 0.5), R0 - 0.21, 0.02, water, verts=8)
    wd.rotation_euler = (0, 0, math.pi / 8)
    wd.name = "ftn_pool"; wd["water"] = True
    objs.append(wd)
    # pillar, bowl, finial
    objs.append(lathe((cx, cy, 0.1), [(0.34, 0.0), (0.34, 0.2), (0.22, 0.3), (0.16, 0.5), (0.14, 1.0), (0.2, 1.08), (0.18, 1.14)], dressed, verts=24))
    BZ = 1.14
    objs.append(lathe((cx, cy, BZ), [(0.16, 0.0), (0.4, 0.14), (0.52, 0.28), (0.53, 0.34), (0.46, 0.34), (0.02, 0.24)], st, verts=28))
    ub = cyl((cx, cy, BZ + 0.3), 0.46, 0.02, water, verts=28)
    ub.name = "ftn_bowl"; ub["water"] = True
    objs.append(ub)
    objs.append(lathe((cx, cy, BZ + 0.28), [(0.09, 0.0), (0.11, 0.22), (0.05, 0.4), (0.1, 0.5), (0.0, 0.66)], dressed, verts=16))
    # the water: eight thin streams spilling over notches in the bowl's lip and arcing into the basin
    for k in range(8):
        a0 = (k + 0.5) / 8 * math.tau
        verts, faces = [], []
        NZ = 14
        for j in range(NZ + 1):
            t = j / NZ
            rr = 0.52 + 0.42 * t
            z = BZ + 0.32 - (BZ + 0.32 - 0.5) * t ** 1.6
            wdt = 0.045 + 0.05 * t
            for sgn in (-1, 1):
                a = a0 + sgn * wdt / rr
                verts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr, z))
        for j in range(NZ):
            faces.append((j * 2, j * 2 + 1, j * 2 + 3, j * 2 + 2))
        fall = mesh_from("fall_ftn_%d_%d_%d" % (int(cx * 10), int(-cy * 10), k), verts, faces, None, _spill_mat())
        fall["water"] = True
        objs.append(fall)
        # a churn of white where each stream lands
        lx, ly = cx + math.cos(a0) * 0.94, cy + math.sin(a0) * 0.94
        objs.append(ball((lx, ly, 0.52), 0.1, _plain("foam", "#e6ece8", "#b8c4c0", rough=0.4, var=0.5, bump=0.2, bump_scale=60), scale=(1.3, 1.3, 0.25), subdiv=2))
    # coins glinting on the basin floor
    r = random.Random(int(cx * 13))
    for i in range(9):
        a, d = r.uniform(0, math.tau), r.uniform(0.95, 1.15)
        objs.append(cyl((cx + math.cos(a) * d, cy + math.sin(a) * d, 0.14), 0.035, 0.01, M_brass(), verts=10))
    return objs


def M_brass():
    return tex_mat("brass_c", "#d8b04a", "#8a6a20", rough=0.35, metal=1.0, scale=3, var=0.3, bump=0)


def _still_water():
    m = bpy.data.materials.get("ftn_water")
    if m:
        return m
    m = bpy.data.materials.new("ftn_water"); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*lin("#2a4a4c"), 1)
    b.inputs["Roughness"].default_value = 0.05
    nt = m.node_tree
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 22
    bm = nt.nodes.new("ShaderNodeBump"); bm.inputs["Strength"].default_value = 0.25
    nt.links.new(n.outputs["Fac"], bm.inputs["Height"]); nt.links.new(bm.outputs["Normal"], b.inputs["Normal"])
    return m


def _spill_mat():
    m = bpy.data.materials.get("ftn_spill")
    if m:
        return m
    m = bpy.data.materials.new("ftn_spill"); m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (18, 18, 1.2)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 1.5; n.inputs["Detail"].default_value = 8
    nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
    rmp = nt.nodes.new("ShaderNodeValToRGB")
    rmp.color_ramp.elements[0].position = 0.45; rmp.color_ramp.elements[1].position = 0.65
    rmp.color_ramp.elements[0].color = (*lin("#5a7a78"), 1); rmp.color_ramp.elements[1].color = (*lin("#e4ecea"), 1)
    nt.links.new(n.outputs["Fac"], rmp.inputs[0])
    nt.links.new(rmp.outputs[0], b.inputs["Base Color"])
    nt.links.new(n.outputs["Fac"], b.inputs["Alpha"])
    b.inputs["Roughness"].default_value = 0.1
    b.inputs["Alpha"].default_value = 0.75
    return m


def bench_stone(tx, ty, **kw):
    """A plain stone bench: a thick slab on two blocks, worn smooth on top."""
    bx, by, _ = W_(tx, ty)
    st = _plain("bench_stone", "#b4ab98", "#857c6c", scale=5, var=0.5, bump=0.9, bump_scale=10)
    o = [bevel(box((bx, by, 0.44), (1.45, 0.48, 0.12), st), 0.04)]
    for sx in (-1, 1):
        o.append(bevel(box((bx + sx * 0.5, by, 0.19), (0.26, 0.4, 0.38), st), 0.03))
    return o


def bench_back(tx, ty, **kw):
    """A wooden town bench with a back rest and iron-strapped legs."""
    bx, by, _ = W_(tx, ty)
    wd = _plain("bench_wood", "#8a6440", "#4a321c", scale=16, grain='X', bump=0.6)
    o = []
    for k in range(3):
        o.append(bevel(box((bx, by - 0.12 + k * 0.13, 0.46), (1.45, 0.12, 0.05), wd), 0.015))
    for k in range(2):
        o.append(bevel(box((bx, by + 0.24, 0.72 + k * 0.2), (1.45, 0.04, 0.12), wd, rot=(-0.15, 0, 0)), 0.015))
    for sx in (-1, 1):
        o.append(box((bx + sx * 0.62, by - 0.12, 0.23), (0.07, 0.07, 0.46), wd))
        o.append(box((bx + sx * 0.62, by + 0.22, 0.5), (0.07, 0.07, 1.0), wd, rot=(-0.12, 0, 0)))
        o.append(box((bx + sx * 0.62, by + 0.05, 0.4), (0.075, 0.4, 0.03), iron()))
    return o


# ---------------------------------------------------------------- shop fronts (used by kit.house)
GOODS = ["bread", "fruit", "pots", "cloth", "cheese", "boots"]


def shop_front(wx, fy, seed):
    """An open shop window in a cottage's front wall: the lower shutter let down as a counter on
    brackets with goods on it, the upper shutter propped up as a little roof, dark inside."""
    r = random.Random(seed)
    from kit import M
    objs = []
    w = 0.96
    objs.append(box((wx, fy + 0.02, 1.35), (w, 0.08, 1.0), _plain("shop_dark", "#1c1610", "#0c0806", rough=0.9, var=0.3, bump=0)))
    objs.append(box((wx, fy - 0.04, 1.88), (w + 0.2, 0.12, 0.12), M("oak")))
    objs.append(box((wx, fy - 0.04, 0.8), (w + 0.2, 0.12, 0.1), M("oak")))
    for sx in (-1, 1):
        objs.append(box((wx + sx * (w / 2 + 0.05), fy - 0.04, 1.35), (0.1, 0.12, 1.15), M("oak")))
    # counter (the let-down shutter) on two brackets
    objs.append(bevel(box((wx, fy - 0.27, 0.86), (w + 0.1, 0.48, 0.06), M("wood")), 0.015))
    for sx in (-1, 1):
        objs.append(box((wx + sx * 0.38, fy - 0.2, 0.68), (0.06, 0.05, 0.4), M("oak"), rot=(0.7, 0, 0)))
    kind = GOODS[seed % len(GOODS)]
    gz = 0.89
    if kind == "bread":
        m = tex_mat("loaf", "#c88a44", "#7a4a1c", rough=0.7, scale=8, var=0.5, bump=0.6)
        for i in range(6):
            objs.append(ball((wx - 0.36 + i * 0.145, fy - 0.24 + r.uniform(-0.08, 0.08), gz + 0.06), 0.08, m, scale=(1.3, 0.9, 0.7), subdiv=2))
    elif kind == "fruit":
        for i in range(3):
            objs.append(box((wx - 0.3 + i * 0.3, fy - 0.27, gz + 0.06), (0.26, 0.3, 0.12), M("staves")))
            c = ["#c8322c", "#e0a030", "#6aa63a"][i]
            mm = tex_mat("fr" + c, c, rough=0.45, var=0.25, bump=0.05)
            for k in range(5):
                objs.append(ball((wx - 0.3 + i * 0.3 + r.uniform(-0.08, 0.08), fy - 0.27 + r.uniform(-0.09, 0.09), gz + 0.15), 0.05, mm, subdiv=2))
    elif kind == "pots":
        for i in range(4):
            objs.append(lathe((wx - 0.33 + i * 0.22, fy - 0.26, gz), [(0.05, 0), (0.09, 0.07), (0.07, 0.16), (0.05, 0.2), (0.06, 0.22)], M("pot"), verts=14))
    elif kind == "cloth":
        for i, c in enumerate(["#7a2e2a", "#2e4a6a", "#c8b48a", "#4a5a2e"]):
            objs.append(cyl((wx - 0.33 + i * 0.22, fy - 0.27, gz + 0.07), 0.07, 0.4, tex_mat("bolt" + c, c, rough=0.95, var=0.3, bump=0.3, grain='Y'), rot=(math.pi / 2, 0, 0), verts=12))
    elif kind == "cheese":
        m = tex_mat("cheese", "#e8c46a", "#b08a30", rough=0.6, var=0.3, bump=0.2)
        for i in range(3):
            objs.append(cyl((wx - 0.3 + i * 0.3, fy - 0.26, gz + 0.06), 0.13, 0.11, m, verts=20))
    else:
        m = tex_mat("leather", "#6a4026", "#3a2212", rough=0.6, var=0.4, bump=0.3)
        for i in range(3):
            objs.append(box((wx - 0.3 + i * 0.3, fy - 0.24, gz + 0.1), (0.1, 0.26, 0.2), m))
    # upper shutter propped open, or a striped awning
    if seed % 2 == 0:
        objs.append(bevel(box((wx, fy - 0.3, 2.02), (w + 0.1, 0.62, 0.05), M("wood"), rot=(-0.35, 0, 0)), 0.015))
        for sx in (-1, 1):
            objs.append(cyl((wx + sx * 0.42, fy - 0.42, 1.9), 0.018, 0.4, M("oak"), verts=6))
    else:
        aw = stripes_mat("awning%d" % (seed % 3), lin(["#a8402e", "#3a5a7a", "#6a7a3a"][seed % 3]), lin("#e6d8b8"), scale=7.0, axis='X', bump=0.2, distort=0.3)
        objs.append(box((wx, fy - 0.33, 2.04), (w + 0.4, 0.72, 0.03), aw, rot=(-0.42, 0, 0)))
        for sx in (-1, 1):
            objs.append(cyl((wx + sx * 0.55, fy - 0.64, 1.45), 0.02, 1.0, M("oak"), verts=6))
    return objs


def shop_sign(x, fy, seed):
    """A painted board hanging from an iron arm at the corner of a shop."""
    from kit import M
    objs = [box((x, fy - 0.3, 2.45), (0.04, 0.62, 0.04), iron())]
    objs.append(cyl((x, fy - 0.08, 2.3), 0.015, 0.36, iron(), rot=(0.9, 0, 0), verts=6))
    c = ["#8a3a28", "#2e4a6a", "#5a6a2e", "#6a4a2a"][seed % 4]
    objs.append(bevel(box((x, fy - 0.42, 2.12), (0.05, 0.46, 0.36), tex_mat("sign" + c, c, rough=0.8, var=0.4, bump=0.3)), 0.02))
    objs.append(box((x - 0.03, fy - 0.42, 2.12), (0.01, 0.24, 0.18), tex_mat("signgold", "#d8b04a", "#8a6a20", rough=0.5, var=0.3, bump=0.1)))
    for sy in (-0.3, -0.54):
        objs.append(cyl((x, fy + sy, 2.37), 0.008, 0.14, iron(), verts=4))
    return objs


def register(DECOR):
    DECOR["fountain"] = fountain
    DECOR["bench_stone"] = bench_stone
    DECOR["bench_back"] = bench_back
