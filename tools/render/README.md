# Pre-rendered art pipeline

Bramblemoor's new art is modeled in 3D and rendered into 2D sprites with Blender, from a fixed
camera looking north and down at 45 degrees, lit by a sun in the upper left.

- `common.py` sets up the camera, lighting and simple materials. One tile is 1 Blender unit; renders are 2x (64 px per tile).
- `yard.py` renders the test screen: the ground with all shadows baked in (`yard_ground`), then each tall object on its own so characters can walk behind it.
- `people.py` renders character sheets: 4 directions x 3 frames, 160 x 160 px per frame.

Run with Blender's Python module (`pip install bpy==5.1.2` in a Python 3.13 virtual env):

```
python tools/render/yard.py /tmp/yard
python tools/render/people.py /tmp/people
```

The results go into a story pack (see `mods/art_test`): a map can use `"backdrop"` for its ground picture,
`"sprite"` entities for tall objects, and characters can use `"look": {"sheet": "art/odo.png"}`.
