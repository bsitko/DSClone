"""Look-dev: the wrecked royal post wagon on a stretch of road, from the game camera.
    python tools/render/cart_test.py OUT.png"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from common import *
import kit

out = [a for a in sys.argv[1:] if a.endswith(".png")][0]
s = reset()
sun()
bpy.ops.mesh.primitive_plane_add(size=60, location=(7, -4 * K, 0))
g = bpy.context.object
g.data.materials.append(tex_mat("road", "#a08660", "#6a5434", scale=9, var=0.6, bump=0.6, bump_scale=80))
kit.cart_wrecked(5, 3)
s.cycles.samples = 128
camera(6, 3, 8, 8 * PX, 4 * PX)
s.render.film_transparent = False
s.render.filepath = out
bpy.ops.render.render(write_still=True)
print("DONE")
