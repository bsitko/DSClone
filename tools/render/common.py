"""Shared helpers for Bramblemoor's pre-rendered art.

The camera looks north and down at 45 degrees (orthographic). One map tile is 1 Blender unit
wide; along the ground's north-south axis a tile is K units deep, so on screen every tile is
square. Renders are made at 2x (64 px per tile) and shown at half size in the game.
"""
import math, random, os
import bpy

# LOOK=crisp (now the default): more samples so the denoiser stops smearing texture into clay,
# a harder sun with less flat sky fill, more contrast, and fine surface detail on every material.
# LOOK=soft gives the earlier look for comparison.
CRISP = os.environ.get("LOOK", "crisp") == "crisp"
# GRIME (on by default with the crisp look): dirt gathers in creases, mud splashes up the bottom of
# walls, legs and props, rain streaks run down walls, and blotchy stains break up clean surfaces.
# Bill, 2026-11-30: "still has a very clean (and perfect) look to it". GRIME=0 turns it off.
GRIME = CRISP and os.environ.get("GRIME", "1") == "1"

THETA = math.radians(45)       # camera tilt away from straight down
K = 1 / math.cos(THETA)        # ground depth per tile so tiles look square
# pixels per tile in renders: RES=2 (64 px, the old default) or RES=3 (96 px, sharp at 1920x1080).
# The game reads the size from the pictures, so maps and characters can be at either.
RES = float(os.environ.get("RES", "2"))
PX = int(round(32 * RES))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device = 'CPU'
    s.cycles.samples = 128 if CRISP else 48
    s.cycles.use_denoising = True
    if CRISP:
        s.cycles.denoising_input_passes = 'RGB_ALBEDO_NORMAL'   # keeps texture edges through the denoiser
        s.cycles.denoising_prefilter = 'ACCURATE'
        s.cycles.adaptive_threshold = 0.02
    s.render.film_transparent = True
    # Standard keeps colors saturated (AgX washed them out into a 'clay' look)
    s.view_settings.view_transform = 'Standard'
    s.view_settings.look = 'None'
    if CRISP:
        for look in ("Medium High Contrast", "Standard - Medium High Contrast"):
            try:
                s.view_settings.look = look
                break
            except TypeError:
                pass
    world = bpy.data.worlds.new("World")
    s.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.42, 0.58, 1.0, 1)   # blue sky fill: cool, colorful shadows
    bg.inputs[1].default_value = 0.3 if CRISP else 0.42
    return s


# Time of day for a map's bake ("light" in the map file, LIGHT=... to override). The sun always comes
# from the upper left of the screen; only its height, color and the sky fill change. "afternoon" is
# the look every map had before times of day existed, so maps without a setting don't change.
#   elevation (degrees above the horizon), sun color, sun strength, sky color, sky strength
LIGHTS = {
    "morning":        (34, (0.86, 0.92, 1.0), 3.5, (0.46, 0.62, 1.0), 0.42),   # low, cool, airy blue shade
    "midday":         (62, (1.0, 0.95, 0.86), 4.3, (0.42, 0.58, 1.0), 0.28),   # high, short shadows
    "afternoon":      (48, (1.0, 0.88, 0.7), 4.0, (0.42, 0.58, 1.0), 0.30),
    "late_afternoon": (33, (1.0, 0.76, 0.5), 4.1, (0.36, 0.48, 0.95), 0.27),   # golden, long shadows
    "dusk":           (16, (1.0, 0.52, 0.32), 2.4, (0.30, 0.34, 0.72), 0.34),  # low red sun, cold blue shade
}
LIGHT = os.environ.get("LIGHT", "")


def light_name(map_light=""):
    name = LIGHT or map_light or "afternoon"
    return name if name in LIGHTS else "afternoon"


def sun(light=""):
    elev, color, energy, sky, sky_k = LIGHTS[light_name(light)]
    bpy.ops.object.light_add(type='SUN')
    l = bpy.context.object
    # from the upper left of the screen (north-west); only the height changes with the time of day
    l.rotation_euler = (math.radians(90 - elev), 0, math.radians(-38))
    l.data.energy = energy if CRISP else energy * 0.9
    l.data.color = color
    l.data.angle = math.radians(1.2 if CRISP else 4)
    w = bpy.context.scene.world
    if w and w.use_nodes and light_name(light) != "afternoon":
        bg = w.node_tree.nodes["Background"]
        bg.inputs[0].default_value = (*sky, 1)
        bg.inputs[1].default_value = sky_k if CRISP else sky_k * 1.4
    return l


def tile_to_world(tx, ty, z=0.0):
    """Tile coordinates (x right, y down) to Blender coordinates."""
    return (tx, -ty * K, z)


def camera(center_tx, center_ty, ortho_w, res_x, res_y, shift_y=0.0, theta=None):
    theta = THETA if theta is None else theta
    s = bpy.context.scene
    bpy.ops.object.camera_add()
    cam = bpy.context.object
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = ortho_w if res_x >= res_y else ortho_w * res_y / res_x
    cam.data.shift_y = shift_y
    cam.rotation_euler = (theta, 0, 0)
    tx, ty, _ = tile_to_world(center_tx, center_ty)
    d = 40.0
    cam.location = (tx, ty - d * math.sin(theta), d * math.cos(theta))
    cam.data.clip_end = 200
    s.camera = cam
    s.render.resolution_x = res_x
    s.render.resolution_y = res_y
    s.render.resolution_percentage = 100
    return cam


# ---------------------------------------------------------------- materials

def mat(name, color, rough=0.8, bump=0.0, bump_scale=30.0, noise_var=0.0, noise_scale=8.0, metal=0.0):
    """A simple painterly material: base color, optional color variation and bump."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    col = nt.nodes.new("ShaderNodeRGB")
    col.outputs[0].default_value = (*color, 1)
    out_col = col.outputs[0]
    if noise_var > 0:
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = noise_scale
        noise.inputs["Detail"].default_value = 6
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.blend_type = 'MULTIPLY'
        nt.links.new(noise.outputs["Fac"], mix.inputs["Factor"])
        mix.inputs["Factor"].default_value = noise_var
        nt.links.new(col.outputs[0], mix.inputs[6])
        light = nt.nodes.new("ShaderNodeRGB")
        light.outputs[0].default_value = (0.75, 0.75, 0.75, 1)
        nt.links.new(light.outputs[0], mix.inputs[7])
        # use noise to vary between full color and darker color
        nt.links.new(noise.outputs["Fac"], mix.inputs["Factor"])
        out_col = mix.outputs[2]
    nt.links.new(out_col, bsdf.inputs["Base Color"])
    if bump > 0:
        n2 = nt.nodes.new("ShaderNodeTexNoise")
        n2.inputs["Scale"].default_value = bump_scale
        n2.inputs["Detail"].default_value = 8
        b = nt.nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = bump
        nt.links.new(n2.outputs["Fac"], b.inputs["Height"])
        nt.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def stripes_mat(name, color, dark, scale=12.0, axis='X', bump=0.4, distort=2.0):
    """Wood grain, planks or thatch straw: stretched wave texture between two colors."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.bands_direction = axis
    wave.inputs["Scale"].default_value = scale
    wave.inputs["Distortion"].default_value = distort
    wave.inputs["Detail"].default_value = 4
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*dark, 1)
    ramp.color_ramp.elements[1].color = (*color, 1)
    nt.links.new(wave.outputs["Fac"], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bsdf.inputs["Base Color"])
    b = nt.nodes.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = bump
    nt.links.new(wave.outputs["Fac"], b.inputs["Height"])
    nt.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def assign(obj, m):
    obj.data.materials.clear()
    obj.data.materials.append(m)
    return obj


def smooth(obj, level=0):
    for p in obj.data.polygons:
        p.use_smooth = True
    if level:
        mod = obj.modifiers.new("sub", 'SUBSURF')
        mod.levels = level
        mod.render_levels = level
    return obj


# ---------------------------------------------------------------- primitives

def box(loc, size, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = bpy.context.object
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    bpy.ops.object.transform_apply(scale=True)
    return assign(o, m)


def cyl(loc, r, depth, m, rot=(0, 0, 0), verts=16, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(location=loc, radius=r, depth=depth, rotation=rot, vertices=verts)
    else:
        bpy.ops.mesh.primitive_cone_add(location=loc, radius1=r, radius2=r2, depth=depth, rotation=rot, vertices=verts)
    return smooth(assign(bpy.context.object, m))


def ball(loc, r, m, scale=(1, 1, 1), subdiv=3, displace=0.0, seed=0):
    bpy.ops.mesh.primitive_ico_sphere_add(location=loc, radius=r, subdivisions=subdiv)
    o = bpy.context.object
    o.scale = scale
    if displace > 0:
        tex = bpy.data.textures.new("lump%d" % seed, 'CLOUDS')
        tex.noise_scale = r * 0.6
        d = o.modifiers.new("disp", 'DISPLACE')
        d.texture = tex
        d.strength = displace
    return smooth(assign(o, m))


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    for o in objs:
        bpy.context.view_layer.objects.active = o
        for mod in list(o.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    return o


# ---------------------------------------------------------------- round 2 helpers

def lin(c):
    """'#rrggbb' (as picked on screen) to Blender's linear color. Tuples pass through."""
    if isinstance(c, str):
        c = c.lstrip('#')
        rgb = [int(c[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        return tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in rgb)
    return tuple(c)


def _coords(nt):
    tc = nt.nodes.new("ShaderNodeTexCoord")
    return tc.outputs["Object"]


def wall_vector(nt):
    """Maps vertical faces to a 2D (along-wall, height) space so brick textures wrap boxes."""
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(_coords(nt), sep.inputs[0])
    add = nt.nodes.new("ShaderNodeMath"); add.operation = 'ADD'
    nt.links.new(sep.outputs[0], add.inputs[0]); nt.links.new(sep.outputs[1], add.inputs[1])
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(add.outputs[0], comb.inputs[0]); nt.links.new(sep.outputs[2], comb.inputs[1])
    return comb.outputs[0]


def brick_mat(name, c1, c2, mortar, scale=4.0, brick_w=0.5, row_h=0.25, mortar_size=0.02, bump=0.6, rough=0.9,
              irregular=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    br = nt.nodes.new("ShaderNodeTexBrick")
    br.inputs["Color1"].default_value = (*lin(c1), 1)
    br.inputs["Color2"].default_value = (*lin(c2), 1)
    br.inputs["Mortar"].default_value = (*lin(mortar), 1)
    br.inputs["Scale"].default_value = scale
    br.inputs["Brick Width"].default_value = brick_w
    br.inputs["Row Height"].default_value = row_h
    br.inputs["Mortar Size"].default_value = mortar_size
    br.inputs["Mortar Smooth"].default_value = 0.3
    vec = wall_vector(nt)
    if irregular:   # wobble the courses so it reads as rough fieldstone, not neat bricks
        wn = nt.nodes.new("ShaderNodeTexNoise"); wn.inputs["Scale"].default_value = 2.5
        nt.links.new(vec, wn.inputs["Vector"])
        sc = nt.nodes.new("ShaderNodeVectorMath"); sc.operation = 'SCALE'; sc.inputs[3].default_value = irregular
        nt.links.new(wn.outputs["Color"], sc.inputs[0])
        ad = nt.nodes.new("ShaderNodeVectorMath"); ad.operation = 'ADD'
        nt.links.new(vec, ad.inputs[0]); nt.links.new(sc.outputs[0], ad.inputs[1])
        vec = ad.outputs[0]
    nt.links.new(vec, br.inputs["Vector"])
    noise = nt.nodes.new("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value = 30
    nt.links.new(_coords(nt), noise.inputs["Vector"])
    mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = 'RGBA'; mix.blend_type = 'OVERLAY'
    mix.inputs["Factor"].default_value = 0.35
    nt.links.new(br.outputs["Color"], mix.inputs[6]); nt.links.new(noise.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    b = nt.nodes.new("ShaderNodeBump"); b.inputs["Strength"].default_value = bump
    nt.links.new(br.outputs["Fac"], b.inputs["Height"])
    nt.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def tex_mat(name, color, dark=None, rough=0.85, scale=6.0, var=0.4, bump=0.3, bump_scale=40.0, grain=None, metal=0.0):
    """Colored surface with visible variation. grain='X'/'Y'/'Z' adds wood grain along that axis."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    co = _coords(nt)
    c = lin(color)
    d = lin(dark) if dark else tuple(v * 0.45 for v in c)
    if grain:
        tex = nt.nodes.new("ShaderNodeTexWave")
        tex.bands_direction = grain
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Distortion"].default_value = 6
        tex.inputs["Detail"].default_value = 3
        tex.inputs["Detail Scale"].default_value = 2
        fac = tex.outputs["Fac"]
    else:
        tex = nt.nodes.new("ShaderNodeTexNoise")
        tex.inputs["Scale"].default_value = scale
        tex.inputs["Detail"].default_value = 6
        fac = tex.outputs["Fac"]
    nt.links.new(co, tex.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.5 - var / 2 if not grain else 0.0
    ramp.color_ramp.elements[1].position = 0.5 + var / 2 if not grain else 1.0
    ramp.color_ramp.elements[0].color = (*d, 1)
    ramp.color_ramp.elements[1].color = (*c, 1)
    nt.links.new(fac, ramp.inputs[0])
    base = ramp.outputs[0]
    micro = None
    if CRISP:
        # fine detail: weave, pores, grit; a crisp speckle multiplied over the color
        micro = nt.nodes.new("ShaderNodeTexNoise")
        micro.inputs["Scale"].default_value = max(scale, 4.0) * 12
        micro.inputs["Detail"].default_value = 10
        micro.inputs["Roughness"].default_value = 0.75
        nt.links.new(co, micro.inputs["Vector"])
        mr = nt.nodes.new("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = 0.3; mr.inputs["From Max"].default_value = 0.7
        mr.inputs["To Min"].default_value = 0.78; mr.inputs["To Max"].default_value = 1.12
        nt.links.new(micro.outputs["Fac"], mr.inputs["Value"])
        mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'
        mul.inputs["Factor"].default_value = 1.0
        nt.links.new(base, mul.inputs[6]); nt.links.new(mr.outputs["Result"], mul.inputs[7])
        base = mul.outputs[2]
        rr = nt.nodes.new("ShaderNodeMapRange")
        rr.inputs["To Min"].default_value = max(0.05, rough - 0.15); rr.inputs["To Max"].default_value = min(1.0, rough + 0.1)
        nt.links.new(micro.outputs["Fac"], rr.inputs["Value"])
        nt.links.new(rr.outputs["Result"], bsdf.inputs["Roughness"])
    if GRIME and rough >= 0.2:
        base = _grime(nt, base, rough)
    nt.links.new(base, bsdf.inputs["Base Color"])
    if CRISP and bump <= 0 and metal < 0.5:
        bump = 0.15
    if bump > 0:
        n2 = nt.nodes.new("ShaderNodeTexNoise")
        n2.inputs["Scale"].default_value = bump_scale
        n2.inputs["Detail"].default_value = 8
        nt.links.new(co, n2.inputs["Vector"])
        h = nt.nodes.new("ShaderNodeMath"); h.operation = 'ADD'
        nt.links.new(n2.outputs["Fac"], h.inputs[0]); nt.links.new(fac, h.inputs[1])
        if micro is not None:
            h2 = nt.nodes.new("ShaderNodeMath"); h2.operation = 'MULTIPLY_ADD'
            nt.links.new(micro.outputs["Fac"], h2.inputs[0]); h2.inputs[1].default_value = 0.6
            nt.links.new(h.outputs[0], h2.inputs[2])
            h = h2
        b = nt.nodes.new("ShaderNodeBump"); b.inputs["Strength"].default_value = bump * (1.3 if CRISP else 1.0)
        nt.links.new(h.outputs[0], b.inputs["Height"])
        nt.links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def _grime(nt, base, rough):
    """Darkens and browns a color where dirt would be: creases (ambient occlusion), the bottom
    half-metre (mud splash), vertical streaks on upright faces, and big soft stains."""
    def node(t, **kw):
        n = nt.nodes.new(t)
        for k, v in kw.items():
            n.inputs[k].default_value = v
        return n
    def mrange(src, a, b, c=0.0, d=1.0):
        n = node("ShaderNodeMapRange")
        n.inputs["From Min"].default_value = a; n.inputs["From Max"].default_value = b
        n.inputs["To Min"].default_value = c; n.inputs["To Max"].default_value = d
        nt.links.new(src, n.inputs["Value"])
        return n.outputs["Result"]
    def math_(op, *vals):
        n = node("ShaderNodeMath"); n.operation = op
        for i, v in enumerate(vals):
            if isinstance(v, float):
                n.inputs[i].default_value = v
            else:
                nt.links.new(v, n.inputs[i])
        return n.outputs[0]
    geo = node("ShaderNodeNewGeometry")
    sep = node("ShaderNodeSeparateXYZ"); nt.links.new(geo.outputs["Position"], sep.inputs[0])
    # creases
    ao = node("ShaderNodeAmbientOcclusion"); ao.samples = 8; ao.inputs["Distance"].default_value = 0.12
    crease = mrange(ao.outputs["AO"], 0.35, 1.0, 1.0, 0.0)
    # splash: worst at ground level, gone by half a metre, uneven
    sp_n = node("ShaderNodeTexNoise", Scale=9.0, Detail=6.0); nt.links.new(geo.outputs["Position"], sp_n.inputs["Vector"])
    splash = math_('MULTIPLY', mrange(sep.outputs["Z"], 0.0, 0.5, 1.0, 0.0), mrange(sp_n.outputs["Fac"], 0.35, 0.65, 0.3, 1.0))
    # streaks down upright faces
    sc = node("ShaderNodeMapping"); sc.inputs["Scale"].default_value = (7.0, 7.0, 0.6)
    nt.links.new(geo.outputs["Position"], sc.inputs["Vector"])
    st_n = node("ShaderNodeTexNoise", Scale=3.0, Detail=4.0); nt.links.new(sc.outputs[0], st_n.inputs["Vector"])
    nsep = node("ShaderNodeSeparateXYZ"); nt.links.new(geo.outputs["Normal"], nsep.inputs[0])
    upright = mrange(math_('ABSOLUTE', nsep.outputs["Z"], 0.0), 0.3, 0.8, 1.0, 0.0)
    streak = math_('MULTIPLY', mrange(st_n.outputs["Fac"], 0.55, 0.75), upright)
    # stains
    bl = node("ShaderNodeTexNoise", Scale=1.6, Detail=3.0); nt.links.new(geo.outputs["Position"], bl.inputs["Vector"])
    stain = mrange(bl.outputs["Fac"], 0.52, 0.72)
    g = math_('MULTIPLY_ADD', crease, 0.8, math_('MULTIPLY', splash, 0.75))
    g = math_('MULTIPLY_ADD', streak, 0.45, g)
    g = math_('MULTIPLY_ADD', stain, 0.4, g)
    g = math_('MINIMUM', g, 0.9)
    mix = node("ShaderNodeMix"); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'
    nt.links.new(g, mix.inputs["Factor"])
    nt.links.new(base, mix.inputs[6]); mix.inputs[7].default_value = (*lin("#4e3e2c"), 1)
    out = mix.outputs[2]
    if rough >= 0.7:
        # moss and lichen on rough surfaces that face the sky: sparse, soft-edged patches
        mn = node("ShaderNodeTexNoise", Scale=2.4, Detail=8.0); nt.links.new(geo.outputs["Position"], mn.inputs["Vector"])
        up = mrange(nsep.outputs["Z"], 0.3, 0.9)
        moss = math_('MULTIPLY', mrange(mn.outputs["Fac"], 0.6, 0.75), up)
        mm = node("ShaderNodeMix"); mm.data_type = 'RGBA'
        nt.links.new(math_('MULTIPLY', moss, 0.55), mm.inputs["Factor"])
        nt.links.new(out, mm.inputs[6]); mm.inputs[7].default_value = (*lin("#55602e"), 1)
        out = mm.outputs[2]
    return out


def vcol_mat(name, rough=0.7, sss=0.0):
    """Uses the mesh's 'Col' color attribute (per leaf / per stone colors)."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "Col"
    nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])
    if sss:
        bsdf.inputs["Subsurface Weight"].default_value = sss
    return m


def _vec(a):
    import mathutils
    return mathutils.Vector(a)


def mesh_from(name, verts, faces, colors=None, m=None):
    """colors: one (r,g,b) per face, stored as the 'Col' corner attribute."""
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    if colors is not None:
        attr = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
        for poly, col in zip(me.polygons, colors):
            for li in poly.loop_indices:
                attr.data[li].color = (*col, 1)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    if m:
        o.data.materials.append(m)
    for p in me.polygons:
        p.use_smooth = True
    return o


def foliage(name, blobs, palette, leaf=0.26, density=110, seed=0, extra=None):
    """A leafy crown: many small leaf shapes facing outward over a set of blobs.
    blobs: [(center xyz, (rx, ry, rz))]. palette: list of '#hex' greens (light last).
    extra: optional [(hex, chance)] for blossoms or fruit mixed into the leaves."""
    rng = random.Random(seed)
    pal = [lin(c) for c in palette]
    verts, faces, cols = [], [], []
    sun_dir = _vec((-0.55, 0.45, 0.7)).normalized()
    for (c, r) in blobs:
        c = _vec(c)
        area = 4 * math.pi * ((r[0] * r[1] + r[1] * r[2] + r[0] * r[2]) / 3)
        n = int(area * density)
        for _ in range(n):
            d = _vec((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized()
            depth = rng.uniform(0.78, 1.04)
            p = c + _vec((d.x * r[0], d.y * r[1], d.z * r[2])) * depth
            nrm = (d + _vec((rng.uniform(-.7, .7), rng.uniform(-.7, .7), rng.uniform(-.4, .8)))).normalized()
            t1 = nrm.cross(_vec((0, 0, 1)))
            if t1.length < 0.01:
                t1 = _vec((1, 0, 0))
            t1.normalize()
            t1.rotate(__import__('mathutils').Quaternion(nrm, rng.uniform(0, math.tau)))
            t2 = nrm.cross(t1).normalized()
            s = leaf * rng.uniform(0.7, 1.3)
            i = len(verts)
            # leaf: a pointed oval in 5 points, slightly cupped
            verts += [p - t1 * s * 0.5, p - t2 * s * 0.22 + nrm * s * 0.06, p + t1 * s * 0.55,
                      p + t2 * s * 0.22 + nrm * s * 0.06, p + nrm * s * 0.03]
            faces += [(i, i + 1, i + 4), (i + 1, i + 2, i + 4), (i + 2, i + 3, i + 4), (i + 3, i, i + 4)]
            # outer, sunlit leaves lighter; inner ones darker
            lit = max(0.0, d.dot(sun_dir)) * 0.6 + (depth - 0.78) * 1.2 + rng.uniform(-0.25, 0.25)
            k = min(len(pal) - 1, max(0, int(lit * len(pal))))
            col = pal[k]
            if extra:
                for (hx, chance) in extra:
                    if rng.random() < chance:
                        col = lin(hx)
            col = tuple(v * rng.uniform(0.85, 1.12) for v in col)
            cols += [col] * 4
    o = mesh_from(name, verts, faces, cols, vcol_mat("leafmat", rough=0.6, sss=0.0))
    # dark core so you can't see through the crown
    core_m = mat("leafcore", lin(palette[0]), rough=0.9)
    cores = []
    for (c, r) in blobs:
        cores.append(ball(c, 1.0, core_m, scale=(r[0] * 0.82, r[1] * 0.82, r[2] * 0.82), subdiv=2))
    return [o] + cores


def stone_ring(cx, cy, z0, radius, rows, per_row, h, palette, seed=0):
    """A round wall of individual stones (wells, towers)."""
    rng = random.Random(seed)
    m = vcol_mat("stonemat", rough=0.9)
    objs = []
    for r in range(rows):
        off = (r % 2) * 0.5
        for i in range(per_row):
            a = (i + off + rng.uniform(-0.08, 0.08)) / per_row * math.tau
            w = math.tau * radius / per_row * rng.uniform(0.82, 0.95)
            hh = h * rng.uniform(0.82, 0.96)
            bpy.ops.mesh.primitive_cube_add(location=(cx + math.cos(a) * radius, cy + math.sin(a) * radius, z0 + r * h + h / 2),
                                            rotation=(0, 0, a))
            o = bpy.context.object
            o.scale = (0.14 + rng.uniform(0, 0.04), w / 2, hh / 2)
            bpy.ops.object.transform_apply(scale=True)
            bev = o.modifiers.new("bev", 'BEVEL'); bev.width = 0.035; bev.segments = 2
            col = lin(rng.choice(palette))
            col = tuple(v * rng.uniform(0.85, 1.15) for v in col)
            attr = o.data.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
            for d in attr.data:
                d.color = (*col, 1)
            o.data.materials.append(m)
            objs.append(o)
    return objs


def outline(thickness=1.6, color=(0.12, 0.07, 0.04), exclude=()):
    """Thin dark outline around shapes (Freestyle), so sprites read against busy ground."""
    s = bpy.context.scene
    s.render.use_freestyle = True
    s.render.line_thickness_mode = 'ABSOLUTE'
    s.render.line_thickness = thickness
    vl = s.view_layers[0]
    vl.use_freestyle = True
    fs = vl.freestyle_settings
    ls = fs.linesets[0] if fs.linesets else fs.linesets.new("Lines")
    ls.select_by_visibility = True
    ls.select_by_edge_types = True
    ls.select_silhouette = False
    ls.select_border = False
    ls.select_crease = False
    ls.select_external_contour = True
    if ls.linestyle is None:
        ls.linestyle = bpy.data.linestyles.new("Outline")
    if exclude:
        coll = bpy.data.collections.new("NoOutline")
        bpy.context.scene.collection.children.link(coll)
        for o in exclude:
            for c in list(o.users_collection):
                c.objects.unlink(o)
            coll.objects.link(o)
        ls.select_by_collection = True
        ls.collection = coll
        ls.collection_negation = 'EXCLUSIVE'
    ls.linestyle.color = color
    ls.linestyle.thickness = thickness
    ls.linestyle.alpha = 0.85


def limb(p0, p1, r, r2, m, verts=8):
    """A tapered cylinder from point p0 to p1 (branches, poles)."""
    import mathutils
    a, b = mathutils.Vector(p0), mathutils.Vector(p1)
    d = b - a
    o = cyl(tuple((a + b) / 2), r, d.length, m, r2=r2, verts=verts)
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = mathutils.Vector((0, 0, 1)).rotation_difference(d.normalized())
    return o


def lathe(loc, profile, m, verts=20):
    """A turned shape (barrels, pots): profile is [(radius, z)] from bottom to top."""
    vs, fs = [], []
    for (r, z) in profile:
        for i in range(verts):
            a = i / verts * math.tau
            vs.append((loc[0] + math.cos(a) * r, loc[1] + math.sin(a) * r, loc[2] + z))
    for k in range(len(profile) - 1):
        for i in range(verts):
            a, b = k * verts + i, k * verts + (i + 1) % verts
            fs.append((a, b, b + verts, a + verts))
    fs.append(tuple(range(verts))[::-1])
    fs.append(tuple(range((len(profile) - 1) * verts, len(profile) * verts)))
    o = mesh_from("lathe", vs, fs, None, m)
    return o


def straw_hair(obj, count, length, colors=("#8a6224", "#e6c070"), comb=(0, 0, 0), lift=1.0):
    """Shaggy straw on a surface (thatch), as many short hairs."""
    ps = obj.modifiers.new("straw", 'PARTICLE_SYSTEM').particle_system
    st = ps.settings
    st.type = 'HAIR'
    st.count = count
    st.hair_length = length
    st.use_advanced_hair = True
    st.normal_factor = lift * length
    st.object_align_factor = comb     # comb the straw along the surface (e.g. down the roof)
    st.factor_random = 0.25 * length
    st.brownian_factor = 0.05
    st.root_radius = 1.0
    st.tip_radius = 0.3
    st.radius_scale = 0.014
    m = bpy.data.materials.get("strawhair")
    if not m:
        m = bpy.data.materials.new("strawhair"); m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = 0.8
        hi = nt.nodes.new("ShaderNodeHairInfo")
        n = nt.nodes.new("ShaderNodeTexNoise"); n.inputs["Scale"].default_value = 6
        mix = nt.nodes.new("ShaderNodeMath"); mix.operation = 'MULTIPLY_ADD'
        nt.links.new(hi.outputs["Random"], mix.inputs[0]); mix.inputs[1].default_value = 0.5
        nt.links.new(n.outputs["Fac"], mix.inputs[2])
        r = nt.nodes.new("ShaderNodeValToRGB")
        r.color_ramp.elements[0].color = (*lin(colors[0]), 1); r.color_ramp.elements[1].color = (*lin(colors[1]), 1)
        nt.links.new(mix.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs["Base Color"])
    obj.data.materials.append(m)
    st.material = len(obj.data.materials)
    return obj
