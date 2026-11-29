"""Look-dev: the tree species side by side on grass, from the game camera.
    python tools/render/tree_test.py OUT.png [old]"""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from common import *
import kit, trees

out = [a for a in sys.argv[1:] if a.endswith(".png")][0]
s = reset()
sun()
bpy.ops.mesh.primitive_plane_add(size=60, location=(7, -4 * K, 0))
g = bpy.context.object
g.data.materials.append(tex_mat("testgrass", "#4a8030", "#2f6420", scale=30, var=0.6, bump=0.4, bump_scale=200))
x = 1.5
for i, spc in enumerate(["oak", "beech", "birch", "pine", "oak"]):
    trees.make("t%d" % i, x, 5.2 + (i % 2) * 0.6, spc, size=0.9, seed=11 + i * 7)
    x += 2.6
if "old" in sys.argv:
    kit.tree("old", 14.5, 7.5, 0.85, seed=3)
s.cycles.samples = 64
camera(7, 4, 14, 14 * PX, 8 * PX)
s.render.film_transparent = False
s.render.filepath = out
bpy.ops.render.render(write_still=True)
print("DONE")
