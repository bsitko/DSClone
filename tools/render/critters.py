"""Renders four-legged critters (the runaway pig, cellar and cave rats): 4 directions (down, up, left,
right) x 7 frames (stand, 6 trot frames), 160 x 160 px each (2x), same camera as people.py.
The rat has its own rig and 9 frames, like the people: stand (sniffing), 6 scurry frames (a bounding
gallop with the spine bunching and stretching), crouch (the wind-up before a bite) and the bite lunge.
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
    "rat": dict(body="#6a5e50", dark="#3a322a", mud="#4a3e32", snout="#c48e84", size=0.36, girth=0.13, legs=0.06,
                ear="round", tail="long", snout_len=0.09, long=1.5, rig="rat"),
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


def build_rat(c, pose, t, uid):
    """A brown rat facing -Y. pose: stand (up on its haunches a little, sniffing), run (t = gallop phase
    in [0,1)), crouch (bunched, head low, ears back: about to bite) or bite (stretched out, jaws open)."""
    G = c["girth"]
    fur = tex_mat("ratfur" + uid, c["body"], c["dark"], rough=0.92, scale=30, var=0.55, bump=0.9, bump_scale=160)
    belly = tex_mat("ratbelly" + uid, "#9a8c78", "#5e5446", rough=0.92, scale=30, var=0.4, bump=0.6, bump_scale=160)
    pink = tex_mat("ratpink" + uid, c["snout"], "#7a5048", rough=0.55, scale=8, var=0.35, bump=0.2)
    tailm = tex_mat("rattail" + uid, "#a88a80", "#6a5048", rough=0.6, scale=40, var=0.25, bump=0.6, bump_scale=200)
    eye = tex_mat("rateye", "#0a0807", rough=0.08, var=0.05, bump=0)
    tooth = tex_mat("rattooth", "#d8b060", "#8a6a28", rough=0.4, var=0.2, bump=0)
    whisk = tex_mat("ratwhisker", "#d8d0c4", "#8a847a", rough=0.6, var=0.1, bump=0)
    th = t * math.tau
    s = math.sin(th) if pose == "run" else 0.0          # +1 stretched out, -1 bunched up
    hip_y, chest_y = G * 1.0, -G * 0.75                 # body centers along the spine
    hip_z, chest_z = G * 1.15, G * 1.0                 # up on its legs, so the legs read
    head_dy, head_dz, jaw = 0.0, 0.0, 0.0
    ear_back = 0.0
    if pose == "run":
        hip_y += 0.4 * G * s
        chest_y -= 0.4 * G * s
        lift = 0.45 * G * max(0.0, math.cos(th))         # airborne between strides
        hip_z += lift + 0.25 * G * (-s)                   # the back arches when bunched
        chest_z += lift
        head_dy = -0.1 * G
    elif pose == "stand":
        chest_z += 0.35 * G                              # up on its haunches, nose in the air
        chest_y += 0.15 * G
        head_dz = 0.45 * G
    elif pose == "crouch":
        hip_y -= 0.15 * G; chest_y += 0.25 * G
        hip_z += 0.25 * G; chest_z -= 0.25 * G           # hunched, front end low
        head_dz = -0.25 * G; head_dy = 0.1 * G
        ear_back = 0.6
    elif pose == "bite":
        hip_y += 0.35 * G; chest_y -= 0.5 * G
        hip_z -= 0.1 * G; chest_z += 0.05 * G
        head_dy = -0.35 * G
        jaw = 1.0
    o = []
    # body: a fat pear of haunches and a narrower chest, a lighter belly under it
    o.append(ball((0, hip_y, hip_z), G * 1.12, fur, scale=(1.0, 1.25, 0.9), subdiv=3, displace=0.012, seed=21))
    span = abs(hip_y - chest_y)
    o.append(ball((0, (hip_y + chest_y) / 2, (hip_z + chest_z) / 2 + G * 0.05), G * 1.0, fur, scale=(0.97, 0.6 + span / G * 0.55, 0.88), subdiv=3))
    o.append(ball((0, chest_y, chest_z), G * 0.82, fur, scale=(0.9, 1.15, 0.9), subdiv=3, displace=0.01, seed=22))
    o.append(ball((0, (hip_y + chest_y) / 2, min(hip_z, chest_z) - G * 0.35), G * 0.8, belly, scale=(0.85, 1.8, 0.55), subdiv=3))
    # head: a long wedge running to a pink nose; beady eyes, big thin ears, whiskers
    hy = chest_y - G * 1.0 + head_dy
    hz = chest_z + G * 0.25 + head_dz
    o.append(ball((0, hy, hz), G * 0.6, fur, scale=(0.95, 1.2, 0.85), subdiv=3))
    sn = cyl((0, hy - G * 0.62, hz - G * 0.1), G * 0.4, G * 0.75, fur, rot=(math.pi / 2 + 0.15, 0, 0), verts=18, r2=G * 0.12)
    o.append(sn)
    ny, nz = hy - G * 1.0, hz - G * 0.18
    o.append(ball((0, ny, nz), G * 0.11, pink, subdiv=2))
    if jaw:
        o.append(cyl((0, ny + G * 0.15, nz - G * 0.28), G * 0.22, G * 0.45, fur, rot=(math.pi / 2 - 0.5, 0, 0), verts=12, r2=G * 0.1))
        mouth = tex_mat("ratmouth", "#5a2a26", "#2a1210", rough=0.5, var=0.2, bump=0)
        o.append(ball((0, ny + G * 0.12, nz - G * 0.16), G * 0.12, mouth, scale=(1, 1.4, 0.8), subdiv=2))
        for sx in (-1, 1):
            o.append(box((sx * G * 0.04, ny + G * 0.04, nz - G * 0.1), (G * 0.06, G * 0.04, G * 0.16), tooth))
            o.append(box((sx * G * 0.04, ny + G * 0.16, nz - G * 0.36), (G * 0.06, G * 0.04, G * 0.14), tooth))
    else:
        o.append(box((0, ny + G * 0.06, nz - G * 0.14), (G * 0.12, G * 0.03, G * 0.12), tooth))
    for sx in (-1, 1):
        o.append(ball((sx * G * 0.3, hy - G * 0.3, hz + G * 0.2), G * 0.085, eye, subdiv=2))
        ear = ball((sx * G * 0.42, hy + G * 0.2, hz + G * 0.5 - ear_back * G * 0.2), G * 0.3, pink, scale=(1.0, 0.25, 0.95), subdiv=2)
        ear.rotation_euler = (-0.3 - ear_back, 0, sx * (0.35 + ear_back * 0.5))
        o.append(ear)
        for k in range(4):
            a = (k - 1.5) * 0.18
            p0 = (sx * G * 0.12, ny + G * 0.12, nz + G * 0.02)
            p1 = (sx * G * (0.95 + 0.1 * k), ny + G * (0.2 - 0.25 * k), nz + G * (0.15 - a))
            o.append(limb(p0, p1, 0.0035, 0.0015, whisk, verts=4))
    # legs: front pair and hind pair move together in a bound; pink paws with toes
    def leg(top, foot, r1, r2):
        mid = (top[0] + (foot[0] - top[0]) * 0.5, top[1] + (foot[1] - top[1]) * 0.4, top[2] + (foot[2] - top[2]) * 0.55 + G * 0.05)
        o.append(limb(top, mid, r1, r2, fur))
        o.append(limb(mid, foot, r2, r2 * 0.7, pink))
        o.append(ball((foot[0], foot[1] - G * 0.08, foot[2] + 0.004), G * 0.12, pink, scale=(1.0, 1.5, 0.45), subdiv=2))
    for sx in (-1, 1):
        off = 0.06 * sx                                   # the pair lands a hair apart
        if pose == "run":
            fr = math.sin(th + off)
            front_foot = (sx * G * 0.45, chest_y - G * (0.3 + 0.9 * max(0.0, fr)) + G * 0.5 * max(0.0, -fr),
                          G * 0.35 * max(0.0, math.cos(th + off + 0.8)))
            hind_foot = (sx * G * 0.6, hip_y + G * (0.5 + 0.9 * max(0.0, math.sin(th + off + 0.5))) - G * 0.9 * max(0.0, -math.sin(th + off + 0.5)),
                         G * 0.35 * max(0.0, math.cos(th + off + 0.5 + math.pi)))
        elif pose == "stand":
            front_foot = (sx * G * 0.35, chest_y - G * 0.35, G * 0.55)       # forepaws held up
            hind_foot = (sx * G * 0.65, hip_y - G * 0.3, 0.0)
        elif pose == "crouch":
            front_foot = (sx * G * 0.55, chest_y - G * 0.25, 0.0)
            hind_foot = (sx * G * 0.7, hip_y - G * 0.55, 0.0)
        else:  # bite: front paws thrown forward, hind legs shoving
            front_foot = (sx * G * 0.5, chest_y - G * 0.9, G * 0.12)
            hind_foot = (sx * G * 0.6, hip_y + G * 0.9, 0.0)
        leg((sx * G * 0.5, chest_y - G * 0.1, chest_z - G * 0.35), front_foot, G * 0.24, G * 0.1)
        leg((sx * G * 0.62, hip_y + G * 0.15, hip_z - G * 0.3), hind_foot, G * 0.36, G * 0.12)
    # tail: long, bare, scaly pink-grey; trails behind with a lagging wave and drags its tip
    n = 15
    wave = th if pose == "run" else 0.6
    pts = []
    for k in range(n):
        f = k / (n - 1)
        pts.append(Vector((math.sin(wave * 1.0 - f * 3.2) * G * 0.9 * f, hip_y + G * 1.05 + f * G * 4.2,
                           max(0.008, hip_z - G * 0.4 - f * G * 1.2 + (0.25 * G if pose == "crouch" else 0) * (1 - f)))))
    for k, (a, b) in enumerate(zip(pts, pts[1:])):
        r0 = G * 0.15 * (1 - k / n) + 0.004
        o.append(limb(tuple(a), tuple(b), r0, max(0.004, r0 - G * 0.15 / n), tailm))
    return o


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
    if c.get("rig") == "rat":
        frames = [("stand", 0.0)] + [("run", i / TROT) for i in range(TROT)] + [("crouch", 0.0), ("bite", 0.0)]
    else:
        frames = [(0.0, False)] + [(i / TROT, True) for i in range(TROT)]
    for f, (t, moving) in enumerate(frames):
        objs = build_rat(c, t, moving, name) if c.get("rig") == "rat" else build(c, t, moving, name)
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
