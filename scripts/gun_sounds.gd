extends RefCounted
## Original arcade one-shots. PCM is generated once and shared across all guns.
const RATE := 24000
const SECONDS := {"shot":0.23, "empty":0.085, "reload_open":0.24, "reload_close":0.18, "confirm":0.10}
static var _clips: Dictionary = {}

static func clips() -> Dictionary:
	if not _clips.is_empty():
		return _clips
	for cue in SECONDS:
		var frames := ceili(RATE * float(SECONDS[cue]))
		var data := PackedByteArray()
		data.resize(frames * 2)
		var random := RandomNumberGenerator.new()
		random.seed = 14937
		var low_noise := 0.0
		var previous_noise := 0.0
		for i in frames:
			var t := float(i) / RATE
			var noise := random.randf_range(-1, 1)
			low_noise = lerpf(low_noise, noise, 0.20)
			var edge := (noise - previous_noise) * 0.5
			previous_noise = noise
			var sample := 0.0
			match cue:
				"shot":
					# Bright onset above a descending electronic thump and a short tail.
					var body := sin(TAU * (69*t + 4.8*(1-exp(-34*t))))
					sample = 0.49*body*exp(-25*t) + 0.74*low_noise*exp(-17*t) + 0.52*edge*exp(-100*t)
				"empty":
					sample = (0.37*sin(TAU*1070*t) + 0.38*edge) * exp(-88*t)
				"reload_open":
					var sweep := sin(TAU*(440*t-570*t*t))
					sample = (0.30*low_noise + 0.13*sweep) * sin(PI*t/SECONDS[cue])
					sample += 0.35*edge*exp(-84*t)
				"reload_close":
					var snap := maxf(0,t-0.056)
					sample = (0.32*sin(TAU*330*t)+0.38*edge)*exp(-66*t)
					if t > 0.056:
						sample += (0.33*sin(TAU*680*snap)+0.22*edge)*exp(-65*snap)
				"confirm":
					sample = 0.24 * (sin(TAU*1380*t) + 0.36*sin(TAU*2070*t)) * exp(-48*t)
			var envelope := minf(1,t/0.001) * minf(1,float(frames-1-i)/(0.006*RATE))
			data.encode_s16(i*2, roundi(clampf(sample*envelope,-0.95,0.95) * 32767))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = RATE
		stream.data = data
		_clips[cue] = stream
	return _clips
