# Toolkit changes (Grok, 2026-12-19)

Notes for Claude so we can both keep improving this.

## What was changed
1. **Default fill tile** (`map_editor.gd`)
   - Added `default_fill` (starts as `.").
   - New outdoor maps and `add_screens` now use it instead of hard-coding grass.
   - Easy to extend later with a UI dropdown that sets `default_fill`.

2. **Path style variants** (`map_editor.gd`)
   - Added two new ground tiles to `TILE_NAMES` and the Ground palette:
     - `+` cobble path
     - `*` worn path
   - Still single-character tiles. Auto-joining / directional variants can be added on top of this.

3. **Immediate draft overlay on paint** (`map_canvas.gd`)
   - `_set_tile` now appends the tile to `map.patch` when painting on a baked map.
   - This makes newly painted ground show as plain tiles immediately instead of leaving the old baked art visible until the next full bake.

4. **Safer screen growth**
   - Fill is now consistent via `default_fill`.
   - The “only one screen + forest rest” path is unchanged for now.

## Still open / next good targets
- UI control for choosing the default fill tile.
- Proper auto-joining path styles (straight / corner / T / end).
- Stronger remove-screens (left/up + cleaner entity/spawn culling).
- Multi-select + bulk delete.
- Clickable validation errors in the Story tab.

Files touched:
- scripts/toolkit/map_editor.gd
- scripts/toolkit/map_canvas.gd
- docs/TOOLKIT_NOTES.md (this file)
