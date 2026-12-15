extends Node
## Game state plus the story engine's command language (conditions and actions).
## Everything a story pack can do goes through run_actions() and check().

signal stats_changed
signal message(text)
signal dialogue_show(speaker, text, choices)
signal dialogue_closed
signal shop_requested(shop_id)
signal save_requested(prompt)
signal warp_requested(map_id, spawn)
signal quest_updated(quest_id)
signal level_up(level)
signal time_changed
signal cue(a)                    # a cut scene step for the world and HUD: walk, face, wait, fade, cutscene

const SAVE_DIR := "user://saves"

var s: Dictionary = {}            # player stats
var inventory: Dictionary = {}    # item id -> count
var spells: Array = []
var weapon: String = ""
var spell: String = ""
var flags: Dictionary = {}
var counters: Dictionary = {}
var quests: Dictionary = {}       # quest id -> {stage:int, done:bool}
var secrets: Array = []           # "map:id"
var broken: Array = []            # "map:id" of opened chests, broken walls etc.
var journal: Array = []           # letters and notes Wren has found (item ids), kept even after he gives them away
var map_id: String = ""
var spawn_pos: Vector2 = Vector2.ZERO
var active_mods: Array = []
var time_of_day := ""          # the story's time of day, e.g. "afternoon" or "dusk" (see Mods.start.times)

var in_dialogue := false
var in_cutscene := false          # a script ran `cutscene`: letterbox on, Wren not under your control
var speech_scene := ""            # `speech bubbles` / `speech box` in the running script ("" = the story's default)
var line_speech := ""             # the line on show: "box" or "bubble" if the line asked for one ("Name [box]: ...")
var line_as := ""                 # the line on show: the id of the person to put its bubble over, if it named one
var line_aside := false            # the line on show is said to oneself ("Wren [aside]: ..."): italics
var line_at := ""                 # the line on show: a spot or thing to hang its bubble over ("Marla [at hatch]: ...")
var talker = null                 # the person Wren pressed E on, while their conversation runs
var _waiting := false             # a script is paused on a cut scene step (someone walking, a wait, a fade)

## Cut scene steps that take time: the script waits for the world to call cue_done().
const WAIT_CUES := ["walk", "wait", "fade", "wait_for", "route"]
const CUES := ["walk", "face", "wait", "fade", "cutscene", "route", "wander", "halt", "wait_for"]
var cue_serial := 0               # counts the steps a script has waited on, so a late finish can't end the wrong one
var instant_cues := false         # tests: cut scene steps don't wait
var pending_shop := ""
var pending_warp: Array = []
var pending_save := ""

func _ready() -> void:
	_setup_input()

func _setup_input() -> void:
	var map := {
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"attack": [KEY_SPACE, KEY_J], "cast": [KEY_K, KEY_F], "interact": [KEY_E, KEY_ENTER],
		"inventory": [KEY_I, KEY_TAB], "quests": [KEY_Q], "menu": [KEY_ESCAPE],
		"quicksave": [KEY_F5], "quickload": [KEY_F9],
	}
	var pad := {"attack": JOY_BUTTON_X, "cast": JOY_BUTTON_Y, "interact": JOY_BUTTON_A,
		"inventory": JOY_BUTTON_BACK, "menu": JOY_BUTTON_START, "quests": JOY_BUTTON_RIGHT_SHOULDER,
		"move_up": JOY_BUTTON_DPAD_UP, "move_down": JOY_BUTTON_DPAD_DOWN,
		"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
		if pad.has(action):
			var jb := InputEventJoypadButton.new()
			jb.button_index = pad[action]
			InputMap.action_add_event(action, jb)
	for pair in [["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0],
			["move_up", JOY_AXIS_LEFT_Y, -1.0], ["move_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var jm := InputEventJoypadMotion.new()
		jm.axis = pair[1]
		jm.axis_value = pair[2]
		InputMap.action_add_event(pair[0], jm)

# ---------------------------------------------------------------- new game / stats

func new_game() -> void:
	Mods.build()
	active_mods = Mods.active_ids()
	var st: Dictionary = Mods.start
	s = {"level": 1, "xp": 0, "points": 0, "str": 3, "def": 1, "mag": 1, "gold": int(st.get("gold", 0)),
		"hp": 20, "max_hp": 20, "mp": 5, "max_mp": 5, "sta": 30, "max_sta": 30}
	inventory = {}
	spells = []
	weapon = ""
	spell = ""
	flags = {}
	counters = {}
	quests = {}
	secrets = []
	broken = []
	journal = []
	time_of_day = str(st.get("time", ""))
	map_id = st.get("map", "")
	spawn_pos = _spawn_point(map_id, st.get("spawn", "start"))
	run_actions(st.get("do", []))
	recalc()
	s.hp = s.max_hp
	s.mp = s.max_mp
	s.sta = s.max_sta

func _spawn_point(mid: String, spawn: String) -> Vector2:
	var m: Dictionary = Mods.data.maps.get(mid, {})
	var p = m.get("spawns", {}).get(spawn, [2, 2])
	return Vector2((float(p[0]) + 0.5) * 32.0, (float(p[1]) + 0.5) * 32.0)

func recalc() -> void:
	s.max_hp = 20 + (int(s.level) - 1) * 6 + int(s.def) * 2
	s.max_mp = 3 + int(s.mag) * 2
	s.max_sta = 30 + (int(s.level) - 1) * 4   # stamina: every swing spends it; it grows slowly with level
	s.sta = min(float(s.get("sta", s.max_sta)), float(s.max_sta))
	s.hp = min(s.hp, s.max_hp)
	s.mp = min(s.mp, s.max_mp)
	stats_changed.emit()

func xp_to_next() -> int:
	return 20 + (int(s.level) - 1) * 25

func add_xp(amount: int) -> void:
	s.xp = int(s.xp) + amount
	while int(s.xp) >= xp_to_next():
		s.xp = int(s.xp) - xp_to_next()
		s.level = int(s.level) + 1
		s.points = int(s.points) + 3
		recalc()
		s.hp = s.max_hp
		s.mp = s.max_mp
		s.sta = s.max_sta
		level_up.emit(s.level)
		message.emit("Level %d! You have stat points to spend (press I)." % s.level)
		Audio.play("level_up", 0.0, 0.0)
	stats_changed.emit()

func spend_point(stat: String) -> void:
	if int(s.points) <= 0 or not ["str", "def", "mag"].has(stat):
		return
	s.points = int(s.points) - 1
	s[stat] = int(s[stat]) + 1
	recalc()

func attack_damage() -> int:
	var base := int(Mods.item(weapon).get("damage", 1))
	return base + int(s["str"]) + randi_range(0, 2)

func spell_power(sp: Dictionary) -> int:
	return int(sp.get("power", 1)) + int(s.mag) * 2 + randi_range(0, 2)

func hurt(amount: int) -> int:
	var dmg: int = max(1, amount - int(s.def))
	s.hp = max(0, int(s.hp) - dmg)
	stats_changed.emit()
	return dmg

func use_item(id: String) -> void:
	var it := Mods.item(id)
	if it.is_empty() or not inventory.has(id):
		return
	match it.get("type", ""):
		"weapon":
			weapon = id
			message.emit("Equipped %s." % it.name)
		"letter":
			read_letter(id)
			return
		"consumable":
			s.hp = min(int(s.max_hp), int(s.hp) + int(it.get("heal", 0)))
			s.mp = min(int(s.max_mp), int(s.mp) + int(it.get("mana", 0)))
			take_item(id, 1)
			message.emit("Used %s." % it.name)
		_:
			run_actions(it.get("on_use", [{"do": "message", "text": it.get("desc", "Nothing happens.")}]))
	stats_changed.emit()

## A letter or note: its "text" (one string per page) is shown like narration, headed by its name.
## Letters and notes go into the journal (Q) the first time Wren finds them, and stay there.
## Quill: `journal <letter id>` adds one he only reads where it hangs (a notice, a gravestone).
func add_to_journal(id: String) -> void:
	if journal.has(id):
		return
	journal.append(id)
	message.emit("In your journal: %s (Q)" % Mods.item(id).get("name", id))

## All letter-type items the active story packs define (for the journal's "found 3 of 9").
func journal_total() -> int:
	var n := 0
	for id in Mods.data.get("items", {}):
		if Mods.item(id).get("type", "") == "letter":
			n += 1
	return n

func read_letter(id: String) -> void:
	var it := Mods.item(id)
	var pages = it.get("text", [it.get("desc", "")])
	if typeof(pages) == TYPE_STRING:
		pages = [pages]
	var steps: Array = []
	for t in pages:
		steps.append({"t": "line", "who": "", "text": str(t)})
	Audio.play("page")
	_run_script({"nodes": {"start": steps}}, "")

func give_item(id: String, count: int = 1) -> void:
	inventory[id] = int(inventory.get(id, 0)) + count
	var it := Mods.item(id)
	if it.get("type", "") == "letter":
		add_to_journal(id)
	if it.get("type", "") == "weapon" and weapon == "":
		weapon = id
	stats_changed.emit()

func take_item(id: String, count: int = 1) -> void:
	inventory[id] = int(inventory.get(id, 0)) - count
	if int(inventory[id]) <= 0:
		inventory.erase(id)
		if weapon == id:
			weapon = ""
	stats_changed.emit()

func learn_spell(id: String) -> void:
	if not spells.has(id):
		spells.append(id)
	if spell == "":
		spell = id
	stats_changed.emit()

func mark_secret(key: String) -> void:
	if not secrets.has(key):
		secrets.append(key)
		message.emit("You found a secret!")
		stats_changed.emit()

# ---------------------------------------------------------------- conditions

func check(cond) -> bool:
	if cond == null:
		return true
	if typeof(cond) == TYPE_ARRAY:
		for c in cond:
			if not check(c):
				return false
		return true
	if typeof(cond) != TYPE_DICTIONARY:
		return true
	var c: Dictionary = cond
	if c.has("not"):
		return not check(c["not"])
	if c.has("any"):
		for sub in c.any:
			if check(sub):
				return true
		return false
	if c.has("flag") and not flags.get(c.flag, false):
		return false
	if c.has("not_flag") and flags.get(c.not_flag, false):
		return false
	if c.has("has_item") and int(inventory.get(c.has_item, 0)) < int(c.get("count", 1)):
		return false
	if c.has("not_item") and inventory.has(c.not_item):
		return false
	if c.has("knows_spell") and not spells.has(c.knows_spell):
		return false
	if c.has("quest"):
		var q: Dictionary = quests.get(c.quest, {})
		if c.has("stage") and (q.is_empty() or q.done or int(q.stage) != int(c.stage)):
			return false
		if c.get("state", "") == "not_started" and not q.is_empty():
			return false
		if c.get("state", "") == "active" and (q.is_empty() or q.done):
			return false
		if c.get("state", "") == "done" and (q.is_empty() or not q.done):
			return false
	if c.has("gold_gte") and int(s.gold) < int(c.gold_gte):
		return false
	if c.has("level_gte") and int(s.level) < int(c.level_gte):
		return false
	if c.has("counter") and int(counters.get(c.counter, 0)) < int(c.get("gte", 1)):
		return false
	if c.has("time") and time_of_day != str(c.time):
		return false
	return true

# ---------------------------------------------------------------- actions

func run_actions(list) -> void:
	if typeof(list) == TYPE_DICTIONARY:
		list = [list]
	if typeof(list) != TYPE_ARRAY:
		return
	for a in list:
		if typeof(a) == TYPE_DICTIONARY:
			run_action(a)

func run_action(a: Dictionary) -> void:
	if a.has("if") and a.get("do", "") != "if" and not check(a["if"]):
		return
	match a.get("do", ""):
		"give_item":
			give_item(a.item, int(a.get("count", 1)))
			if not a.get("silent", false):
				message.emit("Got %s%s." % [Mods.item(a.item).get("name", a.item), (" x%d" % int(a.count)) if int(a.get("count", 1)) > 1 else ""])
		"take_item":
			take_item(a.item, int(a.get("count", 1)))
		"journal":
			add_to_journal(str(a.item))
		"speech":
			speech_scene = "" if str(a.get("mode", "default")) == "default" else str(a.mode)
		"give_gold":
			s.gold = int(s.gold) + int(a.amount)
			message.emit("Got %d gold." % int(a.amount))
			Audio.play("coins")
		"take_gold":
			s.gold = max(0, int(s.gold) - int(a.amount))
		"give_xp":
			add_xp(int(a.amount))
		"give_points":
			s.points = int(s.points) + int(a.get("amount", 1))
		"learn_spell":
			learn_spell(a.spell)
			if not a.get("silent", false):
				message.emit("Learned the spell %s!" % Mods.spell(a.spell).get("name", a.spell))
		"set_flag":
			flags[a.flag] = a.get("value", true)
		"add_counter":
			counters[a.counter] = int(counters.get(a.counter, 0)) + int(a.get("amount", 1))
		"start_quest":
			if not quests.has(a.quest):
				quests[a.quest] = {"stage": 0, "done": false}
				message.emit("New quest: %s" % Mods.data.quests.get(a.quest, {}).get("name", a.quest))
				quest_updated.emit(a.quest)
		"set_quest_stage":
			if not quests.has(a.quest):
				quests[a.quest] = {"stage": 0, "done": false}
			quests[a.quest].stage = int(a.stage)
			message.emit("Quest updated: %s" % Mods.data.quests.get(a.quest, {}).get("name", a.quest))
			quest_updated.emit(a.quest)
		"complete_quest":
			if not quests.has(a.quest):
				quests[a.quest] = {"stage": 0, "done": false}
			if not quests[a.quest].done:
				quests[a.quest].done = true
				var q: Dictionary = Mods.data.quests.get(a.quest, {})
				message.emit("Quest complete: %s" % q.get("name", a.quest))
				Audio.play("quest", 0.0, 0.0)
				run_actions(q.get("rewards", []))
				quest_updated.emit(a.quest)
		"heal":
			s.hp = s.max_hp if a.get("full", true) else min(int(s.max_hp), int(s.hp) + int(a.get("amount", 0)))
			s.mp = s.max_mp
		"message":
			message.emit(a.text)
		"open_shop":
			pending_shop = a.shop
			if not in_dialogue:
				_flush_pending()
		"sound":
			Audio.play(a.get("sound", ""))
		"music":
			Audio.music(a.get("music", ""))
		"ambience":
			Audio.ambient(a.get("sound", ""))
		"time":
			if time_of_day != str(a.get("time", "")):
				time_of_day = str(a.get("time", ""))
				time_changed.emit()
		"save":
			pending_save = a.get("prompt", "Save your progress")
			if not in_dialogue:
				_flush_pending()
		"warp":
			pending_warp = [a.map, a.get("spawn", "start")]
			if not in_dialogue:
				_flush_pending()
		"dialogue":
			start_dialogue(a.id)
		"if":
			if check(a.get("if")):
				run_actions(a.get("then", []))
			else:
				run_actions(a.get("else", []))
		"event":
			fire(str(a.get("event", "")))   # runs after the current script (cut scenes chain this way)
		"walk", "face", "wait", "fade", "cutscene", "route", "wander", "halt", "wait_for":
			cue.emit(a)   # outside a script there's nothing to wait for
		"":
			pass
		_:
			push_warning("Unknown action: %s" % a.get("do"))
	stats_changed.emit()

## The story pack's save rule: "anywhere" (menu and quicksave any time), "spots" (only at
## save spots and through the Quill `save` command) or "both" (free saving and save spots).
func save_rule() -> String:
	var r := str(Mods.start.get("saving", "anywhere"))
	return r if r in ["anywhere", "spots", "both"] else "anywhere"

func can_save_anywhere() -> bool:
	return save_rule() != "spots"

func _flush_pending() -> void:
	if pending_save != "":
		var sp := pending_save
		pending_save = ""
		save_requested.emit(sp)
	if pending_shop != "":
		var sid := pending_shop
		pending_shop = ""
		shop_requested.emit(sid)
	if not pending_warp.is_empty():
		var w := pending_warp
		pending_warp = []
		warp_requested.emit(w[0], w[1])

# ---------------------------------------------------------------- scripts (Quill runtime)
# A running script is a stack of [steps, index] frames. It pauses on spoken lines and choices.

var _script: Dictionary = {}
var _stack: Array = []
var _choices: Array = []
var _queue: Array = []

## Fire a story event such as "enter:mill_road", "kill:goblin_knight", "use:shovel".
func fire(key: String) -> void:
	for handler in Mods.data.get("events", {}).get(key, []):
		_run_script(handler, "")

func start_dialogue(id: String, speaker_name: String = "") -> void:
	var d = Mods.data.dialogue.get(id)
	if d == null:
		message.emit("(missing dialogue '%s')" % id)
		return
	_run_script(d, speaker_name if speaker_name != "" else d.get("speaker", ""))

func _run_script(d: Dictionary, speaker: String) -> void:
	if not _stack.is_empty() or in_dialogue:
		_queue.append([d, speaker])
		return
	_script = {"nodes": d.nodes, "speaker": speaker}
	_stack = [[d.nodes.get("start", []), 0]]
	_continue()

func _goto(label: String) -> void:
	if label == "end" or not _script.nodes.has(label):
		if label != "end":
			push_warning("Script jumps to missing label '%s'" % label)
		_stack = []
	else:
		_stack = [[_script.nodes[label], 0]]

func _continue() -> void:
	while not _stack.is_empty():
		var frame: Array = _stack[-1]
		if frame[1] >= frame[0].size():
			_stack.pop_back()
			continue
		var step: Dictionary = frame[0][frame[1]]
		frame[1] += 1
		match step.t:
			"do":
				var a: Dictionary = step.a
				# a walk that doesn't hold the scene: `meanwhile walk ...`, and paths round and round
				var holds: bool = a.get("wait", true) and not (a.get("do") == "route" and a.get("loop", true))
				if a.get("do") in WAIT_CUES and holds and not instant_cues:
					_waiting = true
					cue_serial += 1
					in_dialogue = true   # keeps Wren, enemies and strollers still while it plays
					cue.emit(a)
					return
				if a.get("do") == "cutscene":
					in_cutscene = true
					in_dialogue = true
					cue.emit(a)
					continue
				if a.get("do") in CUES:
					cue.emit(a)
					continue
				if a.get("do") == "dialogue":
					var d = Mods.data.dialogue.get(a.id)
					if d != null:
						_script = {"nodes": d.nodes, "speaker": d.get("speaker", _script.speaker)}
						_stack = [[d.nodes.get("start", []), 0]]
					continue
				run_action(a)
			"goto":
				_goto(step.to)
			"if":
				_stack.append([step.then if check(step.cond) else step["else"], 0])
			"line":
				var who: String = step.who if step.who != "" else ""
				line_speech = str(step.get("speech", ""))
				line_as = str(step.get("as", ""))
				line_at = str(step.get("at", ""))
				line_aside = bool(step.get("aside", false))
				_choices = []
				if frame[1] < frame[0].size() and frame[0][frame[1]].t == "choice":
					_choices = _visible(frame[0][frame[1]].options)
					frame[1] += 1
				in_dialogue = true
				dialogue_show.emit(who, step.text, _choices.map(func(c): return c.text))
				return
			"choice":
				_choices = _visible(step.options)
				if _choices.is_empty():
					continue
				line_speech = ""
				line_as = ""
				line_at = ""
				line_aside = false
				in_dialogue = true
				dialogue_show.emit("", "", _choices.map(func(c): return c.text))
				return
	_finish()

## The world or HUD finished a cut scene step (someone arrived, the wait or fade is over).
func cue_done() -> void:
	if not _waiting:
		return
	_waiting = false
	_continue()

## A finisher for the step the script is waiting on right now: it does nothing if that step is long
## over (a pause from an earlier scene that ran without waiting, say).
func cue_finisher() -> Callable:
	var s := cue_serial
	var waited := _waiting
	return func():
		if waited and s == cue_serial:
			cue_done()

## How the line on show should appear: "bubble" over the speaker or "box" at the bottom. The line's own
## [box]/[bubble] wins, then a `speech` command earlier in the script, then the story pack's setting
## (data.json start → speech, set in the toolkit's Story tab). Narration and letters always use the box.
func speech_style() -> String:
	if line_speech != "":
		return line_speech
	if speech_scene != "":
		return speech_scene
	return "box" if str(Mods.start.get("speech", "bubbles")) == "box" else "bubble"

func busy() -> bool:
	return in_dialogue or in_cutscene or _waiting

func _visible(options: Array) -> Array:
	return options.filter(func(o): return check(o.get("if")))

## Called by the UI. choice = -1 to continue after a plain line.
func dialogue_advance(choice: int = -1) -> void:
	if not in_dialogue or _waiting:
		return
	if not _choices.is_empty():
		if choice < 0 or choice >= _choices.size():
			return
		var opt: Dictionary = _choices[choice]
		_choices = []
		_stack.append([opt.steps, 0])
	_continue()

func _finish() -> void:
	var was := in_dialogue
	in_dialogue = false
	_waiting = false
	_stack = []
	_choices = []
	speech_scene = ""
	line_as = ""
	line_at = ""
	talker = null
	if was:
		dialogue_closed.emit()
	if in_cutscene:
		in_cutscene = false
		cue.emit({"do": "cutscene_end"})
	_flush_pending()
	if not _queue.is_empty():
		var nxt: Array = _queue.pop_front()
		_run_script(nxt[0], nxt[1])

func end_dialogue() -> void:
	_stack = []
	_finish()

# ---------------------------------------------------------------- save / load

func save_game(slot: int, player_pos: Vector2) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var d := {"version": 1, "mods": active_mods, "stats": s, "inventory": inventory, "spells": spells,
		"weapon": weapon, "spell": spell, "flags": flags, "counters": counters, "quests": quests,
		"secrets": secrets, "broken": broken, "journal": journal, "map": map_id, "time_of_day": time_of_day, "pos": [player_pos.x, player_pos.y],
		"time": Time.get_datetime_string_from_system()}
	var f := FileAccess.open("%s/slot%d.json" % [SAVE_DIR, slot], FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	return true

func has_save(slot: int) -> bool:
	return FileAccess.file_exists("%s/slot%d.json" % [SAVE_DIR, slot])

func load_game(slot: int) -> bool:
	var path := "%s/slot%d.json" % [SAVE_DIR, slot]
	if not FileAccess.file_exists(path):
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	Mods.build(d.get("mods", []))
	active_mods = d.get("mods", [])
	s = d.stats
	for k in s:
		s[k] = int(s[k])
	s.sta = int(s.get("max_sta", 30))   # older saves have no stamina; it always starts full
	inventory = {}
	for k in d.inventory:
		inventory[k] = int(d.inventory[k])
	spells = d.spells
	weapon = d.weapon
	spell = d.spell
	flags = d.flags
	counters = {}
	for k in d.counters:
		counters[k] = int(d.counters[k])
	quests = {}
	for k in d.quests:
		quests[k] = {"stage": int(d.quests[k].stage), "done": bool(d.quests[k].done)}
	secrets = d.secrets
	broken = d.broken
	journal = d.get("journal", [])
	for id in inventory:   # older saves: anything carried counts as found
		if Mods.item(id).get("type", "") == "letter" and not journal.has(id):
			journal.append(id)
	time_of_day = str(d.get("time_of_day", Mods.start.get("time", "")))
	map_id = d.map
	spawn_pos = Vector2(d.pos[0], d.pos[1])
	stats_changed.emit()
	return true

func secret_count(mid: String) -> Array:
	var total := 0
	var found := 0
	for e in Mods.data.maps.get(mid, {}).get("entities", []):
		if e.get("secret", false):
			total += 1
			if secrets.has(mid + ":" + str(e.get("id", ""))):
				found += 1
	return [found, total]
