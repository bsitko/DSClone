"""Renders four-legged critters (the runaway pig, cellar and cave rats): 4 directions (down, up, left,
right) x 7 frames (stand, 6 trot frames), 160 x 160 px each (2x), same camera as people.py.
    python tools/render/critters.py OUT_DIR [name ...]
Pack with sheet.py like the people.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector
from common import *

args = [a for a in sys.argv[1:] if not a.endswith('.py')]
OUT = args[0] if args else '/tmp/critters'
ONLY = args[1:]
os.makedirs(OUT, exist_ok=True)
FW = FH = int(round(80 * PX / 32))
FEET = 12 * PX / 32
CHAR_THETA = math.radians(60)
TROT = 6

CRITTERS = {
    # a fat pink farm pig with muddy legs: body length 1.0 = about a tile and a quarter
    "pig": dict(body="#e9b3a0", dark="#b9806c", mud="#6a4e34", snout="#e49a8c", size=0.62, girth=0.36, legs=0.16,
                ear="flop", tail="curl", snout_len=0.1, long=1.45),
    # a big brown rat with a long bare tail
    "rat": dict(body="#7a6a58", dark="#4a3e32", mud="#4a3e32", snout="#d8a094", size=0.36, girth=0.13, legs=0.06,
                ear="round", tail="long", snout_len=0.09, long=1.5),
    # Old Nell's goat: shaggy off-white with a brown saddle, little curved horns and a beard
    "goat": dict(body="#e4ddcc", dark="#8a6a4a", mud="#5a4a3a", snout="#d8b8a8", size=0.5, girth=0.22, legs=0.2,
                 ear="flop", tail="tuft", snout_len=0.08, horns=True, beard=True, long=1.6),
}


def build(c, t, moving, uid):
    """The critter facing -Y; t in [0,1) is the trot phase."""
    L, G, LEG = c["size"], c["girth"], c["legs"]
    body = tex_mat("body" + uid, c["body"], c["dark"], rough=0.75, scale=5, var=0.35, bump=0.25, bump_scale=60)
    dark = tex_mat("dark" + uid, c["dark"], rough=0.8, var=0.3, bump=0.2)
    mud = tex_mat("mud" + uid, c["mud"], "#2e2216", rough=0.9, var=0.5, bump=0.4)
    snout = tex_mat("snout" + uid, c["snout"], rough=0.6, var=0.2, bump=0.1)
    eye = tex_mat("eye", "#14100c", rough=0.15, var=0.1, bump=0)
    th = t * math.tau
    bob = 0.02 * L * abs(math.sin(th)) if moving else 0.0
    z = LEG + G * 0.9 + bob
    objs = []
    # body: a long rounded barrel
    long = c.get("long", 1.4)
    objs.append(ball((0, 0, z), G, body, scale=(1.0, long, 0.92), subdiv=3, displace=0.006, seed=2))
    # head, at the front end of the body
    hy = -G * long * 0.95
    hz = z + G * 0.25
    objs.append(ball((0, hy, hz), G * 0.62, body, scale=(0.95, 1.05, 0.9), subdiv=3))
    sy = hy - G * 0.55 - c["snout_len"] * 0.5
    objs.append(cyl((0, sy, hz - G * 0.12), G * 0.26, c["snout_len"] + 0.02, snout, rot=(math.pi / 2, 0, 0), verts=18,
                    r2=G * 0.22))
    for sx in (-1, 1):
        objs.append(ball((sx * G * 0.28, hy - G * 0.45, hz + G * 0.16), G * 0.07, eye, subdiv=2))
        if c["ear"] == "flop":
            o = ball((sx * G * 0.38, hy - G * 0.2, hz + G * 0.42), G * 0.24, dark, scale=(0.9, 1.1, 0.25), subdiv=2)
            o.rotation_euler = (0.7, sx * 0.5, 0)
        else:
            o = ball((sx * G * 0.42, hy + G * 0.1, hz + G * 0.48), G * 0.24, snout, scale=(1.0, 0.3, 1.0), subdiv=2)
        objs.append(o)
    # legs: diagonal pairs trot together
    for i, (sx, sy_) in enumerate(((-1, -1), (1, 1), (1, -1), (-1, 1))):
        ph = 0 if i < 2 else math.pi
        swing = (0.32 * math.sin(th + ph)) if moving else 0.0
        lift = (0.35 * max(0.0, math.cos(th + ph)) * LEG) if moving else 0.0
        ly = sy_ * G * long * 0.6
        top = Vector((sx * G * 0.55, ly, z - G * 0.4))
        foot = Vector((sx * G * 0.58, ly - math.sin(swing) * (LEG + G * 0.5), lift + 0.01))
        objs.append(limb(tuple(top), tuple(top.lerp(foot, 0.6)), G * 0.2, G * 0.13, body))
        objs.append(limb(tuple(top.lerp(foot, 0.6)), tuple(foot), G * 0.13, G * 0.11, mud))
    if c.get("horns"):
        horn = tex_mat("horn", "#8a7a62", "#4a3e30", rough=0.5, var=0.3, bump=0.2)
        for sx in (-1, 1):
            a = Vector((sx * G * 0.2, hy - G * 0.05, hz + G * 0.5))
            b = Vector((sx * G * 0.3, hy + G * 0.35, hz + G * 0.85))
            objs.append(limb(tuple(a), tuple(b), G * 0.09, G * 0.03, horn))
    if c.get("beard"):
        objs.append(ball((0, sy + 0.01, hz - G * 0.45), G * 0.12, dark, scale=(0.7, 0.7, 1.4), subdiv=2))
    # tail
    ty = G * long * 0.95
    if c["tail"] == "tuft":
        objs.append(ball((0, ty, z + G * 0.45), G * 0.16, dark, scale=(0.6, 0.8, 1.3), subdiv=2))
    elif c["tail"] == "curl":
        bpy.ops.mesh.primitive_torus_add(location=(0, ty + 0.02, z + G * 0.3), major_radius=G * 0.13, minor_radius=G * 0.035,
                                         rotation=(0, math.pi / 2, 0))
        objs.append(smooth(assign(bpy.context.object, body)))
    else:
        wag = 0.15 * math.sin(th * 2) if moving else 0.0
        pts = [Vector((math.sin(k * 0.6 + wag) * 0.05 * k, ty + k * L * 0.28, z - G * 0.4 - k * 0.025)) for k in range(5)]
        for a, b in zip(pts, pts[1:]):
            objs.append(limb(tuple(a), tuple(b), G * 0.1, G * 0.08, snout))
    return objs


for name, c in CRITTERS.items():
    if ONLY and name not in ONLY:
        continue
    s = reset()
    s.cycles.samples = 128 if CRISP else 64
    sun()
    bpy.ops.mesh.primitive_plane_add(size=60)
    bpy.context.object.is_shadow_catcher = True
    ortho_h = FH / PX
    shift = (ortho_h / 2 - FEET / PX) / ortho_h
    camera(0, 0, FW / PX, FW, FH, shift_y=shift, theta=CHAR_THETA)
    bpy.ops.object.empty_add(location=(0, 0, 0))
    root = bpy.context.object
    frames = [(0.0, False)] + [(i / TROT, True) for i in range(TROT)]
    for f, (t, moving) in enumerate(frames):
        objs = build(c, t, moving, name)
        for o in objs:
            o.parent = root
        for d, yaw in enumerate((0, math.pi, -math.pi / 2, math.pi / 2)):
            root.rotation_euler = (0, 0, yaw)
            s.render.filepath = os.path.join(OUT, "_%s_%d_%d.png" % (name, d, f))
            bpy.ops.render.render(write_still=True)
        root.rotation_euler = (0, 0, 0)
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)
    print("rendered", name)
print("DONE")
