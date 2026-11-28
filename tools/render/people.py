"""Renders character sprite sheets: 4 directions (down, up, left, right) x 3 frames (stand, step, step).
Each frame is 80 x 112 px (2x). Characters are built from simple shapes and posed per frame.
    python tools/render/people.py OUT_DIR
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from common import *

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith('.py') else '/tmp/people'
os.makedirs(OUT, exist_ok=True)
FW, FH = 160, 160
SCALE = 1.4

PEOPLE = {
    "wren": dict(skin=(0.82, 0.6, 0.45), hair=(0.42, 0.18, 0.08), tunic=(0.2, 0.28, 0.4), legs=(0.3, 0.22, 0.15),
                 boots=(0.18, 0.11, 0.07), belt=(0.25, 0.15, 0.08), cap=(0.16, 0.22, 0.32), scarf=(0.55, 0.15, 0.1),
                 satchel=(0.4, 0.25, 0.12), height=1.0),
    "odo": dict(skin=(0.8, 0.58, 0.45), hair=(0.78, 0.76, 0.72), beard=(0.8, 0.78, 0.74), tunic=(0.42, 0.36, 0.3),
                tabard=(0.18, 0.26, 0.4), legs=(0.24, 0.2, 0.18), boots=(0.15, 0.1, 0.07), belt=(0.25, 0.15, 0.08),
                height=0.95, girth=1.25),
}

def person(p):
    """Returns (root empty, dict of pivot empties) for a character built around the origin."""
    h = p.get("height", 1.0)
    g = p.get("girth", 1.0)
    M = lambda n, c, **kw: mat(n + str(id(p)), c, **kw)
    skin = M("skin", p["skin"], rough=0.6)
    tunic = M("tunic", p["tunic"], rough=0.9, bump=0.3, bump_scale=60, noise_var=0.3)
    legs_m = M("legs", p["legs"], rough=0.9, noise_var=0.2)
    boots = M("boots", p["boots"], rough=0.5)
    belt = M("belt", p["belt"], rough=0.5)
    hair = M("hair", p["hair"], rough=0.7, bump=0.6, bump_scale=80)
    bpy.ops.object.empty_add(location=(0, 0, 0))
    root = bpy.context.object
    piv = {}

    def pivot(name, loc, parent=root):
        bpy.ops.object.empty_add(location=loc)
        e = bpy.context.object
        e.name = name
        e.parent = parent
        e.matrix_parent_inverse = parent.matrix_world.inverted()
        piv[name] = e
        return e

    def attach(o, parent):
        o.parent = parent
        o.matrix_parent_inverse = parent.matrix_world.inverted()
        return o

    hip_z = 0.95 * h
    for side, x in (("L", -0.14 * g), ("R", 0.14 * g)):
        hip = pivot("hip" + side, (x, 0, hip_z))
        attach(cyl((x, 0, hip_z - 0.3 * h), 0.085 * g, 0.6 * h, legs_m, r2=0.07 * g), hip)
        attach(cyl((x, 0, hip_z - 0.75 * h), 0.08, 0.32 * h, boots), hip)
        attach(box((x, -0.06, 0.05), (0.16, 0.3, 0.1), boots), hip)
    # torso (tunic flares a little to a skirt)
    attach(cyl((0, 0, hip_z + 0.32 * h), 0.2 * g, 0.75 * h, tunic, r2=0.17 * g, verts=20), root)
    attach(cyl((0, 0, hip_z - 0.1 * h), 0.25 * g, 0.3 * h, tunic, r2=0.2 * g, verts=20), root)
    attach(cyl((0, 0, hip_z + 0.05), 0.215 * g, 0.08, belt, verts=20), root)
    attach(box((0, -0.2 * g, hip_z + 0.05), (0.07, 0.03, 0.07), mat("brass", (0.8, 0.6, 0.2), rough=0.3, metal=1.0)), root)
    if "tabard" in p:
        tb = M("tabard", p["tabard"], rough=0.9, noise_var=0.2)
        attach(box((0, -0.19 * g, hip_z + 0.15), (0.26, 0.04, 0.9 * h), tb), root)
        attach(box((0, 0.19 * g, hip_z + 0.15), (0.26, 0.04, 0.9 * h), tb), root)
        attach(ball((0, -0.22 * g, hip_z + 0.35), 0.05, mat("brass", (0.8, 0.6, 0.2), rough=0.3, metal=1.0), scale=(1, 0.4, 1), subdiv=2), root)
    if "satchel" in p:
        sm = M("satchel", p["satchel"], rough=0.6, bump=0.3)
        attach(box((0.27 * g, -0.02, hip_z + 0.08), (0.1, 0.32, 0.28), sm), root)
        attach(box((0, 0, hip_z + 0.42), (0.04, 0.44, 0.06), sm, rot=(0, 0.65, 0)), root)
    sh_z = hip_z + 0.62 * h
    for side, x in (("L", -0.27 * g), ("R", 0.27 * g)):
        sh = pivot("sh" + side, (x, 0, sh_z))
        attach(cyl((x, 0, sh_z - 0.24 * h), 0.07, 0.5 * h, tunic, r2=0.06), sh)
        attach(ball((x, 0, sh_z - 0.52 * h), 0.065, skin), sh)
    # head
    hz = sh_z + 0.27 * h
    head = pivot("head", (0, 0, sh_z + 0.05))
    attach(cyl((0, 0, sh_z + 0.07), 0.07, 0.12, skin), head)
    attach(ball((0, 0, hz), 0.2, skin, scale=(0.92, 0.95, 1.05)), head)
    attach(ball((0, -0.19, hz - 0.02), 0.035, skin), head)  # nose
    for x in (-0.07, 0.07):
        attach(ball((x, -0.175, hz + 0.02), 0.024, mat("eye", (0.05, 0.04, 0.03), rough=0.3)), head)
    attach(ball((0, 0.045, hz + 0.06), 0.205, hair, scale=(0.98, 0.95, 0.8)), head)
    if "beard" in p:
        bm = M("beard", p["beard"], rough=0.8, bump=0.8, bump_scale=60)
        attach(ball((0, -0.11, hz - 0.13), 0.14, bm, scale=(1.0, 0.7, 1.0)), head)
    if "cap" in p:
        cm = M("cap", p["cap"], rough=0.8, noise_var=0.2)
        attach(cyl((0, 0.02, hz + 0.16), 0.2, 0.08, cm, r2=0.18, verts=20), head)
        attach(box((0, -0.2, hz + 0.13), (0.22, 0.1, 0.025), cm, rot=(0.25, 0, 0)), head)
    if "scarf" in p:
        sc = M("scarf", p["scarf"], rough=0.9, noise_var=0.2)
        attach(cyl((0, 0, sh_z + 0.04), 0.14, 0.09, sc, verts=16), root)
        attach(box((0.08, -0.15, sh_z - 0.12), (0.07, 0.03, 0.25), sc), root)
    return root, piv

def pose(piv, frame):
    swing = (0, 0.45, -0.45)[frame]
    piv["hipL"].rotation_euler = (swing, 0, 0)
    piv["hipR"].rotation_euler = (-swing, 0, 0)
    piv["shL"].rotation_euler = (-swing * 0.8, 0, 0.06)
    piv["shR"].rotation_euler = (swing * 0.8, 0, -0.06)

for name, p in PEOPLE.items():
    s = reset()
    s.cycles.samples = 48
    sun()
    root, piv = person(p)
    root.scale = (SCALE, SCALE, SCALE)
    # shadow catcher floor
    bpy.ops.mesh.primitive_plane_add(size=8)
    bpy.ops.object.select_all(action='DESELECT')
    floor = bpy.data.objects["Plane"]
    floor.is_shadow_catcher = True
    # camera: frame is 1.25 tiles wide, 1.75 tall; feet sit 16 px above the bottom
    ortho_h = FH / PX
    shift = (ortho_h / 2 - 24 / PX) / ortho_h
    camera(0, 0, FW / PX, FW, FH, shift_y=shift)
    frames = []
    for d, yaw in enumerate((0, math.pi, -math.pi / 2, math.pi / 2)):   # down, up, left, right
        root.rotation_euler = (0, 0, yaw)
        for f in range(3):
            pose(piv, f)
            fp = os.path.join(OUT, "_%s_%d_%d.png" % (name, d, f))
            s.render.filepath = fp
            bpy.ops.render.render(write_still=True)
            frames.append(fp)
    print("rendered", name)
print("DONE")
