"""Natural trees for the pre-rendered maps: a branching skeleton grown from the ground up, with flared
roots that grip the soil, real bark, and leaves in loose clumps at the twig ends so light and sky
show through the crown. Several species so a wood never looks cloned.

    objs = trees.make(name, tx, ty, species="oak", size=1.0, seed=0)

Species: oak (broad, gnarled), beech (tall smooth grey trunk, dense oval crown), birch (white bark,
light drooping crown), pine (tall bare trunk, flat-topped tufts of needles), spruce (dark cone).
"""
import math, random
import bpy
from mathutils import Vector, Quaternion
from common import *

SPECIES = {
    "oak": dict(height=2.6, trunk_r=0.3, split=1.3, kids=(3, 4), spread=0.95, levels=3, shrink=0.72, gnarl=0.32,
                bark=("#5e5242", "#2a231b"), leaves=["#22381a", "#2f4a1e", "#3e5c24", "#5e7e32", "#86a04a"],
                leaf=0.13, clump=0.6, per_tip=120, droop=0.1, roots=8),
    "beech": dict(height=3.0, trunk_r=0.24, split=1.7, kids=(3, 3), spread=0.6, levels=3, shrink=0.74, gnarl=0.15,
                  bark=("#8a8780", "#4e4c47"), leaves=["#2a4419", "#375620", "#496c28", "#6a8c38", "#90ac4e"],
                  leaf=0.12, clump=0.58, per_tip=120, droop=0.05, roots=8),
    "birch": dict(height=3.0, trunk_r=0.13, split=1.6, kids=(3, 3), spread=0.5, levels=3, shrink=0.72, gnarl=0.2,
                  bark=("#e2ded2", "#a09a8e"), leaves=["#3e5a20", "#4e6c28", "#647f32", "#88a046", "#a8b85a"],
                  leaf=0.1, clump=0.45, per_tip=90, droop=0.6, roots=6, birch=True),
    "pine": dict(height=3.8, trunk_r=0.19, split=2.6, kids=(2, 3), spread=1.0, levels=2, shrink=0.65, gnarl=0.3,
                 bark=("#86563a", "#3a2416"), leaves=["#18301c", "#203c22", "#2a4a2a", "#385c34", "#4a6e40"],
                 leaf=0.17, clump=0.5, per_tip=320, droop=0.0, roots=7, needles=True, flat=True),
}


def bark_mat(name, sp):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = tex_mat(name, sp["bark"][0], sp["bark"][1], rough=0.9, scale=26, grain='Z', bump=1.4, bump_scale=60)
    if sp.get("birch"):
        # birch: white bark with dark horizontal lenticels and black knots
        nt = m.node_tree
        bsdf = nt.nodes["Principled BSDF"]
        co = nt.nodes.new("ShaderNodeTexCoord")
        mp = nt.nodes.new("ShaderNodeMapping"); mp.inputs["Scale"].default_value = (6, 6, 40)
        nt.links.new(co.outputs["Object"], mp.inputs["Vector"])
        n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 3; n.inputs["Detail"].default_value = 4
        nt.links.new(mp.outputs[0], n.inputs["Vector"])
        r = nt.nodes.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].position = 0.62; r.color_ramp.elements[1].position = 0.66
        r.color_ramp.elements[0].color = (1, 1, 1, 1); r.color_ramp.elements[1].color = (0.06, 0.05, 0.05, 1)
        nt.links.new(n.outputs["Fac"], r.inputs[0])
        mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'
        mul.inputs["Factor"].default_value = 1.0
        base = bsdf.inputs["Base Color"].links[0].from_socket
        nt.links.new(base, mul.inputs[6]); nt.links.new(r.outputs[0], mul.inputs[7])
        nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    return m


def _tube(verts, faces, p0, p1, r0, r1, sides=7):
    """A tapered tube from p0 to p1, added to verts/faces (open ends overlap the next segment)."""
    d = (p1 - p0)
    if d.length < 1e-5:
        return
    d.normalize()
    u = d.orthogonal().normalized()
    v = d.cross(u).normalized()
    p0 = p0 - d * r0 * 0.3
    i = len(verts)
    for k in range(sides):
        a = k / sides * math.tau
        o = u * math.cos(a) + v * math.sin(a)
        verts.append(p0 + o * r0)
        verts.append(p1 + o * r1)
    for k in range(sides):
        a0, b0 = i + 2 * k, i + 2 * k + 1
        a1, b1 = i + 2 * ((k + 1) % sides), i + 2 * ((k + 1) % sides) + 1
        faces.append((a0, a1, b1, b0))


def make(name, tx, ty, species="oak", size=1.0, seed=0):
    sp = SPECIES[species]
    rng = random.Random(seed)
    bx, by, _ = tile_to_world(tx, ty)
    base = Vector((bx, by, 0.0))
    verts, faces = [], []
    tips = []          # (position, direction) of twig ends, where the leaves go
    s = size

    def grow(p, d, length, r, level):
        """A limb in a few bent segments, then children."""
        segs = 3 if level == 0 else 2
        for k in range(segs):
            d = (d + Vector((rng.gauss(0, sp["gnarl"]), rng.gauss(0, sp["gnarl"]), rng.gauss(0, sp["gnarl"] * 0.5)))).normalized()
            if level > 0:
                d.z += 0.12 - sp["droop"] * 0.25 * level   # reach up for light, birch twigs hang
                d.normalize()
            q = p + d * (length / segs)
            r2 = r * (0.86 if k < segs - 1 else 0.78)
            _tube(verts, faces, p, q, r, r2, 7 if level < 2 else 5)
            p, r = q, r2
        if level >= sp["levels"]:
            tips.append((p, d))
            return
        n = rng.randint(*sp["kids"])
        for i in range(n):
            a = i / n * math.tau + rng.uniform(-0.5, 0.5)
            side = Vector((math.cos(a), math.sin(a), 0))
            spread = sp["spread"] * rng.uniform(0.7, 1.1)
            nd = (d * (1 - spread * 0.6) + side * spread).normalized()
            grow(p, nd, length * sp["shrink"] * rng.uniform(0.85, 1.1), r * 0.62, level + 1)
        if level >= 1 and rng.random() < 0.6:
            tips.append((p, d))   # leaves along the limb too, so the crown fills from inside

    # trunk: straight-ish to the first split, then the crown
    trunk_h = sp["split"] * s * rng.uniform(0.85, 1.1)
    lean = Vector((max(-0.1, min(0.1, rng.gauss(0, 0.05))), max(-0.1, min(0.1, rng.gauss(0, 0.05))), 1)).normalized()
    top = base + lean * trunk_h
    r0 = sp["trunk_r"] * s
    # trunk: one lathed mesh whose foot spreads into root buttresses (lobes) that sink into the soil,
    # with knots and bulges along it so it never reads as a clean cone
    rings, sides = 14, 18
    lobes = sp["roots"]
    phase = rng.uniform(0, math.tau)
    lobe_w = [rng.uniform(0.6, 1.3) for _ in range(lobes)]
    bumps = [(rng.uniform(0.15, 1.0), rng.uniform(0, math.tau), rng.uniform(0.04, 0.12)) for _ in range(5)]
    i0 = len(verts)
    for ri in range(rings):
        t = ri / (rings - 1)
        z = -0.12 + (trunk_h + 0.12) * t
        c = base + lean * max(0.0, z)
        taper = r0 * (1.0 - 0.25 * t)
        flare = math.exp(-max(0.0, z) / (0.2 * s)) * (1.3 if species == "oak" else 0.9)
        for k in range(sides):
            th = k / sides * math.tau
            lobe_i = int(((th - phase) % math.tau) / math.tau * lobes)
            lobe = abs(math.cos((th - phase) * lobes / 2)) ** 6 * lobe_w[lobe_i]
            r = taper * (1 + flare * (0.12 + lobe * 1.0))
            for (bz, bth, bh) in bumps:   # knots and swellings
                r += r0 * bh * math.exp(-((t - bz) / 0.06) ** 2) * max(0.0, math.cos(th - bth)) ** 4
            r *= 1 + rng.uniform(-0.03, 0.03)
            verts.append(c + Vector((math.cos(th) * r, math.sin(th) * r, 0)))
    for ri in range(rings - 1):
        for k in range(sides):
            a0 = i0 + ri * sides + k
            a1 = i0 + ri * sides + (k + 1) % sides
            faces.append((a0, a1, a1 + sides, a0 + sides))
    if sp.get("flat"):
        _tube(verts, faces, top, top + lean * trunk_h * 0.45, r0 * 0.8, r0 * 0.3, 7)
    if sp.get("flat"):
        # pine: a few short side branches up the top of a tall trunk, flat tufts of needles
        for i in range(11):
            h = trunk_h * rng.uniform(0.75, 1.35)
            a = rng.uniform(0, math.tau)
            p = base + lean * h
            grow(p, Vector((math.cos(a), math.sin(a), 0.2)).normalized(), max(0.5, (sp["height"] * 1.4 - h)) * 0.4 * s, r0 * 0.35, 1)
        tips.append((top + Vector((0, 0, 0.4 * s)), Vector((0, 0, 1))))
    else:
        grow(top, lean, (sp["height"] - sp["split"] * 0.5) * 0.7 * s, r0 * 0.8, 0)
    # a few surface roots snaking off through the grass on old oaks
    for i in range(3 if species == "oak" else 0):
        a = rng.uniform(0, math.tau)
        out = Vector((math.cos(a), math.sin(a), 0))
        p0 = base + out * r0 * 1.2 + Vector((0, 0, 0.04))
        p1 = p0 + (out + Vector((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), 0))).normalized() * rng.uniform(0.3, 0.55) * s
        p1.z = -0.03
        _tube(verts, faces, p0, p1, r0 * 0.28, r0 * 0.1, 6)
    wood = mesh_from(name + "_wood", verts, faces, None, bark_mat("bark_" + species, sp))

    # leaves: loose clumps at the tips, sunlit on top and outside, darker underneath and inside
    pal = [lin(c) for c in sp["leaves"]]
    lv, lf, lc = [], [], []
    sun_dir = Vector((-0.55, 0.45, 0.7)).normalized()
    centre = sum((t[0] for t in tips), Vector()) / max(1, len(tips))
    hue = rng.uniform(0.92, 1.08)                     # each tree its own shade
    for (p, d) in tips:
        n = int(sp["per_tip"] * rng.uniform(0.6, 1.2))
        cr = sp["clump"] * s * rng.uniform(0.75, 1.2)
        cc = p + d * cr * 0.4 + Vector((0, 0, -sp["droop"] * cr * 0.6))
        flat = 0.45 if sp.get("needles") else 0.8
        for _ in range(n):
            # leaves sit in the outer shell of each clump, facing out, so clumps read as dense masses
            g = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            g.z = g.z * flat - sp["droop"] * 0.3
            q = cc + g * cr * rng.uniform(0.55, 1.0)
            out = (q - centre)
            out.z += 0.5
            out = out.normalized() if out.length > 1e-4 else Vector((0, 0, 1))
            nrm = (g * 0.6 + out * 0.5 + Vector((rng.uniform(-.35, .35), rng.uniform(-.35, .35), rng.uniform(-.1, .45)))).normalized()
            t1 = nrm.orthogonal().normalized()
            t1.rotate(Quaternion(nrm, rng.uniform(0, math.tau)))
            t2 = nrm.cross(t1).normalized()
            if sp.get("needles"):
                L = sp["leaf"] * rng.uniform(0.8, 1.3)
                i = len(lv)
                lv += [q, q + t1 * L + nrm * 0.02, q + t1 * L + t2 * 0.025]
                lf.append((i, i + 1, i + 2))
                nfaces = 1
            else:
                L = sp["leaf"] * s ** 0.3 * rng.uniform(0.7, 1.25)
                i = len(lv)
                lv += [q - t1 * L * 0.5, q - t2 * L * 0.24 + nrm * L * 0.07, q + t1 * L * 0.55,
                       q + t2 * L * 0.24 + nrm * L * 0.07, q + nrm * L * 0.03]
                lf += [(i, i + 1, i + 4), (i + 1, i + 2, i + 4), (i + 2, i + 3, i + 4), (i + 3, i, i + 4)]
                nfaces = 4
            lit = max(0.0, g.dot(sun_dir)) * 0.55 + max(0.0, out.dot(sun_dir)) * 0.3 + (q.z - centre.z) * 0.12 + rng.uniform(-0.2, 0.2) + 0.12
            k = min(len(pal) - 1, max(0, int(lit * len(pal))))
            col = tuple(min(1.0, v * hue * rng.uniform(0.85, 1.12)) for v in pal[k])
            lc += [col] * nfaces
    leaves = mesh_from(name + "_leaves", lv, lf, lc, vcol_mat("leafmat2", rough=0.55))
    return [wood, leaves]


def pick(seed):
    """Species for a forest tile: mostly oak and beech, some birch and pine."""
    r = random.Random(seed).random()
    return "oak" if r < 0.45 else "beech" if r < 0.8 else "birch"   # pine needs more work before it goes in
