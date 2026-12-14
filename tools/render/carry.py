"""Renders the things Wren can carry, as small sprites the game hangs on him (data.json items with
"carry"): a bucket of water held by its handle, a sack of charcoal for the shoulder. Same camera as people.
    python tools/render/carry.py OUT_DIR      ->  carry_bucket.png, carry_sack.png (raw, 2x)
then  python3 tools/render/carry.py --pack OUT_DIR PACK_DIR   (grade and sharpen into PACK/art)
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
if "--pack" in sys.argv:
    from PIL import Image
    import crisp
    src, pack = [a for a in sys.argv[1:] if not a.startswith("--")][:2]
    for n in ("carry_bucket", "carry_sack"):
        im = Image.open(os.path.join(src, n + ".png")).convert("RGBA")
        crisp.sharpen(im).save(os.path.join(pack, "art", n + ".png"))
        print("packed", n)
    sys.exit(0)
import bpy
from common import *
import kit
from kit import M

OUT = [a for a in sys.argv[1:] if not a.endswith('.py')][0]
os.makedirs(OUT, exist_ok=True)
FW = 56


def bucket():
    m = tex_mat("bstave", "#8a6238", "#4e341c", scale=30, grain='Z', bump=0.7)
    o = [lathe((0, 0, -0.17), [(0.1, 0.0), (0.12, 0.05), (0.135, 0.25), (0.13, 0.27)], m, 18)]
    for z in (-0.12, 0.04):
        bpy.ops.mesh.primitive_torus_add(location=(0, 0, z), major_radius=0.13 + (z + 0.17) * 0.07, minor_radius=0.008)
        o.append(assign(bpy.context.object, M("iron")))
    o.append(cyl((0, 0, 0.06), 0.12, 0.01, tex_mat("bwater", "#3e6a7a", "#16303a", rough=0.05, var=0.5, bump=0.05), verts=18))
    bpy.ops.mesh.primitive_torus_add(location=(0, 0, 0.1), major_radius=0.13, minor_radius=0.009, rotation=(math.pi / 2, 0, 0))
    h = bpy.context.object
    assign(h, M("rope"))
    return o + [h]


def sack():
    m = tex_mat("csack", "#9a8a6a", "#5a4a32", rough=0.95, scale=9, var=0.5, bump=0.5, bump_scale=60)
    o = [ball((0, 0, 0), 0.22, m, scale=(1.5, 0.8, 0.9), subdiv=3, displace=0.05, seed=4)]
    o.append(cyl((0.33, 0, 0.02), 0.06, 0.12, m, rot=(0, math.pi / 2, 0), verts=10))
    for k in range(6):   # charcoal showing at the mouth, smudges
        o.append(ball((0.38 + (k % 2) * 0.03, (k - 3) * 0.015, 0.06), 0.035, tex_mat("coal", "#1c1a18", "#060606", rough=0.6), subdiv=1, displace=0.01, seed=k))
    return o


for name, build in (("carry_bucket", bucket), ("carry_sack", sack)):
    s = reset()
    sun()
    s.cycles.samples = 128
    camera(0, 0, FW / 64, FW, FW, theta=math.radians(60))   # always 2x: the game shows it at half size
    objs = build()
    s.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
print("DONE")
