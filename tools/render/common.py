"""Shared helpers for Bramblemoor's pre-rendered art.

The camera looks north and down at 45 degrees (orthographic). One map tile is 1 Blender unit
wide; along the ground's north-south axis a tile is K units deep, so on screen every tile is
square. Renders are made at 2x (64 px per tile) and shown at half size in the game.
"""
import math, random
import bpy

THETA = math.radians(45)       # camera tilt away from straight down
K = 1 / math.cos(THETA)        # ground depth per tile so tiles look square
PX = 64                        # pixels per tile in renders (2x)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device = 'CPU'
    s.cycles.samples = 48
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.view_settings.view_transform = 'AgX'
    try:
        s.view_settings.look = 'AgX - Punchy'
    except Exception:
        pass
    world = bpy.data.worlds.new("World")
    s.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.62, 0.74, 0.92, 1)
    bg.inputs[1].default_value = 0.32
    return s


def sun():
    bpy.ops.object.light_add(type='SUN')
    l = bpy.context.object
    # from the upper left of the screen (north-west), 50 degrees up
    l.rotation_euler = (math.radians(42), 0, math.radians(-38))
    l.data.energy = 3.2
    l.data.color = (1.0, 0.93, 0.82)
    l.data.angle = math.radians(4)
    return l


def tile_to_world(tx, ty, z=0.0):
    """Tile coordinates (x right, y down) to Blender coordinates."""
    return (tx, -ty * K, z)


def camera(center_tx, center_ty, ortho_w, res_x, res_y, shift_y=0.0):
    s = bpy.context.scene
    bpy.ops.object.camera_add()
    cam = bpy.context.object
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = ortho_w if res_x >= res_y else ortho_w * res_y / res_x
    cam.data.shift_y = shift_y
    cam.rotation_euler = (THETA, 0, 0)
    tx, ty, _ = tile_to_world(center_tx, center_ty)
    d = 40.0
    cam.location = (tx, ty - d * math.sin(THETA), d * math.cos(THETA))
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
