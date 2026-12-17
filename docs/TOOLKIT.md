# Bramblemoor Toolkit

The toolkit is the map editor and story editor for Bramblemoor. It comes in the same download as the
game: double-click **Bramblemoor Toolkit** (keep it in the same folder as Bramblemoor).

A friendlier step-by-step guide with pictures: [Bramblemoor Toolkit: how it all works](https://claude.ai/artifact/7ykbnenfrkKsbyaywwXAAj)
(also under **Help** in the toolkit).

## Where your changes go

Pressing **Save** writes your changes into a folder called `mods` next to the game. Files there
override the game's own files with the same name (for example `mods/main_story/maps/village.json`
replaces the village), and everything you haven't touched still comes from the game. So:

- Changes show up the next time the game starts. Nothing needs rebuilding.
- New game downloads keep your changes, as long as you copy your `mods` folder across.
- To undo everything, delete the `mods` folder (or just one file in it).

## Editing the real game (while the game is being made)

The downloaded game is sealed into one packed file, so its Toolkit saves into a `mods` folder beside it.
To edit the game's own files instead, work from a copy of the project:

1. Install [GitHub Desktop](https://desktop.github.com), sign in, and clone `bsitko/DSClone`.
2. Download [Godot 4.3](https://github.com/godotengine/godot/releases/tag/4.3-stable) (the standard build, not .NET)
   and put it in the project's `godot` folder (see `godot/README.txt`).
3. Double-click **Toolkit - edit the real game** (`.bat` on Windows, `.command` on a Mac). Save now writes
   straight into `mods/main_story`, the game itself. **Play from the start** runs the game from these files.
4. In GitHub Desktop, review what changed, type a one-line summary, **Commit to main**, then **Push origin**.

## Maps

- Pick a map on the left. The mouse wheel zooms. To move around, drag with the right or middle button, or hold
  **Space** and drag with the left button. On a trackpad, slide with two fingers and pinch to zoom.
  A right *click* (without dragging) puts down whatever you picked from the palette.
- **Palette**: pick something, then click on the map.
  - Ground, trees, water, fences, rock walls and flower beds are *tiles*: you paint them.
  - Props, furniture, people and creatures are *placed* one at a time (hold Shift to place several).
  - Story things: signs, chests, dig spots, cracked walls, bramble bushes, spots you can press E on,
    ways to another map, story triggers and arrival spots.
- **Open ground** (in *Ground*): *Meadow* is long wild grass with flowers; *Sandy ground* is pale grit with
  wind ripples and the odd pebble. Plain *grass* stays short turf.
- **Thin trees** (tool button): brush over a wood and some of its trees turn into open grass. Pick how many go
  next to the brush size (*a few*, *half*, or *all*) and make the brush bigger (up to 9) for wide clearings.
  Each tree is decided once per stroke, so scrubbing back and forth doesn't clear more than you picked.
  Ctrl+Z undoes a stroke. Then bake the map.
- **Rocks and stone** (palette group). Walk-on grounds: *Stony ground* (dry earth with stones worked up through it
  and a little grass), *Scree* (loose broken stone and gravel), *Bare rock* (weathered bedrock slabs with moss
  and grass in the joints). Solid rock: *Boulder* (one tile), *Rock outcrop* (paint a patch: the middle stands
  tallest, the edges break down, rubble at its foot), *Rocky slope* (paint a row: a steep bank of earth and
  stones, lower and more slumped than a cliff), and *Cliff*. Outcrops, slopes and boulders shed scree round their
  feet by themselves. *Breakable boulder* hides a way through: a swing breaks it.
- **Fences and walls** (palette group): paint them like ground, along rows and down columns; corners join up by
  themselves. *Rail fence* (posts and two rails), *Split-rail fence* (a zig-zag of stacked split logs, no posts),
  *Wattle fence* (woven hazel hurdles, for gardens and pens), *Dry-stone wall* (field stones stacked without
  mortar).
  - Breakable sections for secrets: leave a one-tile gap in a fence painted along a row and drop a *Rotten rail
    fence*, *Tumbled split-rail*, *Holed wattle* or *Slumped wall* into it. A swing smashes it. Tick *Secret* to
    count it as a secret found; its *Hint* is what the player reads when they press E on it.
  - *Breakable barrel* and *Breakable crate* (also under *Story things*): smash them for loot. Pick what drops
    under *When it breaks, it gives* (nothing, gold, or any item such as a Healing Draught).
- **Water and cliffs**: paint *pond or lake* (still water), *stream or river* (flowing water), *ford*
  (ankle-deep water the player can wade through, with ripples and splashes), *bridge*, *cliff* and *waterfall*.
  - Riverbanks make themselves: wet mud along every shore, reeds and rushes and lily pads by still water,
    stones and foam along streams, gravel under the shallows. Just paint the water's shape.
  - A *cliff* is a rock face one tile tall; paint two rows for a taller one. The ground above it reads as higher ground.
  - A *waterfall* goes in a cliff row: put stream tiles above it and below it. Water flows away from
    waterfalls; with none on the map it flows in from the edge chosen under *Name, music and light*.
  - In the game the water moves: current streaks run downstream, ponds shimmer, waterfalls pour and foam churns.
- **Castles and squares** (palette group): castles are painted like fences and water, and the bake builds them.
  - *Castle wall*: paint it in any shape. It becomes a tall curtain wall with a walkway and battlements.
    Battlements and arrow slits face outward (away from the enclosed courtyard); the courtyard side gets a low parapet.
  - *Tower*: paint a 2 x 2 or 3 x 3 block where walls meet or end. It becomes one round tower with a shingle roof.
  - *Gate*: paint 1 to 3 tiles in a wall that runs east-west. It becomes a gatehouse with an arched passage,
    a raised portcullis, banners and torches. You can walk into it: use **Door** on a gate tile to build the
    room behind it (it suggests "Castle Hall" with stone walls) or to send it to another map, such as a courtyard.
  - *Moat* is pond water; *Drawbridge*: paint bridge tiles across the moat right in front of a gate (a strip of
    ground between is fine) and they become a plank drawbridge hanging on chains.
  - *Paving*: flagstones for town squares, courtyards and lanes.
  - *Small shop*: drops a 4 x 3 shop with an open counter either side of the door (goods on the counter,
    a propped shutter or striped awning, a hanging sign). Use **Door** on it to build the shop inside.
    *Shop window* paints a counter into any house's front wall.
  - *Fountain* (3 x 3): its water shimmers and pours in the game. *Benches* are save spots (sit to save).
  - Walls are about three tiles tall on screen and towers higher, so the ground just behind a wall is hidden:
    keep places the player walks a few rows clear of a wall's back.
- **Show** (the row above the map): untick a layer to hide it so you can see and edit what's underneath.
  The layers are *1 Trees & rocks*, *2 Buildings* (cottages, castle walls, fences, cave walls), *3 Props*
  (props, furniture, signs, chests and other story things), *4 People* (people and creatures) and *5 Ways & spots*
  (ways to other maps, story triggers, arrival spots). The number keys 1 to 5 switch them on and off; 0 shows everything.
  - Hidden things can't be clicked, so you can select and drag whatever they were covering.
  - Hidden trees and buildings leave a faint outline, so you still see where they stand.
  - The baked picture is one painting with the trees and buildings in it, so while either is hidden the map
    shows its plain tiles. Tick it again (or press 0) to get the picture back.
  - *Baked picture*, *Tile types* and *Grid* on the same row change how the map is drawn.
- **House**: click to drop a 6 x 3 cottage, or drag to make it bigger or smaller.
- **Door**: click a cottage's door. Choose *Make a new room behind this door* and the toolkit makes the
  room, the way in and the way back out. Or send the door to any other map.
- **Grow**: the arrow buttons add a column or a row of screens (each screen is 20 x 10 tiles).
- **Select** something to change it on the right: what a sign says, who a person talks to, when it
  shows up. Drag anything to move it: people, things, doors' ways in, **arrival spots** (the ⚑ markers)
  and whole **cottages** (their door, way in and the spot in front move along). Del deletes, the arrow
  keys nudge, Ctrl+D duplicates, Ctrl+C / Ctrl+V copy and paste where the mouse is, Ctrl+Z undoes.
- **Arrival spots**: select one to rename it (doors that lead to it follow), play from it, or press
  **★ Start new games here**.
- **Scripts**: a selected person, thing, sign, chest, creature or story trigger has a green **Script**
  box. **✎ Write its script** writes a starter script in the story file, links it, and opens it in the
  Story tab. Screens have a ✎ button under *Screens and their scripts* for `on enter` scripts.

### Drafts and baking

The game's pictures are rendered in 3D. When you change the ground or buildings of a map, it
becomes a **draft**: it plays straight away, with the real trees, props and people but plain ground,
roofs and walls. **Bake this map…** renders it in the full look again.

Moving, adding, changing or deleting a **prop** (a crate, a bed, a sign) keeps the baked picture. The
prop is lifted out of the picture and shows as its own piece on top, in the toolkit and in the game,
along with any props the bake drew in the same strip of the picture. Things painted flat into the floor
(hatches, stairs, bottles) leave their old painted copy until you bake. Baking again blends everything
back in with the room's light and shadows.

Baking uses **Blender**, which is free: install it from [blender.org](https://www.blender.org/download/)
(version 4.2 or newer). The toolkit finds it by itself; if not, press Browse and pick `blender.exe`.
A one-screen room takes a few minutes; a big outdoor map can take half an hour or more on an ordinary
computer. *Quick bake* is about three times faster and a little grainier, which is fine while you try a layout.
The first bake also downloads a small picture library for Blender, so it needs the internet once.

## Story

The **Story** tab edits the Quill files (see [QUILL.md](QUILL.md) for every command).

- The **Outline** on the left lists every quest, conversation and event; click to jump there.
- **Go to the opening scene** jumps to `on start`, the script that plays when a new game begins.
  The map and spot at the top set where a new game starts.
- Problems show at the bottom while you type: mistakes in the script, and names that point at
  nothing (an item, quest, map or conversation the game doesn't know).
- A person on a map has **Edit '…' in the story** to jump to their conversation.

### Cut scenes

The **Cut scenes** row above the story writes cut scenes for you (see the Cut scenes section of
[QUILL.md](QUILL.md) for what each line does):

- **New cut scene…** asks for a name and when it plays: the first time Wren walks onto a screen you pick,
  or only when something calls it (a story trigger on the map, a thing's script, or `play scene <name>`).
  It writes a starter scene for you to change.
- **+ Walk…** picks a map, then who moves (anyone with an id on that map, or Wren) and where to: a ⚑ arrival
  spot, ☺ a person, ▣ a thing (a prop, chest or sign by its id, its event or what it is, like `chamber_pot`),
  or ✛ a tile by its x and y (the Map tab shows the tile under the mouse). People and things are walked up
  to, on the nearest free side, and turned to. Everyone finds their own way round furniture and walls.
  Tick **Run** to run, and **Don't wait for them** to let the scene carry on while they walk (`meanwhile`).
  Arrival spots are your actors' marks: add one (⚑) on the map and drag it where you want them.
- **+ Path…** blocks out a walk like a film: add stops (spots, people, things, tiles) and pauses in order,
  then choose **round and round** (`walk kit around …`, carries on until `stop kit`, never holds the scene)
  or **once** (`walk kit through …`).
- **+ Wander / stop…** lets someone stroll about (`wander kit 3`), stops them (`stop kit`), or holds the
  scene until they get where they're going (`wait for kit`).
- **+ Face…** turns someone to a direction or toward another person or thing.
- **+ Wait**, **+ Fade out**, **+ Fade in** and **+ Light…** (the time of day) add those lines at the cursor.
- **▶ Play this cut scene** starts a fresh game on the map and spot you choose and plays the `on …`
  script the cursor is in, so you can watch it straight away.
- The problems list warns about walks and turns for people who aren't on any map, and spots, things or path
  stops that don't exist.

### Speech: bubbles or the box

The **Speech** row sets how people talk (see Speech bubbles in [QUILL.md](QUILL.md)):

- **people talk in** picks the story's default: bubbles over their heads, or the box at the bottom.
  Narration, letters and Wren's reply choices always use the box.
- **+ Bubbles from here** and **+ Box from here** add a `speech` line at the cursor, which changes it
  until the end of that scene or conversation.
- **This line: bubble / box** marks the spoken line the cursor is on: click once for a bubble, again for
  the box, and once more to go back to normal. It writes `[bubble]` or `[box]` after the name.
- To put a line's bubble over someone whose name doesn't match (a stranger, a disguise), write their id in
  the brackets, like `Woman [isolde]:`. The problems list warns when that id isn't on any map.
- **This line: say it from…** hangs the spoken line's bubble over a ⚑ spot or ▣ thing instead of the speaker,
  for a voice from off screen: `Marla [at door]: WREN PICKETT!` shouts through the attic door from downstairs.
- A bubble holds about three lines. Longer lines go over several pages (Space turns the page), and the
  problems list shows each one in blue with where it splits. Put a `|` in the line to choose the split.

## Playing

- **Play from the start** saves and starts a new game, opening scene and all.
- **Play this map** saves and starts a fresh game right on the map you're editing, at the selected
  person or thing, or in the middle of what you're looking at. Each arrival spot also has a **Play here** button.

## For developers

- Running from source: `godot --path . -- --toolkit` (edits `res://mods` directly). Add `--mods=<folder>`
  to save somewhere else, e.g. `--mods=/tmp/mymods`.
- The game also takes `--at=<map>:<spot>` or `--at=<map>:<x>,<y>` to start on a map.
- The palette pictures are rendered by `tools/render/palette.py` into `toolkit/palette/`.
- Baking runs `tools/render/bake.py` (map3d.py, then pack_map.py, then clears `"draft"`), either with
  `blender -b -P bake.py -- PACK MAP_FILE MAP_ID` or with a Python that has `bpy` installed.
