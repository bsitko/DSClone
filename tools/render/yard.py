"""Renders the test screen 'Wren's yard': a ground backdrop with baked shadows, plus one
sprite per tall object (so characters can walk behind them). Run with Blender's Python:
    python tools/render/yard.py OUT_DIR
"""
import sys, os, math, random, json
sys.path.insert(0, os.path.dirname(__file__))
import bpy
import numpy as np
from common import *

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith('.py') else '/tmp/yard'
os.makedirs(OUT, exist_ok=True)
random.seed(4)
W, H = 20, 10
s = reset()
sun()

# ---------------------------------------------------------------- materials
dirt = tex_mat("dirt", "#a77b4c", "#6e4a2a", scale=5, var=0.6, bump=0.6, bump_scale=18)
soil = tex_mat("soil", "#6b4426", "#3a2312", scale=6, var=0.7, bump=0.8, grain='Y')
plaster = tex_mat("plaster", "#f1e2c2", "#c9b28a", scale=4, var=0.5, bump=0.35, bump_scale=25)
beam = tex_mat("beam", "#6e4526", "#3b2312", scale=22, grain='X', bump=0.35)
thatch = tex_mat("thatch", "#e6b85c", "#7a5420", scale=140, grain='X', bump=1.6, bump_scale=120)
thatch_dark = tex_mat("thatch_dark", "#c99a48", "#664418", scale=140, grain='X', bump=1.6, bump_scale=120)
stone = tex_mat("stone", "#a39d92", "#6d675e", scale=5, var=0.7, bump=1.2, bump_scale=6)
chimney = brick_mat("chimney", "#9c9282", "#7a7064", "#4a443c", scale=1.0, brick_w=0.36, row_h=0.18, mortar_size=0.025, bump=1.2, irregular=0.1)
found = brick_mat("foundation", "#9c968c", "#7c766c", "#5a554e", scale=1.0, brick_w=0.55, row_h=0.22, mortar_size=0.02, bump=1.0)
wood = tex_mat("wood", "#9a6a3e", "#5a3a1e", scale=18, grain='X', bump=0.5)
door_m = tex_mat("door", "#8a6440", "#4a321c", scale=14, grain='Z', bump=0.6)
shutter = tex_mat("shutter", "#6f8396", "#3e4c5a", scale=14, grain='Z', bump=0.5)
fieldstone = brick_mat("fieldstone", "#a89c88", "#857a6a", "#4e463c", scale=1.0, brick_w=0.42, row_h=0.2,
                       mortar_size=0.025, bump=1.4, irregular=0.12)
oak = tex_mat("oak", "#8a6a48", "#4e3a26", scale=16, grain='X', bump=0.6)
iron = tex_mat("iron", "#3a3633", "#1c1a18", rough=0.5, var=0.4, bump=0.1)
glass = tex_mat("glass", "#2a3c4a", "#141c24", rough=0.15, var=0.4, bump=0)
bark = tex_mat("bark", "#7a5233", "#3e2716", scale=12, grain='Z', bump=0.9)
cabbage = tex_mat("cabbage", "#8cc25a", "#4f8a2e", rough=0.6, scale=9, var=0.7, bump=1.0, bump_scale=10)
cabbage2 = tex_mat("cabbage2", "#a7cf6a", "#5e9a36", rough=0.6, scale=9, var=0.7, bump=1.0, bump_scale=10)
red = tex_mat("red", "#c8322c", "#8a1e1a", rough=0.45, var=0.3, bump=0.05)
brass = tex_mat("brass", "#f0c24a", "#a87a20", rough=0.3, metal=1.0, scale=3, var=0.3, bump=0)
flower_cols = ["#f4d03f", "#ef6f8e", "#fbf7ee", "#9b72d6", "#f08a3c", "#e0403a"]
flowers = [tex_mat("f%d" % i, c, rough=0.6, var=0.2, bump=0) for i, c in enumerate(flower_cols)]
GREENS = ["#2f5e1f", "#3f7a28", "#56962f", "#77b23e", "#9fcd55"]

# ---------------------------------------------------------------- ground with a painted path mask
RES = 512
yy, xx = np.mgrid[0:RES // 2, 0:RES] / np.array([RES // 2 / H, RES / W])[:, None, None]
def blob_path(points, width):
    m = np.zeros(xx.shape)
    for (ax, ay), (bx, by) in zip(points, points[1:]):
        dx, dy = bx - ax, by - ay
        t = np.clip(((xx - ax) * dx + (yy - ay) * dy) / (dx * dx + dy * dy), 0, 1)
        d = np.hypot(xx - (ax + t * dx), yy - (ay + t * dy))
        m = np.maximum(m, np.clip((width - d) / 0.35, 0, 1))
    return m
rng = np.random.default_rng(3)
wobble = sum(np.sin(xx * f + rng.uniform(0, 6)) * np.cos(yy * f * 0.8 + rng.uniform(0, 6)) for f in (1.7, 3.1, 5.3)) * 0.12
path = blob_path([(6.0, 5.4), (6.3, 7.0), (8.5, 8.4), (20.5, 8.7)], 0.85 + wobble)
path = np.maximum(path, blob_path([(6.3, 7.0), (5.0, 10.5)], 0.7 + wobble))
img = bpy.data.images.new("pathmask", RES, RES // 2, alpha=False)
px = np.zeros((RES // 2, RES, 4), dtype=np.float32)
px[..., 0] = px[..., 1] = px[..., 2] = path[::-1]
px[..., 3] = 1
img.pixels = px.ravel()

bpy.ops.mesh.primitive_plane_add(size=1)
ground = bpy.context.object
ground.name = "ground"
ground.scale = (W + 4, (H + 4) * K, 1)
bpy.ops.object.transform_apply(scale=True)
ground.location = (W / 2, -H / 2 * K, 0)
# UVs: map the screen area 0..1
for loop in ground.data.loops:
    v = ground.data.vertices[loop.vertex_index].co
    ground.data.uv_layers.active.data[loop.index].uv = ((v.x + W / 2) / W, (v.y + H / 2 * K) / (H * K))
gm = bpy.data.materials.new("groundmat")
gm.use_nodes = True
nt = gm.node_tree
bsdf = nt.nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = 0.95
uv = nt.nodes.new("ShaderNodeUVMap")
tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img; tex.extension = 'EXTEND'
nt.links.new(uv.outputs[0], tex.inputs[0])
# grass color: two noise layers
gn = nt.nodes.new("ShaderNodeTexNoise"); gn.inputs["Scale"].default_value = 2.5; gn.inputs["Detail"].default_value = 8
gr = nt.nodes.new("ShaderNodeValToRGB")
gr.color_ramp.elements[0].color = (*lin("#557f2a"), 1)
gr.color_ramp.elements[1].color = (*lin("#a3b04c"), 1)
nt.links.new(gn.outputs["Fac"], gr.inputs[0])
dn = nt.nodes.new("ShaderNodeTexNoise"); dn.inputs["Scale"].default_value = 9; dn.inputs["Detail"].default_value = 10
drr = nt.nodes.new("ShaderNodeValToRGB")
drr.color_ramp.elements[0].color = (*lin("#b89a70"), 1)
drr.color_ramp.elements[1].color = (*lin("#e3cfa4"), 1)
nt.links.new(dn.outputs["Fac"], drr.inputs[0])
# ragged edge: path mask + noise
en = nt.nodes.new("ShaderNodeTexNoise"); en.inputs["Scale"].default_value = 14
add = nt.nodes.new("ShaderNodeMath"); add.operation = 'ADD'
nt.links.new(tex.outputs[0], add.inputs[0])
sub = nt.nodes.new("ShaderNodeMath"); sub.operation = 'SUBTRACT'; sub.inputs[1].default_value = 0.5
nt.links.new(en.outputs["Fac"], sub.inputs[0])
mul = nt.nodes.new("ShaderNodeMath"); mul.operation = 'MULTIPLY'; mul.inputs[1].default_value = 0.6
nt.links.new(sub.outputs[0], mul.inputs[0])
nt.links.new(mul.outputs[0], add.inputs[1])
mr = nt.nodes.new("ShaderNodeMapRange"); mr.inputs[1].default_value = 0.4; mr.inputs[2].default_value = 0.6
nt.links.new(add.outputs[0], mr.inputs[0])
mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = 'RGBA'
nt.links.new(mr.outputs[0], mix.inputs["Factor"])
nt.links.new(gr.outputs[0], mix.inputs[6]); nt.links.new(drr.outputs[0], mix.inputs[7])
nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
bn = nt.nodes.new("ShaderNodeBump"); bn.inputs["Strength"].default_value = 0.5
nt.links.new(dn.outputs["Fac"], bn.inputs["Height"]); nt.links.new(bn.outputs["Normal"], bsdf.inputs["Normal"])
ground.data.materials.append(gm)

# grass blades as hair, kept off the path and garden using a vertex-group density
bpy.context.view_layer.objects.active = ground
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.subdivide(number_cuts=120); bpy.ops.object.mode_set(mode='OBJECT')
vg = ground.vertex_groups.new(name="grass")
for v in ground.data.vertices:
    gx = v.co.x + ground.location.x
    gy = -(v.co.y + ground.location.y) / K
    ix = int(np.clip(gx / W * RES, 0, RES - 1)); iy = int(np.clip(gy / H * (RES // 2), 0, RES // 2 - 1))
    w = 1.0 - path[iy, ix]
    if 12.0 < gx < 18.6 and 2.6 < gy < 6.6:
        w = 0.0
    if 2.6 < gx < 9.4 and 2.2 < gy < 5.2:
        w = 0.0
    vg.add([v.index], max(0.0, w), 'REPLACE')
ps = ground.modifiers.new("grass", 'PARTICLE_SYSTEM').particle_system
st = ps.settings
st.type = 'HAIR'
st.count = 36000
st.hair_length = 0.13
st.child_type = 'SIMPLE'
st.rendered_child_count = 5
st.child_radius = 0.07
st.clump_factor = 0.7
st.child_length = 1.0
st.child_length_threshold = 0.3
st.child_percent = 1
st.use_advanced_hair = True
st.factor_random = 0.08
st.brownian_factor = 0.03
st.root_radius = 1.0
st.tip_radius = 0.0
st.radius_scale = 0.012
ps.vertex_group_density = "grass"
ps.vertex_group_length = "grass"
hairm = bpy.data.materials.new("hairgrass"); hairm.use_nodes = True
hb = hairm.node_tree.nodes["Principled BSDF"]
hn = hairm.node_tree.nodes.new("ShaderNodeTexNoise"); hn.inputs["Scale"].default_value = 3
hr = hairm.node_tree.nodes.new("ShaderNodeValToRGB")
hr.color_ramp.elements[0].color = (*lin("#4a7426"), 1); hr.color_ramp.elements[1].color = (*lin("#c2bb62"), 1)
hairm.node_tree.links.new(hn.outputs["Fac"], hr.inputs[0]); hairm.node_tree.links.new(hr.outputs[0], hb.inputs["Base Color"])
hb.inputs["Roughness"].default_value = 0.8
ground.data.materials.append(hairm)
st.material = 2

# ---------------------------------------------------------------- objects (each becomes a sprite)
sprites = {}   # name -> (objects, base tile y)

def W_(tx, ty, z=0.0):
    return tile_to_world(tx, ty, z)

def thatch_roof(cx, cy, length, half, z0, ridge, courses=7, seed=0):
    """Two slopes of overlapping straw courses, each lumpy (displaced) with a ragged lower edge."""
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
                    thatch if c % 2 == 0 else thatch_dark, rot=(sgn * -ang, 0, 0))
            bev = r.modifiers.new("bev", 'BEVEL'); bev.width = 0.12; bev.segments = 3
            sub = r.modifiers.new("sub", 'SUBSURF'); sub.levels = sub.render_levels = 3
            sub.subdivision_type = 'SIMPLE'
            d = r.modifiers.new("disp", 'DISPLACE'); d.texture = lump; d.strength = 0.12; d.mid_level = 0.5
            d2 = r.modifiers.new("rag", 'DISPLACE'); d2.texture = rag; d2.strength = 0.08; d2.direction = 'Y'
            out.append(r)
        # shaggy straw over the courses
        bpy.ops.mesh.primitive_plane_add(size=1)
        pl = bpy.context.object
        pl.scale = (length, slope, 1)
        bpy.ops.object.transform_apply(scale=True)
        pl.location = (cx, cy + sgn * half / 2, (z0 + ridge) / 2 + 0.3)
        pl.rotation_euler = (sgn * -ang, 0, 0)
        assign(pl, thatch)
        straw_hair(pl, int(length * slope * 2600), 0.14, comb=(0, sgn * 0.17, 0), lift=0.15)
        out.append(pl)
    out.append(cyl((cx, cy, ridge + 0.1), 0.1 + 0.03 * courses, length, thatch_dark, rot=(0, math.pi / 2, 0)))
    return out

# Cottage: tiles x 3..9, front wall at y=4.8
parts = []
x0, x1, yb, yf = 3.0, 9.0, 2.8, 4.8
wh = 2.8
cx = (x0 + x1) / 2
cy = -(yb + yf) / 2 * K
depth = (yf - yb) * K
fy = -yf * K - 0.02
# thick fieldstone walls with slightly rounded, uneven edges
w_ = box((cx, cy, wh / 2), (x1 - x0, depth, wh), fieldstone)
bev = w_.modifiers.new("bev", 'BEVEL'); bev.width = 0.12; bev.segments = 3
parts.append(w_)
for bx in (x0, x1):   # big corner stones
    for k in range(6):
        parts.append(box((bx + (0.05 if bx == x0 else -0.05), fy + 0.18, 0.25 + k * 0.45), (0.5 if k % 2 else 0.35, 0.4, 0.42), found))
        parts[-1].modifiers.new("bev", 'BEVEL').width = 0.06
# door: weathered oak planks with iron straps, under a heavy timber lintel
parts.append(box((6.0, fy + 0.0, 1.0), (1.05, 0.1, 2.0), door_m))
for zz in (0.45, 1.55):
    parts.append(box((6.0, fy - 0.06, zz), (0.95, 0.03, 0.08), iron))
parts.append(ball((6.35, fy - 0.08, 1.0), 0.045, iron, subdiv=2))
parts.append(box((6.0, fy - 0.06, 2.1), (1.5, 0.22, 0.24), oak))
parts.append(box((6.0, fy - 0.35, 0.1), (1.3, 0.6, 0.2), found))                         # step
for wx in (4.1, 7.9):
    parts.append(box((wx, fy - 0.0, 1.35), (0.7, 0.06, 0.65), glass))                    # small deep window
    parts.append(box((wx, fy - 0.05, 1.35), (0.06, 0.05, 0.65), oak))
    parts.append(box((wx, fy - 0.06, 1.75), (0.95, 0.2, 0.16), oak))                     # lintel
    parts.append(box((wx, fy - 0.1, 0.96), (0.9, 0.25, 0.1), found))                     # sill
    for sx in (-1, 1):   # open shutters
        parts.append(box((wx + sx * 0.55, fy - 0.07, 1.35), (0.36, 0.05, 0.7), shutter))
    parts.append(box((wx, fy - 0.22, 0.85), (0.9, 0.32, 0.2), wood))                       # flower box
    parts += foliage("box%d" % wx, [((wx, fy - 0.22, 1.0), (0.45, 0.16, 0.12))], GREENS, leaf=0.14, density=160,
                     seed=int(wx), extra=[("#ef6f8e", 0.18), ("#f4d03f", 0.12), ("#fbf7ee", 0.08)])
# thatched roof: overlapping courses of straw, gable running east-west
ov = 0.5
ridge = wh + 1.9
half = depth / 2 + ov
ang = math.atan2(ridge - wh, half)
slope = math.hypot(half, ridge - wh) + 0.1
parts += thatch_roof(cx, cy, x1 - x0 + 2 * ov, half, wh, ridge, courses=7)
parts.append(box((8.2, cy + 0.6, ridge - 0.1), (0.75, 0.75, 1.9), chimney))
parts.append(box((8.2, cy + 0.6, ridge + 0.88), (0.9, 0.9, 0.14), found))
# hollyhocks against the wall: tall stalks of pink and red blooms
for i, hx in enumerate((3.4, 3.75, 8.65, 9.0)):
    stalk = 1.6 + (i % 2) * 0.35
    parts.append(cyl((hx, fy - 0.25, stalk / 2), 0.025, stalk, tex_mat("stalk", "#4f8a2e", var=0.3, bump=0)))
    parts += foliage("holly%d" % i, [((hx, fy - 0.25, stalk * 0.62), (0.16, 0.16, stalk * 0.38))], GREENS, leaf=0.12,
                     density=220, seed=30 + i, extra=[("#e84f7a" if i % 2 else "#c8283a", 0.45)])
sprites["cottage"] = (parts, yf)

# Garden fence: split rails around x 11.6..18.4, y 2.4..6.3, gate gap on the left side
def fence_line(a, b, gate=None):
    objs = []
    n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 1.35))
    pts = [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(n + 1)]
    for i, (px_, py_) in enumerate(pts):
        lean = (random.uniform(-0.08, 0.08), random.uniform(-0.08, 0.08), random.uniform(0, 3))
        objs.append(cyl(W_(px_, py_, 0.75), 0.09, 1.5, wood, rot=lean, verts=7))
    for (p, q) in zip(pts, pts[1:]):
        mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        if gate and abs(mid[1] - gate) < 0.6 and abs(p[0] - q[0]) < 0.01:
            continue
        dx = q[0] - p[0]; dy = -(q[1] - p[1]) * K
        L = math.hypot(dx, dy) + 0.25
        yaw = math.atan2(dy, dx)
        for h in (0.55, 1.15):
            objs.append(cyl(W_(mid[0], mid[1], h + random.uniform(-0.05, 0.05)), 0.065, L, wood,
                            rot=(0, math.pi / 2, yaw), verts=7))
    return objs
gx0, gx1, gy0, gy1 = 12.0, 18.6, 2.6, 6.6
sprites["fence_back"] = (fence_line((gx0, gy0), (gx1, gy0)), gy0)
sprites["fence_left"] = (fence_line((gx0, gy0), (gx0, gy1), gate=4.8), gy1 - 0.1)
sprites["fence_right"] = (fence_line((gx1, gy0), (gx1, gy1)), gy1 - 0.1)
sprites["fence_front"] = (fence_line((gx0, gy1), (gx1, gy1)), gy1)
# tilled soil and cabbages, part of the ground render
bed = box(((gx0 + gx1) / 2, -(gy0 + gy1) / 2 * K, 0.04), (gx1 - gx0 - 0.4, (gy1 - gy0 - 0.4) * K, 0.08), soil)
cabbages = []
for row in range(4):
    for col in range(8):
        cx_ = gx0 + 0.75 + col * 0.8 + random.uniform(-0.08, 0.08)
        cy_ = gy0 + 0.75 + row * 0.85
        cabbages.extend(foliage("cab%d_%d" % (row, col), [(W_(cx_, cy_, 0.2), (0.27, 0.25, 0.2))],
                                ["#4f8a2e", "#6aa63a", "#8cc25a", "#b2d77a"], leaf=0.17, density=200, seed=row * 9 + col))

# Well: a ring of real stones, posts, a little thatched roof and a bucket on a rope
wparts = []
wx, wy = 10.3, 6.4
wcx, wcy, _ = W_(wx, wy)
STONES = ["#a8a196", "#8f887c", "#b9b0a0", "#958a78", "#7f7a72"]
wparts += stone_ring(wcx, wcy, 0.0, 0.68, 4, 14, 0.26, STONES, seed=5)
wparts.append(cyl((wcx, wcy, 0.5), 0.6, 1.0, tex_mat("wellin", "#4a453f", "#1e1b18", var=0.5, bump=0.3), verts=20))
wparts.append(cyl((wcx, wcy, 0.86), 0.52, 0.02, tex_mat("water", "#2b6a8a", "#123448", rough=0.05, var=0.5, bump=0.05), verts=20))
for dx in (-0.72, 0.72):
    wparts.append(box((wcx + dx, wcy, 1.55), (0.14, 0.14, 2.1), wood))
rz = 2.85
wparts += thatch_roof(wcx, wcy, 2.0, 0.65, 2.45, rz, courses=3)
wparts.append(box((wcx, wcy, rz + 0.02), (2.05, 0.14, 0.14), beam))
wparts.append(cyl((wcx, wcy, 2.05), 0.07, 1.5, wood, rot=(0, math.pi / 2, 0)))      # windlass
wparts.append(box((wcx + 0.8, wcy - 0.12, 2.05), (0.05, 0.25, 0.05), beam))          # crank
wparts.append(cyl((wcx + 0.05, wcy, 1.6), 0.012, 0.9, tex_mat("rope", "#c9a96a", var=0.3, bump=0)))
wparts.append(cyl((wcx + 0.05, wcy, 1.1), 0.17, 0.26, wood, r2=0.21))                 # bucket
wparts.append(cyl((wcx + 0.05, wcy, 1.2), 0.215, 0.035, tex_mat("iron", "#3a3633", "#1c1a18", var=0.4, bump=0.1)))
sprites["well"] = (wparts, wy + 0.5)

# Trees: trunk, a few branches, and thousands of individual leaves
def tree(name, tx, ty, size=1.0, seed=0, extra=None, palette=GREENS):
    rng = random.Random(seed)
    bx, by, _ = W_(tx, ty)
    o = [cyl((bx, by, 1.5 * size), 0.34 * size, 3.0 * size, bark, r2=0.2 * size, verts=12)]
    for i in range(6):   # roots spreading into the ground
        a = i / 6 * math.tau + rng.uniform(-0.3, 0.3)
        L = rng.uniform(0.42, 0.6) * size
        o.append(limb((bx + math.cos(a) * 0.1 * size, by + math.sin(a) * 0.1 * size, 0.38 * size),
                      (bx + math.cos(a) * L, by + math.sin(a) * L, -0.04), 0.17 * size, 0.07, bark))
    blobs = [((bx, by, 3.9 * size), (1.55 * size, 1.4 * size, 1.15 * size))]
    for i in range(5):
        a = rng.uniform(0, math.tau) if i else -1.2
        r = rng.uniform(0.7, 1.15) * size
        c = (bx + math.cos(a) * r, by + math.sin(a) * r * 0.8, (3.5 + rng.uniform(-0.4, 0.8)) * size)
        blobs.append((c, tuple(rng.uniform(0.75, 1.0) * size for _ in range(3))))
        o.append(limb((bx, by, 2.4 * size), c, 0.11 * size, 0.05 * size, bark))
    o += foliage(name, blobs, palette, leaf=0.24, density=120, seed=seed, extra=extra)
    return o
sprites["tree_a"] = (tree("tree_a", 0.9, 8.7, 1.05, 1, extra=[("#d8322a", 0.025)]), 8.7)       # apple tree
sprites["tree_b"] = (tree("tree_b", 18.9, 8.9, 0.95, 2), 8.9)
sprites["tree_c"] = (tree("tree_c", 1.0, 1.4, 1.0, 3, extra=[("#f7c6d6", 0.16), ("#fbe9ef", 0.08)]), 1.4)   # blossom
sprites["tree_d"] = (tree("tree_d", 11.0, 1.2, 0.85, 4, palette=["#2c5a2a", "#3b7432", "#4f8e3a", "#6aa846", "#8cc25a"]), 1.2)

# Message post by the path: an oak box on a post with an iron slot and a little shingled roof
mbx, mby, _ = W_(7.6, 6.3)
mb = [box((mbx, mby, 0.55), (0.14, 0.14, 1.1), oak),
      box((mbx, mby, 1.3), (0.5, 0.45, 0.42), oak),
      box((mbx, mby - 0.12, 1.6), (0.62, 0.32, 0.06), wood, rot=(0.45, 0, 0)),
      box((mbx, mby + 0.12, 1.6), (0.62, 0.32, 0.06), wood, rot=(-0.45, 0, 0)),
      box((mbx, mby - 0.235, 1.4), (0.26, 0.02, 0.05), iron),
      cyl((mbx, mby - 0.235, 1.22), 0.06, 0.02, red, rot=(math.pi / 2, 0, 0))]       # red wax royal seal plaque
sprites["mailbox"] = (mb, 6.4)


# Props scattered around so the place feels lived in: barrels, a lumber stack, crates, a chopping block
def barrel(tx, ty, rot=0.0, seed=0):
    bx, by, _ = W_(tx, ty)
    prof = [(0.27, 0.0), (0.31, 0.15), (0.34, 0.4), (0.31, 0.65), (0.27, 0.8)]
    o = [lathe((bx, by, 0), prof, tex_mat("staves", "#8a6238", "#4e341c", scale=30, grain='X', bump=0.7))]
    for z, r in ((0.1, 0.3), (0.7, 0.3)):
        bpy.ops.mesh.primitive_torus_add(location=(bx, by, z), major_radius=r, minor_radius=0.018)
        o.append(assign(bpy.context.object, iron))
    o.append(cyl((bx, by, 0.8), 0.26, 0.02, tex_mat("lid", "#6e4e2e", "#3e2a16", scale=20, grain='Y', bump=0.5)))
    return o
sprites["barrels"] = (barrel(12.55, 7.3) + barrel(13.05, 7.45) + barrel(12.8, 7.05), 7.6)

def lumber(tx, ty, layers=4):
    bx, by, _ = W_(tx, ty)
    o = []
    rng = random.Random(9)
    for l in range(layers):
        for k in range(4 - (l % 2)):
            if l % 2 == 0:
                o.append(box((bx + rng.uniform(-0.05, 0.05), by - 0.45 + k * 0.3, 0.09 + l * 0.17), (1.6, 0.26, 0.15), oak))
            else:
                o.append(box((bx - 0.6 + k * 0.6, by - 0.3 + rng.uniform(-0.03, 0.03), 0.09 + l * 0.17), (0.24, 1.15, 0.15), oak,
                             rot=(0, 0, rng.uniform(-0.04, 0.04))))
            o[-1].modifiers.new("bev", 'BEVEL').width = 0.02
    return o
sprites["lumber"] = (lumber(1.6, 4.5), 5.1)

def crate(tx, ty, z=0.0, size=0.6, rot=0.0):
    bx, by, _ = W_(tx, ty)
    o = [box((bx, by, z + size / 2), (size, size, size), tex_mat("crate", "#a07a4c", "#5c4224", scale=18, grain='X', bump=0.6),
             rot=(0, 0, rot))]
    o[-1].modifiers.new("bev", 'BEVEL').width = 0.03
    for zz in (z + 0.05, z + size - 0.05):
        o.append(box((bx, by, zz), (size + 0.03, size + 0.03, 0.08), oak, rot=(0, 0, rot)))
    return o
sprites["crates"] = (crate(10.8, 3.7, 0, 0.62, 0.1) + crate(11.35, 3.85, 0, 0.55, -0.15) + crate(11.05, 3.75, 0.62, 0.5, 0.3), 4.1)

def chopping(tx, ty):
    bx, by, _ = W_(tx, ty)
    o = [cyl((bx, by, 0.25), 0.3, 0.5, bark, verts=14),
         cyl((bx, by, 0.505), 0.27, 0.01, tex_mat("endgrain", "#c8a070", "#7a5a34", scale=30, bump=0.3), verts=14)]
    o.append(limb((bx - 0.05, by - 0.05, 0.5), (bx + 0.25, by - 0.35, 0.95), 0.03, 0.025, oak))     # axe handle
    o.append(box((bx - 0.02, by - 0.02, 0.53), (0.24, 0.05, 0.12), iron, rot=(0, 0.2, 0.8)))
    for k in range(5):   # split logs lying around
        a = k * 1.3
        o.append(cyl((bx + math.cos(a) * 0.6, by + math.sin(a) * 0.5, 0.1), 0.11, 0.45, tex_mat("log", "#9a7a54", "#5a4228", scale=20, grain='Z', bump=0.5),
                     rot=(math.pi / 2, 0, a), verts=6))
    return o
sprites["chopping"] = (chopping(2.6, 6.2), 6.3)

# Rocks and flowers (low, baked into the ground)
low = []
for (rx, ry, rs) in ((0.6, 5.9, 0.4), (15.2, 7.6, 0.3), (10.4, 3.2, 0.22), (0.8, 2.5, 0.5), (19.0, 6.6, 0.35)):
    low.append(ball(W_(rx, ry, rs * 0.3), rs, stone, scale=(1.2, 1, 0.7), subdiv=2, displace=0.12, seed=int(rx * 10)))
flower_spots = []
for i in range(60):
    fx_, fy_ = random.uniform(0.3, 19.7), random.uniform(0.3, 9.7)
    if 2.6 < fx_ < 9.4 and 2.2 < fy_ < 5.6 or gx0 - 0.3 < fx_ < gx1 + 0.3 and gy0 - 0.3 < fy_ < gy1 + 0.3:
        continue
    ix = int(fx_ / W * RES); iy = int(fy_ / H * (RES // 2))
    if path[iy, ix] > 0.1:
        continue
    flower_spots.append((fx_, fy_))
for i, (fx_, fy_) in enumerate(flower_spots):
    c = flower_cols[i % len(flower_cols)]
    fx, fyw, _ = W_(fx_, fy_)
    if i % 3 == 0:    # a little leafy clump in flower
        low.extend(foliage("clump%d" % i, [((fx, fyw, 0.18), (0.3, 0.26, 0.18))], GREENS, leaf=0.13, density=200,
                           seed=100 + i, extra=[(c, 0.3)]))
    else:             # scattered wildflowers: five petals around a center
        for j in range(4):
            px_, py_ = fx + random.uniform(-0.3, 0.3), fyw + random.uniform(-0.3, 0.3)
            for k in range(5):
                a = k / 5 * math.tau
                low.append(ball((px_ + math.cos(a) * 0.045, py_ + math.sin(a) * 0.045, 0.2), 0.035, flowers[i % len(flowers)],
                                scale=(1, 1, 0.4), subdiv=1))
            low.append(ball((px_, py_, 0.21), 0.025, flowers[0] if c != flower_cols[0] else flowers[4], subdiv=1))

# ---------------------------------------------------------------- render
cam = camera(W / 2, H / 2, W, W * PX, H * PX)
all_sprite_objs = [o for objs, _ in sprites.values() for o in objs]

def set_cam_visible(objs_visible):
    for o in bpy.context.scene.objects:
        if o.type in ('MESH',) and o.name != "leaf_card":
            o.visible_camera = o in objs_visible

# 1) ground: everything casts shadows, only ground, soil, cabbages, rocks, flowers seen
s.render.film_transparent = False
s.cycles.samples = 64
set_cam_visible(set([ground, bed] + cabbages + low))
s.render.filepath = os.path.join(OUT, "yard_ground.png")
bpy.ops.render.render(write_still=True)

# 2) each tall object alone, transparent, cropped later
s.render.film_transparent = True
s.cycles.samples = 48
ps.settings.display_percentage = 0
meta = {}
for name, (objs, base_ty) in sprites.items():
    set_cam_visible(set(objs))
    ground.hide_render = False
    s.render.filepath = os.path.join(OUT, "_full_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    meta[name] = {"base_y": base_ty}
json.dump(meta, open(os.path.join(OUT, "_meta.json"), "w"))
print("DONE")
