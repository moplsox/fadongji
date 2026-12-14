extends Node
## Local, precomputed PCM. No global bus changes and no synthesis during rallies.

static var _clips := {}
var _players := {}
var _paused := false
var _rng := RandomNumberGenerator.new()

func _exit_tree() -> void:
	for output in _players.values():
		output.stop()

func setup(kind: String) -> void:
	for child in _players.values():
		child.stop()
		child.free()
	_players.clear()
	_paused = false
	var volleyball := kind == "volleyball"
	for cue: String in ["wind", "whistle", "cheer", "kick", "bounce"]:
		var key := kind + cue if cue in ["kick", "bounce"] else cue
		if not _clips.has(key):
			_rng.seed = key.hash()
			match cue:
				"wind": _clips[key] = _sea_breeze()
				"whistle": _clips[key] = _referee()
				"cheer": _clips[key] = _crowd()
				_: _clips[key] = _impact(volleyball, cue == "bounce")
		var output := AudioStreamPlayer.new()
		output.name = cue.capitalize()
		output.stream = _clips[key]
		add_child(output)
		_players[cue] = output
	_players.wind.volume_db = -25.0
	_players.wind.play()

func set_paused(value: bool) -> void:
	_paused = value
	for output in _players.values():
		output.stream_paused = value

func _play(cue: String, volume: float, pitch: float) -> void:
	if _paused or not _players.has(cue): return
	var output: AudioStreamPlayer = _players[cue]
	output.volume_db = volume
	output.pitch_scale = pitch
	output.play()

func kick(strength: float = 0.7) -> void:
	var force := clampf(strength, 0.0, 1.0)
	_play("kick", -16.0 + 11.0 * force, _rng.randf_range(0.96, 1.04) + 0.05 * force)

func bounce() -> void:
	if _players.has("bounce") and not _players.bounce.playing:
		_play("bounce", -12.5, _rng.randf_range(0.93, 1.06))

func whistle() -> void:
	_play("whistle", -15.0, _rng.randf_range(0.984, 1.016))

func cheer() -> void:
	_play("cheer", -9.0, _rng.randf_range(0.96, 1.04))

static func _wave(samples: PackedFloat32Array, hz: int, stereo := false, loop := false) -> AudioStreamWAV:
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = hz
	clip.stereo = stereo
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	var peak := 0.00001
	for sample in samples: peak = maxf(peak, absf(sample))
	var gain := 28500.0 / peak
	for i in samples.size():
		data.encode_s16(i * 2, roundi(samples[i] * gain))
	clip.data = data
	if loop:
		clip.loop_end = samples.size() >> int(stereo)
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	return clip

func _impact(volleyball: bool, ground: bool) -> AudioStreamWAV:
	# A stretched skin rings higher at contact, then settles to a hollow thunk.
	const HZ := 24000
	var pcm := PackedFloat32Array()
	pcm.resize(7200)
	var base := (162.0 if volleyball else 106.0) * (1.13 if ground else 1.0)
	var phase := 0.0
	var snap := 0.0
	for i in pcm.size():
		var t := float(i) / HZ
		phase += TAU * base * (1.0 + 0.85 * exp(-100.0 * t)) / HZ
		snap = lerpf(snap, _rng.randf_range(-1, 1), 0.62 if volleyball else 0.36)
		var attack := snap * exp(-116 * t) * (0.45 if ground else 1.4)
		var body := sin(phase) * exp(-28 * t) + 0.38 * sin(phase * 2.13) * exp(-47 * t)
		pcm[i] = (attack + body) * minf(1.0, t * 1400.0)
		if i >= 1379: pcm[i] += 0.12 * pcm[i - 1379]
	return _wave(pcm, HZ)

func _referee() -> AudioStreamWAV:
	const HZ := 24000
	var pcm := PackedFloat32Array()
	pcm.resize(16800)
	var phase := 0.0
	for i in pcm.size():
		var t := float(i) / HZ
		var air := smoothstep(0, 0.025, t) * (1.0 - smoothstep(0.31, 0.42, t))
		var trill := sin(TAU * (28.0 * t + 8 * t * t))
		phase += TAU * (1870 + air * 338 + 34 * trill + _rng.randf_range(-38, 38)) / HZ
		pcm[i] = air * (0.79 + 0.21 * trill) * (sin(phase) + 0.48 * sin(phase * 1.064) + _rng.randf_range(-0.24, 0.24))
		if i >= 2519: pcm[i] += 0.14 * pcm[i - 2519]
	return _wave(pcm, HZ)

func _crowd() -> AudioStreamWAV:
	const HZ := 16000
	var pcm := PackedFloat32Array()
	pcm.resize(2 * 2 * HZ)
	for side in 2:
		# Two broad vocal resonances over many voices. A handful of separate
		# handclaps on each side of the listener continue after the shout.
		var a := 0.0
		var b := 0.0
		var c := 0.0
		var d := 0.0
		var clap := 0.0
		for i in 2 * HZ:
			var t := float(i) / HZ
			var envelope := smoothstep(0.0, 0.19, t) * (1.0 - smoothstep(0.42, 1.72, t))
			var noise := _rng.randf_range(-1.0, 1.0)
			var pitch := 410.0 + 132.0 * envelope + 37.0 * sin(17 * t + side)
			var low := noise + 1.90 * cos(TAU * pitch / HZ) * a - 0.9025 * b
			var high := noise + 1.81 * cos(TAU * 2.43 * pitch / HZ) * c - 0.819 * d
			b = a
			a = low
			d = c
			c = high
			clap *= 0.994
			if t > 0.2 and _rng.randf() < 0.0019: clap = _rng.randf_range(0.2, 0.87)
			pcm[2*i+side] = (0.042 * low + 0.076 * high + 0.09 * noise) * envelope + noise * clap * (1 - smoothstep(1.1, 1.94, t))
	return _wave(pcm, HZ, true)

func _sea_breeze() -> AudioStreamWAV:
	const HZ := 10000
	const LOOP := HZ * 6
	const FADE := HZ >> 1
	var pcm := PackedFloat32Array()
	pcm.resize(LOOP * 2)
	for side in 2:
		var low := 0.0
		var mid := 0.0
		var dc := 0.0
		for i in LOOP + FADE:
			var noise := _rng.randf_range(-1.0, 1.0)
			low = lerpf(low, noise, 0.088)
			mid = lerpf(mid, noise, 0.36)
			dc = lerpf(dc, low, 0.039)
			var phase := TAU * i / LOOP
			var gust := 0.78 + 0.14 * sin(phase * 2.0 + side) + 0.08 * cos(phase * 3)
			var value := (low - dc + 0.20 * (mid - low)) * gust
			var index := 2 * (i % LOOP) + side
			pcm[index] = value if i < LOOP else lerpf(value, pcm[index], smoothstep(0, FADE, i - LOOP))
	return _wave(pcm, HZ, true, true)
