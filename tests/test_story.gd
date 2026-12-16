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

## Talk, picking choices in order from `picks` (the last one repeats).
func talk_picks(npc: String, picks: Array) -> void:
	Game.start_dialogue(npc)
	var i := 0
	var guard := 0
	while Game.in_dialogue and guard < 200:
		guard += 1
		if Game._choices.is_empty():
			Game.dialogue_advance(-1)
		else:
			Game.dialogue_advance(picks[min(i, picks.size() - 1)])
			i += 1

func enter_warp(tile: Vector2i, destination: String, arrival: String) -> void:
	# Let the newly loaded warp zones register the player outside first.
	await get_tree().physics_frame
	await get_tree().physics_frame
	main.world.player.global_position = Vector2(tile) * 32 + Vector2(16, 16)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ok(Game.map_id == destination and Mods.data.maps[destination].spawns.has(arrival)
		and main.world.player.global_position.is_equal_approx(Game._spawn_point(destination, arrival)),
		"arrive in %s at %s" % [destination, arrival])

func _ready() -> void:
	await get_tree().process_frame
	print("Mods found: ", Mods.available.map(func(m): return m.id))
	Mods.enabled = {"main_story": true, "lost_sock": true}
	Game.instant_cues = true   # cut scenes don't wait for walking, pauses and fades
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
	ok(Game.map_id == "tavern_attic", "Wren wakes in the tavern attic")
	Game.fire("attic_chest")
	talk_through()
	ok(not Game.inventory.has("farm_notice"), "the attic chest is Marla's, not Wren's")
	Game.fire("hay")
	talk_through()
	ok(Game.inventory.has("farm_notice") and Game.inventory.has("cecily_letter") and Game.flags.get("knows_cecily", false), "Wren's things in Wat's barn: the farm notice and Cecily's letter")
	ok(not Game.in_cutscene and not Game.busy(), "the flashback at the stile ends and Wren can move")
	Game.read_letter("cecily_letter")
	ok(Game.in_dialogue, "Cecily's letter can be read")
	talk_through()
	ok(main.world.warps.size() == 1, "the attic has a door to the hall")
	await enter_warp(Vector2i(13, 8), "tavern_hall", "attic")
	await enter_warp(Vector2i(15, 4), "tavern_attic", "door")
	await enter_warp(Vector2i(13, 8), "tavern_hall", "attic")
	await enter_warp(Vector2i(2, 5), "tavern", "stairs")
	await enter_warp(Vector2i(2, 2), "tavern_hall", "stairs")
	await enter_warp(Vector2i(2, 5), "tavern", "stairs")
	await get_tree().physics_frame
	ok(main.world.warps.size() == 2, "the tavern has stairs up and a door out")
	# cut scene directing: walk up to things, find the way round furniture, paths, anchored bubbles
	var wq = Mods.Quill.new()
	var wp: Dictionary = wq.parse("on w\n    walk wren to chamber_pot\n    meanwhile run kit to 12,5\n    walk kit around well 3 4 wait 2 bar\n    walk kit through 5,5 pause 1 door\n    wander kit 3\n    stop kit\n    wait for kit\n    Marla [at door]: Wren!\n    stop music\n", "t.quill")
	var ws: Array = wp.events.w[0].nodes.start
	ok(wq.errors.is_empty(), "Quill: the directing commands parse " + str(wq.errors))
	ok(ws[0].a.do == "walk" and ws[0].a.to == "chamber_pot", "Quill: walk wren to a thing")
	ok(ws[1].a.do == "walk" and ws[1].a.x == 12 and ws[1].a.y == 5 and ws[1].a.wait == false and ws[1].a.speed > 100.0, "Quill: meanwhile run kit to 12,5")
	ok(ws[2].a.do == "route" and ws[2].a.loop and ws[2].a.stops == ["well", {"x": 3, "y": 4}, {"wait": 2.0}, "bar"], "Quill: walk kit around stops, tiles and pauses")
	ok(ws[3].a.do == "route" and not ws[3].a.loop and ws[3].a.stops.size() == 3, "Quill: walk kit through stops")
	ok(ws[4].a.do == "wander" and ws[4].a.tiles == 3.0, "Quill: wander kit 3")
	ok(ws[5].a.do == "halt" and ws[6].a.do == "wait_for", "Quill: stop kit, wait for kit")
	ok(ws[7].get("at") == "door" and ws[7].who == "Marla", "Quill: Marla [at door]: line")
	ok(ws[8].a.do == "music", "Quill: stop music still stops the music")
	main.world.load_map("tavern_attic", "start")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var wl = main.world
	var pot = wl.thing("chamber_pot")
	ok(pot != null, "the chamber pot can be found by name")
	var goal = wl._target("chamber_pot", wl.player)
	var fp: Rect2 = wl._footprint(pot)
	ok(goal != null and not fp.grow(2).has_point(goal.at) and goal.at.distance_to(fp.get_center()) < 34.0, "Wren stands beside the pot, not in it: %s vs %s" % [goal.at if goal else null, fp])
	Game.instant_cues = false
	Game._run_script({"nodes": {"start": [{"t": "do", "a": {"do": "walk", "who": "wren", "to": "chamber_pot", "speed": 240.0}}]}}, "")
	for i in 400:
		await get_tree().physics_frame
		if not Game.busy():
			break
	ok(not Game.busy() and wl.player.global_position.distance_to(goal.at) < 3.0, "walk wren to chamber_pot: he gets there and the scene carries on")
	var to_pot: Vector2 = fp.get_center() - wl.player.global_position
	var want := (2 if to_pot.x < 0 else 3) if abs(to_pot.x) > abs(to_pot.y) else (1 if to_pot.y < 0 else 0)
	ok(wl.player.facing == want, "and he ends up facing it")
	# the way round: from the bed's far side to the hatch must not cut through the bed
	var bed = wl.thing("bed")
	var way: Array = wl.find_path(Vector2(4.5 * 32, 5.6 * 32), Vector2(12.5 * 32, 6.5 * 32))
	ok(way.size() >= 1 and way[-1] == Vector2(12.5 * 32, 6.5 * 32), "find_path ends where it was asked to")
	var prev := Vector2(4.5 * 32, 5.6 * 32)
	var through_pot := false
	for q in way:
		for k in 20:
			if fp.has_point(prev.lerp(q, k / 20.0)):
				through_pot = true
		prev = q
	ok(not through_pot, "the way round doesn't walk through the chamber pot")
	# a bubble hung over a spot: Marla calling up from downstairs
	Game._run_script({"nodes": {"start": [{"t": "line", "who": "Marla", "text": "WREN PICKETT!", "at": "door"}]}}, "")
	ok(wl.hud.bubble.visible and wl.hud.bubble.target == wl._mark and wl._mark.global_position == wl.spot("door"), "Marla [at door]: the bubble hangs over the attic door")
	talk_through()
	Game._run_script({"nodes": {"start": [{"t": "line", "who": "Marla", "text": "Boot?", "at": "chamber_pot"}]}}, "")
	ok(wl.hud.bubble.visible and wl.hud.bubble.target == pot, "a bubble can hang over a thing too")
	talk_through()
	# paths: Wren loops between two spots with a pause, the scene carries on, then stop
	Game._run_script({"nodes": {"start": [{"t": "do", "a": {"do": "route", "who": "wren", "speed": 240.0, "loop": true, "stops": ["door", {"wait": 0.2}, "start"]}}]}}, "")
	ok(not Game._waiting, "walk ... around: the scene doesn't wait for a loop")
	var seen_hatch := false
	for i in 300:
		await get_tree().physics_frame
		if wl.player.global_position.distance_to(wl.spot("door")) < 3.0:
			seen_hatch = true
		if seen_hatch and wl.player.global_position.distance_to(wl.spot("start")) < 3.0:
			break
	ok(seen_hatch and wl.player.global_position.distance_to(wl.spot("start")) < 3.0, "the loop goes to the hatch, pauses, and comes back")
	Game.run_action({"do": "halt", "who": "wren"})
	ok(not wl.player.is_walking() and wl.routes.is_empty(), "stop wren ends the loop")
	# a one-way path holds the scene until the last stop
	Game._run_script({"nodes": {"start": [{"t": "do", "a": {"do": "route", "who": "wren", "speed": 240.0, "loop": false, "stops": [{"x": 9, "y": 6}, {"wait": 0.1}, "door"]}},
		{"t": "do", "a": {"do": "set_flag", "flag": "walked_through"}}]}}, "")
	ok(Game._waiting and not Game.flags.get("walked_through", false), "walk ... through holds the scene")
	for i in 400:
		await get_tree().physics_frame
		if not Game.busy():
			break
	ok(Game.flags.get("walked_through", false) and wl.player.global_position.distance_to(wl.spot("door")) < 3.0, "...until the last stop")
	Game.instant_cues = true
	main.world.load_map("tavern", "stairs")
	await get_tree().physics_frame
	# speech bubbles: Quill tags, the scene command, and who the HUD puts a bubble over
	var sq = Mods.Quill.new()
	var parsed: Dictionary = sq.parse("on bub\n    speech box\n    Marla: Hello.\n    Woman [isolde bubble]: Hi.\n    Wren [box]: Oi.\n    speech default\n", "t.quill")
	var sst: Array = parsed.events.bub[0].nodes.start
	ok(sq.errors.is_empty() and sst[0].a.do == "speech" and sst[0].a.mode == "box", "Quill: speech box")
	ok(sst[1].who == "Marla" and not sst[1].has("speech"), "Quill: a plain line has no speech tag")
	ok(sst[2].who == "Woman" and sst[2].get("as") == "isolde" and sst[2].get("speech") == "bubble", "Quill: Name [id bubble]: line")
	ok(sst[3].who == "Wren" and sst[3].get("speech") == "box" and sst[3].text == "Oi.", "Quill: Name [box]: line")
	var hud = main.world.hud
	ok(Game.speech_style() == "bubble", "the main story speaks in bubbles by default")
	ok(hud.find_speaker("Marla") != null and hud.find_speaker("Marla").e.id == "marla", "Marla's lines find Marla")
	ok(hud.find_speaker("Wren") == main.world.player, "Wren's lines find Wren")
	ok(hud.find_speaker("Somebody") == null, "a stranger who isn't here goes in the box")
	Game._run_script({"nodes": {"start": [{"t": "line", "who": "Marla", "text": "Rats."}]}}, "")
	ok(hud.bubble.visible and not hud.dlg.visible, "Marla's line shows in a bubble, not the box")
	talk_through()
	ok(not hud.bubble.visible, "the bubble goes away when she's done")
	Game._run_script({"nodes": {"start": [{"t": "do", "a": {"do": "speech", "mode": "box"}}, {"t": "line", "who": "Marla", "text": "Rats."}]}}, "")
	ok(hud.dlg.visible and not hud.bubble.visible, "speech box: the same line goes in the bottom box")
	talk_through()
	Game._run_script({"nodes": {"start": [{"t": "line", "who": "", "text": "The tavern smells of turnips."}]}}, "")
	ok(hud.dlg.visible and not hud.bubble.visible, "narration stays in the bottom box")
	talk_through()
	Game._run_script({"nodes": {"start": [{"t": "line", "who": "Marla", "text": "Well?"}, {"t": "choice", "options": [{"text": "Yes", "steps": []}, {"text": "No", "steps": []}]}]}}, "")
	ok(hud.bubble.visible and not hud.dlg.visible, "Wren's replies wait while the question is still being said")
	hud.typing.visible_characters = -1
	await get_tree().process_frame
	await get_tree().process_frame
	ok(hud.bubble.visible and hud.dlg.visible and hud.dlg_text.text == "", "a question in a bubble, Wren's replies in the box")
	talk_through()
	var SB = load("res://scripts/speech_bubble.gd")
	var long_line := "I was walking to Fordwick. The coach is a shilling. I heard the shouting and I hid, and one of them found me, and I hit it with a rock. Then I hid better. And then I hid even better than that, in the holly, until you came."
	var pg: Array = SB.paginate(long_line)
	ok(pg.size() >= 2 and " ".join(pg) == long_line, "a long line splits into bubble pages and loses no words " + str(pg))
	ok(SB.paginate("Short. | Forced page.") == ["Short.", "Forced page."], "a | forces a new bubble page")
	Game._run_script({"nodes": {"start": [{"t": "line", "who": "Marla", "text": long_line}]}}, "")
	ok(hud.bubble.visible and hud.pages.size() >= 2 and hud.page_i == 0, "a long line opens on its first page")
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	hud._dialogue_input(ev)   # finish typing
	hud._dialogue_input(ev)   # next page
	ok(hud.page_i == 1 and Game.in_dialogue, "E turns to the next page without ending the line")
	talk_through()
	var keep = Mods.start.get("speech")
	Mods.start["speech"] = "box"
	ok(Game.speech_style() == "box", "a story pack can choose the bottom box for everything")
	Mods.start["speech"] = keep
	for room in ["post_station", "fennick_cottage", "nell_cottage"]:
		main.world.load_map(room, "door")
		await get_tree().physics_frame
		ok(main.world.warps.size() == 1 and main.world.warps[0].e.to == "village", "%s has a door back out" % room)
	main.world.load_map("post_station", "door")
	await get_tree().physics_frame
	main.world.player.global_position = Vector2(7.5 * 32, 6 * 32)
	main.world.player.facing = 1
	var across = main.world.interact_target(main.world.player.global_position + Vector2(0, -24))
	ok(across != null and across.e.get("id", "") == "odo", "talk to Odo across his counter")
	main.world.load_map("tavern", "door")
	await get_tree().physics_frame
	# The tab: water, then cellar rats
	talk("marla")
	ok(Game.quests.has("tab"), "Marla puts Wren to work")
	main.world.load_map("village", "tavern")
	await get_tree().physics_frame
	ok(main.world.screen == Vector2i(1, 0), "out the door, in front of the tavern")
	Game.fire("trough")
	talk_through()
	ok(int(Game.counters.get("buckets", 0)) == 0, "no water without a bucket")
	for i in 3:
		Game.fire("well")
		talk_through()
		ok(Game.inventory.has("bucket") and main.world.player.carry.visible, "Wren carries the bucket")
		Game.fire("trough")
		talk_through()
	ok(not Game.inventory.has("bucket"), "bucket emptied into the trough")
	ok(int(Game.quests.tab.stage) == 1, "three buckets, then rats")
	await get_tree().physics_frame
	var outside: Array = main.world.entities.get_children().filter(func(c): return c.get("type_id") == "rat")
	ok(outside.is_empty(), "no rats in the street: they're down in the cellar (%d)" % outside.size())
	var to_cellar: Array = main.world.warps.filter(func(w): return w.e.to == "tavern_cellar")
	ok(to_cellar.size() == 1, "the cellar doors beside the tavern lead down")
	main.world.load_map("tavern_cellar", "steps")
	await get_tree().physics_frame
	talk_through()   # Wren's first look round the cellar
	ok(Game.flags.get("cellar_seen", false), "Wren takes in the cellar the first time down")
	var rats: Array = main.world.entities.get_children().filter(func(c): return c.get("type_id") == "rat")
	ok(rats.size() == 3, "three rats in Marla's cellar (%d)" % rats.size())
	ok(main.world.warps.size() == 1 and main.world.warps[0].e.to == "village", "the cellar steps lead back up")
	await combat_checks(rats)
	for r in rats:
		r.hit(999, r.global_position)
		talk_through()
	ok(int(Game.quests.tab.stage) == 2, "rats cleared")
	main.world.load_map("tavern", "door")
	await get_tree().physics_frame
	talk("marla", 1)
	ok(Game.quests.tab.done and Game.flags.get("kind_marla", false), "tab paid, kindness remembered")
	main.world.load_map("village", "tavern")
	await get_tree().physics_frame
	# Brannoc: charcoal and the sleeping apprentice
	talk("brannoc")
	for i in 3:
		Game.fire("charcoal_pile")
		talk_through()
		talk("brannoc")
	ok(int(Game.quests.charcoal.stage) == 1, "three sacks hauled")
	Game.fire("hay")
	talk_through()
	talk("brannoc")
	ok(Game.quests.charcoal.done and Game.flags.get("covered_pip", false), "found Pip and covered for him")
	# The stranger, then the royal rider at the well (a cut scene), once the tab is paid and two jobs done
	talk("rook")
	ok(Game.flags.get("told_rook", false), "Wren tells the stranger which road the post takes")
	main.world.load_map("village", "post")
	await get_tree().physics_frame
	ok(Game.flags.get("courier_seen", false), "entering the square plays the royal rider's cut scene")
	talk_through()
	await get_tree().physics_frame
	ok(Game.flags.get("courier_gone", false) and Game.flags.get("rook_gone", false), "the rider rides east and the stranger follows")
	ok(Game.time_of_day == "afternoon", "the day moves on to afternoon")
	ok(not Game.in_cutscene and not Game.busy(), "the cut scene ends and Wren is free to move")
	ok(not main.world.entities.get_children().any(func(c): return c.get("e") is Dictionary and c.e.get("id") in ["rook", "courier"]), "rider and stranger have left the square")
	Game.fire("rook_spot")
	talk_through()
	ok(Game.inventory.has("rook_note") and Mods.item("rook_note").type == "letter", "the stranger dropped a note")
	Game.read_letter("rook_note")
	ok(Game.in_dialogue, "reading a letter shows it")
	talk_through()
	# Jory's letter for Granny, Brannoc's ribbon for Marla
	talk("jory")
	ok(Game.quests.has("letter") and Game.inventory.has("davey_letter"), "Jory hands over Granny's letter")
	talk_picks("jory", [2, 0])
	ok(Game.flags.get("asked_jory_cecily", false), "Jory has news of Cecily, once Wren has thought of her")
	talk("fennick")
	ok(Game.quests.letter.done and Game.inventory.has("pasty") and Game.flags.get("read_davey_twice", false), "Wren reads Granny her letter, twice")
	talk("brannoc")
	ok(Game.quests.has("ribbon") and Game.inventory.has("ribbon"), "Brannoc sends a ribbon")
	talk("marla")
	ok(Game.quests.ribbon.done and Game.flags.get("ribbon_secret", false), "the ribbon is from an admirer")
	# Granny's shovel and Tam's frog
	talk("fennick")
	talk("tam")
	ok(Game.quests.has("frog"), "Tam's bet")
	for i in 3:
		Game.fire("frog")
		talk_through()
	ok(Game.quests.frog.done and Game.inventory.has("shovel"), "patience catches the frog, Tam hands over the shovel")
	talk("fennick")
	ok(Game.quests.shovel.done, "shovel returned")
	# Old Nell's goat
	talk("nell")
	Game.fire("goat")
	talk_through()
	ok(Game.flags.get("tried_climb", false), "climbing the thatch goes badly")
	Game.s.gold = 5
	Game.fire("stall")
	talk_through()
	Game.fire("goat")
	talk_through()
	ok(Game.quests.goat.done and Game.flags.get("goat_down", false), "cabbage brings the goat down")
	await get_tree().physics_frame
	ok(main.world.entities.get_children().any(func(c): return c.get("e") is Dictionary and c.e.get("id") == "goat_down"), "goat appears on the ground")
	# Farmer Wat's pig
	talk("wat")
	ok(Game.quests.has("pig"), "Wat offers the pig job after enough odd jobs")
	await get_tree().physics_frame
	var pig = null
	for c in main.world.entities.get_children():
		if c.get("e") is Dictionary and c.e.get("id") == "pig":
			pig = c
	ok(pig != null and pig.e.has("flee"), "Gertrude is loose")
	for i in 9:
		Game.fire("pig_%d" % (i + 1))
		talk_through()
	ok(Game.flags.get("pig_in_woods", false) and int(Game.quests.pig.stage) == 1, "the pig bolts into Whisperwood")
	# Whisperwood: the cart
	main.world.load_map("whisperwood", "west")
	await get_tree().physics_frame
	talk("mugwort")
	ok(Game.spells.has("spark"), "Mugwort gives Wren fire")
	Game.fire("pig_woods_3")
	talk_through()
	await get_tree().physics_frame
	var gobs: Array = main.world.entities.get_children().filter(func(c): return c.get("type_id") == "goblin")
	ok(gobs.size() == 3, "goblins at the cart (%d)" % gobs.size())
	for g in gobs:
		g.hit(999, g.global_position)
		talk_through()
	ok(Game.flags.get("met_meg", false) and Game.flags.get("isolde_here", false), "a woman in the holly helps tend the dying courier")
	await get_tree().physics_frame
	ok(main.world.entities.get_children().any(func(c): return c.get("e") is Dictionary and c.e.get("id") == "isolde"), "Meg Hedge is at the cart")
	Game.fire("courier")
	talk_through()
	await get_tree().physics_frame
	ok(not Game.flags.get("isolde_here", false) and Game.inventory.has("fine_handkerchief"), "Meg slips away and leaves a handkerchief")
	ok(Game.inventory.has("sealed_letter") and Game.quests.pig.done and Game.flags.get("chapter1_done", false), "the letter, end of Chapter 1")
	ok(int(Game.counters.get("kindness", 0)) >= 5, "kindness counted (%d)" % int(Game.counters.get("kindness", 0)))
	# After the chapter: Gloomhollow and the boss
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
	ok(Game.inventory.has("torn_note"), "boss drops the torn note")
	ok(Game.journal.has("torn_note") and Game.journal_total() >= Game.journal.size(), "letters go into the journal (%d of %d)" % [Game.journal.size(), Game.journal_total()])
	Game.run_actions([{"do": "journal", "item": "goblin_note"}])
	ok(Game.journal.has("goblin_note") and not Game.inventory.has("goblin_note"), "Quill journal adds a note without carrying it")
	ok(int(Game.s.level) >= 2, "leveled up (level %d)" % Game.s.level)
	var crack = null
	for c in main.world.entities.get_children():
		if c.get("kind") == "crack":
			crack = c
	crack.hit(1, Vector2.ZERO)
	ok(Game.secrets.has("gloomhollow:hidden_room"), "cracked wall is a secret")
	# Save / load round trip
	Game.save_game(3, Vector2(100, 100))
	var lvl := int(Game.s.level)
	Game.new_game()
	ok(Game.load_game(3), "load slot 3")
	ok(int(Game.s.level) == lvl and Game.quests.pig.done and Game.secrets.size() == 1, "state survives save/load")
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
	# castles and town squares: walls and towers block, the gate and paving let you through,
	# the gate and a shop door lead inside, and the fountain is solid over its whole basin
	var Art = load("res://scripts/art.gd")
	ok(Art.SOLID.has("C") and Art.SOLID.has("O") and Art.SOLID.has("m") and not Art.SOLID.has("G") and not Art.SOLID.has(":"), "castle walls and towers are solid, gates and paving are not")
	main.world.load_map("castle_town", "start")
	await get_tree().physics_frame
	ok(main.world.warps.any(func(w): return w.e.to == "castle_hall") and main.world.warps.any(func(w): return w.e.to == "bakery"), "the castle gate and the bakery lead inside")
	main.world.load_map("castle_hall", "door")
	await get_tree().physics_frame
	ok(main.world.warps.size() == 1 and main.world.warps[0].e.to == "castle_town", "the castle hall has a way back out")
	# held move keys: Wren walks straight on across a screen edge, but stops after a door until they're let go
	main.world.hud.close_menu()
	main.world.load_map("village", "tavern")
	await get_tree().physics_frame
	var vt: Array = main.world.tiles
	var edge_x: int = main.world.screen.x * 20   # the screen edge to the west
	var edge_row := -1
	for y in range(main.world.screen.y * 10 + 1, main.world.screen.y * 10 + 9):
		var open := true
		for x in range(edge_x - 4, edge_x + 4):
			if Art.SOLID.has(vt[y][x]):
				open = false
		if open:
			edge_row = y
			break
	ok(edge_row >= 0, "an open road across a village screen edge")
	var edge_wren = main.world.player
	await get_tree().physics_frame
	edge_wren.wait_release = false
	edge_wren.global_position = Vector2((edge_x + 1.5) * 32, edge_row * 32 + 16)
	await get_tree().physics_frame
	var screen0: Vector2i = main.world.screen
	Input.action_press("move_left")
	var slid := false
	for i in 40:
		await get_tree().physics_frame
		slid = slid or main.world.sliding
	ok(slid and main.world.screen == screen0 + Vector2i(-1, 0), "walking left slides to the next screen")
	ok(not edge_wren.wait_release, "a screen slide doesn't wait for the keys to be let go")
	var x_after: float = edge_wren.global_position.x
	for i in 20:
		await get_tree().physics_frame
	ok(edge_wren.global_position.x < x_after - 10.0, "holding left keeps Wren walking after the slide (%.0f -> %.0f)" % [x_after, edge_wren.global_position.x])
	main.world.load_map("tavern", "door")
	await get_tree().physics_frame
	var door_pos: Vector2 = edge_wren.global_position
	for i in 20:
		await get_tree().physics_frame
	ok(edge_wren.global_position.is_equal_approx(door_pos), "after a door, holding the key doesn't walk Wren on")
	Input.action_release("move_left")
	await get_tree().physics_frame
	Input.action_press("move_up")
	for i in 20:
		await get_tree().physics_frame
	ok(edge_wren.global_position.distance_to(door_pos) > 5.0, "let go and press again, and Wren walks")
	Input.action_release("move_up")
	print("\n%s: %d failure(s)" % ["PASS" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


## Enemies wind up before they strike (so the player can step away), and swings spend stamina.
func combat_checks(rats: Array) -> void:
	var p = main.world.player
	var r = rats[0]
	for other in rats.slice(1):
		other.set_physics_process(false)
	r.global_position = p.global_position + Vector2(14, 0)
	var hp0 := int(Game.s.hp)
	for i in 6:
		await get_tree().physics_frame
	ok(r.state == "windup" and int(Game.s.hp) == hp0, "rat winds up before it bites")
	for i in 40:
		await get_tree().physics_frame
	ok(int(Game.s.hp) < hp0, "standing still gets you bitten")
	# step away during a wind-up and the bite misses
	Game.s.hp = Game.s.max_hp
	p.hurt_t = 0.0
	r.touch_cd = 0.0
	r.state = "move"
	r.global_position = p.global_position + Vector2(14, 0)
	for i in 6:
		await get_tree().physics_frame
	p.global_position += Vector2(-60, 0)
	for i in 40:
		await get_tree().physics_frame
	ok(int(Game.s.hp) == int(Game.s.max_hp), "stepping back dodges the bite")
	var sta0 := float(Game.s.sta)
	p.attack()
	p.attack_t = 0.0
	p.attack()
	ok(float(Game.s.sta) < sta0 - 15.0, "swings spend stamina (%.0f -> %.0f)" % [sta0, float(Game.s.sta)])
	for i in 200:
		await get_tree().physics_frame
	ok(float(Game.s.sta) >= float(Game.s.max_sta) - 0.5, "stamina refills after a breather")
	for other in rats.slice(1):
		other.set_physics_process(true)
	Game.s.hp = Game.s.max_hp
