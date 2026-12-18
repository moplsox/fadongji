extends RefCounted
## Quiet loop behind the positional cues. Two independent low-pass filters
## turn seeded noise into wind and surf. Blend across the loop boundary.
const RATE := 11025
static var clips := {}

static func ambient(level: int) -> AudioStreamWAV:
	if clips.has(level): return clips[level]
	var rng := RandomNumberGenerator.new()
	rng.seed = 27+level
	var count := RATE*8
	var data := PackedByteArray()
	data.resize(2*count)
	var low := 0.
	var body := 0.
	for i in count+1100:
		var t := float(i)/RATE
		var air := rng.randf_range(-1.,1.)
		body = lerpf(body,air,.16)
		low = lerpf(low,body,.024)
		var swell := .6+.24*cos(1.57*t)+.12*sin(4.71*t+.75)
		var v := low*1.56+body*.22
		match level:
			0:
				# Surf and an offshore foghorn's two beating harmonics.
				var horn := sin(87.*TAU*t)+.38*sin(130.*TAU*t)
				v += (body*.36+air*.08)*swell + .13*horn*exp(-2.8*pow(t-4.,2))
			1:
				# Dry gusts over the mirror field and a generator turning.
				v += (sin(TAU*58*t)+.23*sin(TAU*116*t))*.081
				v += (air*.14+body*.28)*swell*swell
			2:
				# Wind whistling across the cable sleeves.
				var tone := TAU*271*t+5.*sin(5.*t)+11.*sin(t)
				v += (sin(tone)*.09+body*.67)*swell*swell
		var at := (i%count)*2
		if i>=count: v = lerpf(v,data.decode_s16(at)/32767.,float(i-count)/1100.)
		data.encode_s16(at,roundi(32767.*clampf(v,-1.,1.)))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	wav.data = data
	clips[level] = wav
	return wav

static func servo() -> AudioStreamWAV:
	if clips.has("motor"): return clips.motor
	var count := int(.95*RATE)
	var data := PackedByteArray()
	data.resize(2*count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 521
	var pressure := 0.
	var angle := 0.
	for i in count:
		var t := float(i)/RATE
		pressure = lerpf(pressure,rng.randf_range(-1.,1.),.17)
		var st := smoothstep(.0,.19,t)*(1.-smoothstep(.66,.85,t))
		angle += TAU*(78.+72.*st)/RATE
		var v := (.22*sin(angle)+.12*sin(angle*3.)+.46*pressure)*st
		v += (pressure+.31*sin(412.*t))*exp(-30.*absf(t-.848))
		data.encode_s16(i*2,roundi(32767.*clampf(v,-1.,1.)))
	var wav := AudioStreamWAV.new()
	wav.mix_rate = RATE
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.data = data
	clips.motor = wav
	return wav
