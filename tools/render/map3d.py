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
import water as wt
import rocks
import fences
import castle
castle.register(kit.DECOR)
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
sun(mp.get("light", ""))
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
# flagstone paving (town squares, courtyards): crisp edges with a slightly ragged border
pave = np.clip((blur(mask(":G"), 2) - 0.5 + wob * 0.35) * 6 + 0.5, 0, 1)
path = path * (1 - pave)
# ponds, streams, fords, cliffs and waterfalls: see water.py
HAS_WATER = any(c in row for row in tiles for c in wt.WET + wt.FALL)
WF = wt.fields(tiles, R, wob, blur, mask, mp.get("flow_from", "north")) if HAS_WATER else None
wetm = WF["wet"] if HAS_WATER else np.zeros((H * R, W * R), np.float32)
cliffm = mask(wt.CLIFF + wt.FALL)
bank = np.clip(blur(wetm, 6) * 2.2, 0, 1) * (1 - wetm)
UNDER = any("_" in row for row in tiles)
cave = mask("_#") + (mask("R~-,") if UNDER else 0)   # underground, boulders and pools sit on cave floor
# roads are worn, not swept: two wheel ruts, a darker damp edge, the odd puddle
pb = blur(mask("="), 14)
rut = np.exp(-((pb - 0.86) / 0.075) ** 2) * np.clip(1 - np.abs(blur(rng.random(pb.shape).astype(np.float32), 4) - 0.5) * 3, 0.3, 1)
rut = rut * path
# Bill 2026-12-15: "the road is too clean". A grassy crown between the wheel ruts, churned dark patches,
# hoof and boot prints, and more puddles and stones (below), so lanes read as used, muddy and uneven.
crown = np.clip((pb - 0.9) * 12, 0, 1) * path * np.clip(0.5 + wob * 2.5, 0, 1)
edge = np.clip(1 - np.abs(path - 0.45) * 2.6, 0, 1)
def _pud(n, seed):
    r = np.random.default_rng(seed)
    m = np.zeros_like(path)
    for _ in range(n):
        cx, cy, rr = r.uniform(0, W), r.uniform(0, H), r.uniform(0.15, 0.4)
        d = np.hypot((xx - cx) / 1.6, yy - cy) / rr + wob * 2
        m = np.maximum(m, np.clip((1 - d) * 4, 0, 1))
    return m
puddle = _pud(int(W * H / 12), 21) * np.clip(path * 1.3 - 0.3, 0, 1)
water = puddle * 0.85     # road puddles: a glossy film on the ground (ponds and streams get real water)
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
# mud (u): trodden, wet earth by doors, troughs and pens: dark, churned, with standing puddles
mudm = np.clip((blur(mask("u"), 5) - 0.5 + wob * 1.2 + grain * 0.7) * 3.0 + 0.5, 0, 1)
if mudm.any():
    _mr = np.random.default_rng(33)
    mpud = np.zeros_like(path)     # small standing puddles, mostly away from the mud's dry rim
    for _ in range(int(mask("u").sum() / (R * R) * 0.8)):
        cx, cy, rr = _mr.uniform(0, W), _mr.uniform(0, H), _mr.uniform(0.08, 0.2)
        d = np.hypot((xx - cx) / 1.5, yy - cy) / rr + wob * 2.5 + grain * 0.6
        mpud = np.maximum(mpud, np.clip((1 - d) * 4, 0, 1))
    water = np.maximum(water, mpud * np.clip(mudm * 1.8 - 0.8, 0, 1) * 0.85)
    _pr = np.random.default_rng(41)
    prints = np.zeros_like(path)   # boot and hoof prints pressed into it
    for _ in range(int(mask("u").sum() / (R * R) * 7)):
        cx, cy = _pr.uniform(0, W), _pr.uniform(0, H)
        d = np.hypot((xx - cx) / 0.6, yy - cy) / 0.07
        prints = np.maximum(prints, np.clip((1 - d) * 2, 0, 1))
    prints *= mudm
near = np.clip(blur(np.maximum(mask("=bd"), mask("rhw") * 0.5), 20) * 3, 0, 1)
# rocky ground (stony earth, scree, bare rock) and the rubble round outcrops and slopes: see rocks.py
RF = rocks.fields(tiles, mask, blur, wob, grain)
# open ground: sandy soil (S) and wild meadow (M), long grass and flowers
sand = np.clip((blur(mask("S"), 5) - 0.5 + wob * 1.3 + grain * 0.9) * 3.0 + 0.5, 0, 1) * (1 - RF["any"])
RF["sand"] = sand
meadow = np.clip((blur(mask("M"), 7) - 0.5 + wob * 0.8) * 2.5 + 0.5, 0, 1) * (1 - RF["any"]) * (1 - sand)
dirt = (1 - pave) * (1 - RF["any"]) * (1 - sand) * np.clip(blobs(int(W * H / 18), 0.3, 0.9, 11) * (0.35 + near) + np.clip(blur(path, 10) * 1.6 - 0.2, 0, 1) * 0.45, 0, 1) * (1 - path) * (1 - np.clip(wetm * 2, 0, 1)) * (1 - cliffm)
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
dirt_c, _ = ramp(14, "#5e4a30", "#8e7656", 12)
sand_a, sand_f = ramp(260, "#6e5638", "#b09470", 10)
sand_b, sand_g = ramp(6, "#5e4a32", "#a88e68", 6)
sand_c = mix(sand_g, sand_a, sand_b)    # big uneven patches over the fine grit
churn_r, churn_rf = ramp(14, "#3a2a1a", "#a08460", 5)     # dark, damp, churned stretches along the lanes
sand_c = mix(churn_rf, churn_r, sand_c)
# clods, hoof scuffs and grit, sized in tiles (world position), so they stay sharp at any map size
_rg = nt.nodes.new("ShaderNodeNewGeometry")
def _wnoise(scale, detail, c0, c1, lo=0.35, hi=0.65):
    n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = scale; n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = 0.65
    nt.links.new(_rg.outputs["Position"], n.inputs["Vector"])
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.elements[0].color = (*lin(c0), 1); r.color_ramp.elements[1].color = (*lin(c1), 1)
    r.color_ramp.elements[0].position = lo; r.color_ramp.elements[1].position = hi
    nt.links.new(n.outputs["Fac"], r.inputs[0])
    return r.outputs[0], n.outputs["Fac"]
clods, clods_f = _wnoise(7.0, 10, "#3a2a18", "#b09470")
cm_ = nt.nodes.new("ShaderNodeMix"); cm_.data_type = 'RGBA'; cm_.blend_type = 'OVERLAY'; cm_.inputs["Factor"].default_value = 0.6
nt.links.new(sand_c, cm_.inputs[6]); nt.links.new(clods, cm_.inputs[7])
sand_c = cm_.outputs[2]
_gv = nt.nodes.new("ShaderNodeTexVoronoi"); _gv.inputs["Scale"].default_value = 9.0     # grit and small stones
nt.links.new(_rg.outputs["Position"], _gv.inputs["Vector"])
_gr = nt.nodes.new("ShaderNodeValToRGB")
_gr.color_ramp.elements[0].color = (*lin("#8a7c66"), 1); _gr.color_ramp.elements[1].color = (*lin("#4a3a28"), 1)
_gr.color_ramp.elements[0].position = 0.0; _gr.color_ramp.elements[1].position = 0.12
nt.links.new(_gv.outputs["Distance"], _gr.inputs[0])
_gm = nt.nodes.new("ShaderNodeMix"); _gm.data_type = 'RGBA'; _gm.blend_type = 'OVERLAY'; _gm.inputs["Factor"].default_value = 0.35
nt.links.new(sand_c, _gm.inputs[6]); nt.links.new(_gr.outputs[0], _gm.inputs[7])
sand_c = _gm.outputs[2]
ROAD_H = clods_f      # the road surface is lumpy (bump, below)
mud_c, _ = ramp(7, "#5a4630", "#8a7050")
cave_a, _ = ramp(3, "#2e2a26", "#6e665c", 10)
cave_b, cave_g = ramp(28, "#2a2520", "#5a5248", 8)       # packed grit and scuffs over the big damp patches
cave_c = mix(cave_g, cave_a, cave_b)
col = mix(img_node(to_image("dirt", dirt)), grass_c, dirt_c)
col = mix(img_node(to_image("path", path)), col, sand_c)
grit_c, _ = ramp(40, "#6a5434", "#9a8460", 6)
col = mix(img_node(to_image("edge", edge * 0.6)), col, grit_c)
rut_c, _ = ramp(40, "#3a2a1c", "#5e4a30")
col = mix(img_node(to_image("rut", np.clip(rut * 0.75 + puddle * 0.9, 0, 1))), col, rut_c)
crown_c, _ = ramp(30, "#4a5224", "#6e6a38", 8)            # trampled grass and weeds down the middle
col = mix(img_node(to_image("crown", crown * 0.75)), col, crown_c)
_rp = np.random.default_rng(57)
rprints = np.zeros_like(path)
for _ in range(int(path.sum() / (R * R) * 3)):
    cx, cy = _rp.uniform(0, W), _rp.uniform(0, H)
    if path[min(H * R - 1, int(cy * R)), min(W * R - 1, int(cx * R))] < 0.6:
        continue
    d = np.hypot((xx - cx) / 0.7, yy - cy) / 0.06
    rprints = np.maximum(rprints, np.clip((1 - d) * 2, 0, 1))
rprint_c, _ = ramp(25, "#3a2a18", "#54402a")
col = mix(img_node(to_image("road_prints", rprints * path * 0.7)), col, rprint_c)
col = mix(img_node(to_image("bank", bank)), col, mud_c)
if mudm.any():
    mud_a, _ = ramp(9, "#3a2a1a", "#6a5034", 10)
    mud_b, mud_g = ramp(2.5, "#2e2216", "#5a4430", 4)
    churn, churn_f = ramp(38, "#2a1e12", "#7a6244", 14)      # clods, scuffs and drying crust
    mud_c2 = mix(churn_f, mix(mud_g, mud_a, mud_b), churn)
    col = mix(img_node(to_image("mud", mudm)), col, mud_c2)
    wet_rim, _ = ramp(20, "#2a1d12", "#3e2c1c")               # darker, wetter where it meets the grass
    col = mix(img_node(to_image("mud_rim", np.clip(1 - np.abs(mudm - 0.45) * 3, 0, 1) * 0.6)), col, wet_rim)
    print_c, _ = ramp(30, "#21170e", "#33251a")
    col = mix(img_node(to_image("prints", prints * 0.8)), col, print_c)
col = mix(img_node(to_image("cave", cave)), col, cave_c)
if meadow.any():
    hay_c, _ = ramp(3.0, "#4a7428", "#7a8a3a", 5)   # sun-bleached seed heads over the green
    col = mix(img_node(to_image("meadow", meadow * 0.45)), col, hay_c)
col, ROCK_H = rocks.ground_colors(nt, mix, img_node, to_image, RF, col)
pave_h = None
if pave.any():
    # flagstones laid in courses, each stone its own tone, dark gritty joints with a little moss
    pg = nt.nodes.new("ShaderNodeNewGeometry")
    pw = nt.nodes.new("ShaderNodeTexNoise"); pw.inputs["Scale"].default_value = 1.6
    nt.links.new(pg.outputs["Position"], pw.inputs["Vector"])
    psc = nt.nodes.new("ShaderNodeVectorMath"); psc.operation = 'SCALE'; psc.inputs[3].default_value = 0.07
    nt.links.new(pw.outputs["Color"], psc.inputs[0])
    pad = nt.nodes.new("ShaderNodeVectorMath"); pad.operation = 'ADD'
    nt.links.new(pg.outputs["Position"], pad.inputs[0]); nt.links.new(psc.outputs[0], pad.inputs[1])
    # irregular stone setts: each voronoi cell one stone, its own tone; joints from the distance to an edge
    vor = nt.nodes.new("ShaderNodeTexVoronoi"); vor.feature = 'F1'; vor.inputs["Scale"].default_value = 3.2
    vor.inputs["Randomness"].default_value = 0.85
    nt.links.new(pad.outputs[0], vor.inputs["Vector"])
    vedge = nt.nodes.new("ShaderNodeTexVoronoi"); vedge.feature = 'DISTANCE_TO_EDGE'; vedge.inputs["Scale"].default_value = 3.2
    vedge.inputs["Randomness"].default_value = 0.85
    nt.links.new(pad.outputs[0], vedge.inputs["Vector"])
    jr = nt.nodes.new("ShaderNodeMapRange"); jr.inputs["From Min"].default_value = 0.02; jr.inputs["From Max"].default_value = 0.12
    nt.links.new(vedge.outputs["Distance"], jr.inputs["Value"])
    stone_r = nt.nodes.new("ShaderNodeValToRGB")
    els = stone_r.color_ramp.elements
    els[0].color = (*lin("#6e685c"), 1); els[1].color = (*lin("#bdb4a0"), 1)
    e2 = els.new(0.5); e2.color = (*lin("#968c78"), 1)
    nt.links.new(vor.outputs["Color"], stone_r.inputs[0])
    joint_c, _ = ramp(30, "#3e3828", "#5a5038", 6)
    jm = nt.nodes.new("ShaderNodeMix"); jm.data_type = 'RGBA'
    nt.links.new(jr.outputs["Result"], jm.inputs["Factor"]); nt.links.new(joint_c, jm.inputs[6]); nt.links.new(stone_r.outputs[0], jm.inputs[7])
    pb_ = jr   # joints sink (used for the bump below)
    ptone, _ = ramp(2.6, "#7a7466", "#c4bcaa", 2)
    pm = nt.nodes.new("ShaderNodeMix"); pm.data_type = 'RGBA'; pm.blend_type = 'MULTIPLY'; pm.inputs["Factor"].default_value = 0.45
    nt.links.new(jm.outputs[2], pm.inputs[6]); nt.links.new(ptone, pm.inputs[7])
    pgrit, _ = ramp(60, "#6a6454", "#b0a894", 8)
    pm2 = nt.nodes.new("ShaderNodeMix"); pm2.data_type = 'RGBA'; pm2.blend_type = 'OVERLAY'; pm2.inputs["Factor"].default_value = 0.35
    nt.links.new(pm.outputs[2], pm2.inputs[6]); nt.links.new(pgrit, pm2.inputs[7])
    pstain, _ = ramp(0.8, "#5a5040", "#ffffff", 3)
    pm3 = nt.nodes.new("ShaderNodeMix"); pm3.data_type = 'RGBA'; pm3.blend_type = 'MULTIPLY'; pm3.inputs["Factor"].default_value = 0.35
    nt.links.new(pm2.outputs[2], pm3.inputs[6]); nt.links.new(pstain, pm3.inputs[7])
    col = mix(img_node(to_image("pave", pave)), col, pm3.outputs[2])
    pave_h = (pb_.outputs["Result"], img_node(to_image("pave_h", pave)))
if HAS_WATER:
    col = wt.bed_colors(nt, ramp, mix, img_node, to_image, WF, col)
nt.links.new(col, bsdf.inputs["Base Color"])
bn = nt.nodes.new("ShaderNodeBump"); bn.inputs["Strength"].default_value = 0.5
if pave_h is not None:
    # joints sink between the stones
    inv = nt.nodes.new("ShaderNodeMath"); inv.operation = 'MULTIPLY'; inv.inputs[1].default_value = 1.0
    nt.links.new(pave_h[0], inv.inputs[0])
    hm_ = nt.nodes.new("ShaderNodeMix"); hm_.data_type = 'FLOAT'
    nt.links.new(pave_h[1], hm_.inputs["Factor"]); nt.links.new(sand_f, hm_.inputs[2]); nt.links.new(inv.outputs[0], hm_.inputs[3])
    nt.links.new(hm_.outputs[0], bn.inputs["Height"])
else:
    nt.links.new(sand_f, bn.inputs["Height"])
for _fac, _h in ROCK_H:
    # stones stand up out of the ground; cracks and gaps sink
    _src = bn.inputs["Height"].links[0].from_socket
    _hm = nt.nodes.new("ShaderNodeMix"); _hm.data_type = 'FLOAT'
    nt.links.new(_fac, _hm.inputs["Factor"]); nt.links.new(_src, _hm.inputs[2]); nt.links.new(_h, _hm.inputs[3])
    nt.links.new(_hm.outputs[0], bn.inputs["Height"])
_src = bn.inputs["Height"].links[0].from_socket
_hm = nt.nodes.new("ShaderNodeMix"); _hm.data_type = 'FLOAT'
nt.links.new(img_node(to_image("road_h", path)), _hm.inputs["Factor"]); nt.links.new(_src, _hm.inputs[2]); nt.links.new(ROAD_H, _hm.inputs[3])
nt.links.new(_hm.outputs[0], bn.inputs["Height"])
nt.links.new(bn.outputs["Normal"], bsdf.inputs["Normal"])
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
blocked = np.maximum.reduce([path * (1 - crown * 0.8), water, mudm, np.clip(wetm * 1.5, 0, 1), bank * 0.7, cave, cliffm, mask("rhwdmFCO" + rocks.TALL), dirt * 1.3, pave,
                             RF["stony"] * 0.7, RF["scree"] * 0.97, RF["slab"] * 0.88, sand * 0.8])
if any("_" in row for row in tiles):
    blocked = np.ones_like(blocked)   # underground: no grass at all, not even at a pool edge
bpy.context.view_layer.objects.active = ground
bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.subdivide(number_cuts=min(240, W * 5)); bpy.ops.object.mode_set(mode='OBJECT')
vg = ground.vertex_groups.new(name="grass")
for v in ground.data.vertices:
    gx = v.co.x + ground.location.x
    gy = -(v.co.y + ground.location.y) / K
    ix = int(np.clip(gx * R, 0, W * R - 1)); iy = int(np.clip(gy * R, 0, H * R - 1))
    vg.add([v.index], float(max(0.0, 1.0 - blocked[iy, ix]) * min(1.0, G.get("base", 1.0) * patch[iy, ix] ** G["exp"] + G.get("edge", 0.0) * near_feat[iy, ix] + meadow[iy, ix])), 'REPLACE')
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


# ---------------------------------------------------------------- water, banks, cliffs, falls, bridges
def wt_bridges():
    """Plank bridges over the water from b tiles: a deck across the gap, posts, and a rail on the far side."""
    objs, seen_b = [], set()
    wood, oak = kit.M("wood"), kit.M("oak")
    for y in range(H):
        for x in range(W):
            if tiles[y][x] != "b" or (x, y) in seen_b or (x, y) in DRAWBRIDGES:
                continue
            stack, comp = [(x, y)], []
            seen_b.add((x, y))
            while stack:
                cx, cy = stack.pop(); comp.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if (nx, ny) not in seen_b and at(nx, ny) == "b" and (nx, ny) not in DRAWBRIDGES:
                        seen_b.add((nx, ny)); stack.append((nx, ny))
            xs = [c[0] for c in comp]; ys = [c[1] for c in comp]
            x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys), max(ys) + 1
            # which way you walk across: toward the side with land
            wet_ns = sum(at(cx, y0 - 1) in wt.WET for cx in range(x0, x1)) + sum(at(cx, y1) in wt.WET for cx in range(x0, x1))
            wet_ew = sum(at(x0 - 1, cy) in wt.WET for cy in range(y0, y1)) + sum(at(x1, cy) in wt.WET for cy in range(y0, y1))
            ew = wet_ns >= wet_ew      # water north/south of it: you cross east-west
            r = random.Random(x * 31 + y)
            if ew:
                a, b = x0 - 0.35, x1 + 0.35
                n = int((b - a) / 0.22)
                for k in range(n):
                    px = a + (k + 0.5) * (b - a) / n
                    t = (px - a) / (b - a)
                    z = 0.14 + 0.12 * math.sin(t * math.pi)
                    lx, ly, _ = kit.W_(px, (y0 + y1) / 2)
                    objs.append(box((lx, ly, z), (0.2, (y1 - y0) * K * 0.92, 0.06), wood, rot=(r.uniform(-0.03, 0.03), 0, r.uniform(-0.03, 0.03))))
                for ex in (a + 0.1, b - 0.1):
                    for ey in (y0 + 0.08, y1 - 0.08):
                        objs.append(cyl(kit.W_(ex, ey, 0.05), 0.07, 0.6, oak, verts=8))
                # rail along the north side only, so nobody looks as if they walk through it
                for kx in range(int(math.ceil(b - a)) + 1):
                    px = a + 0.15 + kx * (b - a - 0.3) / max(1, int(math.ceil(b - a)))
                    t = (px - a) / (b - a)
                    objs.append(cyl(kit.W_(px, y0 + 0.12, 0.45 + 0.12 * math.sin(t * math.pi)), 0.045, 0.62, oak, verts=6))
                L = b - a
                objs.append(cyl(kit.W_((a + b) / 2, y0 + 0.12, 0.78), 0.04, L, oak, rot=(0, math.pi / 2, 0), verts=6))
            else:
                a, b = y0 - 0.35, y1 + 0.35
                n = int((b - a) / 0.22)
                for k in range(n):
                    py = a + (k + 0.5) * (b - a) / n
                    lx, ly, _ = kit.W_((x0 + x1) / 2, py)
                    objs.append(box((lx, ly, 0.16), ((x1 - x0) * 0.92, 0.2 * K, 0.06), wood, rot=(r.uniform(-0.03, 0.03), r.uniform(-0.03, 0.03), 0)))
                for side in (x0 + 0.08, x1 - 0.08):
                    for kx in range(int(math.ceil(b - a)) + 1):
                        py = a + 0.15 + kx * (b - a - 0.3) / max(1, int(math.ceil(b - a)))
                        objs.append(cyl(kit.W_(side, py, 0.45), 0.045, 0.62, oak, verts=6))
                    lx, ly, _ = kit.W_(side, (a + b) / 2)
                    objs.append(cyl((lx, ly, 0.76), 0.04, (b - a) * K, oak, rot=(math.pi / 2, 0, 0), verts=6))
    return objs


def wt_scene():
    """The water surface, the falls and cliffs, and what grows and lies along the banks."""
    objs = []
    r = random.Random(17)
    nr = np.random.default_rng(17)
    def px_at(fx, fy, a):
        return a[int(np.clip(fy * R, 0, H * R - 1)), int(np.clip(fx * R, 0, W * R - 1))]
    # cliffs and the water pouring over them
    for si, seg in enumerate(wt.cliff_runs(tiles)):
        x0, x1, y0, y1 = seg
        cl = x0 == 0 or at(x0 - 1, y1) in "T#^v"
        cr = x1 == W or at(x1, y1) in "T#^v"
        falls = [x for x in range(x0, x1) if any(tiles[yy][x] == wt.FALL for yy in range(y0, y1 + 1))]
        face, h, base_y = wt.cliff_face(bpy, mesh_from, tex_mat, K, seg, si, cl, cr, falls, lin)
        objs.append(face)
        runs = []
        for x in falls:
            if runs and runs[-1][1] == x:
                runs[-1][1] = x + 1
            else:
                runs.append([x, x + 1])
        for xa_, xb_ in runs:
            objs.extend(wt.waterfall(bpy, mesh_from, lin, K, xa_, xb_, h, base_y, si * 10 + xa_))
        # fallen rocks along the foot of the face, where it meets dry ground
        for x in range(x0, x1):
            if at(x, y1 + 1) not in wt.WET and r.random() < 0.45:
                objs.extend(kit.rock(x + r.uniform(0.2, 0.8), y1 + 1.05, r.uniform(0.18, 0.32), seed=si * 50 + x))
    if not HAS_WATER:
        return objs
    # stones in the current: some breaking the surface with foam around them
    rocks = []
    for i in range(int(W * H * 0.35)):
        fx, fy = r.uniform(0.3, W - 0.3), r.uniform(0.3, H - 0.3)
        d, mv, sh = px_at(fx, fy, WF["depth"]), px_at(fx, fy, WF["moving"]), px_at(fx, fy, WF["shore"])
        if not px_at(fx, fy, WF["inside"]) or mv < 0.5:
            continue
        if sh > 0.3 and r.random() < 0.6:
            rocks.append((fx, fy, r.uniform(0.08, 0.16), -0.06))       # bank stones, half sunk
        elif 0.25 < d < 0.75 and r.random() < 0.12:
            rocks.append((fx, fy, r.uniform(0.15, 0.24), -0.12))       # a rock mid-stream
    for (fx, fy, sz, z) in rocks:
        bx, by, _ = kit.W_(fx, fy)
        objs.append(ball((bx, by, z), sz, kit.M("stone"), scale=(1.3, 1.0, 0.7), subdiv=3, displace=0.06, seed=int(fx * 100 + fy)))
        if z < -0.1:
            yy, xx_ = np.mgrid[0:H * R, 0:W * R]
            ring = np.exp(-(((xx_ / R - fx) / (sz * 2.2)) ** 2 + ((yy / R - fy) / (sz * 1.7)) ** 2))
            WF["foam"] = np.maximum(WF["foam"], ring.astype(np.float32) * 0.8 * np.clip(WF["streak"] * 0.4 + 0.8, 0, 1))
    # gravel and flat stones in the fords
    for i in range(int(W * H * 2)):
        fx, fy = r.uniform(0.3, W - 0.3), r.uniform(0.3, H - 0.3)
        if at(int(fx), int(fy)) != wt.FORD or r.random() < 0.5:
            continue
        bx, by, _ = kit.W_(fx, fy)
        sz = r.uniform(0.04, 0.12)
        objs.append(ball((bx, by, -0.1), sz, kit.M("stone"), scale=(1.4, 1.1, 0.45), subdiv=2, displace=0.0))
    if any("_" in row for row in tiles):
        objs.append(wt.water_plane(bpy, W, H, K, 0.012, wt.water_material(bpy, to_image, WF, lin)))
        return objs        # underground: a still, dark pool, no reeds or lilies
    # reeds and rushes along still water and slow banks; lily pads out on the pond
    reeds = [wt.reed(bpy, mesh_from, vcol_mat, lin, "reedproto%d" % k, 90 + k, n=r.randint(10, 18), height=r.uniform(0.7, 1.0)) for k in range(5)]
    for rd in reeds:
        rd.location = (0, 0, -60)
    for i in range(int(W * H * 4)):
        fx, fy = r.uniform(0.3, W - 0.3), r.uniform(0.3, H - 0.3)
        w_, mv = px_at(fx, fy, wetm), px_at(fx, fy, WF["moving"])
        if not (0.15 < w_ < 0.75) or r.random() < 0.55 + mv * 0.4:
            continue
        if at(int(fx), int(fy)) in "b=":
            continue
        src = r.choice(reeds)
        o = src.copy(); bpy.context.collection.objects.link(o)
        bx, by, _ = kit.W_(fx, fy)
        o.location = (bx, by, -0.08 * w_); o.rotation_euler = (0, 0, r.uniform(0, 6.28)); s_ = r.uniform(0.7, 1.15)
        o.scale = (s_, s_, s_)
        objs.append(o)
    for i in range(int(W * H * 0.6)):
        fx, fy = r.uniform(0.3, W - 0.3), r.uniform(0.3, H - 0.3)
        if px_at(fx, fy, WF["depth"]) < 0.3 or px_at(fx, fy, WF["moving"]) > 0.15 or r.random() < 0.5:
            continue
        bx, by, _ = kit.W_(fx, fy)
        for k in range(r.randint(1, 3)):
            objs.extend(wt.lily(bpy, mesh_from, vcol_mat, lin, "lily%d_%d" % (i, k), bx + r.uniform(-0.25, 0.25), by + r.uniform(-0.2, 0.2), 0.02, r.uniform(0.09, 0.15), i * 5 + k))
    objs.append(wt.water_plane(bpy, W, H, K, 0.012, wt.water_material(bpy, to_image, WF, lin)))
    return objs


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
        if not INTERIOR and tiles[y][x] in "rhwdm" and (x, y) not in seen:
            stack, comp = [(x, y)], []
            seen.add((x, y))
            while stack:
                cx, cy = stack.pop(); comp.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if (nx, ny) not in seen and at(nx, ny) in "rhwdm":
                        seen.add((nx, ny)); stack.append((nx, ny))
            xs = [c[0] for c in comp]; ys = [c[1] for c in comp]
            x0, x1, y0, y1 = min(xs), max(xs) + 1, min(ys), max(ys)
            doors = [cx + 0.5 for (cx, cy) in comp if tiles[cy][cx] == "d"]
            wins = [cx + 0.5 for (cx, cy) in comp if tiles[cy][cx] == "w"]
            shops = [cx + 0.5 for (cx, cy) in comp if tiles[cy][cx] == "m"]
            add("house%d" % hi, kit.house(x0 + 0.05, x1 - 0.05, y0 + 1.3, y1 + 0.85, doors, wins, style=hi % 2, seed=hi, shops=shops), y1 + 0.9)
            hi += 1

# ---------------------------------------------------------------- castles: walls (C), towers (O), gates (G), drawbridges
DRAWBRIDGES = set()
if not INTERIOR and any(c in row for row in tiles for c in "COG"):
    outside = castle.outside_mask(tiles)
    gates = []      # (x0, x1, y) runs of gate tiles along a row
    for y in range(H):
        x = 0
        while x < W:
            if tiles[y][x] == "G":
                x2 = x
                while x2 + 1 < W and tiles[y][x2 + 1] == "G":
                    x2 += 1
                gates.append((x, x2 + 1, y))
                x = x2 + 1
            else:
                x += 1
    under_gate = set()
    for (gx0, gx1, gy) in gates:
        under_gate |= {(gx0 - 1, gy), (gx1, gy)}
        add("gate_%d_%d" % (gx0, gy), castle.gatehouse(gx0, gx1, gy, tiles, gx0 * 7 + gy), gy + 1.25)
        # bridge tiles straight south of the gate: a drawbridge on chains
        comp, yy = [], gy + 1
        while yy < min(H, gy + 3) and not all(at(cx, yy) == "b" for cx in range(gx0, gx1)) and not any(at(cx, yy) in wt.WET for cx in range(gx0, gx1)):
            yy += 1     # a strip of bank between the gate and the moat
        while yy < H and all(at(cx, yy) == "b" for cx in range(gx0, gx1)):
            comp += [(cx, yy) for cx in range(gx0, gx1)]
            yy += 1
        if comp:
            DRAWBRIDGES |= set(comp)
            low.extend(castle.drawbridge(gx0, gx1, min(c[1] for c in comp), yy - 1, gy + 1.3, gx0 + gy))
    for y in range(H):
        for x in range(W):
            if tiles[y][x] == "C" and (x, y) not in under_gate:
                add("castle_%d" % y, castle.wall_tile(tiles, outside, x, y, x * 13 + y), y + 0.97)
    seen_o = set()
    for y in range(H):
        for x in range(W):
            if tiles[y][x] == "O" and (x, y) not in seen_o:
                stack, comp = [(x, y)], []
                seen_o.add((x, y))
                while stack:
                    cx, cy = stack.pop(); comp.append((cx, cy))
                    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                        if (nx, ny) not in seen_o and at(nx, ny) == "O":
                            seen_o.add((nx, ny)); stack.append((nx, ny))
                xs = [c[0] for c in comp]; ys = [c[1] for c in comp]
                add("tower_%d_%d" % (x, y), castle.tower(min(xs), min(ys), max(xs) + 1, max(ys) + 1, x * 5 + y), max(ys) + 0.94)   # behind the wall ends, which hide its flanks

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
            # weathered boulders in the cliffs' stone (rocks.py); ROCK_LOOK=old for the earlier round stones
            objs = kit.rock(x + 0.5, y + 0.6, 0.45, seed=x * 7 + y) if os.environ.get("ROCK_LOOK") == "old" else rocks.boulder(x, y, x * 7 + y)
            add("rocks_%d" % y, objs, y + 0.9)
        elif c == "#":
            # cave wall: tall broken slabs of stone with sharp faces and sediment bands (kit.cave_wall)
            add("walls_%d" % y, kit.cave_wall(x, y, prng), y + 0.95)
        elif c == "p":
            low.extend(kit.bush("bed%d_%d" % (x, y), x + 0.5, y + 0.5, 0.55, seed=x + y * 40,
                                flowers=[(kit.FLOWERS[(x + y) % 6], 0.3)]))
# fences and walls (f rail, j split-rail, W wattle, Y dry-stone wall): runs, corners and uprights, see fences.py
fences.build(tiles, add)
# rock outcrops (A) and rocky slopes (n)
rocks.outcrops(tiles, add)
for si, seg in enumerate(rocks.slope_runs(tiles)):
    x0_, x1_, y0_, y1_ = seg
    cl = x0_ == 0 or at(x0_ - 1, y1_) in "T#^vnA"
    cr = x1_ == W or at(x1_, y1_) in "T#^vnA"
    add("slope_%d_%d" % (x0_, y1_), rocks.slope_face(seg, 300 + si, cl, cr), y1_ + 0.98)
if INTERIOR:
    # stairwells going down cut a hole in the floor boards
    INTERIOR["holes"] = [[int(e["x"]), int(e["y"]), int(e.get("w", 1)), int(e.get("h", 1))]
                         for e in mp.get("entities", []) if e.get("type") == "decor" and e.get("art") in kit.HOLES]
    low.extend(furn.room(tiles, INTERIOR))
low.extend(wt_bridges())
if HAS_WATER or cliffm.any():
    low.extend(wt_scene())
if not INTERIOR and RF["any"].any():
    low.extend(rocks.scatter(tiles, RF, R))
# pebbles and stones kicked about on the roads
if not INTERIOR:
    for i in range(int(W * H * 2.2)):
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
for i in range(0 if INTERIOR else W * H // 6 + int(meadow.sum() / (R * R) * 3)):
    fx, fy = prng.uniform(0.5, W - 0.5), prng.uniform(0.5, H - 0.5)
    if blocked[int(fy * R), int(fx * R)] > 0.05 or tiles[int(fy)][int(fx)] not in ".M":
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
    if art in kit.FLAT or e.get("flat"):
        low.extend(objs)   # things you walk on or past: part of the ground picture
    else:
        base = float(e["y"]) + float(e.get("h", 1)) - 0.2
        add("decor_%d" % int(base), objs, base)
    baked.append(i)

log('scene built', len(groups), 'groups', len(bpy.data.objects), 'objects')
# ---------------------------------------------------------------- render
s.cycles.samples = (64 if CRISP else 24) if QUICK else (160 if CRISP else 64)
if os.environ.get("SAMPLES"):
    s.cycles.samples = int(os.environ["SAMPLES"])   # e.g. fewer at 3x, where each pixel is smaller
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
FOUNTAINS = [e for e in mp.get("entities", []) if e.get("art") == "fountain" and "x" in e]
if HAS_WATER or cliffm.any() or FOUNTAINS:
    # which pixels show water, and which falling water: the game makes those shimmer and run
    white = bpy.data.materials.new("fxmask_surf"); white.use_nodes = True
    em = white.node_tree.nodes.new("ShaderNodeEmission"); em.inputs[0].default_value = (1, 0, 0, 1)
    white.node_tree.links.new(em.outputs[0], white.node_tree.nodes["Material Output"].inputs[0])
    fallm = bpy.data.materials.new("fxmask_fall"); fallm.use_nodes = True
    em2 = fallm.node_tree.nodes.new("ShaderNodeEmission"); em2.inputs[0].default_value = (0, 1, 0, 1)
    fallm.node_tree.links.new(em2.outputs[0], fallm.node_tree.nodes["Material Output"].inputs[0])
    saved = {}
    for o in bpy.context.scene.objects:
        if o.type != 'MESH':
            continue
        if o.get("water"):
            saved[o.name] = [sl.material for sl in o.material_slots]
            for sl in o.material_slots:
                sl.material = fallm if o.name.startswith("fall_") else white
        else:
            o.is_holdout = True
    ps.settings.display_percentage = 0
    s.render.film_transparent = True
    samples0, den0 = s.cycles.samples, s.cycles.use_denoising
    s.cycles.samples = 4; s.cycles.use_denoising = False
    s.render.filepath = os.path.join(TMP, "water_mask.png")
    bpy.ops.render.render(write_still=True)
    s.cycles.samples, s.cycles.use_denoising = samples0, den0
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            o.is_holdout = False
            if o.name in saved:
                for sl, m_ in zip(o.material_slots, saved[o.name]):
                    sl.material = m_
    ps.settings.display_percentage = 100
    im = bpy.data.images.load(os.path.join(TMP, "water_mask.png"))
    pxs = np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4)[::-1]
    f4 = PX // R
    pxs = pxs[:H * R * f4, :W * R * f4].reshape(H * R, f4, W * R, f4, 4).mean(axis=(1, 3))
    wet_ok = np.clip(wetm * 1.3 - 0.1, 0, 1)
    for e in FOUNTAINS:   # a fountain's basin and bowl count as water too (they shimmer; the spill pours)
        fx_, fy_ = int(e["x"]), int(e["y"])
        wet_ok[max(0, (fy_ - 2) * R):(fy_ + 3) * R, max(0, fx_ * R):(fx_ + 3) * R] = 1
    surf_v = np.clip(pxs[..., 0] * pxs[..., 3], 0, 1) * wet_ok
    fall_v = np.clip(pxs[..., 1] * pxs[..., 3], 0, 1)
    if WF is None:
        WF = {"tx": np.zeros_like(surf_v), "ty": np.ones_like(surf_v), "moving": np.zeros_like(surf_v), "foam": np.zeros_like(surf_v)}
    g = np.clip(0.5 + WF["tx"] * 0.5 * (0.15 + WF["moving"] * 0.85), 0, 1)
    bb = np.clip(0.5 + WF["ty"] * 0.5 * (0.15 + WF["moving"] * 0.85), 0, 1)
    g = g * (1 - fall_v) + 0.5 * fall_v
    bb = bb * (1 - fall_v) + 1.0 * fall_v
    a = np.clip(np.maximum(WF["foam"] * 0.5 * surf_v, fall_v), 0, 1)
    fx = np.dstack([np.maximum(surf_v, fall_v), g, bb, a])
    from PIL import Image as _PI
    _PI.fromarray((np.clip(fx, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(TMP, "water_fx.png"))
    log('water fx saved')
elif os.path.exists(os.path.join(TMP, "water_fx.png")):
    os.remove(os.path.join(TMP, "water_fx.png"))

s.render.film_transparent = True
s.cycles.samples = (64 if CRISP else 24) if QUICK else (128 if CRISP else 48)
if os.environ.get("SAMPLES"):
    s.cycles.samples = int(os.environ["SAMPLES"])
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
