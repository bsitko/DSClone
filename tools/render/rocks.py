"""Rocky landscape for map3d.py: stony ground, scree, bare rock slabs, boulders, rock outcrops and
rocky slopes, in the same weathered stone as the cliffs (water.rock_mat).

Tiles (painted in the Toolkit under "Rocks and stone"):
    k  stony ground   walkable: packed earth with stones worked up through it and a little dry grass
    %  scree          walkable: loose broken stone and gravel, the rubble that collects below rock
    L  bare rock      walkable: flat, cracked bedrock slabs with moss and grass in the joints
    R  boulder        solid: a weathered, lichen-spotted boulder with a few smaller stones at its foot
    A  rock outcrop   solid: paint a patch of tiles; the middle stands tallest, the edges break down
    n  rocky slope    solid: a steep bank of earth and rubble, like a low cliff that has slumped

Outcrops and slopes shed scree around their feet by themselves.
"""
import math, random
import numpy as np
import bpy
from common import *
import kit
import water as wt

STONY, SCREE, SLAB, BOULDER, OUTCROP, SLOPE = "k", "%", "L", "R", "A", "n"
GROUND = STONY + SCREE + SLAB
TALL = OUTCROP + SLOPE


def rock_mat():
    """The cliffs' weathered rock, with moss only in patches on top (out in the open, rock dries out and
    weathers grey; a solid green coat read as blobs). Lichen, strata and cracks as on the cliffs."""
    m = bpy.data.materials.get("fieldrock")
    if m:
        return m
    m = wt.rock_mat(bpy, lin).copy()
    m.name = "fieldrock"
    for n in m.node_tree.nodes:
        if n.type == 'MAP_RANGE' and abs(n.inputs["From Min"].default_value - 0.9) < 1e-3:
            n.inputs["From Min"].default_value = 2.05
            n.inputs["From Max"].default_value = 2.35
            n.inputs["To Max"].default_value = 0.85
    return m


# ---------------------------------------------------------------- ground: where each kind lies
def fields(tiles, mask, blur, wob, grain):
    def soft(chars, r, sharp, ragged=1.0):
        return np.clip((blur(mask(chars), r) - 0.5 + wob * 0.9 * ragged + grain * 0.35 * ragged) * sharp + 0.5, 0, 1).astype(np.float32)
    slab = soft(SLAB, 3, 6, 0.7)
    scree = soft(SCREE, 4, 4)
    stony = soft(STONY, 6, 3)
    # rubble runs out from the foot of outcrops and slopes, and a little from boulders
    tall = mask(TALL)
    skirt = np.clip(blur(tall, 9) * 2.4 - 0.15 + grain * 0.5, 0, 1) * (1 - tall)
    skirt = np.maximum(skirt, np.clip(blur(mask(BOULDER), 6) * 1.6 - 0.2 + grain * 0.6, 0, 1) * 0.6)
    scree = np.maximum(scree, skirt * 0.85) * (1 - slab)
    stony = stony * (1 - scree * 0.7) * (1 - slab)
    return {"stony": stony, "scree": scree, "slab": slab, "any": np.clip(stony + scree + slab, 0, 1)}


def ground_colors(nt, mix, img_node, to_image, F, col):
    """Mixes the three rocky grounds into the ground color. Returns (color, [(mask socket, height socket)])."""
    def N(t, **kw):
        n = nt.nodes.new(t)
        for k, v in kw.items():
            n.inputs[k].default_value = v
        return n

    def L(a, b):
        nt.links.new(a, b)

    def ramp_of(fac, stops):
        r = nt.nodes.new("ShaderNodeValToRGB")
        els = r.color_ramp.elements
        els[0].position, els[0].color = stops[0][0], (*lin(stops[0][1]), 1)
        els[1].position, els[1].color = stops[-1][0], (*lin(stops[-1][1]), 1)
        for p, c in stops[1:-1]:
            e = els.new(p); e.color = (*lin(c), 1)
        L(fac, r.inputs[0])
        return r.outputs[0]

    def mixc(fac, a, b, blend='MIX'):
        m = nt.nodes.new("ShaderNodeMix"); m.data_type = 'RGBA'; m.blend_type = blend
        if isinstance(fac, float):
            m.inputs["Factor"].default_value = fac
        else:
            L(fac, m.inputs["Factor"])
        L(a, m.inputs[6]); L(b, m.inputs[7])
        return m.outputs[2]

    geo = nt.nodes.new("ShaderNodeNewGeometry")
    warpn = N("ShaderNodeTexNoise", Scale=1.3, Detail=3.0)
    L(geo.outputs["Position"], warpn.inputs["Vector"])
    wsc = nt.nodes.new("ShaderNodeVectorMath"); wsc.operation = 'SCALE'; wsc.inputs[3].default_value = 0.12
    L(warpn.outputs["Color"], wsc.inputs[0])
    pos = nt.nodes.new("ShaderNodeVectorMath"); pos.operation = 'ADD'
    L(geo.outputs["Position"], pos.inputs[0]); L(wsc.outputs[0], pos.inputs[1])
    P = pos.outputs[0]

    def vor(scale, feature='F1', rand=1.0):
        v = nt.nodes.new("ShaderNodeTexVoronoi"); v.feature = feature
        v.inputs["Scale"].default_value = scale; v.inputs["Randomness"].default_value = rand
        L(P, v.inputs["Vector"])
        return v

    def noise(scale, detail=6.0, rough=0.55):
        n = N("ShaderNodeTexNoise", Scale=scale, Detail=detail, Roughness=rough)
        L(P, n.inputs["Vector"])
        return n.outputs["Fac"]

    def mrange(v, a, b, c=0.0, d=1.0):
        m = N("ShaderNodeMapRange", **{"From Min": a, "From Max": b, "To Min": c, "To Max": d})
        L(v, m.inputs["Value"])
        return m.outputs["Result"]

    def sep_r(color):
        s = nt.nodes.new("ShaderNodeSeparateColor"); L(color, s.inputs[0])
        return s.outputs[0]

    heights = []
    # --- scree: angular chips of grey-brown stone, each its own tone, in dark gritty gaps
    big = vor(7.5); bigE = vor(7.5, 'DISTANCE_TO_EDGE')
    small = vor(19); smallE = vor(19, 'DISTANCE_TO_EDGE')
    chip = ramp_of(sep_r(big.outputs["Color"]), [(0.0, "#6c665c"), (0.35, "#8e877a"), (0.7, "#a89f8e"), (1.0, "#857a68")])
    chip2 = ramp_of(sep_r(small.outputs["Color"]), [(0.0, "#5e584e"), (0.5, "#9a9282"), (1.0, "#b2a894")])
    gap = ramp_of(noise(30, 8), [(0.3, "#2e2a24"), (0.7, "#4a4236")])
    sm = mixc(mrange(smallE.outputs["Distance"], 0.0, 0.09), gap, chip2)
    scree_c = mixc(mrange(bigE.outputs["Distance"], 0.02, 0.1), sm, chip)
    dust = ramp_of(noise(2.2, 3), [(0.35, "#7a6e5c"), (0.65, "#ffffff")])
    scree_c = mixc(0.3, scree_c, dust, 'MULTIPLY')
    scree_h = nt.nodes.new("ShaderNodeMath"); scree_h.operation = 'ADD'
    L(mrange(bigE.outputs["Distance"], 0.0, 0.12, 0.0, 0.8), scree_h.inputs[0])
    L(mrange(smallE.outputs["Distance"], 0.0, 0.06, 0.0, 0.35), scree_h.inputs[1])
    # --- stony ground: dry, packed brown earth; rounded stones worked up through it
    earth = ramp_of(noise(5, 10, 0.6), [(0.3, "#5c4a34"), (0.55, "#7a6448"), (0.75, "#8e7a5a")])
    earth = mixc(0.35, earth, ramp_of(noise(60, 6), [(0.35, "#4a3a28"), (0.65, "#a08a68")]), 'OVERLAY')
    sv = vor(4.2, 'F1', 0.9); sve = vor(4.2, 'DISTANCE_TO_EDGE', 0.9)
    pick = mrange(sep_r(sv.outputs["Color"]), 0.72, 0.76)            # about a quarter of the cells hold a stone
    round_ = mrange(sve.outputs["Distance"], 0.1, 0.2)               # stones sit inside their cells, with earth between
    stone_m = nt.nodes.new("ShaderNodeMath"); stone_m.operation = 'MULTIPLY'
    L(pick, stone_m.inputs[0]); L(round_, stone_m.inputs[1])
    stones = ramp_of(sep_r(vor(4.2, 'F1', 0.9).outputs["Color"]), [(0.0, "#8a8274"), (0.5, "#a69e8c"), (1.0, "#7a7064")])
    pebv = vor(16, 'F1'); pebe = vor(16, 'DISTANCE_TO_EDGE')
    peb = nt.nodes.new("ShaderNodeMath"); peb.operation = 'MULTIPLY'
    L(mrange(sep_r(pebv.outputs["Color"]), 0.72, 0.76), peb.inputs[0]); L(mrange(pebe.outputs["Distance"], 0.03, 0.08), peb.inputs[1])
    stony_c = mixc(peb.outputs[0], earth, ramp_of(sep_r(pebv.outputs["Color"]), [(0.7, "#7c7468"), (1.0, "#b0a690")]))
    stony_c = mixc(stone_m.outputs[0], stony_c, stones)
    stony_h = nt.nodes.new("ShaderNodeMath"); stony_h.operation = 'MULTIPLY_ADD'
    L(stone_m.outputs[0], stony_h.inputs[0]); stony_h.inputs[1].default_value = 0.9; L(peb.outputs[0], stony_h.inputs[2])
    # --- bare rock: big cracked slabs of grey stone, lichen on top, moss and grass in the joints
    slv = vor(0.6, 'F1', 1.0); sle = vor(0.6, 'DISTANCE_TO_EDGE', 1.0)
    # weathered bedrock: big tonal swings, dark water streaks, only a few long joints
    slab_t = ramp_of(sep_r(slv.outputs["Color"]), [(0.0, "#77716a"), (0.5, "#8e877a"), (1.0, "#a09888")])
    slab_t = mixc(0.7, slab_t, ramp_of(noise(1.6, 10, 0.65), [(0.25, "#4e4a42"), (0.5, "#8a8476"), (0.75, "#b8b0a0")]), 'OVERLAY')
    slab_t = mixc(0.35, slab_t, ramp_of(noise(9, 10, 0.7), [(0.3, "#5a564c"), (0.7, "#c0b8a6")]), 'OVERLAY')
    fine_cr = vor(2.2, 'DISTANCE_TO_EDGE', 1.0)
    jit = noise(4, 4)        # joints come and go rather than ringing every slab
    jgate = mrange(jit, 0.45, 0.55)
    crack0 = nt.nodes.new("ShaderNodeMath"); crack0.operation = 'MULTIPLY'
    L(mrange(sle.outputs["Distance"], 0.0, 0.035, 1.0, 0.0), crack0.inputs[0]); L(jgate, crack0.inputs[1])
    crack1 = nt.nodes.new("ShaderNodeMath"); crack1.operation = 'MULTIPLY'
    L(mrange(fine_cr.outputs["Distance"], 0.0, 0.01, 0.5, 0.0), crack1.inputs[0]); L(mrange(jit, 0.6, 0.7), crack1.inputs[1])
    crack = nt.nodes.new("ShaderNodeMath"); crack.operation = 'MAXIMUM'
    L(crack0.outputs[0], crack.inputs[0]); L(crack1.outputs[0], crack.inputs[1])
    moss = ramp_of(noise(12, 6), [(0.3, "#24381a"), (0.7, "#4c6a2a")])
    joint = mixc(mrange(sle.outputs["Distance"], 0.0, 0.02), moss, ramp_of(noise(40, 4), [(0.4, "#2a261e"), (0.6, "#3e382c")]))
    slab_c = mixc(crack.outputs[0], slab_t, joint)
    lich = mrange(noise(14, 6), 0.6, 0.68, 0.0, 0.55)
    slab_c = mixc(lich, slab_c, ramp_of(noise(50, 3), [(0.4, "#a8a47c"), (0.6, "#cac6a0")]))
    mossy = mrange(noise(2.0, 5), 0.6, 0.75, 0.0, 0.5)    # a few soft green patches where water sits
    slab_c = mixc(mossy, slab_c, moss)
    slab_h = nt.nodes.new("ShaderNodeMath"); slab_h.operation = 'SUBTRACT'
    L(mrange(noise(1.6, 10, 0.65), 0.2, 0.8, 0.0, 0.8), slab_h.inputs[0]); L(crack.outputs[0], slab_h.inputs[1])

    # --- sandy ground: fine grit with a little wind ripple, damp darker hollows, specks of shell and flint
    sand_base = ramp_of(noise(1.2, 6), [(0.3, "#9a8868"), (0.55, "#b4a282"), (0.8, "#c6b696")])
    grit = ramp_of(noise(90, 6, 0.7), [(0.35, "#8e7654"), (0.65, "#e0cca6")])
    sand_c = mixc(0.45, sand_base, grit, 'OVERLAY')
    rip = nt.nodes.new("ShaderNodeTexWave"); rip.inputs["Scale"].default_value = 3.0; rip.inputs["Distortion"].default_value = 4.0
    rip.inputs["Detail"].default_value = 2.0
    L(P, rip.inputs["Vector"])
    sand_c = mixc(0.12, sand_c, ramp_of(rip.outputs["Fac"], [(0.3, "#8a7250"), (0.7, "#e6d4ae")]), 'OVERLAY')
    damp = mrange(noise(0.9, 4), 0.58, 0.72, 0.0, 0.45)
    sand_c = mixc(damp, sand_c, ramp_of(noise(20, 4), [(0.3, "#7a6446"), (0.7, "#96805c")]))
    spv = vor(26, 'F1'); spe = vor(26, 'DISTANCE_TO_EDGE')
    speck = nt.nodes.new("ShaderNodeMath"); speck.operation = 'MULTIPLY'
    L(mrange(sep_r(spv.outputs["Color"]), 0.9, 0.92), speck.inputs[0]); L(mrange(spe.outputs["Distance"], 0.05, 0.1), speck.inputs[1])
    sand_c = mixc(speck.outputs[0], sand_c, ramp_of(sep_r(spv.outputs["Color"]), [(0.9, "#6e665a"), (1.0, "#ece4d0")]))
    sand_h = nt.nodes.new("ShaderNodeMath"); sand_h.operation = 'MULTIPLY_ADD'
    L(rip.outputs["Fac"], sand_h.inputs[0]); sand_h.inputs[1].default_value = 0.15; L(speck.outputs[0], sand_h.inputs[2])

    for key, c, h in (("sand", sand_c, sand_h.outputs[0]), ("stony", stony_c, stony_h.outputs[0]), ("scree", scree_c, scree_h.outputs[0]), ("slab", slab_c, slab_h.outputs[0])):
        if key in F and F[key].any():
            fac = img_node(to_image("rock_" + key, F[key]))
            col = mix(fac, col, c)
            heights.append((fac, h))
    return col, heights


# ---------------------------------------------------------------- loose stones lying on the ground
_PROTO = {}


def _protos(kind, n, size, facets):
    """A handful of broken stones to copy around (sharing their mesh keeps big scree fields quick)."""
    key = (kind, n)
    try:
        if key in _PROTO:
            [o.name for o in _PROTO[key]]
            return _PROTO[key]
    except ReferenceError:
        pass
    m = rock_mat()
    out = []
    for i in range(n):
        o = kit.crag((0, 0, -80 - i * 3), size, m, scale=(1.0, 0.85, 0.55), seed=7000 + hash(kind) % 1000 + i, facets=facets)
        out.append(o)
    _PROTO[key] = out
    return out


def _put(src, loc, s, yaw, tilt=0.25, r=None):
    o = src.copy()
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (r.uniform(-tilt, tilt), r.uniform(-tilt, tilt), yaw)
    o.scale = (s * r.uniform(0.8, 1.25), s * r.uniform(0.8, 1.2), s * r.uniform(0.6, 1.1))
    return o


def scatter(tiles, F, R, seed=5):
    """Stones baked into the ground picture: chips over scree, half-buried stones in stony ground,
    the odd loose slab on bare rock."""
    H, W = len(tiles), len(tiles[0])
    r = random.Random(seed)
    objs = []
    chips = _protos("chip", 10, 0.2, 0.3)
    blocks = _protos("block", 6, 0.3, 0.25)

    def at(a, fx, fy):
        return a[int(np.clip(fy * R, 0, H * R - 1)), int(np.clip(fx * R, 0, W * R - 1))]
    for i in range(int(W * H * 14)):
        fx, fy = r.uniform(0.2, W - 0.2), r.uniform(0.2, H - 0.2)
        if tiles[int(fy)][int(fx)] in TALL + BOULDER:
            continue
        sc, st, sl = at(F["scree"], fx, fy), at(F["stony"], fx, fy), at(F["slab"], fx, fy)
        x, y, _ = kit.W_(fx, fy)
        roll = r.random()
        if sc > 0.2 and roll < sc * 0.75:
            big = r.random() < 0.12
            s = r.uniform(0.7, 1.5) if big else r.uniform(0.18, 0.5)
            objs.append(_put(r.choice(blocks if big else chips), (x, y, 0.01), s * (0.6 if big else 1), r.uniform(0, 6.3), 0.35, r))
        elif st > 0.3 and roll < st * 0.16:
            s = r.uniform(0.35, 0.9)
            objs.append(_put(r.choice(chips), (x, y, -0.04 * s), s, r.uniform(0, 6.3), 0.15, r))
        elif sl > 0.4 and roll < 0.02:
            objs.append(_put(r.choice(blocks), (x, y, -0.02), r.uniform(0.3, 0.6), r.uniform(0, 6.3), 0.1, r))
    # bare rock: low whalebacks of bedrock breaking the surface, worn smooth, grass between them
    for y in range(H):
        for x in range(W):
            if tiles[y][x] != SLAB or r.random() < 0.35:
                continue
            fx, fy = x + r.uniform(0.2, 0.8), y + r.uniform(0.25, 0.8)
            bx, by, _ = kit.W_(fx, fy)
            o = _put(r.choice(blocks), (bx, by, -0.06), 1.0, r.uniform(0, 6.3), 0.06, r)
            o.scale = (r.uniform(1.8, 2.6), r.uniform(1.4, 2.0), r.uniform(0.35, 0.6))
            objs.append(o)
    return objs


# ---------------------------------------------------------------- boulders
def boulder(x, y, seed):
    """One tile's boulder: a big weathered stone, flattish and settled into the ground, with a smaller
    one or two at its foot. Gray stone with strata, lichen, and moss on top (the cliffs' rock)."""
    r = random.Random(seed)
    m = rock_mat()
    cx, cy = x + 0.5 + r.uniform(-0.08, 0.08), y + 0.55 + r.uniform(-0.05, 0.08)
    size = r.uniform(0.4, 0.5)
    zs = r.uniform(0.6, 0.85)
    bx, by, _ = kit.W_(cx, cy)
    objs = [kit.crag((bx, by, size * zs * 0.3), size, m, scale=(r.uniform(1.1, 1.35), r.uniform(0.9, 1.05), zs), seed=seed,
                     facets=0.35, rot=(r.uniform(-0.12, 0.12), r.uniform(-0.12, 0.12), r.uniform(0, 3.1)))]
    for k in range(r.choice((0, 1, 1, 2))):
        a = r.uniform(-1.2, 1.2) + (0 if r.random() < 0.5 else math.pi)
        sx, sy = cx + math.cos(a) * 0.5, cy + 0.2 + abs(math.sin(a)) * 0.15
        s2 = r.uniform(0.1, 0.18)
        px, py, _ = kit.W_(sx, sy)
        objs.append(kit.crag((px, py, s2 * 0.2), s2, m, scale=(1.2, 1.0, 0.7), seed=seed * 3 + k + 1, facets=0.3,
                             rot=(0, 0, r.uniform(0, 3))))
    return objs


# ---------------------------------------------------------------- outcrops
def _blobs(tiles, chars):
    H, W = len(tiles), len(tiles[0])
    seen, out = set(), []
    for y in range(H):
        for x in range(W):
            if tiles[y][x] in chars and (x, y) not in seen:
                stack, comp = [(x, y)], []
                seen.add((x, y))
                while stack:
                    cx, cy = stack.pop(); comp.append((cx, cy))
                    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                        if 0 <= nx < W and 0 <= ny < H and (nx, ny) not in seen and tiles[ny][nx] in chars:
                            seen.add((nx, ny)); stack.append((nx, ny))
                out.append(comp)
    return out


def outcrops(tiles, add):
    """Each patch of A tiles becomes one rock outcrop: tall broken blocks in the middle, lower ones at the
    edges, all leaning a little the same way like bedding planes pushed up, with rubble at the foot.
    Pieces go into per-row sprite groups (outcrop_<row>) so people walk in front and behind."""
    m = rock_mat()
    for bi, comp in enumerate(_blobs(tiles, OUTCROP)):
        cells = set(comp)
        # how far each tile is from the patch edge: 1 at the rim, 2, 3 ... inside
        dist = {}
        for (x, y) in comp:
            d = 1
            while all((x + dx, y + dy) in cells for dx in range(-d, d + 1) for dy in range(-d, d + 1)) and d < 4:
                d += 1
            dist[(x, y)] = d
        r = random.Random(bi * 977 + len(comp))
        lean = (r.uniform(-0.18, 0.18), r.uniform(-0.12, 0.12))   # the whole outcrop's tilt
        for (x, y) in sorted(comp, key=lambda c: (c[1], c[0])):
            d = dist[(x, y)]
            hgt = 0.55 + 0.42 * min(d, 4) + r.uniform(-0.1, 0.25)
            # a low, wide plinth under every tile so the blocks rise out of one body of rock, not a heap
            bx, by, _ = kit.W_(x + 0.5 + r.uniform(-0.1, 0.1), y + 0.55)
            add("outcrop_%d" % y, [kit.crag((bx, by, 0.05), 0.72, m, scale=(1.05, 1.0, 0.45 + 0.1 * min(d, 3)), seed=bi * 1000 + x * 37 + y * 11 + 90,
                                            facets=0.1, rot=(lean[0], lean[1], r.uniform(0, 3.1)))], y + 0.92)
            for k in range(1 if d == 1 else 2):
                cx, cy = x + r.uniform(0.2, 0.8), y + r.uniform(0.3, 0.8)
                size = r.uniform(0.55, 0.75)
                zs = hgt * r.uniform(0.75, 1.15) / size * 0.5
                bx, by, _ = kit.W_(cx, cy)
                add("outcrop_%d" % y, [kit.crag((bx, by, size * zs * 0.35), size, m,
                                                scale=(r.uniform(0.85, 1.2), r.uniform(0.8, 1.1), zs), seed=bi * 1000 + x * 37 + y * 11 + k,
                                                facets=r.uniform(0.08, 0.14),
                                                rot=(lean[0] + r.uniform(-0.1, 0.1), lean[1] + r.uniform(-0.1, 0.1), r.uniform(0, 3.1)))],
                    y + 0.92)
            # fallen blocks lean against the south and side faces
            for (dx, dy) in ((0, 1), (-1, 0), (1, 0)):
                if (x + dx, y + dy) in cells or r.random() < 0.45:
                    continue
                fx = x + 0.5 + dx * 0.55 + r.uniform(-0.3, 0.3)
                fy = y + 0.7 + dy * 0.4 + r.uniform(-0.1, 0.15)
                s = r.uniform(0.14, 0.26)
                bx, by, _ = kit.W_(fx, fy)
                add("outcrop_%d" % y, [kit.crag((bx, by, s * 0.3), s, m, scale=(1.2, 1.0, 0.75), seed=bi * 1000 + x * 37 + y * 11 + 50 + dx,
                                                facets=0.28, rot=(0, 0, r.uniform(0, 3)))], y + 0.95)


# ---------------------------------------------------------------- rocky slopes
def slope_runs(tiles):
    """Like water.cliff_runs, for slope tiles: (x0, x1, y_top, y_bottom) segments."""
    H, W = len(tiles), len(tiles[0])
    cols = {}
    for x in range(W):
        y = 0
        while y < H:
            if tiles[y][x] == SLOPE:
                y0 = y
                while y + 1 < H and tiles[y + 1][x] == SLOPE:
                    y += 1
                cols.setdefault((y0, y), []).append(x)
            y += 1
    segs = []
    for (y0, y1), xs in cols.items():
        xs.sort()
        s = xs[0]
        for a, b in zip(xs, xs[1:] + [None]):
            if b != a + 1:
                segs.append((s, a + 1, y0, y1))
                if b is not None:
                    s = b
    return segs


def slope_face(seg, seed, closed_left, closed_right):
    """A steep bank of earth and broken rock rising to the north, lower and more slumped than a cliff:
    the face leans well back, its foot spreads out, and stones stick out of it all over."""
    x0, x1, y0, y1 = seg
    rows = y1 - y0 + 1
    h = rows * math.sqrt(2) * 0.8 + 0.05
    base_y = -(y1 + 1) * K + 0.15
    r = random.Random(seed)
    ph = [r.uniform(0, 6.28) for _ in range(8)]
    ext0 = 0.0 if closed_left else 0.5
    ext1 = 0.0 if closed_right else 0.5
    xa, xb = x0 - ext0, x1 + ext1
    NX = max(16, int((xb - xa) * 16)); NZ = max(12, int(h * 14))
    verts, faces = [], []
    for j in range(NZ + 1):
        t = j / NZ
        z = t * h
        for i in range(NX + 1):
            x = xa + (xb - xa) * i / NX
            out = 0.2 * math.sin(x * 1.1 + ph[0]) * (0.6 + 0.4 * math.sin(z * 1.3 + ph[1])) + 0.1 * math.sin(x * 2.7 + ph[2])
            back = 0.55 * t * rows + 0.25 * t * t * rows   # leans well back: a slope, not a wall
            e = 0.0
            if not closed_left and x < x0 + 0.5:
                e = min(1.0, ((x0 + 0.5 - x) / (0.5 + ext0)) ** 1.4)
            if not closed_right and x > x1 - 0.5:
                e = max(e, min(1.0, ((x - (x1 - 0.5)) / (0.5 + ext1)) ** 1.4))
            verts.append((x, base_y + back - out + e * 0.9, z * (1 - e * 0.8)))
    for j in range(NZ):
        for i in range(NX):
            a = j * (NX + 1) + i
            faces.append((a, a + 1, a + NX + 2, a + NX + 1))
    top = len(verts)
    for i in range(NX + 1):
        x, y, z = verts[NZ * (NX + 1) + i]
        verts.append((x, y + 0.35, z + 0.03))
    for i in range(NX):
        a = NZ * (NX + 1) + i
        faces.append((a, a + 1, top + i + 1, top + i))
    bank = tex_mat("slopebank", "#857868", "#3e362c", rough=0.95, scale=9, var=0.9, bump=2.0, bump_scale=30)
    o = mesh_from("slope_%d_%d" % (x0, y1), verts, faces, None, bank)
    lip = tex_mat("cliffturf", "#3a6424", "#24401a", rough=0.95, scale=30, var=0.6, bump=0.8, bump_scale=60)
    o.data.materials.append(lip)
    for p in o.data.polygons:
        if p.index >= NX * NZ:
            p.material_index = 1
    t1 = bpy.data.textures.new("slopeclouds%d" % seed, 'CLOUDS'); t1.noise_scale = 0.5; t1.noise_depth = 3
    d1 = o.modifiers.new("lumps", 'DISPLACE'); d1.texture = t1; d1.strength = -0.45; d1.direction = 'Y'; d1.mid_level = 0.5
    d1.texture_coords = 'GLOBAL'
    objs = [o]
    # stones bedded in the face, biggest low down where they have rolled
    m = rock_mat()
    n = int((x1 - x0) * rows * 7)
    for k in range(n):
        u = r.random()
        t = r.random() ** 1.4
        x = x0 + 0.1 + u * (x1 - x0 - 0.2)
        e = 0.0
        if not closed_left and x < x0 + 0.5:
            e = (x0 + 0.5 - x) / 0.5
        if not closed_right and x > x1 - 0.5:
            e = max(e, (x - (x1 - 0.5)) / 0.5)
        z = t * h * (1 - e * 0.8)
        yb = base_y + (0.55 * t * rows + 0.25 * t * t * rows) + e * 0.9 - 0.05
        s = r.uniform(0.1, 0.22) * (1.5 - t * 0.7)
        objs.append(kit.crag((x, yb, z), s, m, scale=(1.2, 0.8, 0.9), seed=seed * 100 + k, facets=0.3,
                             rot=(r.uniform(-0.3, 0.3), r.uniform(-0.3, 0.3), r.uniform(0, 3))))
    return objs
