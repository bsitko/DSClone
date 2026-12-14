# Bramblemoor

An original, old-school top-down action RPG in a grounded medieval kingdom with a little magic, built in Godot 4. You play Wren Pickett, a broke, hungover odd-jobs man in the village of Mossbury, whose hunt for a runaway pig is about to end at a dead royal courier and a letter that decides who wears the crown.

Everything a story needs (quests, conversations, cutscenes, secrets) is written in **Quill**, a simple story language, and loaded from story packs. The main campaign is itself a story pack, so anyone can write new adventures the same way. See [docs/QUILL.md](docs/QUILL.md).

![Mossbury](docs/screenshots/03_cottages.png)

## Play it

1. Install [Godot 4.3 or newer](https://godotengine.org/download) (free, about 100 MB, no installer needed).
2. Open Godot, choose **Import**, and pick `project.godot` in this folder.
3. Press **F5** (or the play button).

## Controls (keyboard first, gamepad works too)

| Key | Action |
| --- | --- |
| Arrows / WASD | Move |
| Space or J | Swing your weapon (breaks cracked walls) |
| K or F | Cast your spell (Spark burns brambles) |
| E or Enter | Talk, read, open, dig |
| I or Tab | Stats, items and spells. Spend stat points here |
| Q | Quest journal |
| Esc | Pause: save, load, quit |
| F5 / F9 | Quick save / quick load |

## What's in this first playable

- Chapter 1 of *Return to Sender*: a slow week of odd jobs in Mossbury (a tavern tab, charcoal for the smith, a frog bet, a goat on a roof), then Farmer Wat's runaway pig leads into Whisperwood and the wrecked royal cart. Gloomhollow Cave and its goblin boss open up afterwards.
- Screen-by-screen world: walk off the edge and the camera slides to the next screen. Every screen can run its own script.
- Real-time combat, hand-spent stats (Strength, Defense, Magic), leveling, items, 3 weapons, 2 spells, a shop.
- 4 secrets: a buried frying pan, a bramble-hidden chest, a cracked rock glade, and a hidden goblin hoard.
- Save and load in 3 slots. Saves are readable JSON.
- An example mod, *The Lost Sock*, that adds a knight and a quest to the main story without editing it.

## Art

Maps, characters and interiors are pre-rendered in Blender (grounded medieval realism, a 45-degree camera, sun from the upper left), then graded and sharpened. The render scripts live in `tools/render/` (see its README). Story packs refer to art by file name, so a mod can bring its own pictures.

## Toolkit

The Bramblemoor Toolkit is a map editor and story editor that ships next to the game. Edits save to a `mods` folder beside the game, with no rebuild. See [docs/TOOLKIT.md](docs/TOOLKIT.md).

## Project layout

| Path | What |
| --- | --- |
| `scripts/` | The engine: story loader (`mods.gd`), Quill parser (`quill.gd`), game state and story commands (`game.gd`), world, player, enemies, HUD |
| `mods/main_story/` | Return to Sender: `story/*.quill`, `data.json` (items, spells, enemies, shops), `maps/` |
| `mods/lost_sock/` | Example mod |
| `tools/render/` | Blender scripts that render maps, characters and interiors |
| `tools/make_maps.py` | Generates the Chapter 1 map layouts |
| `tests/` | `godot --headless --path . res://tests/test.tscn` plays through Chapter 1 by script and checks it |

When exporting the game, add `*.json, *.quill` to the export preset's **Filters to export non-resource files** so story packs are included.
