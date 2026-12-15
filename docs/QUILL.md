# Quill: writing stories for Bramblemoor

Quill is Bramblemoor's story language. You write it in plain text files ending in `.quill`, put them in a story pack, and the game reads them when it starts. No programming needed: it reads like a play script with a few commands.

The whole first chapter of *Return to Sender* is written in Quill: see `mods/main_story/story/chapter1.quill`.

## The three kinds of block

A file is made of blocks. Each block starts at the left edge.

| Block | What it is | Example |
| --- | --- | --- |
| `dialogue <id> "<Name>"` | A conversation, attached to a character on a map with `"talk": "<id>"` | `dialogue odo "Postmaster Odo"` |
| `quest <id> "<Title>"` | A quest with journal stages and rewards | `quest rats "Turnip Trouble"` |
| `on <event>` | Script that runs when something happens in the world | `on kill knight` |

Lines starting with `#` are comments.

## Dialogue

```
dialogue marla "Marla"
== start
if quest rats done -> done
Marla: Welcome to the Tipsy Turnip! We're closed. Rats.
* I'll deal with them.
    start quest rats
    Marla: Four ought to send a message.
* Rats? No thanks.
    Marla: Suit yourself.

== done
Marla: Turnip juice? On the house.
```

- `== name` starts a section. Every dialogue begins at `== start`.
- `Name: text` is a spoken line. `> text` is narration with no speaker.
- `* text` lines right after each other are choices. Indent the lines that happen when that choice is picked. After the choice, the story carries on below.
- `* [has rusty_sword] Show him your sword` only offers that choice when the condition is true.
- `-> name` jumps to a section. `end` stops the conversation.
- `if <condition> -> name` jumps only when the condition is true.
- `if <condition>` with indented lines below, optionally followed by `else` or `else if <condition>`.

## Commands

| Command | Does |
| --- | --- |
| `give item <id> [count]` / `take item <id> [count]` | Add or remove items |
| `give gold <n>` / `take gold <n>` | Money |
| `give xp <n>` | Experience (levels up automatically) |
| `give points <n>` | Stat points to spend |
| `journal <letter id>` | Put a letter or note in Wren's journal (Q) without carrying it, e.g. a notice nailed to a door or words on a gravestone. Letters he's given go in on their own. The journal shows "found 3 of 9", counting every item with `"type": "letter"` |
| `learn spell <id>` | Teach a spell |
| `set <flag>` / `clear <flag>` | Remember a yes/no fact, like `set peeked` |
| `add <counter> [n]` | Count something, like `add letters` |
| `start quest <id>` | Start a quest (shows in the journal) |
| `quest <id> stage <n>` | Move a quest to a new journal entry |
| `complete quest <id>` | Finish a quest and hand out its rewards |
| `heal` | Fully restore HP and MP |
| `notify <text>` | Pop up a short message |
| `shop <id>` | Open a shop after the conversation |
| `warp <map> [spawn]` | Move the player to another map |
| `talk <dialogue id>` | Switch to another conversation |
| `play sound <name>` / `play music <name>` / `play ambience <name>` | Cue a sound effect, switch the music (it crossfades) or the background loop |
| `stop music` | Fade the music out |
| `save [prompt]` | Offer to save the game after the conversation (works under every save rule) |
| `play scene <name>` | Play the `on <name>` script next (a cut scene), once this one finishes |
| `time <name>` | Change the time of day: the light eases to that time's colors (see *Time of day*) |

## Conditions

Use these after `if`, and inside `[ ]` on a choice. Combine with `and`, `or`, and `not`.

| Condition | True when |
| --- | --- |
| `has <item> [count]` | The player carries it |
| `flag <name>` (or just `<name>`) | The flag was `set` |
| `knows <spell>` | The player learned it |
| `quest <id> active` / `done` / `not started` | Quest state |
| `quest <id> stage <n>` | Quest is on that stage |
| `gold >= <n>`, `level >= <n>` | Money or level |
| `<counter> >= <n>` | A counter, e.g. `letters >= 2`. Kills are counted automatically as `kill.<enemy>`, e.g. `kill.rat >= 4` |
| `time <name>` | It is that time of day, e.g. `time dusk` |

## Quests

```
quest parcel "Return to Sender"
    stage 0 "Ask Old Mugwort in Whisperwood about the goblins."
    stage 1 "Get the parcel back from Gloomhollow Cave."
    reward give xp 40
    reward give gold 30
```

## Events

| Event | When it fires |
| --- | --- |
| `on start` | A new game begins |
| `on enter <screen>` | The player walks onto a screen. Screens are named in the map's `screens` list, otherwise `<map>_<x>_<y>` |
| `on enter_map <map>` | A map is loaded |
| `on kill <enemy type or id>` | An enemy dies |
| `on <name>` | A map trigger or object with `"event": "<name>"` fires it |

Events can contain dialogue lines and choices too, which is how cutscenes work.

## Cut scenes

A cut scene is an ordinary `on` script with a few extra commands. People move, the camera holds,
lines of dialogue play in between, and Wren is not under the player's control until it ends.

```
on enter post_office
    if quest tab done and not flag courier_seen
        play scene courier_rides_in

on courier_rides_in
    set courier_seen
    cutscene
    > Hoofbeats on the north road. Fast ones.
    set courier_here
    walk courier to well_side
    face courier wren
    wait 1
    Courier: Water. Gods. Is this water?
    walk courier to north_road
    clear courier_here
    fade out
    > An hour later...
    fade in
```

| Command | Does |
| --- | --- |
| `cutscene` | Black bars slide in and Wren stops taking orders, until the script ends. The dialogue box moves to the top if Wren is low on the screen |
| `walk <who> to <place>` | Someone walks to an arrival spot of this map (the ⚑ markers in the toolkit), up to a person (`walk wren to marla`), or up to a thing: a prop, chest or sign by its id, its `"event"` or its art (`walk wren to chamber_pot`). They stand on the nearest free side and turn to face it. The script waits until they get there |
| `walk <who> to <x> <y>` | Walk to a tile instead (`walk kit to 12 5` or `walk kit to 12,5`) |
| `run <who> to ...` | The same, faster. Every `walk` can be a `run` |
| `meanwhile walk <who> to ...` | Start them walking and carry straight on with the scene, so several people can move at once and talk while they go |
| `walk <who> through <stops>` | A path walked once: spots, people, things, tiles (`12,5`) and pauses (`wait 2`), in order. `walk kit through well wait 1 12,5 gate` |
| `walk <who> around <stops>` | The same path, round and round. It never holds the scene up: they keep at it while people talk, until `stop <who>` or Wren leaves the map |
| `wander <who> [tiles]` | Stroll about at random, up to that many tiles (default 2) from where they are, pausing now and then |
| `stop <who>` | Stand still: ends a path or wandering |
| `wait for <who>` | Hold the scene until they get where they're going (the end of a `meanwhile` walk or a `through` path, or the next stop of an `around`) |
| `face <who> <way>` | Turn to `up`, `down`, `left`, `right`, or toward another person: `face kit wren` |
| `wait <seconds>` | A pause, e.g. `wait 1.5` |
| `fade out [seconds]` / `fade in [seconds]` | Fade to black and back. Narration still shows over the black, which is good for "Later that day...". A scene that ends in the dark fades back in by itself |

`<who>` is a person's id on the current map (the "Id" box when you select them in the toolkit), or `wren`.
People find their own way round furniture and walls. A scene like a film:

```
on marla_tidies
    cutscene
    walk marla around trestle_table wait 1 hearth wait 1 bar_counter
    meanwhile walk wren to trestle_table
    Marla: Mind the tables, I've only just wiped them.
    Wren: You wipe tables?
    stop marla
    walk marla to wren
    Marla: Out.
```

To bring someone on or off during a scene, give them an `"if"` on the map (`"if": "flag courier_here"`) and
`set` or `clear` the flag: during a cut scene they appear and vanish without the usual puff. When the
scene ends, Wren stops whatever it had him doing; other people keep walking their `around` paths.

The toolkit's Story tab has buttons for all of this, including **▶ Play this cut scene**.

## Speech bubbles

Spoken lines (`Name: text`) float in a parchment bubble over whoever is talking, with a tail pointing at
them, and follow them if they walk. Narration (`> text`), letters and notes, and Wren's reply choices
always use the box at the bottom. If the speaker isn't on the screen, their line goes in the box too.

The game finds the speaker by name: Wren's lines go over Wren, and other names match the people on the
screen by their name or id, so `Meg:` finds "Meg Hedge" and `Granny:` finds "Granny Fennick".

| You write | Does |
| --- | --- |
| `"speech": "bubbles"` or `"box"` in data.json's `start` | The story's default (the toolkit's Story tab sets it) |
| `speech box` / `speech bubbles` | From here to the end of this scene or conversation |
| `speech default` | Back to the story's default |
| `Marla [box]: text` / `Marla [bubble]: text` | Just this one line |
| `Marla [at hatch]: text` | Hang the bubble over an arrival spot or a thing instead, with its tail pointing at it: a voice from downstairs, behind a door or off screen |
| `Wren [aside]: text` | Said to oneself: the line is set in italics. Combine: `Wren [aside box]:` |
| `Woman [isolde]: text` | Put the bubble over the person with that id, when the name on the line isn't theirs (a stranger, a disguise, a nickname). Combine: `Woman [isolde box]:` |

A bubble holds about three lines (roughly 120 characters). A longer line goes over several bubble pages:
a small arrow in the corner says there's more, and Space or E turns the page. It splits at the end of a
sentence where it can. To choose the split yourself, put a `|` there: `Meg: I was walking to Fordwick. | The coach is a shilling.`
The toolkit's problems list shows (in blue, it isn't a problem) every line that will take more than one page.

## Time of day

The story pack's `start` section can name times of day, each a color the light is multiplied by, outdoors
and indoors. `"lamps": true` lights the lanterns and hearths, and `"ease"` is how many seconds the change takes:

```json
"times": {
  "afternoon": {"outdoor": "fff0d8", "indoor": "fff4e6"},
  "evening": {"outdoor": "ffd8a4", "indoor": "ffe6c4", "lamps": true},
  "dusk": {"outdoor": "a48ea0", "indoor": "d8b89c", "lamps": true, "ease": 6.0}
}
```

`time evening` in a script switches to one; `time morning` (or any name not in the list) is plain daylight.
`"time"` in `start` sets the time a new game begins at. The time is saved with the game.

## Letters and notes

An item with `"type": "letter"` and `"text"` (a list of pages) is something Wren can read. Letters are listed
separately in the inventory, and pressing E on one shows its pages like narration:

```json
"rook_note": {"name": "A Scrap in a Neat Hand", "type": "letter", "desc": "Left where the stranger stood.",
  "text": ["Good paper, torn from something bigger.", "\"Rider... before... noon... blue...\""]}
```

## Story packs (mods)

A story pack is a folder with a `mod.json` and any `.quill` and `.json` files, in `mods/` (built in) or in the game's user folder under `mods/` (installed by players). Turn packs on and off from **Story Packs** on the title screen, which also lists any errors with file and line number.

```json
{
  "id": "lost_sock",
  "name": "The Lost Sock",
  "author": "You",
  "version": "1.0",
  "requires": ["main_story"],
  "load_order": 50
}
```

### Sound and music

Packs list their audio by name in JSON, as `.ogg` or `.mp3` files inside the pack folder:

```json
{
  "sounds": {"swing": "audio/swing.ogg", "rooster": {"file": "audio/rooster.mp3", "volume": -4}},
  "music": {"village_theme": "audio/village_theme.ogg"}
}
```

A map picks its tune and background loop with `"music"` and `"ambience"`. The game plays these names on its own: `swing`, `hit`, `hurt`, `enemy_die`, `death`, `chest`, `dig`, `break`, `burn`, `coins`, `level_up`, `quest`, `heal`, and `cast_<fx>` for spells (or a spell's own `"sound"`). Enemies can set `"hurt_sound"` and `"death_sound"`. A later pack that uses the same name replaces the sound, so a mod can re-voice the whole game. The main story's sounds are synthesized placeholders from `tools/sound/placeholders.py`.

### Saving

Each story pack decides how saving works with `"saving"` in its `start` section:

| Rule | Means |
| --- | --- |
| `"anywhere"` (default) | Save from the pause menu or with F5 at any time |
| `"spots"` | Save only at save spots or when a script runs `save` |
| `"both"` | Free saving, and save spots too |

Any `decor`, `sign` or `chest` becomes a save spot with `"save": true` (and an optional `"save_prompt"`). For a character, put `save` in their dialogue instead. `"save_prompt"` and `"save_hint"` in `start` set the wording for the save menu and for F5 when it isn't allowed. Return to Sender uses `"spots"`: Wren saves by sitting a spell on a bench, or by sleeping in a bed.

JSON files hold the things that are lists of numbers rather than story: `items`, `spells`, `enemies`, `shops`, `maps`, plus `map_patches` to add characters or chests to another pack's maps.

How an enemy fights is set in its `enemies` entry. It walks up, winds up (leans back and reddens), strikes, then recovers, which is the player's opening. `"windup"` and `"recover"` are seconds (defaults 0.45 and 0.6), `"reach"` is how close it strikes from in pixels (21, or 26 for a boss), `"lunge"` is how hard it lunges, and `"stagger": false` stops hits from cancelling its wind-up (good for bosses). `"attack_sound"` names its strike sound. Every swing of Wren's spends stamina; a weapon can set its own `"stamina"` cost (default 11). With too little stamina he still swings, but weakly and slowly. `mods/lost_sock` is a complete small example that adds a knight, a sock and a quest to the main story without touching it.

## Maps

Maps are grids of screens, each 20 tiles wide and 10 tall. Tiles are letters:

| Letter | Tile | Letter | Tile |
| --- | --- | --- | --- |
| `.` | grass | `=` | dirt path |
| `~` | water (blocks) | `b` | bridge |
| `T` | tree (blocks) | `p` | flower bed |
| `r` `h` `w` `d` | roof, wall, window, door (block) | `f` | fence (blocks) |
| `#` | stone wall (blocks) | `_` | cave floor |
| `R` | boulder (blocks) | `F` | wooden floor |

Things on the map go in `entities`: `npc`, `enemy`, `chest`, `sign`, `decor`, `crack` (break it with a weapon), `bush` (burn it with Spark), `dig` (dig with the shovel), `trigger` and `warp`. Add `"secret": true` to count it in the secrets tally. Give an `npc` `"wander": 2` to let them stroll up to 2 tiles from where they stand.

A few more things entities can do:

| Field | Does |
| --- | --- |
| `"if": "quest tab stage 1"` | Only there while the condition is true. It is checked again as the story moves, so rats can pour out of a cellar or a goat can come down off a roof without leaving the map. On a `warp`, the way is shut until it's true, and `"blocked"` is the message shown. |
| `"event": "well"` | Pressing E on it runs `on well` in your story (for an `npc`, when it has no `talk`) |
| `"art": "none"` | An invisible spot you can press E on, like the edge of a pond. `"w"` makes it wider |
| `"flee": [[16, 12], [12, 10]]` | A runaway animal: whenever you get close it bolts to the next spot, and `"flee_event": "pig"` runs `on pig_1`, `on pig_2`... as it reaches each one |
| `"z": 2` | Draw it above the houses (a goat on a roof) |
| `"glint": false` | No hint sparkle over it (the game shows a small, quiet glint over the nearest thing you can use) |
| `"glint_y": 40` | How high the glint sits, in pixels, if the guess is off |

**Doors and interiors.** A `warp` placed on a door tile (`d`) turns that door into a way in: the tile becomes walkable and stepping into it loads the other map. An interior is a normal map, one screen (20 x 10 tiles), with `"interior": {"wall_h": 2.6, "walls": "plaster" or "plank", "windows": [4, 11]}` for the renderer. Interior tiles: `X` wall, `.` floor, `o` furniture footprint (solid), `s` stairs (walkable), `d` a doorway in the wall. Furniture is decor (`hearth`, `bar_counter`, `shelves`, `trestle_table`, `stool`, `stairs`, `bed`, `chamber_pot`, `bottles`, `trapdoor`, `hatch`, `clothes_chest`, `trough`), with `"w"` and `"h"` for wide pieces. See `mods/main_story/maps/tavern.json`.

**Carried items.** An item with `"carry": "art/carry_bucket.png"` shows on Wren while he has it (in his hand, or `"carry_at": "shoulder"`), and `"carry_speed": 0.8` slows him down while he carries it.
| `"look": {"sheet": "art/pig.png"}` | A pre-rendered character sheet, for an `npc` or in an enemy's definition |
| `"on_death": [...]` | Actions when this enemy dies, e.g. `{"do": "add_counter", "counter": "cellar_rats"}` | `tools/make_maps.py` builds the three Chapter 1 maps and is a handy starting point.
