extends Node3D
## Synthesized mono PCM. An impulse and a pitched mechanical tick feed
## short early reflections; positional playback uses the arena's listener.
const RATE := 22050
const PITCH := [118,136,79,149,74,163,126,59,72,86,103,96,73,67,42,71,79,62,0,0,202]
const SOFT := [1,10]
static var clips := {}
var rng := RandomNumberGenerator.new()
var spatial := []
var local := []
var free_ear := 0
var free_space := 0

func _ready() -> void:
	for i in 24:
		var source := AudioStreamPlayer3D.new()
		source.max_distance = 60
		source.unit_size = 5.0
		source.attenuation_filter_cutoff_hz = 6800
		add_child(source)
		spatial.append(source)
	for i in 8:
		var ear := AudioStreamPlayer.new()
		add_child(ear)
		local.append(ear)

func play(at:Vector3, cue:String, fp:bool, volume:float, pitch := 1.0) -> void:
	if volume < 0.001: return
	var voice
	if fp:
		voice = local[free_ear]
		free_ear = (free_ear+1)%local.size()
	else:
		voice = spatial[free_space]
		free_space = (free_space+1)%spatial.size()
		voice.global_position = at
	voice.stream = clip(cue)
	voice.volume_db = linear_to_db(volume)
	voice.pitch_scale = pitch*rng.randf_range(0.97,1.04)
	voice.play()

func halt() -> void:
	for voice in local: voice.stop()
	for voice in spatial: voice.stop()

static func clip(cue: String) -> AudioStreamWAV:
	if clips.has(cue): return clips[cue]
	var shot := cue.is_valid_int()
	var gun := int(cue) if shot else 0
	var pitch:float = PITCH[gun]
	var suppressed := shot and gun in SOFT
	var delay := int(RATE*(0.033+0.002*(gun%6)))
	var seconds := 0.11
	if shot: seconds = 0.18 if suppressed else 0.35+(145-pitch)*0.001
	elif cue in ["land","step","jump","melee","plant","defuse"]: seconds = 0.2
	var frames := int(seconds*RATE)
	var data := PackedByteArray()
	data.resize(frames*2)
	var random := RandomNumberGenerator.new()
	random.seed = cue.hash()
	var low := 0.0
	var mid := 0.0
	var last := 0.0
	var decay := 13.0+pitch*0.058+(13.0 if suppressed else 0.0)
	for i in frames:
		var n := random.randf_range(-1,1)
		var t := float(i)/RATE
		low = lerpf(low,n,0.092)
		mid = lerpf(mid,n,0.34)
		var hiss := (n-last)*0.5
		last = n
		var s := 0.0
		if shot:
			var f := TAU*(t*pitch+3.9*(1.-exp(-74*t)))
			var impulse := 0.55*sin(f)*exp(-decay*t)
			var roar := (0.84*mid+1.21*low)*exp(-decay*0.72*t)
			var attack := 0.62*hiss*exp(-135*t)
			var action := sin(TAU*t*(pitch*5+571))*exp(-116*absf(t-0.052))
			s = impulse + roar + attack + 0.16*action
			if suppressed: s = impulse*.52 + roar*.36 + attack*.36 + 0.31*action
			if gun==20: s = sin(TAU*(510*t+15*(1-exp(-40*t))))*exp(-22*t)*0.6+attack
			if i>=delay and not suppressed:
				s += 0.22*data.decode_s16(2*(i-delay))/32768.
		else:
			match cue:
				"land","jump","step":
					var weight := 57. if cue=="land" else 102.
					s = (sin(TAU*weight*t)*0.34 + low*1.7)*exp(-27*t)
					s += (0.36*mid+0.22*hiss)*exp(-42*absf(t-0.037))
				"melee":
					s = (mid*0.51 + low*0.83 + n*0.13)*sin(PI*t/seconds)
				"plant","defuse","skill":
					s = (0.42*sin(TAU*t*(920+930*t)) + 0.16*n)*exp(-20*t)
				_:
					var tone := 260.0 + cue.hash()%640
					s = (0.38*sin(TAU*t*tone)+0.71*mid+0.27*hiss)*exp(-68*t)
					s += (0.27*sin(TAU*t*tone*1.57)+0.51*hiss)*exp(-85*absf(t-0.041))
		s *= minf(1.,t*3000)*minf(1.,(seconds-t)*140)
		data.encode_s16(i*2,roundi(32767*clampf(s,-0.96,0.96)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	clips[cue] = wav
	return wav
