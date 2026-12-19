extends SceneTree
## Actual avatar pose sampling in metres, independent of the display frame rate.
const SAMPLE_COUNT := 120
const JOINTS := ["knee_l","foot_l","hand_l","head","knee_r","foot_r","hand_r"]
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ",label)
		failures += 1

func measure(avatar: Node) -> void:
	var rig: Node3D = avatar.rig
	rig.play_state("run",true)
	rig.player.advance(0.)
	var clip: Animation = rig.clips.get_animation("run")
	var samples := {}
	for label in JOINTS: samples[label] = []
	for frame in SAMPLE_COUNT+1:
		for label in JOINTS:
			samples[label].append(avatar._joint(label))
		rig.player.advance(clip.length/SAMPLE_COUNT)
	for label in JOINTS:
		var points: Array = samples[label]
		var max_step := 0.0
		var peak := 0.0
		var point := 0
		var min_y := INF
		var max_y := -INF
		for i in SAMPLE_COUNT:
			var v: Vector3 = points[i]-points[(i+SAMPLE_COUNT-1)%SAMPLE_COUNT]
			var u: Vector3 = points[i+1]-points[i]
			if v.distance_to(u)>peak:
				peak = v.distance_to(u)
				point = i
			max_step = maxf(max_step,u.length())
			min_y = minf(min_y,points[i].y)
			max_y = maxf(max_y,points[i].y)
		print(label," max_step=",snappedf(max_step,.00001)," peak=",snappedf(peak,.00001)," at=",point," y=",snappedf(max_y-min_y,.0001))
		check(points[0].distance_to(points[-1])<.0001,"cycle wraps "+label)
		check(peak<.009,"no sudden change in joint velocity "+label)
		if label == "head": check(max_y-min_y<.105,"limited head bounce")
		if label.begins_with("foot"): check(max_y-min_y>.1,"foot leaves the ground")
		if label.begins_with("hand"): check(max_y-min_y>.09,"arm swing")
	check(rig.pace(8.)/clip.length<=2.321,"sprint cadence")
	check(rig.locomotion(5.06,5.15)=="run" and rig.locomotion(4.8,5.15)=="walk","speed hysteresis")
	print("pace 5.3 / 8 m/s ",rig.pace(5.3)/clip.length," ",rig.pace(8.)/clip.length," cycles/s, leg ",rig.gait.rise)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func transitions(game: Node) -> void:
	var actor: CharacterBody3D = game.player
	var avatar: Node = game.avatar
	actor.global_position = Vector3(-8,.05,7)
	actor.rotation.y = 0.
	game._set_view(true)
	for i in 24: await physics_frame
	var observed := []
	var peak := 0.
	var peak_phase := 0.
	var previous: Vector3 = avatar._joint("knee_l")
	var previous_phase := 0.
	var previous_state := "idle"
	for frame in 240:
		if frame == 0: key(KEY_W,true)
		if frame == 42: key(KEY_SHIFT,true)
		if frame == 146: key(KEY_SHIFT,false)
		if frame == 184: key(KEY_W,false)
		await physics_frame
		var state: String = avatar.rig.slot
		if observed.is_empty() or state != observed.back(): observed.append(state)
		var current: Vector3 = avatar._joint("knee_l")
		peak = maxf(peak,current.distance_to(previous))
		var player: AnimationPlayer = avatar.rig.player
		var phase := player.current_animation_position/player.current_animation_length
		if state in ["walk","run"] and previous_state in ["walk","run"]:
			peak_phase = maxf(peak_phase,absf(wrapf(phase-previous_phase,-.5,.5)))
		previous_state = state
		previous_phase = phase
		previous = current
	print("TRANSITIONS ",observed," max knee step ",peak," max phase step ",peak_phase)
	if observed.front()=="idle": observed.pop_front()
	check(observed==["walk","run","walk","idle"],"W, Shift, release and stop")
	check(peak<.085 and peak_phase<.03,"continuous stride through acceleration at 120 Hz")

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	game.ui.action.emit("new_builtin",{})
	for i in 6: await physics_frame
	var sources := PackedStringArray(["res://samples/models/tern_unrigged.glb"])
	sources.append_array(OS.get_cmdline_user_args())
	for source in sources:
		var id: String = game.assets.import_glb(source,"prop","",true,true)
		check(not id.is_empty() and game.avatar.set_model(id),"change avatar "+source)
		if not failures:
			print("RUN_CYCLE ",source.get_file())
			measure(game.avatar)
			await transitions(game)
	print("RUN_CYCLE errors=",failures)
	quit(int(failures>0))
