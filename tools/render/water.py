"""Water and terrain for map3d.py: ponds, streams, fords, cliffs and waterfalls.

Tiles:
    ~  still water (ponds, lakes, the mill pool): calm, reeds and lily pads along the banks
    -  flowing water (streams, rivers): current streaks, stones and foam along the banks
    ,  ford: ankle-deep water over gravel you can wade through
    ^  cliff: a rock face one tile tall per row (stack rows for a taller face); the ground above it
       reads as higher ground
    v  waterfall: a cliff tile with water pouring over it (put flowing water above and below it)

The numpy half (fields) works out where the water is, how deep it is and which way it flows; the
Blender half builds the riverbed, the water surface, the banks, the cliffs and the falls. Water flows
away from waterfalls, or else from the map edge named by the map's "flow_from" (north by default).
fx_image() writes the picture the game uses to make the water shimmer and the falls run.
"""
import math, os, random
import numpy as np

# water looks to compare (WATER=name): how much sky the surface shows and what the water tints the bed
STYLES = {
    "clear": dict(sky="#8aa2a8", tint="#b8d0c6", sheen=(0.3, 0.12), deep=("#16261f", "#1e3028")),
    "deep": dict(sky="#6a8288", tint="#9cb8a8", sheen=(0.22, 0.07), deep=("#101c16", "#16241c")),
    "brown": dict(sky="#7a8c88", tint="#b8b89c", sheen=(0.22, 0.08), deep=("#1e1c12", "#2a2618")),
}
STYLE = STYLES[os.environ.get("WATER", "deep")]

STILL, FLOW, FORD, CLIFF, FALL = "~", "-", ",", "^", "v"
WET = STILL + FLOW + FORD


def _shift(a, dy, dx, fill):
    out = np.full_like(a, fill)
    H, W = a.shape
    ys, yd = (slice(dy, H), slice(0, H - dy)) if dy >= 0 else (slice(0, H + dy), slice(-dy, H))
    xs, xd = (slice(dx, W), slice(0, W - dx)) if dx >= 0 else (slice(0, W + dx), slice(-dx, W))
    out[ys, xs] = a[yd, xd]
    return out


def distance_inside(inside, limit):
    """Pixels from each inside pixel to the nearest outside one (counted up to limit)."""
    d = np.zeros(inside.shape, np.float32)
    cur = inside.copy()
    for _ in range(limit):
        if not cur.any():
            break
        d += cur
        cur = cur & _shift(cur, 1, 0, True) & _shift(cur, -1, 0, True) & _shift(cur, 0, 1, True) & _shift(cur, 0, -1, True)
    return d


def _sample(a, y, x):
    H, W = a.shape
    return a[np.clip(y.astype(np.int32), 0, H - 1), np.clip(x.astype(np.int32), 0, W - 1)]


def lic(noise, ty, tx, steps=14):
    """Line integral convolution: smears noise along the flow so it reads as current streaks."""
    H, W = noise.shape
    y0, x0 = np.mgrid[0:H, 0:W].astype(np.float32)
    acc = noise.copy()
    n = 1
    for sgn in (1, -1):
        y, x = y0.copy(), x0.copy()
        for _ in range(steps):
            dy, dx = _sample(ty, y, x), _sample(tx, y, x)
            y += dy * sgn; x += dx * sgn
            acc += _sample(noise, y, x)
            n += 1
    return acc / n


def fields(tiles, R, wob, blur, mask, flow_from="north"):
    H, W = len(tiles), len(tiles[0])
    still_h, flow_h, ford_h, fall_h = mask(STILL), mask(FLOW), mask(FORD), mask(FALL)
    wet_h = np.maximum.reduce([still_h, flow_h, ford_h])
    wet = np.clip((blur(wet_h, 7) - 0.45 + wob * 1.1) * 4 + 0.5, 0, 1)
    inside = wet > 0.5
    dist = distance_inside(inside, 40)
    deep = 1 - np.exp(-dist / 9.0)
    fordsoft = np.clip(blur(ford_h, 6) * 1.4, 0, 1)
    depth = deep * (1 - fordsoft) + np.minimum(deep, 0.14) * fordsoft
    moving = np.clip(blur(np.maximum.reduce([flow_h, ford_h, fall_h]), 10) * 1.6, 0, 1) * np.clip(1 - blur(still_h, 6) * 1.2, 0, 1)

    # downstream: breadth-first from the sources (below a waterfall, else the upstream map edge)
    pot = np.full((H, W), -1.0)
    q = []
    for y in range(H):
        for x in range(W):
            if tiles[y][x] in WET and ((y > 0 and tiles[y - 1][x] == FALL) or
                    (y == 0 and flow_from == "north") or (y == H - 1 and flow_from == "south") or
                    (x == 0 and flow_from == "west") or (x == W - 1 and flow_from == "east")):
                pot[y, x] = 0; q.append((x, y))
    i = 0
    while i < len(q):
        x, y = q[i]; i += 1
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < W and 0 <= ny < H and pot[ny, nx] < 0 and tiles[ny][nx] in WET + "b":
                pot[ny, nx] = pot[y, x] + 1; q.append((nx, ny))
    potp = np.repeat(np.repeat(np.where(pot < 0, np.nan, pot), R, 0), R, 1).astype(np.float32)
    known = ~np.isnan(potp)
    potp = np.where(known, potp, 0)
    pw = blur(known.astype(np.float32), 16)
    potp = blur(potp, 16) / np.maximum(pw, 1e-3)
    py_, px_ = np.gradient(potp)
    # along the banks: the tangent of the water's edge, pointed downstream
    S = blur(wet_h, 12)
    gy, gx = np.gradient(S)
    ty, tx = gx, -gy
    m = np.hypot(tx, ty)
    ok = m > 1e-4
    ty = np.where(ok, ty / np.maximum(m, 1e-6), py_); tx = np.where(ok, tx / np.maximum(m, 1e-6), px_)
    sgn = np.sign(tx * px_ + ty * py_); sgn[sgn == 0] = 1
    ty, tx = ty * sgn, tx * sgn
    # in mid-river, blend toward the downstream direction itself
    pm = np.hypot(px_, py_) + 1e-6
    k = np.clip(1 - m / (m.max() + 1e-6) * 3, 0, 1)
    ty = ty * (1 - k) + py_ / pm * k; tx = tx * (1 - k) + px_ / pm * k
    n = np.hypot(tx, ty) + 1e-6
    ty, tx = ty / n, tx / n

    rng = np.random.default_rng(5)
    noise = blur(rng.random(wet.shape).astype(np.float32), 1)
    streak = lic(noise, ty, tx, 14)
    streak = (streak - streak.mean()) / (streak.std() + 1e-6)
    still_rip = blur(blur(rng.random(wet.shape).astype(np.float32), 6), 6)
    still_rip = (still_rip - still_rip.mean()) / (still_rip.std() + 1e-6)
    ripple = streak * moving + still_rip * (1 - moving) * 0.5
    # the bank and trees to the north reflect as a darker band along the north shore
    land_n = 1 - _shift((wet > 0.5).astype(np.float32), 14, 0, 1)
    northbank = np.clip(blur(land_n, 5) * 1.5, 0, 1) * inside
    shore = np.clip(1 - dist / 5.0, 0, 1) * inside
    foam = np.clip((streak * 0.5 + 0.1) * np.clip(moving * 1.4 - 0.4, 0, 1) * (shore * 0.45 + np.clip(1 - depth * 2.5, 0, 1) * 0.3) * (1 - fordsoft * 0.8), 0, 1)
    below_fall = np.clip(blur(_shift(fall_h, 10, 0, 0), 7) * 2.0 - 0.4, 0, 1) * inside
    foam = np.maximum(foam, below_fall * np.clip(streak * 0.5 + 0.55, 0, 1))
    return dict(wet=wet, inside=inside, depth=depth, moving=moving, ty=ty, tx=tx, streak=streak,
                ripple=ripple, foam=foam, northbank=northbank, shore=shore, below_fall=below_fall)


# ---------------------------------------------------------------- Blender half

def water_material(bpy, to_image, f, lin):
    """The water's surface over the bed: see-through, with a sky sheen that breaks into current
    streaks and ripples, sun glints, and white foam where the current breaks. The bed below already
    carries the depth (pale gravel in the shallows, dark green-brown in the deep)."""
    m = bpy.data.materials.new("water")
    m.use_nodes = True
    m.blend_method = 'BLEND' if hasattr(m, "blend_method") else None
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != 'OUTPUT_MATERIAL':
            nt.nodes.remove(n)
    out = nt.nodes["Material Output"]
    uv = nt.nodes.new("ShaderNodeUVMap")

    def img(name, a):
        im = bpy.data.images.new(name, a.shape[1], a.shape[0], alpha=False, float_buffer=True)
        im.colorspace_settings.name = 'Non-Color'      # data, not color: set before the pixels
        px = np.ones((a.shape[0], a.shape[1], 4), dtype=np.float32)
        px[..., 0] = px[..., 1] = px[..., 2] = a[::-1]
        im.pixels = px.ravel()
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = im; t.extension = 'EXTEND'
        nt.links.new(uv.outputs[0], t.inputs[0])
        return t.outputs[0]

    def math_(op, *args):
        clamp = len(args) == 3 and op != 'MULTIPLY_ADD' or len(args) == 4
        if clamp:
            args = args[:-1]
        n = nt.nodes.new("ShaderNodeMath"); n.operation = op; n.use_clamp = clamp
        for i, v in enumerate(args):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                nt.links.new(v, n.inputs[i])
        return n.outputs[0]
    rip = img("ripple", np.clip(f["ripple"] * 0.2 + 0.5, 0, 1))
    foam = img("foam", f["foam"])
    wet = img("wetalpha", np.clip((f["wet"] - 0.42) * 7 + 0.5, 0, 1))
    dep = img("depthw", np.clip(f["depth"] * 1.6, 0, 1))
    bump = nt.nodes.new("ShaderNodeBump"); bump.inputs["Strength"].default_value = 0.6
    bump.inputs["Distance"].default_value = 0.03
    nt.links.new(rip, bump.inputs["Height"])
    fine = nt.nodes.new("ShaderNodeTexNoise"); fine.inputs["Scale"].default_value = 70; fine.inputs["Detail"].default_value = 3
    bump2 = nt.nodes.new("ShaderNodeBump"); bump2.inputs["Strength"].default_value = 0.12
    nt.links.new(fine.outputs["Fac"], bump2.inputs["Height"]); nt.links.new(bump.outputs["Normal"], bump2.inputs["Normal"])
    nrm = bump2.outputs["Normal"]
    gl = nt.nodes.new("ShaderNodeBsdfGlossy")
    gl.inputs["Color"].default_value = (*lin("#c4d8e0"), 1)
    gl.inputs["Roughness"].default_value = 0.04
    nt.links.new(nrm, gl.inputs["Normal"])
    fb = nt.nodes.new("ShaderNodeBsdfDiffuse")
    fb.inputs["Color"].default_value = (*lin("#e6ebe4"), 1)
    fn = nt.nodes.new("ShaderNodeTexNoise"); fn.inputs["Scale"].default_value = 70; fn.inputs["Detail"].default_value = 6
    fr = nt.nodes.new("ShaderNodeMapRange"); fr.inputs["From Min"].default_value = 0.3; fr.inputs["From Max"].default_value = 0.7
    nt.links.new(fn.outputs["Fac"], fr.inputs["Value"])
    foamf = math_('MULTIPLY', math_('MULTIPLY', foam, fr.outputs["Result"]), 2.2, True)
    # the sky's sheen: a soft blue-grey light that the ripples and current streaks break up
    sky = nt.nodes.new("ShaderNodeEmission")
    sky.inputs["Color"].default_value = (*lin(STYLE["sky"]), 1); sky.inputs["Strength"].default_value = float(__import__("os").environ.get("SKYS", "1.0"))
    lw = nt.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.5
    nt.links.new(nrm, lw.inputs["Normal"])
    sheen = math_('MULTIPLY_ADD', rip, 0.9, -0.12)
    sheen = math_('ADD', sheen, math_("MULTIPLY", lw.outputs["Fresnel"], 0.3), True)
    sheen = math_('ADD', sheen, math_('MULTIPLY_ADD', fine.outputs["Fac"], 0.6, -0.3))
    nb = img("northbank", f["northbank"])
    sheen = math_('MULTIPLY', sheen, math_('MULTIPLY_ADD', nb, -0.75, 1.0))
    sheen = math_('MULTIPLY', sheen, math_('MULTIPLY_ADD', dep, STYLE["sheen"][0], STYLE["sheen"][1]), True)   # clear in the shallows
    tint = nt.nodes.new("ShaderNodeBsdfTransparent")
    tint.inputs["Color"].default_value = (*lin(STYLE["tint"]), 1)
    body = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(sheen, body.inputs[0]); nt.links.new(tint.outputs[0], body.inputs[1]); nt.links.new(sky.outputs[0], body.inputs[2])
    glint = nt.nodes.new("ShaderNodeAddShader")       # sun glints on the ripples
    gw = nt.nodes.new("ShaderNodeMixShader"); gw.inputs[0].default_value = 0.07
    tr0 = nt.nodes.new("ShaderNodeBsdfTransparent"); tr0.inputs["Color"].default_value = (0, 0, 0, 1)
    nt.links.new(tr0.outputs[0], gw.inputs[1]); nt.links.new(gl.outputs[0], gw.inputs[2])
    nt.links.new(body.outputs[0], glint.inputs[0]); nt.links.new(gw.outputs[0], glint.inputs[1])
    top = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(foamf, top.inputs[0]); nt.links.new(glint.outputs[0], top.inputs[1]); nt.links.new(fb.outputs[0], top.inputs[2])
    tint2 = nt.nodes.new("ShaderNodeBsdfTransparent")
    surf = nt.nodes.new("ShaderNodeMixShader")       # fades out at the very edge of the water
    nt.links.new(wet, surf.inputs[0]); nt.links.new(tint2.outputs[0], surf.inputs[1]); nt.links.new(top.outputs[0], surf.inputs[2])
    clear = nt.nodes.new("ShaderNodeBsdfTransparent")
    shore = nt.nodes.new("ShaderNodeMixShader")      # outside the water: nothing at all
    nt.links.new(math_('GREATER_THAN', wet, 0.01), shore.inputs[0]); nt.links.new(clear.outputs[0], shore.inputs[1]); nt.links.new(surf.outputs[0], shore.inputs[2])
    lp = nt.nodes.new("ShaderNodeLightPath")
    final = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(lp.outputs["Is Shadow Ray"], final.inputs[0])
    nt.links.new(shore.outputs[0], final.inputs[1]); nt.links.new(clear.outputs[0], final.inputs[2])
    nt.links.new(final.outputs[0], out.inputs[0])
    return m


def water_plane(bpy, W, H, K, z, material):
    bpy.ops.mesh.primitive_plane_add(size=1)
    p = bpy.context.object
    p.name = "water_surface"
    p.scale = (W + 6, (H + 6) * K, 1)
    bpy.ops.object.transform_apply(scale=True)
    p.location = (W / 2, -H / 2 * K, z)
    for loop in p.data.loops:
        v = p.data.vertices[loop.vertex_index].co
        p.data.uv_layers.active.data[loop.index].uv = ((v.x + W / 2) / W, (v.y + H / 2 * K) / (H * K))
    p.data.materials.append(material)
    p["water"] = True
    return p


def bed_colors(nt, ramp, mix, img_node, to_image, f, col):
    """Ground color under the water: dark wet mud at the water's edge, pale gravel in the shallows and
    fords, then silt going dark green-brown as the water deepens."""
    gravel, _ = ramp(40, "#5a5242", "#857a62", 8)
    silt, _ = ramp(5, "#5a5236", "#6e6440", 6)
    shallow = mix(img_node(to_image("moving", np.clip(f["moving"] * 0.8, 0, 1))), silt, gravel)
    mid_c, _ = ramp(4, "#3a4a32", "#46543a", 4)
    deep_c, _ = ramp(3, STYLE["deep"][0], STYLE["deep"][1], 4)
    d = f["depth"]
    bed = mix(img_node(to_image("depth1", np.clip(d * 2.4, 0, 1))), shallow, mid_c)
    bed = mix(img_node(to_image("depth2", np.clip((d - 0.35) * 1.8, 0, 1))), bed, deep_c)
    mud, _ = ramp(9, "#3e3222", "#5a4a32", 8)
    edge = np.clip(1 - np.abs(f["wet"] - 0.45) * 3.2, 0, 1)
    col = mix(img_node(to_image("wetmud", np.clip(edge * 0.85, 0, 1))), col, mud)
    wetbed = np.clip(f["wet"] * 2.0 - 0.7, 0, 1)
    return mix(img_node(to_image("wetbed", wetbed)), col, bed)


def reed(bpy, mesh_from, vcol_mat, lin, name, seed, n=14, height=0.9):
    r = random.Random(seed)
    verts, faces, cols = [], [], []
    pal = ["#4a6a2a", "#5e7a30", "#6f8a3a", "#8a8a48", "#9a8c50"]
    for i in range(n):
        a = r.uniform(0, math.tau); lean = r.uniform(0.05, 0.3); h = height * r.uniform(0.6, 1.1)
        w = r.uniform(0.012, 0.022); bx, by = r.gauss(0, 0.08), r.gauss(0, 0.08)
        dx, dy = math.cos(a), math.sin(a)
        px, py = -dy * w, dx * w
        mid = (bx + dx * lean * h * 0.3, by + dy * lean * h * 0.3, h * 0.6)
        tip = (bx + dx * lean * h, by + dy * lean * h, h)
        k = len(verts)
        verts += [(bx - px, by - py, 0), (bx + px, by + py, 0),
                  (mid[0] + px * 0.6, mid[1] + py * 0.6, mid[2]), (mid[0] - px * 0.6, mid[1] - py * 0.6, mid[2]), tip]
        faces += [(k, k + 1, k + 2, k + 3), (k + 3, k + 2, k + 4)]
        c = r.choice(pal)
        cols += [tuple(v * 0.5 for v in lin(c)), lin(c)]
        if r.random() < 0.22:   # a cattail head on a straight stalk
            hh = h * 1.05; cw = 0.03
            k = len(verts)
            verts += [(bx - cw, by, hh * 0.72), (bx + cw, by, hh * 0.72), (bx + cw, by, hh * 0.92), (bx - cw, by, hh * 0.92),
                      (bx, by - cw, hh * 0.72), (bx, by + cw, hh * 0.72), (bx, by + cw, hh * 0.92), (bx, by - cw, hh * 0.92)]
            faces += [(k, k + 1, k + 2, k + 3), (k + 4, k + 5, k + 6, k + 7)]
            cols += [lin("#4a2e1a"), lin("#5a3820")]
    return mesh_from(name, verts, faces, cols, vcol_mat("reedmat", rough=0.75))


def lily(bpy, mesh_from, vcol_mat, lin, name, x, y, z, r, seed):
    rr = random.Random(seed)
    notch = rr.uniform(0, math.tau)
    verts = [(x, y, z)]
    faces, cols = [], []
    N = 14
    for i in range(N + 1):
        a = notch + 0.35 + (math.tau - 0.7) * i / N
        verts.append((x + math.cos(a) * r, y + math.sin(a) * r, z))
    for i in range(N):
        faces.append((0, i + 1, i + 2))
        cols.append(lin(rr.choice(["#3e6a2a", "#4a7a30", "#56862e"])))
    objs = [mesh_from(name, verts, faces, cols, vcol_mat("lilymat", rough=0.4))]
    return objs


def cliff_runs(tiles):
    """Vertical runs of cliff tiles per column, merged into segments: (x0, x1, y_top, y_bottom)."""
    H, W = len(tiles), len(tiles[0])
    cols = {}
    for x in range(W):
        y = 0
        while y < H:
            if tiles[y][x] in CLIFF + FALL:
                y0 = y
                while y + 1 < H and tiles[y + 1][x] in CLIFF + FALL:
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


def rock_mat(bpy, lin):
    """Weathered cliff rock: layered strata, dark cracks, lichen, and moss on whatever faces up."""
    m = bpy.data.materials.get("cliffrock")
    if m:
        return m
    m = bpy.data.materials.new("cliffrock"); m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = 0.9
    tc = nt.nodes.new("ShaderNodeTexCoord")
    def node(t, **kw):
        n = nt.nodes.new(t)
        for k, v in kw.items():
            n.inputs[k].default_value = v
        return n
    def L(a, b_):
        nt.links.new(a, b_)
    def ramp(fac, stops):
        r = nt.nodes.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position, r.color_ramp.elements[0].color = stops[0][0], (*lin(stops[0][1]), 1)
        r.color_ramp.elements[1].position, r.color_ramp.elements[1].color = stops[-1][0], (*lin(stops[-1][1]), 1)
        for p_, c in stops[1:-1]:
            e = r.color_ramp.elements.new(p_); e.color = (*lin(c), 1)
        L(fac, r.inputs[0])
        return r.outputs[0]
    def mixc(fac, a, c, blend='MIX'):
        n = nt.nodes.new("ShaderNodeMix"); n.data_type = 'RGBA'; n.blend_type = blend
        if isinstance(fac, float):
            n.inputs["Factor"].default_value = fac
        else:
            L(fac, n.inputs["Factor"])
        L(a, n.inputs[6]); L(c, n.inputs[7])
        return n.outputs[2]
    # strata: wavy horizontal bands
    wave = node("ShaderNodeTexWave", Scale=2.2, Distortion=5.0, Detail=4.0)
    wave.bands_direction = 'Z'
    L(tc.outputs["Object"], wave.inputs["Vector"])
    big = node("ShaderNodeTexNoise", Scale=1.6, Detail=8.0, Roughness=0.6)
    L(tc.outputs["Object"], big.inputs["Vector"])
    base = ramp(big.outputs["Fac"], [(0.3, "#5a564c"), (0.5, "#878070"), (0.7, "#a49a86")])
    band = ramp(wave.outputs["Fac"], [(0.0, "#6a6254"), (1.0, "#b0a690")])
    col = mixc(0.35, base, band, 'OVERLAY')
    # cracks: dark voronoi edges
    vmap = nt.nodes.new("ShaderNodeMapping"); vmap.inputs["Scale"].default_value = (2.2, 2.2, 0.45)
    L(tc.outputs["Object"], vmap.inputs["Vector"])
    warp = node("ShaderNodeTexNoise", Scale=2.0, Detail=4.0)
    L(tc.outputs["Object"], warp.inputs["Vector"])
    vadd = nt.nodes.new("ShaderNodeVectorMath"); vadd.operation = 'MULTIPLY_ADD'
    L(warp.outputs["Color"], vadd.inputs[0]); vadd.inputs[1].default_value = (0.35, 0.35, 0.35); L(vmap.outputs[0], vadd.inputs[2])
    vor = nt.nodes.new("ShaderNodeTexVoronoi"); vor.feature = 'DISTANCE_TO_EDGE'; vor.inputs["Scale"].default_value = 1.3
    L(vadd.outputs[0], vor.inputs["Vector"])
    crack = node("ShaderNodeMapRange", **{"From Min": 0.0, "From Max": 0.018, "To Min": 0.6, "To Max": 0.0})
    L(vor.outputs["Distance"], crack.inputs["Value"])
    dark = node("ShaderNodeRGB"); dark.outputs[0].default_value = (*lin("#2a2620"), 1)
    col = mixc(crack.outputs["Result"], col, dark.outputs[0])
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion"); ao.inputs["Distance"].default_value = 0.35
    aof = node("ShaderNodeMapRange", **{"From Min": 0.3, "From Max": 1.0, "To Min": 0.45, "To Max": 1.0})
    L(ao.outputs["AO"], aof.inputs["Value"])
    col = mixc(1.0, col, aof.outputs["Result"], 'MULTIPLY')
    # pale lichen blotches and moss where the rock faces the sky
    lich = node("ShaderNodeTexNoise", Scale=9.0, Detail=6.0)
    L(tc.outputs["Object"], lich.inputs["Vector"])
    lf = node("ShaderNodeMapRange", **{"From Min": 0.62, "From Max": 0.7, "To Min": 0.0, "To Max": 0.5})
    L(lich.outputs["Fac"], lf.inputs["Value"])
    lc = node("ShaderNodeRGB"); lc.outputs[0].default_value = (*lin("#b8b48c"), 1)
    col = mixc(lf.outputs["Result"], col, lc.outputs[0])
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ"); L(geo.outputs["Normal"], sep.inputs[0])
    mn = node("ShaderNodeTexNoise", Scale=6.0, Detail=8.0)
    L(tc.outputs["Object"], mn.inputs["Vector"])
    up = nt.nodes.new("ShaderNodeMath"); up.operation = 'MULTIPLY_ADD'
    L(sep.outputs["Z"], up.inputs[0]); up.inputs[1].default_value = 1.6
    L(mn.outputs["Fac"], up.inputs[2])
    mf = node("ShaderNodeMapRange", **{"From Min": 0.9, "From Max": 1.3, "To Min": 0.0, "To Max": 1.0})
    L(up.outputs[0], mf.inputs["Value"])
    moss = ramp(mn.outputs["Fac"], [(0.3, "#2e4a1c"), (0.7, "#5a7a30")])
    col = mixc(mf.outputs["Result"], col, moss)
    L(col, b.inputs["Base Color"])
    hb = nt.nodes.new("ShaderNodeMath"); hb.operation = 'ADD'
    L(big.outputs["Fac"], hb.inputs[0]); L(crack.outputs["Result"], hb.inputs[1])
    fine = node("ShaderNodeTexNoise", Scale=40.0, Detail=10.0, Roughness=0.7)
    L(tc.outputs["Object"], fine.inputs["Vector"])
    hb2 = nt.nodes.new("ShaderNodeMath"); hb2.operation = 'MULTIPLY_ADD'
    L(fine.outputs["Fac"], hb2.inputs[0]); hb2.inputs[1].default_value = 0.5; L(hb.outputs[0], hb2.inputs[2])
    bm = node("ShaderNodeBump", Strength=1.0, Distance=0.12)
    L(hb2.outputs[0], bm.inputs["Height"]); L(bm.outputs["Normal"], b.inputs["Normal"])
    return m


def cliff_face(bpy, mesh_from, tex_mat, K, seg, seed, closed_left, closed_right, falls=(), lin=None):
    """A weathered rock face standing on the south edge of its rows, as tall on screen as the rows.
    Columns in falls are worn back into a notch for the water to pour through."""
    x0, x1, y0, y1 = seg
    rows = y1 - y0 + 1
    h = rows * math.sqrt(2) + 0.08
    base_y = -(y1 + 1) * K + 0.1
    r = random.Random(seed)
    ph = [r.uniform(0, 6.28) for _ in range(8)]
    ext0 = 0.0 if closed_left else 0.5
    ext1 = 0.0 if closed_right else 0.5
    xa, xb = x0 - ext0, x1 + ext1
    NX = max(16, int((xb - xa) * 18)); NZ = max(16, int(h * 18))
    verts, faces = [], []
    for j in range(NZ + 1):
        t = j / NZ
        z = t * h
        for i in range(NX + 1):
            x = xa + (xb - xa) * i / NX
            # big buttresses and bays; finer detail comes from the displacement below
            out = 0.16 * math.sin(x * 1.3 + ph[0]) * (0.6 + 0.4 * math.sin(z * 1.1 + ph[1])) + 0.08 * math.sin(x * 3.1 + ph[2])
            back = 0.12 * t + 0.22 * t * t      # leans back toward the top
            notch = 0.0
            for fx in falls:
                d = abs(x - (fx + 0.5))
                notch = max(notch, 0.3 * max(0.0, 1 - d / 0.9) ** 1.5)
            e = 0.0
            if not closed_left and x < x0 + 0.4:
                e = min(1.0, ((x0 + 0.4 - x) / (0.4 + ext0)) ** 1.6)
            if not closed_right and x > x1 - 0.4:
                e = max(e, min(1.0, ((x - (x1 - 0.4)) / (0.4 + ext1)) ** 1.6))
            verts.append((x, base_y + back - out + notch + e * 0.9, z * (1 - e * 0.65)))
    for j in range(NZ):
        for i in range(NX):
            a = j * (NX + 1) + i
            faces.append((a, a + 1, a + NX + 2, a + NX + 1))
    top = len(verts)
    for i in range(NX + 1):
        x, y, z = verts[NZ * (NX + 1) + i]
        verts.append((x, y + 0.3, z + 0.04))
    for i in range(NX):
        a = NZ * (NX + 1) + i
        faces.append((a, a + 1, top + i + 1, top + i))
    o = mesh_from("cliff_%d_%d" % (x0, y1), verts, faces, None, rock_mat(bpy, lin))
    lip = tex_mat("cliffturf", "#3a6424", "#24401a", rough=0.95, scale=30, var=0.6, bump=0.8, bump_scale=60)
    o.data.materials.append(lip)
    for p in o.data.polygons:
        if p.index >= NX * NZ:
            p.material_index = 1
    # rough the rock up: broad lumps, then blocky fractures
    t1 = bpy.data.textures.new("cliffclouds%d" % seed, 'CLOUDS'); t1.noise_scale = 0.45; t1.noise_depth = 4
    d1 = o.modifiers.new("lumps", 'DISPLACE'); d1.texture = t1; d1.strength = -0.5; d1.direction = 'Y'; d1.mid_level = 0.5
    t2 = bpy.data.textures.new("cliffvor%d" % seed, 'VORONOI'); t2.noise_scale = 0.5; t2.distance_metric = 'DISTANCE'
    d2 = o.modifiers.new("blocks", 'DISPLACE'); d2.texture = t2; d2.strength = -0.3; d2.direction = 'Y'; d2.mid_level = 0.5
    for d in (d1, d2):
        d.texture_coords = 'GLOBAL'
    return o, h, base_y


def waterfall(bpy, mesh_from, lin, K, xa, xb, h, base_y, seed):
    """A curtain of falling water over the cliff from column xa to xb, white where it breaks."""
    verts, faces = [], []
    NX, NZ = max(8, int((xb - xa) * 10)), 30
    top_y = base_y + 0.34 + 0.3     # behind the lip, in the notch
    for j in range(NZ + 1):
        t = j / NZ
        z = (h + 0.06) * (1 - t) - 0.01
        # water shoots out over the lip, then drops along a curve
        y = top_y - 0.75 * t ** 0.55 - 0.02
        for i in range(NX + 1):
            u = i / NX
            xx = xa + 0.06 + (xb - xa - 0.12) * u + 0.03 * math.sin(t * 11 + u * 7) * t
            verts.append((xx, y - 0.06 * math.sin(u * math.pi) - 0.03 * math.sin(u * 23 + t * 5), z))
    for j in range(NZ):
        for i in range(NX):
            a = j * (NX + 1) + i
            faces.append((a, a + 1, a + NX + 2, a + NX + 1))
    m = bpy.data.materials.get("fallwater")
    if not m:
        m = bpy.data.materials.new("fallwater"); m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        tc = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (14, 14, 0.5)
        nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
        n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 1.5; n.inputs["Detail"].default_value = 10
        n.inputs["Roughness"].default_value = 0.65
        nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
        rmp = nt.nodes.new("ShaderNodeValToRGB")
        rmp.color_ramp.elements[0].position = 0.42; rmp.color_ramp.elements[1].position = 0.62
        rmp.color_ramp.elements[0].color = (*lin("#2a4642"), 1); rmp.color_ramp.elements[1].color = (*lin("#dfe8e4"), 1)
        nt.links.new(n.outputs["Fac"], rmp.inputs[0])
        # whiter toward the bottom, where it has broken up
        sep = nt.nodes.new("ShaderNodeSeparateXYZ"); nt.links.new(tc.outputs["Object"], sep.inputs[0])
        fz = nt.nodes.new("ShaderNodeMapRange"); fz.inputs["From Min"].default_value = h * 0.3; fz.inputs["From Max"].default_value = -0.1
        nt.links.new(sep.outputs["Z"], fz.inputs["Value"])
        wm = nt.nodes.new("ShaderNodeMix"); wm.data_type = 'RGBA'
        nt.links.new(fz.outputs["Result"], wm.inputs["Factor"]); nt.links.new(rmp.outputs[0], wm.inputs[6])
        wm.inputs[7].default_value = (*lin("#e8eee8"), 1)
        nt.links.new(wm.outputs[2], b.inputs["Base Color"])
        b.inputs["Roughness"].default_value = 0.15
        b.inputs["Emission Color"].default_value = (*lin("#d8e6e2"), 1)
        b.inputs["Emission Strength"].default_value = 0.05
        bm = nt.nodes.new("ShaderNodeBump"); bm.inputs["Strength"].default_value = 0.7
        nt.links.new(n.outputs["Fac"], bm.inputs["Height"]); nt.links.new(bm.outputs["Normal"], b.inputs["Normal"])
    o = mesh_from("fall_%d_%d" % (xa, xb), verts, faces, None, m)
    o["water"] = True
    return [o]


def fx_image(f, R, mask_render):
    """The game's water picture at 16 px per tile: red = water you can see, green/blue = which way it
    flows (and how fast), alpha = foam and falling water."""
    vis = mask_render
    g = np.clip(0.5 + f["tx"] * 0.5 * (0.15 + f["moving"] * 0.85), 0, 1)
    b = np.clip(0.5 + f["ty"] * 0.5 * (0.15 + f["moving"] * 0.85), 0, 1)
    a = np.clip(np.maximum(f["foam"] * 0.8, f.get("fall", 0) if isinstance(f.get("fall", 0), np.ndarray) else 0), 0, 1)
    return np.dstack([vis, g, b, a])
