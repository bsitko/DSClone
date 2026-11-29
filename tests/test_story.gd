extends Node
## Headless smoke test: loads the story packs, plays through Chapter 1 by script, saves and loads.
## Run: godot --headless --path . res://tests/test.tscn

var fails := 0
var main

func ok(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		fails += 1
		print("  FAIL ", what)

## Click through any open dialogue, always picking choice `pick`.
func talk_through(pick := 0) -> void:
	var guard := 0
	while Game.in_dialogue and guard < 200:
		guard += 1
		Game.dialogue_advance(pick if not Game._choices.is_empty() else -1)

func talk(npc: String, pick := 0) -> void:
	Game.start_dialogue(npc)
	talk_through(pick)

func _ready() -> void:
	await get_tree().process_frame
	print("Mods found: ", Mods.available.map(func(m): return m.id))
	Mods.enabled = {"main_story": true, "lost_sock": true}
	Game.new_game()
	ok(Mods.errors.is_empty(), "story packs load without errors " + str(Mods.errors))
	ok(Mods.data.dialogue.has("odo") and Mods.data.dialogue.has("pell"), "dialogue from both packs")
	ok(Mods.data.maps.village.entities.any(func(e): return e.get("id") == "pell"), "mod patched the village map")
	# real world, to make sure scenes build
	main = load("res://scripts/main.gd").new()
	add_child(main)
	await get_tree().process_frame
	main.new_game()
	await get_tree().process_frame
	await get_tree().physics_frame
	ok(main.world != null and main.world.player != null, "world and player spawn")
	ok(Game.in_dialogue, "opening narration plays")
	talk_through()
	ok(main.world.screen == Vector2i(0, 1), "player starts on the cottages screen")
	# Morning rounds
	talk("odo")
	ok(Game.quests.has("rounds") and Game.inventory.has("letter_smith"), "Odo gives the letters")
	talk("brannoc")
	talk("fennick")
	ok(Game.quests.rounds.done, "Morning Rounds completes after both letters")
	ok(Game.inventory.has("shovel"), "Granny gives the shovel")
	ok(int(Game.s.gold) == 20, "gold from rewards (5 start + 5 + 10) = %d" % Game.s.gold)
	# Parcel quest
	talk("odo", 1)
	ok(Game.quests.has("parcel") and Game.inventory.has("letter_hermit"), "parcel quest starts via the 'Why me?' branch")
	talk("mugwort")
	ok(Game.spells.has("spark") and int(Game.quests.parcel.stage) == 1, "Mugwort teaches Spark and advances the quest")
	# Travel to the cave and beat the boss
	main.world.load_map("gloomhollow", "west")
	await get_tree().physics_frame
	ok(Game.map_id == "gloomhollow" and main.world.map.get("dark", false), "warp into the dark cave")
	var knight = null
	for c in main.world.entities.get_children():
		if c.get("type_id") == "goblin_knight":
			knight = c
	ok(knight != null, "boss is in the cave")
	Game.fire("boss_intro")
	talk_through()
	knight.hit(999, knight.global_position)
	talk_through()
	ok(Game.inventory.has("parcel") and int(Game.quests.parcel.stage) == 2, "boss drops the parcel")
	ok(int(Game.s.level) >= 2, "leveled up (level %d)" % Game.s.level)
	# Secrets: break the cracked wall into the hidden room
	var crack = null
	for c in main.world.entities.get_children():
		if c.get("kind") == "crack":
			crack = c
	crack.hit(1, Vector2.ZERO)
	ok(Game.secrets.has("gloomhollow:hidden_room"), "cracked wall is a secret")
	# Return
	talk("odo", 1)
	ok(Game.quests.parcel.done and Game.flags.get("peeked", false), "parcel returned, peek choice remembered")
	# Save / load round trip
	Game.save_game(3, Vector2(100, 100))
	var lvl := int(Game.s.level)
	Game.new_game()
	ok(Game.load_game(3), "load slot 3")
	ok(int(Game.s.level) == lvl and Game.quests.parcel.done and Game.secrets.size() == 1, "state survives save/load")
	# Mod quest
	Game.new_game()
	talk("pell")
	Game.run_action({"do": "give_item", "item": "sock"})
	talk("pell")
	ok(Game.quests.has("sock") and Game.quests.sock.done, "example mod quest completes")
	# Quill errors are reported with line numbers
	var q = load("res://scripts/quill.gd").new()
	q.parse("dialogue x\nBob: hi\nfrobnicate the goblin\n", "bad.quill")
	ok(q.errors.size() == 1 and "line 3" in q.errors[0], "Quill reports bad lines: " + str(q.errors))
	# Save rule is the story pack's choice
	ok(Game.save_rule() == "spots" and not Game.can_save_anywhere(), "main story saves at spots only")
	var asked := []
	var cb := func(p): asked.append(p)
	Game.save_requested.connect(cb)
	Game.run_action({"do": "save", "prompt": "Post a letter?"})
	Game.save_requested.disconnect(cb)
	ok(asked == ["Post a letter?"], "save action asks to save")
	var q2 = load("res://scripts/quill.gd").new()
	var sd: Dictionary = q2.parse("dialogue bed\nsave Sleep until morning?\n", "bed.quill")
	ok(q2.errors.is_empty() and str(sd).contains("Sleep until morning?"), "Quill save command")
	# Sounds and music come from the story pack
	ok(Mods.audio("sounds", "swing") != null and Mods.audio("music", "village_theme") != null, "story pack sounds and music load")
	var q3 = load("res://scripts/quill.gd").new()
	var sd3: Dictionary = q3.parse("dialogue bell\nplay sound quest\nplay music village_theme\nstop music\n", "bell.quill")
	ok(q3.errors.is_empty() and str(sd3).contains("village_theme"), "Quill play/stop commands")
	print("\n%s: %d failure(s)" % ["PASS" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
