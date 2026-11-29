extends Node
## Sound effects, music and ambience. Everything is looked up by name in the active story packs
## ("sounds" and "music" sections), so a mod can add new sounds or replace the main story's.
## Unknown names are silently skipped: a pack without audio just plays quietly.

const VOICES := 10
var sfx: Array[AudioStreamPlayer] = []
var music_a: AudioStreamPlayer
var music_b: AudioStreamPlayer
var ambience: AudioStreamPlayer
var current_music := ""
var current_ambience := ""
var music_volume_db := -8.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx.append(p)
	music_a = AudioStreamPlayer.new()
	music_b = AudioStreamPlayer.new()
	ambience = AudioStreamPlayer.new()
	for p in [music_a, music_b, ambience]:
		add_child(p)

## A one-shot sound effect. pitch_jitter keeps repeated sounds (swings, steps) from sounding canned.
func play(id: String, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	if id == "" or DisplayServer.get_name() == "headless":
		return
	var stream := Mods.audio("sounds", id)
	if stream == null:
		return
	var p: AudioStreamPlayer = null
	for s in sfx:
		if not s.playing:
			p = s
			break
	if p == null:
		p = sfx[0]
	p.stream = stream
	p.volume_db = volume_db + float(Mods.data.sounds.get(id, {}).get("volume", 0.0))
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()

## Crossfades to a music track ("" fades out).
func music(id: String, fade := 1.5) -> void:
	if id == current_music:
		return
	current_music = id
	var old := music_a if music_a.playing else music_b
	var new := music_b if old == music_a else music_a
	var t := create_tween().set_parallel(true)
	if old.playing:
		t.tween_property(old, "volume_db", -60.0, fade)
		t.chain().tween_callback(old.stop)
	if id == "" or DisplayServer.get_name() == "headless":
		return
	var stream := Mods.audio("music", id)
	if stream == null:
		return
	new.stream = stream
	new.volume_db = -60.0
	new.play()
	create_tween().tween_property(new, "volume_db", music_volume_db + float(Mods.data.music.get(id, {}).get("volume", 0.0)), fade)

## A looping background bed (birds, wind, cave drips). Uses the "sounds" section; loops automatically.
func ambient(id: String) -> void:
	if id == current_ambience:
		return
	current_ambience = id
	ambience.stop()
	if id == "" or DisplayServer.get_name() == "headless":
		return
	var stream := Mods.audio("sounds", id)
	if stream == null:
		return
	if "loop" in stream:
		stream.loop = true
	ambience.stream = stream
	ambience.volume_db = -12.0 + float(Mods.data.sounds.get(id, {}).get("volume", 0.0))
	ambience.play()
