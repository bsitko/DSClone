extends RefCounted
## Quill: Bramblemoor's story language. Turns .quill text into dialogue, quest and event data.
## See docs/QUILL.md for the full guide. Short example:
##
##   dialogue postmaster "Odo"
##   == start
##   if quest parcel done -> thanks
##   Odo: Wren! The Queen's parcel is missing.
##   * Where did it go?
##       Odo: Goblins. They adore parcels.
##   * I'll get it back.
##       start quest parcel
##   == thanks
##   Odo: Splendid. Have a stamp.

var errors: Array = []
var out: Dictionary = {"dialogue": {}, "quests": {}, "events": {}}
var _file := ""

## "Name: text", or "Name [tag]: text" where the tag says how this one line is shown: [box] or
## [bubble], and/or the id of the person to put the bubble over (e.g. "Woman [isolde]: Hello.").
const SPEECH := "^([A-Za-z][A-Za-z0-9 '.\\-]{0,30}?)\\s*(?:\\[([A-Za-z0-9_ ]*)\\])?:\\s+(.+)$"
var _speech := RegEx.new()

func _init() -> void:
	_speech.compile(SPEECH)

func parse(text: String, file: String = "") -> Dictionary:
	_file = file
	var lines: Array = []
	var n := 0
	for raw in text.split("\n"):
		n += 1
		var line: String = raw.replace("\t", "    ").strip_edges(false, true)
		var body := line.strip_edges()
		if body == "" or body.begins_with("#") or body.begins_with("//"):
			continue
		lines.append({"n": n, "indent": line.length() - line.strip_edges(true, false).length(), "text": body})
	# split into top-level blocks
	var i := 0
	while i < lines.size():
		var head: Dictionary = lines[i]
		var words := _words(head.text)
		var j := i + 1
		while j < lines.size() and not _is_block_start(lines[j]):
			j += 1
		var body: Array = lines.slice(i + 1, j)
		match words[0] if words.size() > 0 else "":
			"dialogue":
				_parse_dialogue(words, body, head.n)
			"quest":
				_parse_quest(words, body, head.n)
			"on":
				_parse_event(words, body, head.n)
			_:
				_err(head.n, "expected 'dialogue', 'quest' or 'on' but found '%s'" % head.text)
		i = j
	return out

func _is_block_start(l: Dictionary) -> bool:
	if l.indent != 0:
		return false
	var w := _words(l.text)
	if w.size() > 2 and w[0] == "quest" and w[2] == "stage":
		return false  # a command: quest X stage N
	return w.size() > 1 and ["dialogue", "quest", "on"].has(w[0]) and not l.text.contains(":")

func _err(line: int, msg: String) -> void:
	errors.append("%s line %d: %s" % [_file.get_file(), line, msg])

## Split on spaces but keep "quoted text" together (quotes removed).
func _words(s: String) -> Array:
	var res: Array = []
	var cur := ""
	var quoted := false
	for ch in s:
		if ch == "\"":
			quoted = not quoted
			if not quoted:
				res.append(cur)
				cur = ""
			continue
		if ch == " " and not quoted:
			if cur != "":
				res.append(cur)
			cur = ""
		else:
			cur += ch
	if cur != "":
		res.append(cur)
	return res

# ------------------------------------------------------------------ blocks

func _parse_dialogue(words: Array, body: Array, n: int) -> void:
	if words.size() < 2:
		_err(n, "dialogue needs a name, like: dialogue postmaster \"Odo\"")
		return
	var nodes := {}
	var label := "start"
	var chunk: Array = []
	for l in body:
		if l.text.begins_with("=="):
			nodes[label] = _parse_steps(chunk)
			label = l.text.substr(2).strip_edges()
			chunk = []
		else:
			chunk.append(l)
	nodes[label] = _parse_steps(chunk)
	out.dialogue[words[1]] = {"speaker": words[2] if words.size() > 2 else "", "nodes": nodes}

func _parse_event(words: Array, body: Array, n: int) -> void:
	if words.size() < 2:
		_err(n, "'on' needs an event, like: on kill goblin_knight")
		return
	var key: String = words[1]
	if words.size() > 2:
		key += ":" + words[2]
	if not out.events.has(key):
		out.events[key] = []
	out.events[key].append({"speaker": "", "nodes": {"start": _parse_steps(body)}})

func _parse_quest(words: Array, body: Array, n: int) -> void:
	if words.size() < 2:
		_err(n, "quest needs an id, like: quest parcel \"The Queen's Parcel\"")
		return
	var q := {"name": words[2] if words.size() > 2 else words[1], "stages": [], "rewards": [], "desc": ""}
	for l in body:
		var w := _words(l.text)
		match w[0]:
			"stage":
				if w.size() < 3:
					_err(l.n, "stage needs a number and text")
					continue
				var idx := int(w[1])
				while q.stages.size() <= idx:
					q.stages.append("")
				q.stages[idx] = w[2]
			"reward":
				var a = _command(w.slice(1), l.n)
				if a != null:
					q.rewards.append(a)
			"desc", "description":
				q.desc = w[1] if w.size() > 1 else ""
			_:
				_err(l.n, "inside a quest use 'stage', 'reward' or 'desc'")
	out.quests[words[1]] = q

# ------------------------------------------------------------------ statements

func _parse_steps(lines: Array) -> Array:
	var steps: Array = []
	var i := 0
	while i < lines.size():
		i = _parse_one(lines, i, steps)
	return steps

## Children of lines[i]: following lines indented deeper than it.
func _children(lines: Array, i: int) -> Array:
	var base: int = lines[i].indent
	var j := i + 1
	while j < lines.size() and lines[j].indent > base:
		j += 1
	return lines.slice(i + 1, j)

func _parse_one(lines: Array, i: int, steps: Array) -> int:
	var l: Dictionary = lines[i]
	var t: String = l.text
	# choices: a run of '*' lines at the same indent
	if t.begins_with("*"):
		var options: Array = []
		var base: int = l.indent
		while i < lines.size() and lines[i].indent == base and lines[i].text.begins_with("*"):
			var kids := _children(lines, i)
			var label: String = lines[i].text.substr(1).strip_edges()
			var cond = null
			if label.begins_with("["):
				var close := label.find("]")
				if close > 0:
					cond = _cond(label.substr(1, close - 1), lines[i].n)
					label = label.substr(close + 1).strip_edges()
			var opt_steps := _parse_steps(kids)
			if label.contains("->"):
				var parts := label.split("->")
				label = parts[0].strip_edges()
				opt_steps.append({"t": "goto", "to": parts[1].strip_edges()})
			options.append({"text": label, "if": cond, "steps": opt_steps})
			i += 1 + kids.size()
		steps.append({"t": "choice", "options": options})
		return i
	var kids := _children(lines, i)
	var next := i + 1 + kids.size()
	if t.begins_with("->"):
		steps.append({"t": "goto", "to": t.substr(2).strip_edges()})
		return next
	if t == "end":
		steps.append({"t": "goto", "to": "end"})
		return next
	if t.begins_with(">"):
		steps.append({"t": "line", "who": "", "text": t.substr(1).strip_edges()})
		return next
	if t.begins_with("if "):
		var cond_text := t.substr(3)
		var then_steps: Array = []
		if cond_text.contains("->"):
			var parts := cond_text.split("->")
			cond_text = parts[0]
			then_steps.append({"t": "goto", "to": parts[1].strip_edges()})
		then_steps.append_array(_parse_steps(kids))
		var step := {"t": "if", "cond": _cond(cond_text.strip_edges(), l.n), "then": then_steps, "else": []}
		# else / else if
		if next < lines.size() and lines[next].indent == l.indent and (lines[next].text == "else" or lines[next].text.begins_with("else if ")):
			var el: Dictionary = lines[next]
			if el.text == "else":
				var ek := _children(lines, next)
				step["else"] = _parse_steps(ek)
				next = next + 1 + ek.size()
			else:
				var sub: Array = lines.duplicate()
				sub[next] = {"n": el.n, "indent": el.indent, "text": el.text.substr(5)}
				var holder: Array = []
				next = _parse_one(sub, next, holder)
				step["else"] = holder
		steps.append(step)
		return next
	var m := _speech.search(t)
	if m and not t.begins_with("notify"):
		var step := {"t": "line", "who": m.get_string(1).strip_edges(), "text": m.get_string(3)}
		var tags := m.get_string(2).split(" ", false)
		var k := 0
		while k < tags.size():
			var tag := tags[k]
			if tag in ["box", "bubble", "bubbles"]:
				step["speech"] = "box" if tag == "box" else "bubble"
			elif tag in ["aside", "thinks", "self"]:
				step["aside"] = true   # Wren [aside]: talking to himself, shown in italics
			elif tag == "at" and k + 1 < tags.size():
				step["at"] = tags[k + 1]   # Marla [at hatch]: the bubble hangs over the hatch (she's downstairs)
				k += 1
			else:
				step["as"] = tag
			k += 1
		steps.append(step)
		if not kids.is_empty():
			_err(l.n, "lines under a spoken line should not be indented")
		return next
	var a = _command(_words(t), l.n)
	if a != null:
		steps.append({"t": "do", "a": a})
	return next

# ------------------------------------------------------------------ commands

func _command(w: Array, n: int):
	if w.is_empty():
		return null
	var cmd: String = w[0]
	var arg := func(k: int, d = ""): return w[k] if w.size() > k else d
	match cmd:
		"give", "take":
			match arg.call(1):
				"item":
					return {"do": cmd + "_item", "item": arg.call(2), "count": int(arg.call(3, "1"))}
				"gold":
					return {"do": cmd + "_gold", "amount": int(arg.call(2, "0"))}
				"xp":
					return {"do": "give_xp", "amount": int(arg.call(2, "0"))}
				"points":
					return {"do": "give_points", "amount": int(arg.call(2, "1"))}
		"journal":
			return {"do": "journal", "item": arg.call(1)}
		"learn":
			return {"do": "learn_spell", "spell": arg.call(2) if arg.call(1) == "spell" else arg.call(1)}
		"speech":
			var mode: String = arg.call(1, "default")
			if not mode in ["bubbles", "bubble", "box", "default"]:
				_err(n, "speech must be followed by bubbles, box or default")
				return null
			return {"do": "speech", "mode": "bubble" if mode.begins_with("bubble") else mode}
		"set":
			return {"do": "set_flag", "flag": arg.call(1)}
		"clear":
			return {"do": "set_flag", "flag": arg.call(1), "value": false}
		"add":
			return {"do": "add_counter", "counter": arg.call(1), "amount": int(arg.call(2, "1"))}
		"start":
			if arg.call(1) == "quest":
				return {"do": "start_quest", "quest": arg.call(2)}
		"complete", "finish":
			if arg.call(1) == "quest":
				return {"do": "complete_quest", "quest": arg.call(2)}
		"quest":
			if arg.call(2) == "stage":
				return {"do": "set_quest_stage", "quest": arg.call(1), "stage": int(arg.call(3, "0"))}
		"heal":
			return {"do": "heal"}
		"notify":
			return {"do": "message", "text": " ".join(w.slice(1))}
		"shop":
			return {"do": "open_shop", "shop": arg.call(1)}
		"warp":
			return {"do": "warp", "map": arg.call(1), "spawn": arg.call(2, "start")}
		"talk":
			return {"do": "dialogue", "id": arg.call(1)}
		"play":
			if arg.call(1) == "scene":
				return {"do": "event", "event": arg.call(2)}
			match arg.call(1):
				"sound":
					return {"do": "sound", "sound": arg.call(2)}
				"music":
					return {"do": "music", "music": arg.call(2)}
				"ambience":
					return {"do": "ambience", "sound": arg.call(2)}
		"stop":
			if arg.call(1) == "music":
				return {"do": "music", "music": ""}
			if w.size() == 2:
				return {"do": "halt", "who": arg.call(1)}   # stop kit: he stops walking his path or wandering
		"time":
			return {"do": "time", "time": arg.call(1)}
		"cutscene":
			return {"do": "cutscene"}
		"meanwhile":
			# meanwhile walk kit to well: start him walking and carry straight on with the scene
			if w.size() > 1 and w[1] in ["walk", "run"]:
				var a = _command(w.slice(1), n)
				if a != null:
					a["wait"] = false
				return a
			_err(n, "write it like: meanwhile walk kit to well   (the scene carries on while he walks)")
			return null
		"walk", "run":
			# walk <who> to <spot, person or thing>  |  walk <who> to <x> <y>
			# walk <who> through <stops...>  (one way)  |  walk <who> around <stops...>  (round and round)
			var rest: Array = w.slice(1)
			var speed := 110.0 if cmd == "run" else 50.0
			if rest.size() >= 3 and rest[1] == "to":
				var a := {"do": "walk", "who": rest[0], "speed": speed}
				var xy = _xy(rest.slice(2))
				if xy != null and rest.size() <= 4:
					a["x"] = xy[0]
					a["y"] = xy[1]
				else:
					a["to"] = rest[2]
				return a
			if rest.size() >= 3 and rest[1] in ["around", "through"]:
				var stops = _stops(rest.slice(2), n)
				if stops == null:
					return null
				return {"do": "route", "who": rest[0], "speed": speed, "stops": stops, "loop": rest[1] == "around"}
			_err(n, "write it like: %s marla to door   or   %s marla to 12 5   or   %s marla around door 4,6 wait 2 bar" % [cmd, cmd, cmd])
			return null
		"wander":
			if w.size() >= 2:
				var a := {"do": "wander", "who": w[1], "tiles": float(w[2]) if w.size() > 2 and w[2].is_valid_float() else 2.0}
				if w.has("run") or w.has("fast"):
					a["speed"] = 70.0
				return a
			_err(n, "write it like: wander kit 3   (strolls up to 3 tiles from where he is)")
			return null
		"face", "turn":
			if w.size() >= 3:
				return {"do": "face", "who": arg.call(1), "dir": arg.call(w.size() - 1)}
			_err(n, "write it like: face marla left   (up, down, left, right, or another person's id)")
			return null
		"wait", "pause":
			if arg.call(1) == "for" and w.size() > 2:
				return {"do": "wait_for", "who": arg.call(2)}   # wait for kit: until he gets where he's going
			return {"do": "wait", "seconds": float(arg.call(1, "1"))}
		"fade":
			if arg.call(1) in ["out", "in"]:
				return {"do": "fade", "out": arg.call(1) == "out", "seconds": float(arg.call(2, "1"))}
			_err(n, "write it like: fade out   or   fade in")
			return null
		"save":
			if w.size() > 1:
				return {"do": "save", "prompt": " ".join(w.slice(1))}
			return {"do": "save"}
	_err(n, "I don't understand '%s'" % " ".join(w))
	return null

## "12 5" or "12,5" at the front of the words: a tile on the map, as [x, y]. Otherwise null.
func _xy(w: Array) -> Variant:
	if w.size() >= 2 and str(w[0]).is_valid_int() and str(w[1]).is_valid_int():
		return [int(w[0]), int(w[1])]
	if w.size() >= 1 and str(w[0]).count(",") == 1:
		var p := str(w[0]).split(",")
		if p[0].strip_edges().is_valid_int() and p[1].strip_edges().is_valid_int():
			return [int(p[0]), int(p[1])]
	return null

## The stops of a path: spot, person or thing names, tiles ("12,5" or "12 5"), and pauses ("wait 2").
func _stops(w: Array, n: int) -> Variant:
	var out: Array = []
	var i := 0
	while i < w.size():
		var t := str(w[i])
		if t in ["wait", "pause"]:
			if i + 1 < w.size() and str(w[i + 1]).is_valid_float():
				out.append({"wait": float(w[i + 1])})
				i += 2
				continue
			_err(n, "a pause on a path needs seconds, like: wait 2")
			return null
		if t.is_valid_int() and i + 1 < w.size() and str(w[i + 1]).is_valid_int():
			out.append({"x": int(t), "y": int(w[i + 1])})
			i += 2
			continue
		var xy = _xy([t])
		if xy != null:
			out.append({"x": xy[0], "y": xy[1]})
		elif t in ["then", "and", ","]:
			pass
		else:
			out.append(t)
		i += 1
	if out.filter(func(s): return not (s is Dictionary and s.has("wait"))).is_empty():
		_err(n, "a path needs at least one place to walk to")
		return null
	return out

# ------------------------------------------------------------------ conditions

func _cond(text: String, n: int):
	var ors := text.split(" or ")
	if ors.size() > 1:
		var any: Array = []
		for o in ors:
			any.append(_cond(o, n))
		return {"any": any}
	var ands := text.split(" and ")
	if ands.size() > 1:
		var all: Array = []
		for a in ands:
			all.append(_cond(a, n))
		return all
	var w := _words(text.strip_edges())
	if w.is_empty():
		return null
	if w[0] == "not":
		return {"not": _cond(" ".join(w.slice(1)), n)}
	match w[0]:
		"has":
			return {"has_item": w[1], "count": int(w[2]) if w.size() > 2 else 1}
		"flag":
			return {"flag": w[1]}
		"knows":
			return {"knows_spell": w[1]}
		"quest":
			if w.size() >= 4 and w[2] == "stage":
				return {"quest": w[1], "stage": int(w[3])}
			var state := " ".join(w.slice(2))
			if state == "not started":
				state = "not_started"
			if ["active", "done", "not_started"].has(state):
				return {"quest": w[1], "state": state}
			_err(n, "quest condition should end in active, done, not started or stage N")
			return null
		"gold":
			return {"gold_gte": int(w[2])}
		"level":
			return {"level_gte": int(w[2])}
		"time":
			return {"time": w[1] if w.size() > 1 else ""}
	if w.size() == 3 and w[1] == ">=":
		return {"counter": w[0], "gte": int(w[2])}
	if w.size() == 1:
		return {"flag": w[0]}
	_err(n, "I don't understand the condition '%s'" % text)
	return null
