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
grass_m = None
dirt = mat("dirt", (0.42, 0.29, 0.17), rough=0.95, bump=0.6, bump_scale=18, noise_var=0.5, noise_scale=5)
soil = stripes_mat("soil", (0.33, 0.21, 0.12), (0.2, 0.12, 0.07), scale=6, axis='Y', bump=0.8, distort=1.5)
plaster = mat("plaster", (0.7, 0.62, 0.48), rough=0.95, bump=0.4, bump_scale=25, noise_var=0.45, noise_scale=4)
beam = stripes_mat("beam", (0.3, 0.19, 0.11), (0.17, 0.1, 0.06), scale=25, axis='X', bump=0.3)
thatch = stripes_mat("thatch", (0.6, 0.46, 0.22), (0.26, 0.17, 0.07), scale=60, axis='Y', bump=1.5, distort=9)
stone = mat("stone", (0.36, 0.34, 0.31), rough=0.9, bump=1.5, bump_scale=5, noise_var=0.65, noise_scale=5)
wood = stripes_mat("wood", (0.48, 0.33, 0.2), (0.28, 0.18, 0.1), scale=18, axis='X', bump=0.5)
glass = mat("glass", (0.08, 0.1, 0.12), rough=0.2)
bark = stripes_mat("bark", (0.32, 0.22, 0.14), (0.16, 0.11, 0.07), scale=30, axis='Z', bump=1.2, distort=4)
leaf = mat("leaf", (0.16, 0.36, 0.11), rough=0.75, bump=1.2, bump_scale=14, noise_var=0.55, noise_scale=6)
leaf2 = mat("leaf2", (0.22, 0.42, 0.13), rough=0.75, bump=1.2, bump_scale=14, noise_var=0.5, noise_scale=6)
cabbage = mat("cabbage", (0.3, 0.46, 0.2), rough=0.6, bump=1.2, bump_scale=10, noise_var=0.5)
red = mat("red", (0.55, 0.12, 0.08), rough=0.6)
blue = mat("blue", (0.18, 0.28, 0.45), rough=0.5)
flowers = [mat("f1", (0.9, 0.75, 0.2)), mat("f2", (0.85, 0.35, 0.4)), mat("f3", (0.92, 0.9, 0.85)), mat("f4", (0.55, 0.4, 0.8))]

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
gr.color_ramp.elements[0].color = (0.06, 0.16, 0.03, 1)
gr.color_ramp.elements[1].color = (0.24, 0.36, 0.09, 1)
nt.links.new(gn.outputs["Fac"], gr.inputs[0])
dn = nt.nodes.new("ShaderNodeTexNoise"); dn.inputs["Scale"].default_value = 9; dn.inputs["Detail"].default_value = 10
drr = nt.nodes.new("ShaderNodeValToRGB")
drr.color_ramp.elements[0].color = (0.2, 0.12, 0.06, 1)
drr.color_ramp.elements[1].color = (0.42, 0.29, 0.16, 1)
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
st.count = 90000
st.hair_length = 0.16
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
hr.color_ramp.elements[0].color = (0.05, 0.15, 0.03, 1); hr.color_ramp.elements[1].color = (0.3, 0.42, 0.1, 1)
hairm.node_tree.links.new(hn.outputs["Fac"], hr.inputs[0]); hairm.node_tree.links.new(hr.outputs[0], hb.inputs["Base Color"])
hb.inputs["Roughness"].default_value = 0.8
ground.data.materials.append(hairm)
st.material = 2

# ---------------------------------------------------------------- objects (each becomes a sprite)
sprites = {}   # name -> (objects, base tile y)

def W_(tx, ty, z=0.0):
    return tile_to_world(tx, ty, z)

# Cottage: tiles x 3..9, y 1..3 (front wall at y=3)
parts = []
x0, x1, yb, yf = 3.0, 9.0, 2.8, 4.8
wh = 2.8
cx = (x0 + x1) / 2
cy = -(yb + yf) / 2 * K
depth = (yf - yb) * K
parts.append(box((cx, cy, wh / 2), (x1 - x0, depth, wh), plaster))
fy = -yf * K - 0.02
for bx in (x0 + 0.08, 4.9, 7.1, x1 - 0.08, cx):
    parts.append(box((bx, fy, wh / 2), (0.18, 0.08, wh), beam))
parts.append(box((cx, fy, 0.1), (x1 - x0 + 0.1, 0.1, 0.2), beam))
parts.append(box((cx, fy, wh - 0.1), (x1 - x0 + 0.1, 0.1, 0.2), beam))
parts.append(box((cx, fy, 1.75), (x1 - x0, 0.08, 0.14), beam))
for (a, b) in ((x0 + 0.1, 4.85), (7.15, x1 - 0.1)):
    L = math.hypot(b - a, 1.4)
    parts.append(box(((a + b) / 2, fy, 2.5), (L, 0.07, 0.13), beam, rot=(0, -math.atan2(1.4, b - a) if a < 5 else math.atan2(1.4, b - a), 0)))
# door and windows
parts.append(box((6.0, fy - 0.03, 0.95), (0.95, 0.06, 1.9), wood))
parts.append(box((6.0, fy - 0.06, 1.95), (1.15, 0.06, 0.14), beam))
parts.append(box((6.3, fy - 0.08, 0.95), (0.08, 0.04, 0.08), mat("brass", (0.8, 0.6, 0.2), rough=0.3, metal=1.0)))
for wx in (4.0, 8.0):
    parts.append(box((wx, fy - 0.02, 1.25), (0.95, 0.05, 0.85), glass))
    parts.append(box((wx, fy - 0.05, 1.25), (0.08, 0.04, 0.85), beam))
    parts.append(box((wx, fy - 0.05, 1.25), (0.95, 0.04, 0.08), beam))
    parts.append(box((wx, fy - 0.2, 0.75), (1.15, 0.4, 0.22), wood))
    for i in range(6):
        parts.append(ball((wx - 0.45 + i * 0.18, fy - 0.2, 0.92), 0.1, flowers[i % 4], subdiv=1))
# thatched roof (gable running east-west)
ov = 0.45
ridge = wh + 1.8
half = depth / 2 + ov
ang = math.atan2(ridge - wh, half)
slope = math.hypot(half, ridge - wh) + 0.1
for sgn in (1, -1):
    r = box((cx, cy + sgn * half / 2, (wh + ridge) / 2), (x1 - x0 + 2 * ov, slope, 0.45), thatch, rot=(sgn * -ang, 0, 0))
    r.modifiers.new("bev", 'BEVEL').width = 0.15
    parts.append(r)
parts.append(cyl((cx, cy, ridge + 0.05), 0.28, x1 - x0 + 2 * ov, thatch, rot=(0, math.pi / 2, 0)))
parts.append(box((8.2, cy + 0.6, ridge - 0.2), (0.7, 0.7, 1.6), stone))
parts.append(box((6.0, -(yf + 0.25) * K, 0.08), (1.3, 0.5, 0.16), stone))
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
        cabbages.append(ball(W_(cx_, cy_, 0.2), 0.27, cabbage if (row + col) % 3 else leaf2, scale=(1, 1, 0.7), subdiv=2, displace=0.08, seed=row * 9 + col))

# Well at (11, 7.6)
wparts = []
wx, wy = 10.3, 6.4
wparts.append(cyl(W_(wx, wy, 0.5), 0.75, 1.0, stone, verts=20))
wparts.append(cyl(W_(wx, wy, 1.0), 0.58, 0.04, mat("water", (0.05, 0.1, 0.14), rough=0.05), verts=20))
for dx in (-0.65, 0.65):
    wparts.append(box(W_(wx + dx, wy, 1.5), (0.12, 0.12, 2.0), wood))
for sgn in (1, -1):
    wparts.append(box((wx, -wy * K + sgn * 0.35, 2.65), (1.8, 0.9, 0.08), thatch, rot=(sgn * 0.6, 0, 0)))
wparts.append(cyl(W_(wx, wy, 2.1), 0.06, 1.4, wood, rot=(0, math.pi / 2, 0)))
wparts.append(cyl(W_(wx + 0.2, wy, 1.35), 0.18, 0.3, wood, r2=0.22))
sprites["well"] = (wparts, wy + 0.5)

# Trees
bpy.ops.mesh.primitive_plane_add(size=0.32, location=(0, 0, -50))
leaf_obj = bpy.context.object
leaf_obj.name = "leaf_card"
leaf_obj.scale = (1, 0.6, 1)
assign(leaf_obj, mat("leafcard", (0.14, 0.3, 0.08), rough=0.6, noise_var=0.6, noise_scale=3))
leaf_obj.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Subsurface Weight"].default_value = 0.1

def leafy(o, count):
    psys = o.modifiers.new("leaves", 'PARTICLE_SYSTEM').particle_system
    pst = psys.settings
    pst.type = 'HAIR'
    pst.count = count
    pst.render_type = 'OBJECT'
    pst.instance_object = leaf_obj
    pst.particle_size = 1.0
    pst.size_random = 0.5
    pst.use_rotations = True
    pst.rotation_mode = 'NOR'
    pst.phase_factor_random = 2.0
    pst.rotation_factor_random = 0.6
    pst.hair_length = 0.1
    return o

def tree(tx, ty, size=1.0, seed=0):
    random.seed(seed)
    o = [cyl(W_(tx, ty, 1.6 * size), 0.32 * size, 3.2 * size, bark, r2=0.18 * size, verts=10)]
    for i in range(9):
        a = random.uniform(0, math.tau); r = random.uniform(0.3, 1.2) * size
        o.append(ball((tx + math.cos(a) * r, -ty * K + math.sin(a) * r * 0.8, (3.8 + random.uniform(-0.5, 1.2)) * size),
                      random.uniform(0.9, 1.4) * size, leaf if i % 2 else leaf2, subdiv=3, displace=0.35 * size, seed=seed * 20 + i))
        leafy(o[-1], 900)
    return o
sprites["tree_a"] = (tree(1.3, 7.8, 1.1, 1), 7.8)
sprites["tree_b"] = (tree(18.9, 8.9, 0.95, 2), 8.9)
sprites["tree_c"] = (tree(1.0, 1.4, 1.0, 3), 1.4)
sprites["tree_d"] = (tree(11.0, 1.2, 0.85, 4), 1.2)

# Mailbox by the path
mb = [box(W_(7.6, 6.3, 0.6), (0.12, 0.12, 1.2), wood), box(W_(7.6, 6.3, 1.35), (0.45, 0.65, 0.4), blue),
      box(W_(7.85, 6.3, 1.5), (0.05, 0.05, 0.35), red)]
sprites["mailbox"] = (mb, 6.4)

# Rocks and flowers (low, baked into the ground)
low = []
for (rx, ry, rs) in ((2.2, 5.6, 0.4), (15.2, 7.6, 0.3), (10.4, 3.2, 0.22), (0.8, 2.5, 0.5), (19.0, 6.6, 0.35)):
    low.append(ball(W_(rx, ry, rs * 0.3), rs, stone, scale=(1.2, 1, 0.7), subdiv=2, displace=0.12, seed=int(rx * 10)))
for i in range(70):
    fx_, fy_ = random.uniform(0.3, 19.7), random.uniform(0.3, 9.7)
    if 2.6 < fx_ < 9.4 and 2.2 < fy_ < 5.6 or gx0 - 0.3 < fx_ < gx1 + 0.3 and gy0 - 0.3 < fy_ < gy1 + 0.3:
        continue
    ix = int(fx_ / W * RES); iy = int(fy_ / H * (RES // 2))
    if path[iy, ix] > 0.1:
        continue
    for j in range(3):
        low.append(ball(W_(fx_ + random.uniform(-0.12, 0.12), fy_ + random.uniform(-0.1, 0.1), 0.18), 0.06, flowers[i % 4], subdiv=1))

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
