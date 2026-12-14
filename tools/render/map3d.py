"""Pre-renders a whole tile map in Bramblemoor's 3D look and writes the result into its story pack.

    python tools/render/map3d.py PACK_DIR MAP_FILE MAP_ID [--quick]

Reads the map's tile grid and entities, builds the scene (ground, paths, water, cottages from the
r/h/w/d tiles, trees from T, fences from f, rocks from R, village clutter from decor entities and
signs), renders one ground picture with every shadow baked in, then each row of tall objects as its
own cropped sprite so characters can walk in front of and behind them. The map file gets a
"backdrop" and "sprite" entities; decor and signs keep working (talk, collide) but are drawn by the
render instead of the old code art.
"""
import sys, os, math, random, json
sys.path.insert(0, os.path.dirname(__file__))
import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from common import *
import kit
import trees
import furn
import time
T0 = time.time()
def log(*a):
    print("[%5.0fs]" % (time.time() - T0), *a, flush=True)

args = [a for a in sys.argv[1:] if not a.endswith('.py')]
QUICK = "--quick" in args
# grass look (pick with GRASS=name); "meadow" is the default
GRASS_STYLES = {
    "current": dict(floor=("#4a6e27", "#788f3c", "#5a7d2e", "#8f9a48"), dry=("#8a8a45", "#a89b5c"),
                    tufts=["#4f7a26", "#64902e", "#7a9e38", "#8fae46", "#a7b452"], tdry=["#9c9a50", "#b4a764", "#7f8c3c"],
                    count=18, exp=2.2, size=1.0),
    "meadow": dict(floor=("#2f4a1a", "#46632a", "#3a5620", "#557033"), dry=("#5c6430", "#6e6a3c"),
                   tufts=["#3f6620", "#4f7a28", "#5f8a30", "#6f963a", "#86a446"], tdry=["#8c8a48", "#a39a58", "#74803a"],
                   count=48, exp=0.7, size=1.0),
    "earthy": dict(floor=("#4a5226", "#626634", "#556030", "#747642"), dry=("#7a7040", "#8f8250"),
                   tufts=["#556a2a", "#677a32", "#7a873c", "#8e9448", "#a3a058"], tdry=["#a8985a", "#bcaa68", "#8c8446"],
                   count=36, exp=1.0, size=1.0),
    # Bill's pick of direction: one muted, darker green with fine grain and only a few tufts
    "classic": dict(floor=("#2f6420", "#4a8030", "#376e24", "#4f8a34"), dry=("#4a7a2c", "#5a8634"),
                    tufts=["#2a5a1c", "#346a22", "#3f782a", "#4c8632"], tdry=["#5a8a34", "#669238"],
                    count=16, exp=3.0, size=0.8, grain=0.4, base=0.25, edge=1.0),
    "trimmed": dict(floor=("#33521c", "#4a6a28", "#3e5e22", "#567434"), dry=("#5a6a30", "#6a7440"),
                    tufts=["#46702a", "#558030", "#62903a", "#72a042"], tdry=["#7c8a40", "#8e9650"],
                    count=90, exp=0.5, size=0.55),
}
G = GRASS_STYLES[os.environ.get("GRASS", "classic")]
# --region=x0,y0,x1,y1 renders only the ground of that tile box (fast look-dev for grass and dirt)
REGION = next((tuple(float(v) for v in a.split("=")[1].split(",")) for a in args if a.startswith("--region=")), None)
args = [a for a in args if not a.startswith("--")]
PACK, MAP_FILE, MAP_ID = args[:3]
data = json.load(open(MAP_FILE))
mp = data["maps"][MAP_ID]
tiles = mp["tiles"]
H, W = len(tiles), len(tiles[0])
ART = os.path.join(PACK, "art")
os.makedirs(ART, exist_ok=True)
TMP = os.path.join(__import__("tempfile").gettempdir(), "map3d_" + MAP_ID)
os.makedirs(TMP, exist_ok=True)

s = reset()
sun()
INTERIOR = mp.get("interior")   # a room: floor boards, walls, windows, furniture and its own lights
if INTERIOR:
    furn.interior_lights(INTERIOR)

def at(x, y):
    return tiles[y][x] if 0 <= x < W and 0 <= y < H else 'T'

# ---------------------------------------------------------------- ground masks (16 px per tile)
R = 16
def mask(chars):
    m = np.zeros((H * R, W * R), dtype=np.float32)
    for y in range(H):
        for x in range(W):
            if tiles[y][x] in chars:
                m[y * R:(y + 1) * R, x * R:(x + 1) * R] = 1
    return m

def blur(m, r):
    k = 2 * r + 1
    p = np.pad(m, r, mode='edge')
    c = np.cumsum(np.cumsum(p, 0), 1)
    c = np.pad(c, ((1, 0), (1, 0)))
    return (c[k:, k:] - c[:-k, k:] - c[k:, :-k] + c[:-k, :-k]) / (k * k)

rng = np.random.default_rng(3)
yy, xx = np.mgrid[0:H * R, 0:W * R] / R
wob = sum(np.sin(xx * f + rng.uniform(0, 6)) * np.cos(yy * f * 0.8 + rng.uniform(0, 6)) for f in (1.7, 3.1, 5.3)) * 0.12
path = np.clip((blur(mask("=b"), 6) - 0.5 + wob) * 3 + 0.5, 0, 1)
water = np.clip((blur(mask("~"), 5) - 0.45 + wob * 0.6) * 4 + 0.5, 0, 1)
bank = np.clip(blur(water, 6) * 2.2, 0, 1) * (1 - water)
cave = mask("_R#")
# roads are worn, not swept: two wheel ruts, a darker damp edge, the odd puddle
pb = blur(mask("="), 14)
rut = np.exp(-((pb - 0.86) / 0.05) ** 2) * np.clip(1 - np.abs(blur(rng.random(pb.shape).astype(np.float32), 4) - 0.5) * 3, 0.3, 1)
rut = rut * path
edge = np.clip(1 - np.abs(path - 0.45) * 2.6, 0, 1)
def _pud(n, seed):
    r = np.random.default_rng(seed)
    m = np.zeros_like(path)
    for _ in range(n):
        cx, cy, rr = r.uniform(0, W), r.uniform(0, H), r.uniform(0.15, 0.4)
        d = np.hypot((xx - cx) / 1.6, yy - cy) / rr + wob * 2
        m = np.maximum(m, np.clip((1 - d) * 4, 0, 1))
    return m
puddle = _pud(int(W * H / 25), 21) * np.clip(path * 1.3 - 0.3, 0, 1)
water = np.maximum(water, puddle * 0.85)
# bare dirt spots: a few soft blobs of worn earth, more of them near paths and doors
grain = blur(rng.random(path.shape).astype(np.float32), 3) - 0.5
grain = grain / (np.abs(grain).max() + 1e-6) * 0.5
def blobs(n, rmin, rmax, seed):
    r = np.random.default_rng(seed)
    m = np.zeros_like(path)
    for _ in range(n):
        cx, cy, rr = r.uniform(0, W), r.uniform(0, H), r.uniform(rmin, rmax)
        d = np.hypot((xx - cx) / 1.4, yy - cy) / rr + wob * 1.5 + grain * 0.9
        m = np.maximum(m, np.clip((1 - d) * 3, 0, 1))
    return m
near = np.clip(blur(np.maximum(mask("=bd"), mask("rhw") * 0.5), 20) * 3, 0, 1)
dirt = np.clip(blobs(int(W * H / 18), 0.3, 0.9, 11) * (0.35 + near) + np.clip(blur(path, 10) * 1.6 - 0.2, 0, 1) * 0.45, 0, 1) * (1 - path) * (1 - mask("~"))
# tufts gather where mowers and feet don't reach: tree roots, flower beds, fences, walls, props
feat = mask("Tpf") + mask("rhw") * 0.6
for _e in mp.get("entities", []):
    if _e.get("type") in ("decor", "sign", "npc") and "x" in _e:
        ex, ey = int(_e["x"]), int(_e["y"])
        if 0 <= ex < W and 0 <= ey < H:
            feat[ey * R:(ey + 1) * R, ex * R:(ex + 1) * R] = np.maximum(feat[ey * R:(ey + 1) * R, ex * R:(ex + 1) * R], 0.7)
near_feat = np.clip(blur(np.clip(feat, 0, 1), 10) * 2.2, 0, 1)
# where tufts grow thick: patchy, never perfect
patch = np.clip(0.55 + sum(np.sin(xx * f * 1.3 + rng.uniform(0, 6)) * np.cos(yy * f + rng.uniform(0, 6)) for f in (0.9, 2.3, 4.1, 7.7)) * 0.22, 0, 1)

def to_image(name, m):
    img = bpy.data.images.new(name, m.shape[1], m.shape[0], alpha=False)
    px = np.zeros((m.shape[0], m.shape[1], 4), dtype=np.float32)
    px[..., 0] = m[::-1]; px[..., 1] = m[::-1]; px[..., 2] = m[::-1]; px[..., 3] = 1
    img.pixels = px.ravel()
    return img

# ---------------------------------------------------------------- ground plane and its material
bpy.ops.mesh.primitive_plane_add(size=1)
ground = bpy.context.object
ground.name = "ground"
ground.scale = (W + 6, (H + 6) * K, 1)
bpy.ops.object.transform_apply(scale=True)
ground.location = (W / 2, -H / 2 * K, 0)
for loop in ground.data.loops:
    v = ground.data.vertices[loop.vertex_index].co
    ground.data.uv_layers.active.data[loop.index].uv = ((v.x + W / 2) / W, (v.y + H / 2 * K) / (H * K))
gm = bpy.data.materials.new("groundmat"); gm.use_nodes = True
nt = gm.node_tree
bsdf = nt.nodes["Principled BSDF"]; bsdf.inputs["Roughness"].default_value = 0.95
uv = nt.nodes.new("ShaderNodeUVMap")
def img_node(img):
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img; t.extension = 'EXTEND'
    nt.links.new(uv.outputs[0], t.inputs[0])
    return t.outputs[0]
def ramp(scale, c0, c1, detail=8):
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = detail
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.elements[0].color = (*lin(c0), 1); r.color_ramp.elements[1].color = (*lin(c1), 1)
    nt.links.new(n.outputs["Fac"], r.inputs[0])
    return r.outputs[0], n.outputs["Fac"]
def mix(fac, a, b):
    m = nt.nodes.new("ShaderNodeMix"); m.data_type = 'RGBA'
    nt.links.new(fac, m.inputs["Factor"]); nt.links.new(a, m.inputs[6]); nt.links.new(b, m.inputs[7])
    return m.outputs[2]
grass_a, _ = ramp(1.2, G["floor"][0], G["floor"][1], 4)
grass_b, gb_f = ramp(6.0, G["floor"][2], G["floor"][3], 6)
grass_c = mix(gb_f, grass_a, grass_b)
dry_c, _ = ramp(4.0, G["dry"][0], G["dry"][1])
mott = nt.nodes.new("ShaderNodeTexNoise"); mott.inputs["Scale"].default_value = 0.9
mr = nt.nodes.new("ShaderNodeMapRange"); mr.inputs["From Min"].default_value = 0.55; mr.inputs["From Max"].default_value = 0.75
nt.links.new(mott.outputs["Fac"], mr.inputs["Value"])
grass_c = mix(mr.outputs["Result"], grass_c, dry_c)
if G.get("grain"):
    # fine speckle and mowing-like streaks, like a photo of turf
    gn = nt.nodes.new("ShaderNodeTexNoise"); gn.inputs["Scale"].default_value = 700; gn.inputs["Detail"].default_value = 4; gn.inputs["Roughness"].default_value = 0.7
    gr = nt.nodes.new("ShaderNodeValToRGB")
    gr.color_ramp.elements[0].color = (*lin("#26521a"), 1); gr.color_ramp.elements[1].color = (*lin("#5c9238"), 1)
    gr.color_ramp.elements[0].position = 0.42; gr.color_ramp.elements[1].position = 0.58
    nt.links.new(gn.outputs["Fac"], gr.inputs[0])
    gm_ = nt.nodes.new("ShaderNodeMix"); gm_.data_type = 'RGBA'; gm_.inputs["Factor"].default_value = G["grain"]
    nt.links.new(grass_c, gm_.inputs[6]); nt.links.new(gr.outputs[0], gm_.inputs[7])
    grass_c = gm_.outputs[2]
    gb2 = nt.nodes.new("ShaderNodeBump"); gb2.inputs["Strength"].default_value = 0.35
    nt.links.new(gn.outputs["Fac"], gb2.inputs["Height"])
dirt_c, _ = ramp(14, "#76603f", "#a99070", 12)
sand_a, sand_f = ramp(9, "#a08660", "#d2bc92", 10)
sand_b, sand_g = ramp(2.2, "#8e7654", "#c4ab80", 4)
sand_c = mix(sand_g, sand_a, sand_b)    # big uneven patches over the fine grit
mud_c, _ = ramp(7, "#5a4630", "#8a7050")
cave_a, _ = ramp(3, "#2e2a26", "#6e665c", 10)
cave_b, cave_g = ramp(28, "#2a2520", "#5a5248", 8)       # packed grit and scuffs over the big damp patches
cave_c = mix(cave_g, cave_a, cave_b)
col = mix(img_node(to_image("dirt", dirt)), grass_c, dirt_c)
col = mix(img_node(to_image("path", path)), col, sand_c)
grit_c, _ = ramp(40, "#6a5434", "#9a8460", 6)
col = mix(img_node(to_image("edge", edge * 0.6)), col, grit_c)
rut_c, _ = ramp(12, "#5a4428", "#7a6040")
col = mix(img_node(to_image("rut", np.clip(rut * 0.8 + puddle * 0.9, 0, 1))), col, rut_c)
col = mix(img_node(to_image("bank", bank)), col, mud_c)
col = mix(img_node(to_image("cave", cave)), col, cave_c)
nt.links.new(col, bsdf.inputs["Base Color"])
bn = nt.nodes.new("ShaderNodeBump"); bn.inputs["Strength"].default_value = 0.5
nt.links.new(sand_f, bn.inputs["Height"]); nt.links.new(bn.outputs["Normal"], bsdf.inputs["Normal"])
if G.get("grain"):
    nt.links.new(gb2.outputs["Normal"], bn.inputs["Normal"])
# water: glossy dark green-blue where the water mask is
wb = nt.nodes.new("ShaderNodeBsdfPrincipled")
wb.inputs["Base Color"].default_value = (*lin("#2e5a5a"), 1); wb.inputs["Roughness"].default_value = 0.08
wn = nt.nodes.new("ShaderNodeTexNoise"); wn.inputs["Scale"].default_value = 30
wbump = nt.nodes.new("ShaderNodeBump"); wbump.inputs["Strength"].default_value = 0.15
nt.links.new(wn.outputs["Fac"], wbump.inputs["Height"]); nt.links.new(wbump.outputs["Normal"], wb.inputs["Normal"])
ms = nt.nodes.new("ShaderNodeMixShader")
nt.links.new(img_node(to_image("water", water)), ms.inputs[0])
nt.links.new(bsdf.outputs[0], ms.inputs[1]); nt.links.new(wb.outputs[0], ms.inputs[2])
nt.links.new(ms.outputs[0], nt.nodes["Material Output"].inputs[0])
ground.data.materials.append(gm)

# grass tufts everywhere except paths, water, buildings and caves
blocked = np.maximum.reduce([path, water, bank * 0.7, cave, mask("rhwdF"), dirt * 1.3])
bpy.context.view_layer.objects.active = ground
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.subdivide(number_cuts=min(240, W * 5)); bpy.ops.object.mode_set(mode='OBJECT')
vg = ground.vertex_groups.new(name="grass")
for v in ground.data.vertices:
    gx = v.co.x + ground.location.x
    gy = -(v.co.y + ground.location.y) / K
    ix = int(np.clip(gx * R, 0, W * R - 1)); iy = int(np.clip(gy * R, 0, H * R - 1))
    vg.add([v.index], float(max(0.0, 1.0 - blocked[iy, ix]) * min(1.0, G.get("base", 1.0) * patch[iy, ix] ** G["exp"] + G.get("edge", 0.0) * near_feat[iy, ix])), 'REPLACE')
ps = ground.modifiers.new("grass", 'PARTICLE_SYSTEM').particle_system
st = ps.settings
st.type = 'HAIR'
# tufts: instanced little clumps of upright, splayed blades (dark at the root, sunlit at the tips)
def tuft(name, seed, n, height, palette):
    r = random.Random(seed)
    verts, faces, cols = [], [], []
    for i in range(n):
        a = r.uniform(0, math.tau); lean = r.uniform(0.15, 0.6); h = height * r.uniform(0.55, 1.0)
        w = r.uniform(0.02, 0.035); bx, by = r.gauss(0, 0.05), r.gauss(0, 0.05)
        dx, dy = math.cos(a), math.sin(a)
        px, py = -dy * w, dx * w
        mid = (bx + dx * lean * h * 0.35, by + dy * lean * h * 0.35, h * 0.55)
        tip = (bx + dx * lean * h, by + dy * lean * h, h)
        k = len(verts)
        verts += [(bx - px, by - py, 0), (bx + px, by + py, 0),
                  (mid[0] + px * 0.7, mid[1] + py * 0.7, mid[2]), (mid[0] - px * 0.7, mid[1] - py * 0.7, mid[2]), tip]
        faces += [(k, k + 1, k + 2, k + 3), (k + 3, k + 2, k + 4)]
        c = r.choice(palette)
        cols += [tuple(v * 0.55 for v in lin(c)), lin(c)]
    verts = [(z, y, -x) for (x, y, z) in verts]   # hair instances point their X axis along the strand (up)
    o = mesh_from(name, verts, faces, cols, vcol_mat("tuftmat", rough=0.8, sss=0.0))
    o.location = (0, 0, -50)
    return o
TUFT_GREENS = G["tufts"]
TUFT_DRY = G["tdry"]
tcol = bpy.data.collections.new("tufts")
bpy.context.scene.collection.children.link(tcol)
for i in range(6):
    t = tuft("tuft%d" % i, 40 + i, random.Random(i).randint(16, 26), 0.3 + 0.06 * (i % 3), TUFT_GREENS if i < 5 else TUFT_DRY)
    for c in t.users_collection:
        c.objects.unlink(t)
    tcol.objects.link(t)
st.count = 0 if INTERIOR else int(W * H * G["count"])
st.particle_size = G["size"]
st.hair_length = 1.0
st.render_type = 'COLLECTION'
st.instance_collection = tcol
st.use_collection_pick_random = True
st.size_random = 0.75
st.use_rotations = False
st.use_rotation_instance = True
st.child_type = 'NONE'
ps.vertex_group_density = "grass"
hm = bpy.data.materials.new("hairgrass"); hm.use_nodes = True
hb = hm.node_tree.nodes["Principled BSDF"]
hn = hm.node_tree.nodes.new("ShaderNodeTexNoise"); hn.inputs["Scale"].default_value = 3
hr = hm.node_tree.nodes.new("ShaderNodeValToRGB")
hr.color_ramp.elements[0].color = (*lin("#5e8a2c"), 1); hr.color_ramp.elements[1].color = (*lin("#b9bd5e"), 1)
hm.node_tree.links.new(hn.outputs["Fac"], hr.inputs[0])
hi = hm.node_tree.nodes.new("ShaderNodeHairInfo")
hroot = hm.node_tree.nodes.new("ShaderNodeMix"); hroot.data_type = 'RGBA'
hm.node_tree.links.new(hi.outputs["Intercept"], hroot.inputs["Factor"])
hroot.inputs[6].default_value = (*lin("#2c4a16"), 1)
hm.node_tree.links.new(hr.outputs[0], hroot.inputs[7])
hm.node_tree.links.new(hroot.outputs[2], hb.inputs["Base Color"])
ground.data.materials.append(hm)
st.material = 2
if INTERIOR:
    # beyond the walls is just darkness
    vm = tex_mat("void", "#000000", rough=1.0, var=0.0, bump=0)
    ground.data.materials.clear()
    ground.data.materials.append(vm)

FULL_REGION = os.environ.get("FULL_REGION") == "1"   # region look-dev with buildings, trees and props too
if REGION and not FULL_REGION:
    s.cycles.samples = 24
    cam = camera(W / 2, H / 2, W, W * PX, H * PX)
    x0, y0, x1, y1 = REGION
    s.render.use_border = True; s.render.use_crop_to_border = True
    s.render.border_min_x, s.render.border_max_x = x0 / W, x1 / W
    s.render.border_min_y, s.render.border_max_y = 1 - y1 / H, 1 - y0 / H
    s.render.filepath = os.path.join(TMP, "region.png")
    log("rendering region")
    bpy.ops.render.render(write_still=True)
    log("region done")
    sys.exit(0)

low = []          # low things baked into the ground picture
groups = {}       # sprite name -> (objects, base tile y)
def add(name, objs, base_y):
    if name in groups:
        groups[name][0].extend(objs)
    else:
        groups[name] = (list(objs), base_y)

# ---------------------------------------------------------------- buildings from r/h/w/d tiles
seen = set()
hi = 0
log("ground ready")
for y in range(H):
    for x in range(W):
        if not INTERIOR and tiles[y][x] in "rhwd" and (x, y) not in seen:
            stack, comp = [(x, y)], []
            seen.add((x, y))
            while stack:
                cx, cy = stack.pop(); comp.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if (nx, ny) not in seen and at(nx, ny) in "rhwd":
                        seen.add((nx, ny)); stack.append((nx, ny))
            xs = [c[0] for c in comp]; ys = [c[1] for c in comp]
            x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys), max(ys)
            doors = [cx + 0.5 for (cx, cy) in comp if tiles[cy][cx] == "d"]
            wins = [cx + 0.5 for (cx, cy) in comp if tiles[cy][cx] == "w"]
            add("house%d" % hi, kit.house(x0 + 0.05, x1 - 0.05, y0 + 1.3, y1 + 0.85, doors, wins, style=hi % 2, seed=hi), y1 + 0.9)
            hi += 1

# ---------------------------------------------------------------- trees, fences, rocks, flower beds, bridges
prng = random.Random(7)
for y in range(H):
    for x in range(W):
        c = tiles[y][x]
        if c == "T":
            jx, jy = prng.uniform(-0.2, 0.2), prng.uniform(-0.15, 0.15)
            size = prng.uniform(0.8, 1.05)
            interior = all(at(x + dx, y + dy) == "T" for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if interior and (x + y) % 3 == 0:
                continue   # thick woods: a few gaps so it doesn't look planted
            name = "tree_%d_%d" % (x, y)
            # natural trees (tools/render/trees.py): oak, beech and birch mixed, each one different
            objs = trees.make(name, x + 0.5 + jx, y + 0.7 + jy, trees.pick(x * 31 + y), size=size * 0.95, seed=x * 31 + y)
            add("trees_%d" % y, objs, y + 0.75 + jy)
        elif c == "R":
            add("rocks_%d" % y, kit.rock(x + 0.5, y + 0.6, 0.45, seed=x * 7 + y), y + 0.9)
        elif c == "#":
            # cave wall: tall broken slabs of stone with sharp faces and sediment bands (kit.cave_wall)
            add("walls_%d" % y, kit.cave_wall(x, y, prng), y + 0.95)
        elif c == "p":
            low.extend(kit.bush("bed%d_%d" % (x, y), x + 0.5, y + 0.5, 0.55, seed=x + y * 40,
                                flowers=[(kit.FLOWERS[(x + y) % 6], 0.3)]))
        elif c == "b":
            bx, by, _ = kit.W_(x + 0.5, y + 0.5)
            for k in range(5):
                low.append(box((bx - 0.4 + k * 0.2, by, 0.08), (0.18, K, 0.06), kit.M("wood")))
# fences: horizontal runs of f
for y in range(H):
    x = 0
    while x < W:
        if tiles[y][x] == "f":
            x2 = x
            while x2 + 1 < W and tiles[y][x2 + 1] == "f":
                x2 += 1
            add("fence_%d_%d" % (x, y), kit.fence_line((x + 0.1, y + 0.6), (x2 + 0.9, y + 0.6), seed=x + y), y + 0.75)
            x = x2 + 1
        else:
            x += 1
if INTERIOR:
    low.extend(furn.room(tiles, INTERIOR))
# pebbles and stones kicked about on the roads
if not INTERIOR:
    for i in range(int(W * H * 0.9)):
        fx, fy = prng.uniform(0.3, W - 0.3), prng.uniform(0.3, H - 0.3)
        pv = path[int(fy * R), int(fx * R)]
        if pv < 0.25 or prng.random() > pv * 0.8:
            continue
        px_, py_, _ = kit.W_(fx, fy)
        r_ = prng.uniform(0.025, 0.07) * (1.6 if prng.random() < 0.08 else 1)
        low.append(ball((px_, py_, r_ * 0.3), r_, kit.M("stone"), scale=(1.2, 1, 0.6), subdiv=1, displace=0.0))
# cave floors: grit, gravel and chips of fallen stone, thickest along the walls
if not INTERIOR and any("#" in row for row in tiles):
    rm = kit.cave_rock_mat()
    for i in range(W * H * 3):
        fx, fy = prng.uniform(0.3, W - 0.3), prng.uniform(0.3, H - 0.3)
        if tiles[int(fy)][int(fx)] != "_":
            continue
        near = sum(at(int(fx) + dx, int(fy) + dy) == "#" for dx in (-1, 0, 1) for dy in (-1, 0, 1))
        if prng.random() > 0.15 + near * 0.12:
            continue
        px_, py_, _ = kit.W_(fx, fy)
        r_ = prng.uniform(0.02, 0.06) * (2.2 if prng.random() < 0.1 * (1 + near) else 1)
        if r_ > 0.08:
            low.append(kit.crag((px_, py_, r_ * 0.3), r_, rm, scale=(1.2, 1, 0.6), seed=1000 + i, facets=0.3))
        else:
            low.append(ball((px_, py_, r_ * 0.3), r_, kit.M("stone"), scale=(1.2, 1, 0.6), subdiv=1, displace=0.0))
# scattered wildflowers and pebbles on open grass
for i in range(0 if INTERIOR else W * H // 6):
    fx, fy = prng.uniform(0.5, W - 0.5), prng.uniform(0.5, H - 0.5)
    if blocked[int(fy * R), int(fx * R)] > 0.05 or tiles[int(fy)][int(fx)] != ".":
        continue
    px_, py_, _ = kit.W_(fx, fy)
    m = tex_mat("wf%d" % (i % 6), kit.FLOWERS[i % 6], rough=0.6, var=0.2, bump=0)
    for k in range(5):
        a = k / 5 * math.tau
        low.append(ball((px_ + math.cos(a) * 0.045, py_ + math.sin(a) * 0.045, 0.2), 0.035, m, scale=(1, 1, 0.4), subdiv=1))

# ---------------------------------------------------------------- decor entities and signs
baked = []
for i, e in enumerate([e for e in mp.get("entities", []) if e.get("type") != "sprite"]):
    kind = e.get("type")
    art = e.get("art", kind)
    if kind not in ("decor", "sign") or art not in kit.DECOR:
        continue
    tx, ty = float(e["x"]) + 0.5, float(e["y"]) + 0.75
    kw = {k: e[k] for k in ("w", "h") if k in e}
    objs = kit.DECOR[art](tx, ty, **kw)
    if art in ("stairs", "trapdoor", "hatch", "bottles") or e.get("flat"):
        low.extend(objs)   # things you walk on or past: part of the ground picture
    else:
        base = float(e["y"]) + float(e.get("h", 1)) - 0.2
        add("decor_%d" % int(base), objs, base)
    baked.append(i)

log('scene built', len(groups), 'groups', len(bpy.data.objects), 'objects')
# ---------------------------------------------------------------- render
s.cycles.samples = (64 if CRISP else 24) if QUICK else (160 if CRISP else 64)
cam = camera(W / 2, H / 2, W, W * PX, H * PX)
sprite_objs = [o for objs, _ in groups.values() for o in objs]

def visible(objs):
    keep = set(objs)
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            o.visible_camera = o in keep and not o.get("nocam")

s.render.film_transparent = False
visible([o for o in bpy.context.scene.objects])
if REGION:
    x0, y0, x1, y1 = REGION
    s.render.use_border = True; s.render.use_crop_to_border = True
    s.render.border_min_x, s.render.border_max_x = x0 / W, x1 / W
    s.render.border_min_y, s.render.border_max_y = 1 - y1 / H, 1 - y0 / H
    s.render.filepath = os.path.join(TMP, "region_%s.png" % os.environ.get("LOOK", "crisp"))
    bpy.ops.render.render(write_still=True)
    log("full region done")
    sys.exit(0)  # bake everything into the ground so no gaps show under sprites
s.render.filepath = os.path.join(TMP, "ground.png")
log('rendering ground')
bpy.ops.render.render(write_still=True)
log('ground done')

s.render.film_transparent = True
s.cycles.samples = (64 if CRISP else 24) if QUICK else (128 if CRISP else 48)
ps.settings.display_percentage = 0
s.render.use_border = True
s.render.use_crop_to_border = True
meta = {}
deps = bpy.context.evaluated_depsgraph_get()
for name, (objs, base_y) in groups.items():
    # crop the render to the group's on-screen box (much faster than full frames)
    xs, ys = [], []
    for o in objs:
        oe = o.evaluated_get(deps)
        for c in oe.bound_box:
            p = world_to_camera_view(s, cam, oe.matrix_world @ __import__('mathutils').Vector(c))
            xs.append(p.x); ys.append(p.y)
    x0, x1 = max(0.0, min(xs) - 0.01), min(1.0, max(xs) + 0.01)
    y0, y1 = max(0.0, min(ys) - 0.01), min(1.0, max(ys) + 0.01)
    if x1 <= x0 or y1 <= y0:
        continue
    s.render.border_min_x, s.render.border_max_x = x0, x1
    s.render.border_min_y, s.render.border_max_y = y0, y1
    visible(objs)
    s.render.filepath = os.path.join(TMP, name + ".png")
    bpy.ops.render.render(write_still=True)
    log('rendered', name)
    meta[name] = {"base_y": base_y, "left": int(round(x0 * W * PX)), "top": int(round((1 - y1) * H * PX))}
json.dump({"meta": meta, "baked": baked}, open(os.path.join(TMP, "meta.json"), "w"))
print("RENDERED", len(meta), "sprites")
