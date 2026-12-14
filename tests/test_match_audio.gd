extends SceneTree
## Measure the actual Godot audio mix, including the dummy driver in CI.
const MatchAudio = preload("res://scripts/match_audio.gd")
var capture := AudioEffectCapture.new()
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool) -> void:
	if not ok: failures += 1
	print("MATCH_AUDIO ", label, " ", ok)

func wait_mix(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		OS.delay_msec(4)
		await process_frame

func listen(label: String, minimum: float, maximum: float) -> void:
	capture.clear_buffer()
	await wait_mix(210)
	var n := capture.get_frames_available()
	var peak := 0.0
	if n > 0:
		for frame in capture.get_buffer(n):
			peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
	check("%s %.4f" % [label, peak], n > 500 and peak >= minimum and peak < maximum)

func run() -> void:
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(0, capture)
	var sound := MatchAudio.new()
	root.add_child(sound)
	var soccer := PackedByteArray()
	for kind in ["futsal", "volleyball"]:
		var start := Time.get_ticks_usec()
		sound.setup(kind)
		print(kind, " setup ", (Time.get_ticks_usec()-start)/1000.0, " ms")
		sound.set_paused(false)
		await wait_mix(75)
		var kick: AudioStreamWAV = sound.get_node("Kick").stream
		if kind == "futsal": soccer = kick.data
		else: check("distinct ball sounds", soccer != kick.data)
		await listen(kind+" breeze", 0.003, 0.07)
		for cue: String in ["kick", "bounce", "whistle", "cheer"]:
			sound.call(cue)
			await listen(kind+" "+cue, 0.055, 0.95)
			sound.get_node(cue.capitalize()).stop()
			await wait_mix(70)
		sound.cheer()
		await wait_mix(100)
		sound.set_paused(true)
		sound.kick()
		await wait_mix(100)
		await listen(kind+" pause", 0.0, 0.0001)
		sound.set_paused(false)
		await wait_mix(75)
		await listen(kind+" resume", 0.055, 0.95)
	sound.free()
	await wait_mix(75)
	await listen("teardown", 0.0, 0.0001)
	AudioServer.remove_bus_effect(0, 0)
	quit(int(failures > 0))
