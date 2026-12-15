# Pre-rendered art pipeline

Bramblemoor's new art is modeled in 3D and rendered into 2D sprites with Blender, from a fixed
camera looking north and down at 45 degrees, lit by a sun in the upper left.

- `common.py` sets up the camera, lighting and simple materials. One tile is 1 Blender unit; renders are 2x (64 px per tile).
- `yard.py` renders the test screen: the ground with all shadows baked in (`yard_ground`), then each tall object on its own so characters can walk behind it.
- `people.py` renders character frames: 4 directions x 9 frames (stand, 6 walk, cast, swing). The court and war cast
  (king, queen, Edric, boar knight, Varne man-at-arms, bailiff, Queen's knight, royal guard) adds armour options:
  `mail`, `plate`, `bascinet`, `shield`, `charge` (tabard badge), `mantle` + `fur`, `crown`, `cudgel`, `flare`. Characters are seen from a
  lower camera (30 degrees down) than the ground so their faces read.
- `sheet.py` packs those frames into a sprite sheet and adds a dark outline around the figure.
- `water.py` (used by `map3d.py`) builds ponds, streams, fords, riverbanks, cliffs and waterfalls, and the
  water picture (`art/<map>/water.png`) the game animates. `WATER=deep|clear|brown` picks the water's look.
- `rocks.py` (used by `map3d.py`) builds stony ground (`k`), scree (`%`), bare rock (`L`), boulders (`R`), rock
  outcrops (`A`) and rocky slopes (`n`). `fences.py` builds rail (`f`), split-rail (`j`), wattle (`W`) and dry-stone
  (`Y`) fences along rows and columns, and the breakable `weak_*` sections. `M` is meadow, `S` sandy ground.
- `castle.py` (used by `map3d.py`) builds castle walls (`C`), round towers (`O`), gatehouses (`G`) and drawbridges,
  shop fronts (`m` in a house wall), flagstone paving (`:`), the fountain and town benches.
- `pack.py` crops a screen render into sprites and writes them into a story pack's map.

Colors are given as `#rrggbb` (as you would pick them on screen) and converted with `lin()`. Surfaces use
`tex_mat` (color variation, wood grain, bump), `brick_mat`, and per-piece colors for leaves (`foliage`) and
stones (`stone_ring`).

Run with Blender's Python module (`pip install bpy==5.1.2` in a Python 3.13 virtual env):

```
python tools/render/yard.py /tmp/yard
python tools/render/people.py /tmp/people
python3 tools/render/sheet.py /tmp/people wren mods/art_test/art/wren.png
python3 tools/render/pack.py /tmp/yard mods/art_test yard yard_ground
```

The results go into a story pack (see `mods/art_test`): a map can use `"backdrop"` for its ground picture,
`"sprite"` entities for tall objects, and characters can use `"look": {"sheet": "art/odo.png"}`.
