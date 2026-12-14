"""Renders character frames: 4 directions (down, up, left, right) x 9 frames
(stand, 6-step walk, cast, swing), 160 x 160 px each (2x). Pack them with sheet.py.

Bodies are one continuous shape grown from a posed skeleton (Blender's Skin modifier), so knees,
elbows and shoulders bend naturally; clothes are separate layers over it. Each frame the skeleton
is posed and the character rebuilt.
    python tools/render/people.py OUT_DIR [name ...]
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy, mathutils
from mathutils import Vector, Matrix
from common import *

args = [a for a in sys.argv[1:] if not a.endswith('.py')]
OUT = args[0] if args else '/tmp/people'
ONLY = args[1:]
os.makedirs(OUT, exist_ok=True)
FW = FH = int(round(80 * PX / 32))   # 160 px at 2x, 240 px at 3x
SCALE = 0.86   # about a tile and a half tall in game, realistic proportions
FEET = 12 * PX / 32  # px between frame bottom and the feet (24 at 2x)
# Characters are seen from lower than the ground (30 degrees down instead of 45) so faces read.
CHAR_THETA = math.radians(60)
FRAMES = 9  # stand, 6 walk, cast, swing (must match len(POSES))

PEOPLE = {
    # Wren Pickett, odd-jobs man of Mossbury: faded woad tunic, russet hood, patched hose, battered satchel, old short sword
    "wren": dict(skin="#dcae8c", hair="#5a3a22", eyes="#2a2018",
                 coat="#4f6474", trim="#3a4a56", shirt="#ddd2ba", legs="#5b4a36", boots="#3f2a1a",
                 belt="#3a2616", hood="#9c4a2c", satchel="#6e5034",
                 tails=0.34, height=1.0, girth=1.0, hairdo="short", sword=True),
    # Odo, the old postmaster: stout, long russet gown, felt cap, grey beard, reading spectacles, keys at the belt
    "odo": dict(skin="#d9a487", hair="#cfc8bc", eyes="#2a2420",
                coat="#6b3b2a", trim="#4e2a1e", shirt="#e6dcc6", legs="#4a3d35", boots="#33241a",
                belt="#3a2414", beard="#d8d1c6", felt="#3d424c", keys=True,
                tails=0.72, height=0.95, girth=1.25, hairdo="bald", specs=True),
    # Mossbury folk
    "brannoc": dict(skin="#c68e63", hair="#2b1f1a", eyes="#2a2018", beard="#3a2a20", coat="#8a7f72", trim="#5a5248",
                    shirt="#d8ccb0", legs="#4a3b2e", boots="#33241a", belt="#3a2616", apron="#6e4a34",
                    tails=0.12, height=1.02, girth=1.25, hairdo="short"),
    "marla": dict(skin="#efc49c", hair="#a8552a", eyes="#2a2018", coat="#6b7f4e", trim="#4a5a34", shirt="#ece2cc",
                  legs="#6b5a42", boots="#3f2a1a", belt="#5a3a22", apron="#e8dcc0",
                  tails=0.82, height=0.95, girth=1.05, hairdo="bun"),
    "fennick": dict(skin="#eac4a0", hair="#dedad2", eyes="#2a2420", coat="#6e5a7a", trim="#4e3e5a", shirt="#ece2cc",
                    legs="#5a4a6a", boots="#33241a", belt="#3a2616", hood="#5f6b52", coif=True,
                    tails=0.85, height=0.88, girth=1.0, hairdo="bun"),
    "tam": dict(skin="#8d5524", hair="#2b1f1a", eyes="#1a1410", coat="#a8874a", trim="#7a6234", shirt="#d8ccb0",
                legs="#5a6a7a", boots="#4a2c18", belt="#6e5a3a",
                tails=0.18, height=0.72, girth=0.92, hairdo="tousled"),
    "nell": dict(skin="#d9b08c", hair="#9a948a", eyes="#2a2420", coat="#7a6e5c", trim="#5a5040", shirt="#d8ccb0",
                 legs="#5e5446", boots="#33241a", belt="#4a3a2a", hood="#5e5446",
                 tails=0.86, height=0.9, girth=1.0, hairdo="long"),
    "wat": dict(skin="#d9a27a", hair="#8a5a2e", eyes="#2a2018", beard="#8a5a2e", coat="#9a8a62", trim="#6e6244",
                shirt="#d8ccb0", legs="#5a4a36", boots="#3f2a1a", belt="#4a3220", strawhat=True,
                tails=0.25, height=1.0, girth=1.1, hairdo="short"),
    "hobb": dict(skin="#e0b089", hair="#6b4a2e", eyes="#2a2018", coat="#a89a7a", trim="#7a6e54", shirt="#d8ccb0",
                 legs="#4a4038", boots="#33241a", belt="#3a2616", tabard="#8c372b", helmet=True, sword=True,
                 tails=0.32, height=1.0, girth=1.05, hairdo="short"),
    # Old Mugwort, the hermit of Whisperwood: long grey hair and beard, faded purple robe to the ankles, felt cap
    "mugwort": dict(skin="#dcb48c", hair="#e0ddd5", eyes="#2a2420", beard="#e4e0d8", coat="#4b3f62", trim="#352c46",
                    shirt="#d8ccb0", legs="#3e3448", boots="#33241a", belt="#8a6a42", felt="#3e3450",
                    tails=0.92, height=0.94, girth=1.0, hairdo="long"),
    # the royal courier, lying dead by the cart: the Queen's blue and gold, riding boots, an empty scabbard
    "courier": dict(skin="#c9a284", hair="#3a2a1c", eyes="#2a2018", coat="#2f4a7a", trim="#c9a040", shirt="#e6dcc6",
                    legs="#3a3430", boots="#2a1c12", belt="#3a2616", tabard="#2f4a7a",
                    tails=0.4, height=1.0, girth=1.0, hairdo="short", lying=True),
    # the same courier earlier that day, alive: watering his horse at the Mossbury well on his first royal run
    "courier_rider": dict(skin="#c9a284", hair="#3a2a1c", eyes="#2a2018", coat="#2f4a7a", trim="#c9a040", shirt="#e6dcc6",
                          legs="#3a3430", boots="#2a1c12", belt="#3a2616", tabard="#2f4a7a", badge=True, satchel="#5a3a22",
                          tails=0.4, height=0.97, girth=0.95, hairdo="tousled"),
    # Master Rook, the stranger in the black riding coat: lean, well shod, clean shaven, a good sword
    "rook": dict(skin="#d2a888", hair="#1a1614", eyes="#2a2018", coat="#2b292c", trim="#4a3e3a", shirt="#d8d0c0",
                 legs="#2a2624", boots="#18120e", belt="#2a1a10", felt="#1c1a1d",
                 tails=0.55, height=1.06, girth=0.95, hairdo="short", sword=True),
    # Jory the peddler: stout, grizzled, patched brown coat, green hood, a pack of ribbons and gossip
    "jory": dict(skin="#d49c78", hair="#8a7a68", eyes="#2a2018", beard="#8a7a68", coat="#7a5a3a", trim="#5a4028",
                 shirt="#d8ccb0", legs="#4e4a3a", boots="#3a2818", belt="#4a3220", hood="#5e6e40", satchel="#8a6a3a",
                 tails=0.5, height=0.96, girth=1.18, hairdo="short"),
    # "Meg Hedge", hiding in the holly by the wrecked cart: a young woman in a plain dun kirtle and a grey
    # travelling hood, chestnut hair coming down, mud to the knee. Lady Isolde in disguise (Chapter 1 doesn't say so)
    "isolde": dict(skin="#e6bf9c", hair="#3e2216", eyes="#3a2a1a", coat="#7a6e52", trim="#5a5040", shirt="#e4dac4",
                   legs="#5a5040", boots="#3a2a1c", belt="#4a3220", hood="#6e6c68", ribbon="#8a7a5a", streak="#dcd8d0",
                   tails=0.86, height=0.93, girth=0.9, hairdo="braid", bust=1.0),
    # Lady Isolde at court: the Queen's blue and gold, cream linen, a gold girdle and a plain circlet.
    # What makes her HER in every outfit: the dark braid over her left shoulder, the silver lock at her right temple,
    # her height and her figure. Only the clothes, the ribbon and the circlet change.
    "isolde_court": dict(skin="#e6bf9c", hair="#3e2216", eyes="#3a2a1a", coat="#2f4a7a", trim="#c9a040", shirt="#f0e8d6",
                         legs="#2f4a7a", boots="#4a2a1c", belt="#d8b048", ribbon="#c9a040", streak="#dcd8d0", circlet="#2a7a5a",
                         tails=0.97, height=0.93, girth=0.9, hairdo="braid", bust=1.0),
    # goblins: small, wiry, grey-green, ragged hide jerkins, long pointed ears
    "goblin": dict(skin="#7f8a5c", hair="#2a2a1e", eyes="#c9a02a", coat="#6a5a44", trim="#4a3e2e", shirt="#7a6e58",
                   legs="#4a4034", boots="#3a2c1e", belt="#2e2216", hood="#4e4a36", ears=True, sword=True,
                   tails=0.22, height=0.74, girth=0.9, hairdo="bald"),
    "goblin_knight": dict(skin="#6e7a50", hair="#2a2a1e", eyes="#d8a020", coat="#5a5e62", trim="#3a3e42", shirt="#6a6250",
                          legs="#3e3a34", boots="#2e2418", belt="#2e2216", tabard="#5a2a22", helmet=True, ears=True, sword=True,
                          tails=0.3, height=0.86, girth=1.1, hairdo="bald"),
}

# The court and the war: the King, the Queen, Lord Edric Varne and his men, and the Queen's knights.
# Royal colors are the Queen's blue and gold; Varne's are black and blood red with a pale boar badge.
PEOPLE.update({
    # the King (old Osric in a flashback, or a living king): long crimson robe, ermine collar and mantle, crown, grey beard
    "king": dict(skin="#dcaa8a", hair="#bfb8ae", eyes="#2a2420", beard="#cfc8bc", coat="#7a1e22", trim="#c9a040", shirt="#e6dcc6",
                 legs="#3a2a2e", boots="#2a1c14", belt="#5a3418", mantle="#2c3a6a", fur="#efe9dc", crown="#b01a2a",
                 tails=0.95, flare=0.1, height=1.0, girth=1.12, hairdo="long"),
    # the Queen: deep blue gown, gold girdle, ermine collar, crown over a white veil-cap
    "queen": dict(skin="#e8c2a2", hair="#5a3a22", eyes="#2a2420", coat="#2f4a7a", trim="#c9a040", shirt="#ece4d4",
                  legs="#2f4a7a", boots="#2a1c14", belt="#c9a040", mantle="#5a2030", fur="#efe9dc", crown="#2a5ab0", coif=True,
                  tails=0.97, flare=0.12, height=0.95, girth=0.95, hairdo="bun"),
    # Lord Edric Varne, the rival claimant: black doublet, blood-red sleeves and hose, black fur-collared cloak,
    # close dark beard, a lord's sword
    "edric": dict(skin="#d4a684", hair="#1e1612", eyes="#2a2018", beard="#4a3428", coat="#1e1c1e", trim="#7a1a1a", shirt="#d8d0c0",
                  legs="#5a1818", boots="#16100c", belt="#2a1a10", mantle="#141214", fur="#3a2e26", tabard="#1e1c1e", charge="#d8cfc0",
                  tails=0.4, height=1.06, girth=1.02, hairdo="short", sword=True),
    # a black boar knight: mail and plate, black-and-red tabard with the pale badge, open bascinet, sword and shield
    "boar_knight": dict(skin="#c99a78", hair="#2a1e16", eyes="#2a2018", coat="#80858c", trim="#5a1818",
                        shirt="#d8ccb0", legs="#6a6e74", boots="#1e1610", belt="#2a1a10", tabard="#1a181a", charge="#d8cfc0",
                        mail=True, plate=True, steel="#8c9198", bascinet=True, shield=("#1a181a", "#7a1a1a"), sword=True,
                        tails=0.42, height=1.06, girth=1.1, hairdo="bald"),
    # one of Varne's men-at-arms: padded gambeson, kettle hat, black tabard, a sword
    "varne_man": dict(skin="#d2a07a", hair="#4a3424", eyes="#2a2018", beard="#4a3424", coat="#6e6250", trim="#4a4234",
                      shirt="#d8ccb0", legs="#3e3630", boots="#2a1e14", belt="#2a1a10", tabard="#1e1c1e", charge="#8a1e1e",
                      helmet=True, sword=True, tails=0.36, height=1.0, girth=1.08, hairdo="short"),
    # Varne's bailiff, the debt collector who took the Pickett farm: sober black-brown coat, felt cap, ash staff, keys
    "bailiff": dict(skin="#d8ae8e", hair="#5a5048", eyes="#2a2420", coat="#3a2e28", trim="#1e1a18", shirt="#d8d0c0",
                    legs="#2e2824", boots="#1a120c", belt="#2a1a10", felt="#1e1a1a", keys=True, cudgel=True,
                    tails=0.62, height=1.02, girth=1.14, hairdo="short"),
    # a knight of the Queen: bright plate over mail, blue tabard with a gold badge, open bascinet, sword and shield
    "queen_knight": dict(skin="#e0b494", hair="#8a6a42", eyes="#2a2018", coat="#8c9198", trim="#c9a040", shirt="#d8ccb0",
                         legs="#7a7e84", boots="#2a1c12", belt="#3a2616", tabard="#2f4a7a", charge="#d9b24a",
                         mail=True, plate=True, steel="#c4cad2", bascinet=True, shield=("#2f4a7a", "#d9b24a"), sword=True,
                         tails=0.42, height=1.05, girth=1.08, hairdo="bald"),
    # a royal man-at-arms: blue and gold tabard over a gambeson, kettle hat, sword
    "royal_guard": dict(skin="#c68e63", hair="#2b1f1a", eyes="#2a2018", coat="#a89a7a", trim="#7a6e54", shirt="#d8ccb0",
                        legs="#3a3430", boots="#33241a", belt="#3a2616", tabard="#2f4a7a", charge="#d9b24a", helmet=True, sword=True,
                        tails=0.34, height=1.0, girth=1.05, hairdo="short"),
})

# ---------------------------------------------------------------- poses
# Angles in radians. Legs: thigh swing forward (+) / back (-), knee bend. Arms: shoulder swing
# forward (+), elbow bend, and how far the arm lifts out sideways.
def walk_pose(t):
    """One moment of the walk cycle, t in [0, 1): left leg forward at 0, right leg forward at 0.5."""
    th = t * math.tau
    def leg(ph):
        swing = 0.42 * math.sin(th + ph)
        moving_forward = math.cos(th + ph)          # > 0 while the leg swings through
        knee = 0.1 + 0.55 * max(0.0, moving_forward)
        return (swing, knee)
    def arm(ph):
        swing = -0.38 * math.sin(th + ph)           # arms swing against the legs
        return (swing, 0.28 + 0.3 * max(0.0, swing / 0.38), 0.1)
    return dict(L=leg(0.0), R=leg(math.pi), aL=arm(0.0), aR=arm(math.pi),
                drop=0.012 + 0.022 * abs(math.sin(th)), lean=0.07)


WALK = 6    # walk frames per direction
# Sheet columns: stand, WALK walk frames, cast, swing
POSES = [dict(L=(0.1, 0.04), R=(-0.12, 0.14), aL=(0.14, 0.6, 0.16), aR=(-0.04, 0.42, 0.13), drop=0.008, lean=0.04)]
POSES += [walk_pose(i / WALK) for i in range(WALK)]
POSES += [
    # cast: left hand thrust forward, palm out
    dict(L=(0.2, 0.08), R=(-0.15, 0.15), aL=(1.35, 0.1, 0.05), aR=(0.1, 0.3, 0.1), drop=0.01, lean=0.08),
    # swing: sword arm extended forward
    dict(L=(0.3, 0.15), R=(-0.25, 0.25), aL=(-0.3, 0.3, 0.12), aR=(1.45, 0.05, 0.0), drop=0.02, lean=0.12),
]


def rot_x(v, a):
    return Matrix.Rotation(a, 3, 'X') @ v


def skeleton(p, pose):
    """Joint positions (character faces -Y). Returns dict of Vectors."""
    h, g = p.get("height", 1.0), p.get("girth", 1.0)
    j = {}
    hip_z = 0.98 * h - pose["drop"]
    thigh, shin = 0.45 * h, 0.43 * h
    for side, sx in (("L", -1), ("R", 1)):
        a, b = pose[side]
        hip = Vector((sx * 0.1 * g, 0, hip_z))
        knee = hip + rot_x(Vector((0, 0, -thigh)), -a)
        ankle = knee + rot_x(Vector((0, 0, -shin)), -(a - b))
        if ankle.z < 0.09:            # keep the planted foot on the ground
            d = 0.09 - ankle.z
            knee.z += d; ankle.z += d; hip_plant = d
        toe = ankle + rot_x(Vector((0, -0.2, -0.06)), -(a - b) * 0.4)
        j["hip" + side], j["knee" + side], j["ankle" + side], j["toe" + side] = hip, knee, ankle, toe
    lean = pose["lean"]
    pelvis = Vector((0, 0, hip_z + 0.04))
    up = rot_x(Vector((0, 0, 1)), -lean)
    j["pelvis"] = pelvis
    j["waist"] = pelvis + up * 0.16 * h
    j["chest"] = pelvis + up * 0.36 * h
    j["neck"] = pelvis + up * 0.56 * h
    j["head"] = pelvis + up * 0.56 * h + Vector((0, -0.02, 0.17 * h))
    for side, sx in (("L", -1), ("R", 1)):
        swing, elbow, out = pose["a" + side]
        sh = j["neck"] + Vector((sx * 0.2 * g, 0, -0.05 * h))
        upper = Matrix.Rotation(sx * out, 3, 'Y') @ rot_x(Vector((0, 0, -0.33 * h)), -swing)
        el = sh + upper
        lower = Matrix.Rotation(sx * out, 3, 'Y') @ rot_x(Vector((0, 0, -0.3 * h)), -(swing + elbow))
        wr = el + lower
        j["sh" + side], j["el" + side], j["wr" + side] = sh, el, wr
        j["fore" + side] = lower.normalized()
        j["hand" + side] = wr + lower.normalized() * 0.07
    return j


def skin_mesh(name, nodes, edges, m, levels=2):
    """nodes: [(Vector, radius or (rx, ry))]; edges: [(i, k)]. Grows a smooth body around the graph."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(n[0]) for n in nodes], edges, [])
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    sk = o.modifiers.new("skin", 'SKIN')
    sk.use_smooth_shade = True
    sk.branch_smoothing = 0.6
    data = me.skin_vertices[0].data
    for i, (_, r) in enumerate(nodes):
        data[i].radius = (r, r) if isinstance(r, (int, float)) else r
    data[0].use_root = True
    sub = o.modifiers.new("sub", 'SUBSURF')
    sub.levels = sub.render_levels = levels
    o.data.materials.append(m)
    return o


def build(p, pose, uid):
    """Builds the whole character for one pose. Returns the list of objects."""
    h, g = p.get("height", 1.0), p.get("girth", 1.0)
    def M(n, c, **kw):
        return tex_mat(n + uid, p[c] if c in p else c, **kw)
    skin = M("skin", "skin", rough=0.7, scale=3, var=0.15, bump=0.0)
    coat = M("coat", "coat", rough=0.95, scale=7, var=0.4, bump=0.35, bump_scale=70)
    folds = M("folds", "coat", rough=0.95, scale=9, var=0.6, bump=0.6, bump_scale=70, grain='X')
    if p.get("mail"):   # a mail hauberk instead of a cloth coat: dull riveted rings
        coat = folds = M("mail", "coat", rough=0.5, metal=0.85, scale=90, var=0.55, bump=1.0, bump_scale=260)
    shirt = M("shirt", "shirt", rough=0.9, scale=8, var=0.25, bump=0.2, bump_scale=90)
    trim = M("trim", "trim", rough=0.9, scale=5, var=0.3, bump=0.1)
    legs_m = M("legs", "legs", rough=0.9, scale=6, var=0.35, bump=0.2)
    boots = M("boots", "boots", rough=0.45, scale=4, var=0.4, bump=0.2)
    belt = M("belt", "belt", rough=0.45, scale=4, var=0.3, bump=0.1)
    hair = M("hair", "hair", rough=0.6, scale=40, var=0.5, bump=0.6, bump_scale=90, grain='Z')
    brass = tex_mat("brass", "#f0c24a", "#a87a20", rough=0.3, metal=1.0, scale=3, var=0.3, bump=0)
    white = tex_mat("eyewhite", "#f6f1e8", rough=0.3, var=0.05, bump=0)
    pupil = tex_mat("pupil" + uid, p["eyes"], "#0c0806", rough=0.2, var=0.3, bump=0)
    mouth = tex_mat("mouth", "#8a3a32", rough=0.5, var=0.1, bump=0)
    j = skeleton(p, pose)
    objs = []

    # legs (trousers) and boots
    for s in "LR":
        hip, knee, ank, toe = j["hip" + s], j["knee" + s], j["ankle" + s], j["toe" + s]
        objs.append(skin_mesh("leg" + s, [(hip, 0.105 * g), (knee, 0.07 * g), (ank.lerp(knee, 0.25), 0.06 * g)],
                              [(0, 1), (1, 2)], legs_m))
        top = ank.lerp(knee, 0.3)
        objs.append(skin_mesh("boot" + s, [(top, 0.068), (ank, 0.058), (ank.lerp(toe, 0.55), (0.06, 0.05)), (toe, (0.05, 0.035))],
                              [(0, 1), (1, 2), (2, 3)], boots))
    # body under the coat: one piece from hips through chest and shoulders down the arms
    nodes = [(j["pelvis"], (0.17 * g, 0.12 * g)), (j["waist"], (0.15 * g, 0.11 * g)), (j["chest"], (0.17 * g, 0.115 * g)),
             (j["neck"], 0.07)]
    edges = [(0, 1), (1, 2), (2, 3)]
    for s in "LR":
        i = len(nodes)
        nodes += [(j["sh" + s], 0.075 * g), (j["el" + s], 0.06 * g), (j["wr" + s], 0.052 * g)]
        edges += [(3, i), (i, i + 1), (i + 1, i + 2)]
    objs.append(skin_mesh("coat", nodes, edges, coat))
    for s in "LR":   # linen shirt cuffs peeking out of the sleeves
        objs.append(limb(tuple(j["wr" + s] - j["fore" + s] * 0.03), tuple(j["wr" + s] + j["fore" + s] * 0.01), 0.05, 0.047,
                         shirt, verts=14))
    # coat tails: a flared skirt below the belt
    tl = p["tails"] * h
    bot = j["pelvis"].z - tl
    fl = p.get("flare", 0.3)   # how much the skirt widens toward the hem
    t = cyl((0, 0.01, (j["pelvis"].z + 0.06 + bot) / 2), 0.17 * g + tl * fl, j["pelvis"].z + 0.06 - bot, folds,
            r2=0.17 * g, verts=28)
    t.scale = (1.0, 0.78, 1.0)
    objs.append(t)
    hem = cyl((0, 0.01, bot + 0.02), 0.172 * g + tl * fl, 0.03, trim, verts=28)
    hem.scale = (1.0, 0.8, 1.0)
    objs.append(hem)
    bz = j["pelvis"].z + 0.06
    b = cyl((0, 0, bz), 0.172 * g, 0.06, belt, verts=24)
    b.scale = (1.0, 0.74, 1.0)
    objs.append(b)
    objs.append(rbox((0, -0.13 * g, bz), (0.07, 0.03, 0.065), brass))
    front = -0.118 * g      # front of the chest
    cz = j["chest"].z
    n = j["neck"]
    bpy.ops.mesh.primitive_torus_add(location=(0, n.y - 0.005, n.z + 0.0), major_radius=0.075, minor_radius=0.022)
    objs.append(smooth(assign(bpy.context.object, shirt)))                      # shirt collar
    objs.append(box((0, front - 0.004, cz - 0.02), (0.02, 0.02, 0.2 * h), trim))  # laced front opening
    if p.get("bust"):    # a woman's figure under the kirtle: two soft rounds on the chest, kept modest
        bu, c = p["bust"], j["chest"]
        for sx in (-1, 1):
            objs.append(ball((sx * 0.064 * g, c.y + front + 0.045 * bu, cz - 0.07), 0.072 * g, coat,
                             scale=(1.0, 0.6 + 0.2 * bu, 0.85), subdiv=3))
    if p.get("badge"):   # the Queen's courier badge: a brass disc with a crown
        objs.append(cyl((-0.08 * g, front - 0.01, cz + 0.04), 0.035, 0.012, brass, rot=(math.pi / 2, 0, 0), verts=20))
    if "keys" in p:
        iron = tex_mat("iron", "#4a4743", "#24221f", rough=0.4, metal=0.8, var=0.4, bump=0.1)
        for k in range(3):
            objs.append(limb((-0.16 * g + k * 0.02, -0.09 * g, bz - 0.03), (-0.17 * g + k * 0.025, -0.1 * g, bz - 0.15), 0.008, 0.008, iron))
        bpy.ops.mesh.primitive_torus_add(location=(-0.16 * g, -0.1 * g, bz - 0.03), major_radius=0.03, minor_radius=0.006,
                                         rotation=(math.pi / 2, 0, 0))
        objs.append(assign(bpy.context.object, iron))
    pouch = tex_mat("pouch" + uid, p.get("satchel", "#6a4a2c"), rough=0.5, var=0.4, bump=0.3)
    objs.append(rbox((-0.15 * g, -0.06 * g, bz - 0.08), (0.06, 0.07, 0.09), pouch))
    # hands: palm and a thumb, following the forearm
    for s, sx in (("L", -1), ("R", 1)):
        w, f = j["wr" + s], j["fore" + s]
        objs.append(skin_mesh("hand" + s, [(w, 0.038), (w + f * 0.06, (0.045, 0.03)), (w + f * 0.1, 0.03)], [(0, 1), (1, 2)], skin, 1))
        objs.append(skin_mesh("thumb" + s, [(w + f * 0.02 + Vector((0, -0.03, 0)), 0.018),
                                             (w + f * 0.06 + Vector((0, -0.05, 0)), 0.015)], [(0, 1)], skin, 1))

    # neck and head
    head = j["head"]
    head_start = len(objs) + 1
    objs.append(skin_mesh("neck", [(j["neck"], 0.06), (head + Vector((0, 0.01, -0.1)), 0.055)], [(0, 1)], skin, 1))
    R = 0.17
    objs.append(ball(tuple(head), R, skin, scale=(0.92, 0.95, 1.05), subdiv=4))
    objs.append(ball(tuple(head + Vector((0, -0.04, -0.075))), 0.12, skin, scale=(0.95, 0.95, 0.85), subdiv=3))   # jaw
    fz, fy = head.z, head.y - R * 0.9
    for sx in (-1, 1):
        objs.append(ball((sx * R * 0.95, head.y + 0.01, fz - 0.01), 0.04, skin, scale=(0.45, 0.75, 1.0), subdiv=2))
        objs.append(ball((sx * 0.058, fy + 0.012, fz + 0.01), 0.026, white, scale=(1.1, 0.5, 0.8), subdiv=2))
        objs.append(ball((sx * 0.058, fy + 0.0, fz + 0.008), 0.017, pupil, scale=(1.0, 0.6, 1.0), subdiv=2))
        brow = p["beard"] if "beard" in p else p["hair"]
        objs.append(rbox((sx * 0.062, fy - 0.002, fz + 0.06), (0.07, 0.02, 0.018), tex_mat("brow" + uid, brow, var=0.1, bump=0),
                         rot=(0, sx * -0.18, 0), level=1))
    objs.append(ball((0, fy - 0.02, fz - 0.03), 0.03, skin, scale=(0.85, 1.0, 1.2), subdiv=2))     # nose
    if p.get("ears"):    # goblin ears: long, swept back and out, and a hooked nose
        for sx in (-1, 1):
            o = ball((sx * R * 1.35, head.y + 0.03, fz + 0.03), 0.075, skin, scale=(1.6, 0.35, 0.5), subdiv=2)
            o.rotation_euler = (0, sx * -0.35, sx * -0.3)
            objs.append(o)
        objs.append(ball((0, fy - 0.045, fz - 0.045), 0.03, skin, scale=(0.7, 1.3, 0.9), subdiv=2))
    objs.append(rbox((0, fy + 0.0, fz - 0.095), (0.055, 0.015, 0.013), mouth, level=1))
    hz = fz
    if p["hairdo"] == "short":
        objs.append(ball((0, head.y + 0.025, hz + 0.035), R * 1.05, hair, scale=(1.0, 1.0, 0.88), subdiv=3, displace=0.02, seed=7))
        for fx, rz in ((-0.07, 0.4), (0.0, 0.0), (0.07, -0.4)):
            o = ball((fx, fy + 0.04, hz + 0.1), 0.045, hair, scale=(1.0, 0.5, 0.9), subdiv=2)
            o.rotation_euler = (0.6, rz, 0)
            objs.append(o)
        for i in range(5):
            a = (i - 2) * 0.4
            objs.append(ball((math.sin(a) * 0.12, head.y + 0.1 + math.cos(a) * 0.02, hz - 0.05), 0.05, hair,
                             scale=(0.9, 0.8, 1.2), subdiv=2))
    elif p["hairdo"] in ("bun", "long", "braid"):
        objs.append(ball((0, head.y + 0.025, hz + 0.03), R * 1.05, hair, scale=(1.0, 1.0, 0.9), subdiv=3, displace=0.015, seed=8))
        if p["hairdo"] == "bun":
            objs.append(ball((0, head.y + 0.16, hz + 0.06), 0.075, hair, subdiv=3, displace=0.01, seed=4))
        elif p["hairdo"] == "braid":   # gathered at the nape; the braid itself is added after the clothes
            objs.append(ball((-0.04, head.y + 0.14, hz - 0.07), 0.08, hair, scale=(1.2, 0.8, 1.0), subdiv=2))
        else:
            for i in range(4):
                objs.append(ball((0, head.y + 0.13, hz - 0.08 - i * 0.07), 0.1 - i * 0.012, hair, scale=(1.2, 0.7, 1.0), subdiv=2))
    elif p["hairdo"] == "tousled":
        top = 0.8 if "cap" in p else 0.9
        objs.append(ball((0, head.y + 0.025, hz + 0.03), R * 1.06, hair, scale=(1.0, 0.98, top), subdiv=3, displace=0.02, seed=7))
        for fx, fzz, rz in ((-0.1, 0.09, 0.5), (-0.035, 0.1, 0.15), (0.03, 0.1, -0.2), (0.09, 0.09, -0.5)):
            o = ball((fx, fy + 0.03, hz + fzz), 0.05, hair, scale=(0.8, 0.55, 1.3), subdiv=2)
            o.rotation_euler = (0.5, rz, 0)
            objs.append(o)
        for sx in (-1, 1):
            objs.append(ball((sx * 0.15, head.y - 0.03, hz + 0.0), 0.05, hair, scale=(0.6, 0.9, 1.4), subdiv=2))
        for i in range(5):
            a = (i - 2) * 0.35
            objs.append(ball((math.sin(a) * 0.12, head.y + 0.11 + math.cos(a) * 0.02, hz - 0.08), 0.055, hair,
                             scale=(0.9, 0.8, 1.3), subdiv=2))
    else:
        objs.append(ball((0, head.y + 0.04, hz - 0.03), R * 1.0, hair, scale=(1.0, 0.95, 0.55), subdiv=3, displace=0.02, seed=9))
        for sx in (-1, 1):
            objs.append(ball((sx * 0.145, head.y - 0.01, hz), 0.055, hair, scale=(0.6, 1.0, 1.0), subdiv=2))
    if "beard" in p:
        bm = M("beard", "beard", rough=0.7, scale=50, var=0.4, bump=0.7, bump_scale=90, grain='Z')
        objs.append(ball((0, fy + 0.05, hz - 0.12), 0.13, bm, scale=(1.05, 0.75, 1.15), subdiv=3, displace=0.02, seed=11))
        for sx in (-1, 1):
            o = ball((sx * 0.045, fy - 0.01, hz - 0.065), 0.04, bm, scale=(1.3, 0.6, 0.6), subdiv=2)
            o.rotation_euler = (0, sx * 0.35, 0)
            objs.append(o)
    if p.get("specs"):
        rim = tex_mat("rim", "#e2b54a", rough=0.25, metal=1.0, var=0.2, bump=0)
        for sx in (-1, 1):
            bpy.ops.mesh.primitive_torus_add(location=(sx * 0.06, fy - 0.012, fz + 0.005), major_radius=0.04,
                                             minor_radius=0.008, rotation=(math.pi / 2, 0, 0))
            objs.append(smooth(assign(bpy.context.object, rim)))
        objs.append(box((0, fy - 0.015, fz + 0.012), (0.04, 0.008, 0.008), rim))
    if "felt" in p:   # a soft round felt cap
        fm = M("felt", "felt", rough=0.95, scale=10, var=0.3, bump=0.3, bump_scale=60)
        objs.append(ball((0, head.y + 0.02, hz + 0.07), R * 1.08, fm, scale=(1.0, 1.0, 0.62), subdiv=3))
        objs.append(cyl((0, head.y + 0.02, hz + 0.045), R * 1.1, 0.04, fm, verts=24))
    if p.get("coif"):    # white linen cap tied under the chin
        cm = tex_mat("coif", "#efe8da", "#c8bea8", rough=0.95, var=0.3, bump=0.2)
        objs.append(ball((0, head.y + 0.03, hz + 0.04), R * 1.12, cm, scale=(1.0, 1.0, 0.85), subdiv=3))
    if p.get("strawhat"):
        sm = tex_mat("strawhat", "#d9b56a", "#9a7a3a", scale=90, grain='X', bump=0.8)
        objs.append(cyl((0, head.y + 0.02, hz + 0.1), R * 2.0, 0.025, sm, verts=28))
        objs.append(cyl((0, head.y + 0.02, hz + 0.16), R * 0.95, 0.12, sm, r2=R * 0.8, verts=24))
    if p.get("helmet"):  # a kettle hat: iron dome with a wide brim
        im = tex_mat("helm", "#9aa0a8", "#4e535a", rough=0.35, metal=1.0, var=0.4, bump=0.1)
        objs.append(ball((0, head.y + 0.02, hz + 0.06), R * 1.12, im, scale=(1.0, 1.0, 0.8), subdiv=3))
        objs.append(cyl((0, head.y + 0.02, hz + 0.05), R * 1.6, 0.025, im, verts=28))
    if p.get("bascinet"):   # a pointed open-faced bascinet; the mail aventail hangs from it (added below)
        im = tex_mat("bascinet", "#a9afb6", "#4e535a", rough=0.3, metal=1.0, var=0.4, bump=0.1)
        objs.append(lathe((0, head.y + 0.025, hz + 0.03), [(R * 1.14, 0.0), (R * 1.13, 0.07), (R * 0.95, 0.15), (R * 0.6, 0.22),
                                                            (R * 0.25, 0.27), (0.01, 0.3)], im, verts=28))
        objs.append(cyl((0, head.y + 0.025, hz + 0.045), R * 1.17, 0.03, tex_mat("helm_rim", "#6e7278", rough=0.4, metal=1.0, var=0.3, bump=0),
                        verts=28))
        # mail around the cheeks, chin and throat, open in front for the face
        am = tex_mat("aventail" + uid, p["coat"] if p.get("mail") else "#7c8086", "#3a3c40", rough=0.5, metal=0.85, scale=90,
                     var=0.55, bump=1.0, bump_scale=260)
        av = cyl((0, head.y + 0.02, hz - 0.08), R * 1.13, 0.26, am, r2=R * 1.15, verts=28)
        cut = box((0, head.y - R * 0.9, hz - 0.04), (0.2, R * 1.2, 0.2), am)
        mod = av.modifiers.new("cut", 'BOOLEAN')
        mod.object = cut
        mod.operation = 'DIFFERENCE'
        bpy.context.view_layer.objects.active = av
        bpy.ops.object.modifier_apply(modifier="cut")
        bpy.data.objects.remove(cut, do_unlink=True)
        objs.append(av)
    if "crown" in p:     # a gold circlet with fleurons, set with a few stones
        gold = tex_mat("crown_gold", "#f2c650", "#9a6e1a", rough=0.22, metal=1.0, scale=3, var=0.3, bump=0)
        gem = tex_mat("crown_gem", p["crown"], rough=0.1, var=0.1, bump=0)
        cz0 = hz + (0.07 if "felt" in p else 0.085)
        bpy.ops.mesh.primitive_torus_add(location=(0, head.y + 0.025, cz0), major_radius=R * 0.98, minor_radius=0.011)
        o = bpy.context.object
        o.scale = (1.0, 1.0, 1.5)
        objs.append(smooth(assign(o, gold)))
        for i in range(8):
            a = i * math.tau / 8
            x, y = math.sin(a) * R * 1.0, head.y + 0.025 - math.cos(a) * R * 1.0
            objs.append(ball((x, y, cz0 + 0.03), 0.013, gold, scale=(1.0, 1.0, 2.0), subdiv=2))
            if i % 2 == 0:
                objs.append(ball((x * 1.03, (y - head.y - 0.025) * 1.03 + head.y + 0.025, cz0), 0.009, gem, subdiv=2))
    if "streak" in p:    # a lock of silver at the right temple: the old king's line has it, and it shows in any hat
        sm = M("streak", "streak", rough=0.5, scale=40, var=0.3, bump=0.5, bump_scale=90, grain='Z')
        # a strip of the hair cap, a hair's breadth proud of it, from the right temple back over the crown
        import bmesh
        o = ball((0, head.y + 0.025, hz + 0.03), R * 1.07, sm, scale=(1.0, 1.0, 0.9), subdiv=5)
        bm_ = bmesh.new()
        bm_.from_mesh(o.data)
        drop = [v for v in bm_.verts if not (0.12 < v.co.normalized().x < 0.5 and v.co.normalized().z > 0.2
                                             and v.co.normalized().y < 0.25)]
        bmesh.ops.delete(bm_, geom=drop, context='VERTS')
        bm_.to_mesh(o.data)
        bm_.free()
        objs.append(o)
    if "circlet" in p:   # a plain gold band with one stone at the brow
        gold_c = tex_mat("circlet_gold", "#f2c650", "#9a6e1a", rough=0.22, metal=1.0, scale=3, var=0.3, bump=0)
        ca, cr, cz0 = 0.12, R * 0.98, hz + 0.075
        bpy.ops.mesh.primitive_torus_add(location=(0, head.y + 0.025, cz0), major_radius=cr, minor_radius=0.011,
                                         rotation=(ca, 0, 0))
        o = bpy.context.object
        o.scale = (1.0, 1.0, 1.5)
        objs.append(smooth(assign(o, gold_c)))
        objs.append(ball((0, head.y + 0.025 - cr * math.cos(ca) - 0.01, cz0 - cr * math.sin(ca)), 0.018, tex_mat("circlet_gem" + uid, p["circlet"], rough=0.1, var=0.1, bump=0),
                         subdiv=2))
    # realistic proportions: shrink everything on the head around its center
    k = 0.84
    for o in objs[head_start:]:
        o.location = head + (o.location - head) * k
        o.scale = o.scale * k
    if "hood" in p:   # hood worn down: a capelet over the shoulders, the hood bunched at the back, a long tail
        hm = M("hood", "hood", rough=0.95, scale=7, var=0.4, bump=0.4, bump_scale=70)
        cap_ = cyl((0, n.y + 0.01, n.z - 0.1), 0.25 * g, 0.2, hm, r2=0.085, verts=28)
        cap_.scale = (1.0, 0.72, 1.0)
        objs.append(cap_)
        objs.append(ball((0, n.y + 0.08, n.z + 0.03), 0.09, hm, scale=(1.05, 0.7, 0.8), subdiv=3, displace=0.015, seed=3))
        objs.append(limb((0.02, n.y + 0.15, n.z + 0.0), (0.05, n.y + 0.16, j["waist"].z), 0.035, 0.02, hm))
    if p["hairdo"] == "braid":   # one thick plait over the left shoulder, down the front, tied with a ribbon
        sl = j["shL"]
        path = [Vector((-0.07, head.y + 0.15, hz - 0.12)), Vector((-0.15 * g, n.y + 0.04, n.z - 0.02)),
                Vector((-0.17 * g, n.y - 0.1, n.z - 0.08)), Vector((-0.13 * g, -0.2 * g, n.z - 0.17)),
                Vector((-0.11 * g, -0.21 * g, n.z - 0.3)), Vector((-0.1 * g, -0.2 * g, n.z - 0.4))]
        k = 0
        for a_, b_ in zip(path, path[1:]):
            for t_ in range(4):
                c = a_.lerp(b_, t_ / 4)
                r = 0.042 - 0.012 * (k / 20)
                objs.append(ball((c.x + (0.012 if k % 2 else -0.012), c.y - 0.005, c.z), r, hair,
                                 scale=(1.0, 0.8, 1.15), subdiv=2))
                k += 1
        end = path[-1]
        rib = tex_mat("ribbon" + uid, p.get("ribbon", "#c9a040"), rough=0.4, var=0.2, bump=0)
        objs.append(cyl((end.x, end.y - 0.005, end.z - 0.01), 0.032, 0.025, rib, verts=16))
        objs.append(ball((end.x, end.y - 0.004, end.z - 0.06), 0.028, hair, scale=(0.8, 0.7, 1.4), subdiv=2))   # the tuft
    if "apron" in p:
        am = M("apron", "apron", rough=0.8, scale=8, var=0.4, bump=0.3)
        top_z = j["chest"].z - (0.02 if p.get("tails", 0) < 0.3 else 0.12)
        bot_z = bot + 0.06
        objs.append(box((0, -0.17 * g - p["tails"] * 0.12, (top_z + bot_z) / 2), (0.26 * g, 0.02, top_z - bot_z), am,
                        rot=(-0.12 * min(1.0, p["tails"] * 2), 0, 0)))
    if "tabard" in p:
        tm = M("tabard", "tabard", rough=0.9, scale=7, var=0.4, bump=0.3)
        for sy in (-1, 1):
            objs.append(box((0, sy * (0.13 * g + 0.01), (j["neck"].z - 0.05 + bot + 0.1) / 2), (0.26 * g, 0.02, j["neck"].z - bot - 0.15),
                            tm, rot=(sy * 0.08, 0, 0)))
        objs.append(cyl((0, -0.15 * g, j["chest"].z), 0.05, 0.01, brass, rot=(math.pi / 2, 0, 0), verts=16))
    if "satchel" in p:
        sm = M("satchel", "satchel", rough=0.5, scale=5, var=0.45, bump=0.3)
        dark = tex_mat("satchel_dark" + uid, "#6e3c16", rough=0.5, var=0.3, bump=0.2)
        sz = j["pelvis"].z - 0.02
        objs.append(rbox((0.21 * g, 0.0, sz), (0.1, 0.3, 0.24), sm))
        objs.append(rbox((0.265 * g, 0.0, sz + 0.05), (0.025, 0.31, 0.15), dark))
        objs.append(rbox((0.28 * g, 0.0, sz + 0.0), (0.015, 0.05, 0.06), brass, level=1))
        if p.get("letter"):
            objs.append(box((0.2 * g, 0.05, sz + 0.14), (0.025, 0.15, 0.1), tex_mat("paper", "#fbf6ea", var=0.1, bump=0), rot=(0.25, 0, 0)))
            objs.append(box((0.2 * g, 0.0, sz + 0.155), (0.028, 0.025, 0.025), tex_mat("seal", "#c4282a", var=0.1, bump=0)))
        bpy.ops.mesh.primitive_torus_add(location=(0.02, j["chest"].y, (j["chest"].z + j["waist"].z) / 2), major_radius=0.24 * g,
                                         minor_radius=0.02, rotation=(0, -0.8, 0))
        o = bpy.context.object
        o.scale = (1.0, 0.6, 1.0)
        objs.append(smooth(assign(o, dark)))
    if p.get("sword"):
        steel = tex_mat("steel", "#dfe4ea", "#8a929c", rough=0.22, metal=1.0, scale=4, var=0.35, bump=0)
        grip_m = tex_mat("grip", "#5a3418", "#2e1a0c", rough=0.6, scale=60, grain='Z', bump=0.3)
        H = j["handR"]
        d = rot_x(j["foreR"], -1.1).normalized()      # blade tipped forward from the forearm
        side = Vector((1, 0, 0))
        objs.append(limb(tuple(H - d * 0.08), tuple(H + d * 0.06), 0.02, 0.02, grip_m))
        objs.append(ball(tuple(H - d * 0.1), 0.03, brass, subdiv=2))
        objs.append(limb(tuple(H + d * 0.07 - side * 0.1), tuple(H + d * 0.07 + side * 0.1), 0.02, 0.02, brass))
        blade = limb(tuple(H + d * 0.08), tuple(H + d * 0.68), 0.055, 0.012, steel, verts=4)
        blade.scale = (1.0, 0.4, 1.0)
        objs.append(blade)
    if p.get("bascinet"):   # the mail aventail: a mail cape from the helmet's rim over the shoulders
        am = bpy.data.materials["aventail" + uid]
        av = cyl((0, n.y + 0.01, n.z - 0.02), 0.24 * g, 0.16, am, r2=0.1, verts=28)
        av.scale = (1.0, 0.75, 1.0)
        objs.append(av)
    if p.get("plate"):      # plate harness pieces over the mail: breastplate, pauldrons, couters, vambraces, greaves
        pm = tex_mat("plate" + uid, p.get("steel", "#b8bec6"), "#50555c", rough=0.28, metal=1.0, scale=3, var=0.35, bump=0.05)
        bp = ball((0, j["chest"].y - 0.035, j["chest"].z - 0.04), 0.19 * g, pm, scale=(1.0, 0.72, 1.15), subdiv=3)
        bp.rotation_euler = (-pose["lean"], 0, 0)
        objs.append(bp)
        for s, sx in (("L", -1), ("R", 1)):
            sh = j["sh" + s]
            objs.append(ball(tuple(sh + Vector((sx * 0.015, 0, 0.01))), 0.08 * g, pm, scale=(1.0, 1.1, 0.7), subdiv=3))
            objs.append(ball(tuple(j["el" + s]), 0.06 * g, pm, subdiv=2))
            objs.append(limb(tuple(j["el" + s].lerp(j["wr" + s], 0.15)), tuple(j["wr" + s]), 0.064 * g, 0.056 * g, pm, verts=14))
            objs.append(limb(tuple(j["knee" + s].lerp(j["ankle" + s], 0.12)), tuple(j["ankle" + s].lerp(j["knee" + s], 0.28)),
                             0.074 * g, 0.066 * g, pm, verts=14))
            objs.append(ball(tuple(j["knee" + s] + Vector((0, -0.03, 0))), 0.066 * g, pm, scale=(1.0, 0.9, 1.1), subdiv=2))
            # a gauntlet cuff over the hand
            objs.append(limb(tuple(j["wr" + s] - j["fore" + s] * 0.01), tuple(j["wr" + s] + j["fore" + s] * 0.05),
                             0.05, 0.044, pm, verts=12))
    if "charge" in p and "tabard" in p:   # the badge sewn on the tabard, chest and back (a pale shield shape)
        cm = tex_mat("charge" + uid, p["charge"], rough=0.85, scale=8, var=0.3, bump=0.2)
        for sy in (-1, 1):
            o = box((0, sy * (0.13 * g + 0.025), j["chest"].z - 0.04), (0.13, 0.012, 0.15), cm, rot=(sy * 0.08, 0, 0))
            objs.append(o)
            objs.append(ball((0, sy * (0.13 * g + 0.025), j["chest"].z - 0.115), 0.065, cm, scale=(1.0, 0.18, 0.7), subdiv=2))
    if "mantle" in p:       # a long cloak from the shoulders to the heels, with a fur collar
        mm = M("mantle", "mantle", rough=0.9, scale=7, var=0.4, bump=0.45, bump_scale=70, grain='Z')
        back = cyl((0, n.y + 0.1, (n.z - 0.02 + 0.08) / 2), 0.36 * g, n.z - 0.1, mm, r2=0.2 * g, verts=32)
        back.scale = (1.0, 0.55, 1.0)
        objs.append(back)
        # cut the front open: the cloak shows only behind and at the sides (a thin front panel would hide the clothes)
        bpy.ops.object.select_all(action='DESELECT')
        cut = box((0, n.y - 0.25, (n.z + 0.08) / 2), (0.4 * g, 0.5, n.z + 0.2), mm)
        mod = back.modifiers.new("cut", 'BOOLEAN')
        mod.object = cut
        mod.operation = 'DIFFERENCE'
        bpy.context.view_layer.objects.active = back
        bpy.ops.object.modifier_apply(modifier="cut")
        bpy.data.objects.remove(cut, do_unlink=True)
        if "fur" in p:
            fm = M("fur", "fur", rough=1.0, scale=60, var=0.5, bump=0.9, bump_scale=120, grain='Z')
            fc = cyl((0, n.y + 0.02, n.z - 0.05), 0.26 * g, 0.12, fm, r2=0.12, verts=28)
            fc.scale = (1.0, 0.78, 1.0)
            objs.append(fc)
            for i in range(9):   # ermine tails: little dark flecks in the white fur
                a = (i - 4) * 0.34
                objs.append(ball((math.sin(a) * 0.235 * g, n.y + 0.02 - math.cos(a) * 0.18 * g, n.z - 0.09 + (i % 2) * 0.04),
                                 0.012, tex_mat("ermine", "#1a1614", var=0.1, bump=0), scale=(0.7, 0.7, 1.6), subdiv=1))
    if "shield" in p:       # a heater shield on the left forearm, painted in the wearer's colors
        field, ch = p["shield"]
        sm = tex_mat("shield" + uid, field, rough=0.7, scale=5, var=0.35, bump=0.2)
        cm = tex_mat("shield_ch" + uid, ch, rough=0.7, scale=5, var=0.3, bump=0.1)
        w, f = j["wrL"], j["foreL"]
        c = w - f * 0.12 + Vector((-0.07, 0, 0))
        yaw = math.atan2(f.y, f.z)
        sh = box(tuple(c), (0.03, 0.3, 0.36), sm, rot=(-yaw + math.pi, 0, 0))
        objs.append(smooth(sh, 1))
        tip = ball(tuple(c), 0.2, sm, scale=(0.12, 0.75, 1.0), subdiv=2)
        tip.rotation_euler = (-yaw + math.pi, 0, 0)
        objs.append(tip)
        bar = box(tuple(c + Vector((-0.022, 0, 0))), (0.012, 0.08, 0.3), cm, rot=(-yaw + math.pi, 0, 0))
        objs.append(bar)
    if p.get("cudgel"):     # a bailiff's ash staff with an iron-shod head, in the right hand
        wood = tex_mat("cudgel", "#7a5a38", "#3e2a18", rough=0.6, scale=40, grain='Z', bump=0.3)
        H = j["handR"]
        d = rot_x(j["foreR"], -1.1).normalized()
        objs.append(limb(tuple(H - d * 0.12), tuple(H + d * 0.55), 0.022, 0.03, wood))
        objs.append(ball(tuple(H + d * 0.56), 0.04, tex_mat("iron", "#4a4743", "#24221f", rough=0.4, metal=0.8, var=0.4, bump=0.1), subdiv=2))
    return objs


def rbox(loc, size, m, rot=(0, 0, 0), level=2):
    return smooth(box(loc, size, m, rot), level)


for name, p in PEOPLE.items():
    if ONLY and name not in ONLY:
        continue
    s = reset()
    s.cycles.samples = 128 if CRISP else 64
    sun()
    bpy.ops.mesh.primitive_plane_add(size=60)
    floor = bpy.context.object
    floor.is_shadow_catcher = True
    ortho_h = FH / PX
    shift = (ortho_h / 2 - FEET / PX) / ortho_h
    camera(0, 0, FW / PX, FW, FH, shift_y=shift, theta=CHAR_THETA)
    bpy.ops.object.empty_add(location=(0, 0, 0))
    root = bpy.context.object
    uid = name
    assert len(POSES) == FRAMES
    if p.get("lying"):
        # one still frame: on his back across the frame, head to the left
        objs = build(p, POSES[0], uid)
        for o in objs:
            o.parent = root
        root.scale = (SCALE, SCALE, SCALE)
        root.rotation_euler = (-math.pi / 2, 0, math.pi / 2 + 0.12)   # on his back, then head to the left
        root.location = (0.62, 0.0, 0.1)
        s.render.filepath = os.path.join(OUT, "%s_lying.png" % name)
        bpy.ops.render.render(write_still=True)
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)
        root.location = (0, 0, 0)
        root.rotation_euler = (0, 0, 0)
        print("rendered", name)
        continue
    PEEK = os.environ.get("PEEK") == "1"   # look-dev: stand and one stride, facing down and right
    for f in range(FRAMES):
        if PEEK and f not in (0, 2):
            continue
        objs = build(p, POSES[f], uid)
        for o in objs:
            o.parent = root
        root.scale = (SCALE, SCALE, SCALE)
        for d, yaw in enumerate((0, math.pi, -math.pi / 2, math.pi / 2)):   # down, up, left, right
            if PEEK and d not in (0, 3):
                continue
            root.rotation_euler = (0, 0, yaw)
            s.render.filepath = os.path.join(OUT, "_%s_%d_%d.png" % (name, d, f))
            bpy.ops.render.render(write_still=True)
        root.scale = (1, 1, 1)
        root.rotation_euler = (0, 0, 0)
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)
    print("rendered", name)
print("DONE")
