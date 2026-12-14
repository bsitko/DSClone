"""Look-dev: the old lumpy cave wall next to the new broken-stone crags, from the game camera.
    python tools/render/cave_test.py OUT.png"""
import sys, os, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from common import *
import kit

out = [a for a in sys.argv[1:] if a.endswith(".png")][0]
s = reset()
sun()
bpy.ops.mesh.primitive_plane_add(size=60, location=(7, -4 * K, 0))
g = bpy.context.object
g.data.materials.append(tex_mat("floor", "#6e665c", "#2e2a26", scale=3, var=0.7, bump=0.6, bump_scale=60))
prng = random.Random(7)
old = tex_mat("caverock", "#7a7268", "#3a352f", rough=0.9, scale=4, var=0.8, bump=1.6, bump_scale=8)
for y in (2, 3):
    for x in range(0, 6):
        for k in range(3):
            cx, cy = x + 0.2 + k * 0.3 + prng.uniform(-0.1, 0.1), y + 0.5 + prng.uniform(-0.25, 0.25)
            ball(kit.W_(cx, cy, 0)[:2] + (prng.uniform(0.2, 0.45),), prng.uniform(0.38, 0.55), old,
                 scale=(1.1, 1.0, prng.uniform(1.2, 1.8)), subdiv=3, displace=0.3, seed=x * 13 + y * 5 + k)
sys.path.insert(0, os.path.dirname(__file__))
import importlib
for y in (2, 3):
    for x in range(8, 14):
        kit.cave_wall(x, y, prng)
s.cycles.samples = 96
camera(7, 3.5, 14, 14 * PX, 5 * PX)
s.render.film_transparent = False
s.render.filepath = out
bpy.ops.render.render(write_still=True)
print("DONE")
