"""Renders character sprite sheets: 4 directions (down, up, left, right) x 3 frames (stand, step, step).
Each frame is 160 x 160 px (2x). Characters are modeled from rounded shapes with faces, hands and
layered clothing, then posed per frame.
    python tools/render/people.py OUT_DIR [name ...]
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from common import *

args = [a for a in sys.argv[1:] if not a.endswith('.py')]
OUT = args[0] if args else '/tmp/people'
ONLY = args[1:]
os.makedirs(OUT, exist_ok=True)
FW, FH = 160, 160
SCALE = 1.12
# Characters are seen from lower than the ground (30 degrees down instead of 45) so faces read,
# the same trick classic pre-rendered RPGs used.
CHAR_THETA = math.radians(60)
FEET = 24   # px between frame bottom and the feet

PEOPLE = {
    # Wren Pickett, junior mail carrier: postal-blue coat, mustard scarf, cap and a big satchel
    "wren": dict(skin="#e8b48f", blush="#e58a7a", hair="#a3471e", eyes="#3b2a1e",
                 coat="#2f62a8", trim="#1d3e70", shirt="#efe6d2", legs="#6b4a2f", boots="#4a2c18",
                 cuff="#9a6a3c", belt="#3d2414", scarf="#e5a52a", cap="#284f8a", satchel="#a2602a",
                 skirt=0.62, height=1.0, girth=1.0, hairdo="tousled", letter=True),
    # Odo, the old postmaster: stout, burgundy frock coat, mustard waistcoat, white beard, spectacles
    "odo": dict(skin="#e2a98a", blush="#d9806e", hair="#ece7dc", eyes="#2c2620",
                coat="#8e2b33", trim="#5e1a20", shirt="#efe6d2", vest="#d9a441", legs="#4a3d35",
                boots="#3a2416", cuff="#c9a25a", belt="#3a2414", beard="#efe9df",
                skirt=0.42, height=0.94, girth=1.22, hairdo="bald", specs=True),
}


def rbox(loc, size, m, rot=(0, 0, 0), level=2):
    """Rounded box (a subdivided cube): pillows for torsos, boots, hands."""
    o = box(loc, size, m, rot)
    return smooth(o, level)


def person(p):
    h = p.get("height", 1.0)
    g = p.get("girth", 1.0)
    uid = str(id(p))
    def M(n, c, **kw):
        return tex_mat(n + uid, p[c] if c in p else c, **kw)
    skin = M("skin", "skin", rough=0.75, scale=3, var=0.15, bump=0.0)
    coat = M("coat", "coat", rough=0.9, scale=5, var=0.35, bump=0.15, bump_scale=60)
    trim = M("trim", "trim", rough=0.9, scale=5, var=0.3, bump=0.1)
    legs_m = M("legs", "legs", rough=0.9, scale=6, var=0.35, bump=0.15)
    boots = M("boots", "boots", rough=0.45, scale=4, var=0.4, bump=0.2)
    cuff_m = M("cuffs", "cuff", rough=0.5, scale=4, var=0.3, bump=0.2)
    belt = M("belt", "belt", rough=0.45, scale=4, var=0.3, bump=0.1)
    hair = M("hair", "hair", rough=0.6, scale=40, var=0.5, bump=0.6, bump_scale=90, grain='Z')
    brass = tex_mat("brass", "#f0c24a", "#a87a20", rough=0.3, metal=1.0, scale=3, var=0.3, bump=0)
    white = tex_mat("eyewhite", "#f6f1e8", rough=0.3, var=0.05, bump=0)
    pupil = tex_mat("pupil" + uid, p["eyes"], "#0c0806", rough=0.2, var=0.3, bump=0)
    blush = tex_mat("blush" + uid, p["blush"], rough=0.6, var=0.1, bump=0)
    mouth = tex_mat("mouth", "#8a3a32", rough=0.5, var=0.1, bump=0)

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

    def at(o, parent=root):
        o.parent = parent
        o.matrix_parent_inverse = parent.matrix_world.inverted()
        return o

    # ---- legs and boots
    hip_z = 0.9 * h
    for side, x in (("L", -0.12 * g), ("R", 0.12 * g)):
        hip = pivot("hip" + side, (x, 0, hip_z))
        at(cyl((x, 0, (hip_z + 0.3) / 2), 0.1 * g, hip_z - 0.3, legs_m, r2=0.078 * g), hip)
        at(cyl((x, 0, 0.19), 0.088, 0.34, boots, r2=0.094), hip)
        at(cyl((x, 0, 0.35), 0.105, 0.07, cuff_m, verts=16), hip)            # turned-down boot top
        at(rbox((x, -0.07, 0.065), (0.17, 0.32, 0.13), boots), hip)            # foot
        at(box((x, -0.07, 0.01), (0.17, 0.33, 0.025), tex_mat("sole", "#2a1a10", var=0.2, bump=0)), hip)

    # ---- torso, coat and skirt
    chest_z = hip_z + 0.36 * h
    t = cyl((0, 0, chest_z), 0.2 * g, 0.66 * h, coat, r2=0.235 * g, verts=24)
    t.scale = (1.0, 0.78, 1.0)
    smooth(t, 1)
    at(t)
    skirt_bottom = hip_z - p["skirt"] * h * 0.55
    hem = cyl((0, 0, skirt_bottom + 0.03), 0.265 * g, 0.05, trim, r2=0.26 * g, verts=24)      # hem
    hem.scale = (1.0, 0.85, 1.0)
    at(hem)
    # coat tails flaring a little over the legs
    tails = cyl((0, 0, (hip_z + skirt_bottom) / 2 + 0.03), 0.26 * g, hip_z - skirt_bottom + 0.06, coat, r2=0.2 * g, verts=24)
    tails.scale = (1.0, 0.85, 1.0)
    at(tails)
    if "vest" in p:
        vest = M("vest", "vest", rough=0.8, scale=8, var=0.35, bump=0.15)
        at(box((0, -0.165 * g, chest_z - 0.02), (0.2 * g, 0.04, 0.5 * h), vest))
        for i in range(4):
            at(ball((0, -0.19 * g, chest_z + 0.14 - i * 0.1), 0.016, brass, subdiv=2))
        for sx in (-1, 1):  # coat lapels and double row of brass buttons
            at(rbox((sx * 0.16 * g, -0.155 * g, chest_z + 0.08), (0.08, 0.05, 0.36), trim, rot=(0, sx * 0.25, 0)))
            for i in range(3):
                at(ball((sx * 0.21 * g, -0.175 * g, chest_z - 0.02 - i * 0.12), 0.025, brass, subdiv=2))
    else:
        # front opening of the coat with brass buttons
        at(box((0.02, -0.17 * g, chest_z - 0.05), (0.035, 0.03, 0.6 * h), trim))
        for i in range(4):
            at(ball((0.06, -0.175 * g, chest_z + 0.18 - i * 0.13), 0.024, brass, subdiv=2))
        at(rbox((-0.13 * g, -0.16 * g, chest_z + 0.1), (0.12, 0.04, 0.05), trim))     # breast pocket flap
    b = cyl((0, 0, hip_z + 0.08), 0.215 * g, 0.065, belt, verts=24)
    b.scale = (1.0, 0.82, 1.0)
    at(b)
    at(rbox((0, -0.18 * g, hip_z + 0.08), (0.08, 0.03, 0.075), brass, level=1))
    # collar
    neck_z = chest_z + 0.33 * h
    bpy.ops.mesh.primitive_torus_add(location=(0, 0, neck_z - 0.02), major_radius=0.14, minor_radius=0.05)
    at(smooth(assign(bpy.context.object, trim)))

    if "scarf" in p:
        sc = M("scarf", "scarf", rough=0.9, scale=14, var=0.4, bump=0.3, bump_scale=80, grain='X')
        bpy.ops.mesh.primitive_torus_add(location=(0, -0.01, neck_z + 0.01), major_radius=0.13, minor_radius=0.065)
        at(smooth(assign(bpy.context.object, sc)))
        at(rbox((0.08, -0.17, neck_z - 0.06), (0.1, 0.07, 0.1), sc))
        at(rbox((0.11, -0.19, neck_z - 0.22), (0.085, 0.04, 0.26), sc, rot=(0.15, 0.2, 0)))
        at(box((0.12, -0.205, neck_z - 0.36), (0.085, 0.03, 0.03), trim))           # stripe at the end
    if "satchel" in p:
        sm = M("satchel", "satchel", rough=0.5, scale=5, var=0.45, bump=0.3)
        dark = tex_mat("satchel_dark" + uid, "#6e3c16", rough=0.5, var=0.3, bump=0.2)
        at(rbox((0.31 * g, -0.01, hip_z - 0.02), (0.14, 0.4, 0.32), sm))
        at(rbox((0.385 * g, -0.01, hip_z + 0.05), (0.03, 0.42, 0.2), dark))           # flap
        at(rbox((0.405 * g, -0.01, hip_z + 0.0), (0.02, 0.07, 0.08), brass, level=1))
        if p.get("letter"):
            at(box((0.3 * g, 0.06, hip_z + 0.18), (0.03, 0.2, 0.14),
                   tex_mat("paper", "#fbf6ea", var=0.1, bump=0), rot=(0.25, 0, 0)))
            at(box((0.3 * g, 0.0, hip_z + 0.2), (0.035, 0.03, 0.035), tex_mat("seal", "#c4282a", var=0.1, bump=0)))
        bpy.ops.mesh.primitive_torus_add(location=(0.04, 0, chest_z - 0.06), major_radius=0.33 * g, minor_radius=0.028,
                                         rotation=(0, -0.75, 0))
        o = bpy.context.object
        o.scale = (1.0, 0.62, 1.0)
        at(smooth(assign(o, dark)))

    # ---- arms (pivot at the shoulder)
    sh_z = chest_z + 0.24 * h
    for side, sx in (("L", -1), ("R", 1)):
        x = sx * 0.255 * g
        sh = pivot("sh" + side, (x, 0, sh_z))
        at(ball((x, 0, sh_z), 0.092 * g, coat, subdiv=2), sh)
        at(cyl((x + sx * 0.02, 0, sh_z - 0.26 * h), 0.085 * g, 0.5 * h, coat, r2=0.072 * g), sh)
        at(cyl((x + sx * 0.025, 0, sh_z - 0.49 * h), 0.085, 0.08, cuff_m if "vest" in p else trim), sh)
        at(rbox((x + sx * 0.025, -0.01, sh_z - 0.6 * h), (0.1, 0.09, 0.13), skin), sh)       # hand
        at(ball((x + sx * 0.0, -0.06, sh_z - 0.57 * h), 0.03, skin, subdiv=2), sh)            # thumb

    # ---- head
    hz = sh_z + 0.37 * h
    head = pivot("head", (0, 0, sh_z + 0.08))
    at(cyl((0, 0, sh_z + 0.1), 0.075, 0.2, skin), head)
    at(ball((0, 0, hz), 0.25, skin, scale=(0.94, 0.9, 1.0), subdiv=4), head)
    for sx in (-1, 1):
        at(ball((sx * 0.235, 0.0, hz - 0.01), 0.06, skin, scale=(0.45, 0.75, 1.0), subdiv=2), head)     # ears
        at(ball((sx * 0.088, -0.2, hz + 0.0), 0.052, white, scale=(1.0, 0.5, 1.2), subdiv=2), head)  # eyes
        at(ball((sx * 0.088, -0.226, hz - 0.005), 0.033, pupil, scale=(1.0, 0.6, 1.15), subdiv=2), head)
        at(ball((sx * 0.135, -0.185, hz - 0.07), 0.042, blush, scale=(1.0, 0.35, 0.7), subdiv=2), head)  # cheeks
        brow_c = "beard" if "beard" in p else "hair"
        at(rbox((sx * 0.09, -0.215, hz + 0.085), (0.1, 0.03, 0.028),
                tex_mat("brow" + uid, p[brow_c], var=0.1, bump=0), rot=(0, sx * -0.18, 0), level=1), head)
    at(ball((0, -0.235, hz - 0.04), 0.042, skin, scale=(0.9, 1.0, 1.1), subdiv=2), head)                  # nose
    at(rbox((0, -0.215, hz - 0.12), (0.08, 0.02, 0.018), mouth, level=1), head)

    if p["hairdo"] == "tousled":
        top = 0.78 if "cap" in p else 0.9
        at(ball((0, 0.035, hz + 0.03), 0.262, hair, scale=(1.0, 0.98, top), subdiv=3, displace=0.03, seed=7), head)
        for i, (fx, fz, rz) in enumerate(((-0.15, 0.13, 0.5), (-0.06, 0.15, 0.15), (0.04, 0.15, -0.2), (0.13, 0.13, -0.5))):
            at(ball((fx, -0.19, hz + fz), 0.075, hair, scale=(0.8, 0.55, 1.3), subdiv=2), head).rotation_euler = (0.5, rz, 0)
        for sx in (-1, 1):   # side locks over the ears
            at(ball((sx * 0.22, -0.04, hz + 0.02), 0.07, hair, scale=(0.6, 0.9, 1.4), subdiv=2), head)
        for i in range(5):   # back of the hair, a little shaggy at the nape
            a = (i - 2) * 0.35
            at(ball((math.sin(a) * 0.17, 0.15 + math.cos(a) * 0.04, hz - 0.12), 0.08, hair, scale=(0.9, 0.8, 1.3), subdiv=2), head)
    else:   # bald on top with a fringe of hair around the back
        at(ball((0, 0.06, hz - 0.03), 0.245, hair, scale=(1.0, 0.95, 0.55), subdiv=3, displace=0.03, seed=9), head)
        for sx in (-1, 1):
            at(ball((sx * 0.215, -0.02, hz + 0.0), 0.08, hair, scale=(0.6, 1.0, 1.0), subdiv=2), head)
    if "beard" in p:
        bm = M("beard", "beard", rough=0.7, scale=50, var=0.4, bump=0.7, bump_scale=90, grain='Z')
        at(ball((0, -0.12, hz - 0.17), 0.2, bm, scale=(1.05, 0.75, 1.1), subdiv=3, displace=0.03, seed=11), head)
        for sx in (-1, 1):  # moustache
            at(ball((sx * 0.07, -0.24, hz - 0.085), 0.06, bm, scale=(1.3, 0.6, 0.6), subdiv=2), head).rotation_euler = (0, sx * 0.35, 0)
    if p.get("specs"):
        rim = tex_mat("rim", "#e2b54a", rough=0.25, metal=1.0, var=0.2, bump=0)
        for sx in (-1, 1):
            bpy.ops.mesh.primitive_torus_add(location=(sx * 0.085, -0.235, hz + 0.01), major_radius=0.055,
                                             minor_radius=0.011, rotation=(math.pi / 2, 0, 0))
            at(smooth(assign(bpy.context.object, rim)), head)
        at(box((0, -0.24, hz + 0.02), (0.06, 0.012, 0.012), rim), head)
    if "cap" in p:
        cm = M("cap", "cap", rough=0.85, scale=6, var=0.35, bump=0.15)
        at(cyl((0, 0.03, hz + 0.19), 0.25, 0.07, cm, r2=0.265, verts=24), head)
        at(cyl((0, 0.03, hz + 0.235), 0.265, 0.03, cm, r2=0.25, verts=24), head)
        at(cyl((0, 0.03, hz + 0.16), 0.254, 0.035, trim, verts=24), head)            # band
        at(rbox((0, -0.23, hz + 0.15), (0.3, 0.12, 0.025), trim, rot=(0.15, 0, 0), level=1), head)   # peak
        at(ball((0, -0.235, hz + 0.2), 0.032, brass, scale=(1, 0.4, 1), subdiv=2), head)            # badge
    return root, piv


def pose(piv, root, frame):
    swing = (0, 0.42, -0.42)[frame]
    piv["hipL"].rotation_euler = (swing, 0, 0)
    piv["hipR"].rotation_euler = (-swing, 0, 0)
    piv["shL"].rotation_euler = (-swing * 0.75, 0, -0.05)
    piv["shR"].rotation_euler = (swing * 0.75, 0, 0.05)
    piv["head"].rotation_euler = (0.06, 0, 0)
    root.location.z = 0.0 if frame == 0 else 0.03


for name, p in PEOPLE.items():
    if ONLY and name not in ONLY:
        continue
    s = reset()
    s.cycles.samples = 64
    sun()
    root, piv = person(p)
    root.scale = (SCALE, SCALE, SCALE)
    bpy.ops.mesh.primitive_plane_add(size=60)
    floor = bpy.context.object
    floor.is_shadow_catcher = True
    # (outline is added after rendering, see sheet.py)
    floor.visible_camera = True
    ortho_h = FH / PX
    shift = (ortho_h / 2 - FEET / PX) / ortho_h
    camera(0, 0, FW / PX, FW, FH, shift_y=shift, theta=CHAR_THETA)
    for d, yaw in enumerate((0, math.pi, -math.pi / 2, math.pi / 2)):   # down, up, left, right
        root.rotation_euler = (0, 0, yaw)
        for f in range(3):
            pose(piv, root, f)
            s.render.filepath = os.path.join(OUT, "_%s_%d_%d.png" % (name, d, f))
            bpy.ops.render.render(write_still=True)
    print("rendered", name)
print("DONE")
