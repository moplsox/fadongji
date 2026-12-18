extends Node3D
## Rehearse a cue sheet with an isolated cast. The sandbox clock stays stopped.
signal finished

const Location = preload("res://scripts/theater_location.gd")
const Rig = preload("res://scripts/npc_rig.gd")
const TheaterSet = preload("res://scripts/theater_set.gd")
const Plays = preload("res://scripts/theater_plays.gd")
const SAMPLES := {"sample:gura":"gawr_gura.glb", "sample:pomni":"pomni-no-labels.glb"}
const SCRIPTED := -2
const MASTER := -1

var game: Node
var recorder = preload("res://scripts/stage_recorder.gd").new()
var active := false
var paused := false
var last_error := ""
var actors: Array = []
var camera: Camera3D
var camera_override := SCRIPTED
var cue_index := 0
var elapsed := 0.0
var _library := Plays.new()
var _show: Dictionary
var _stage: Node3D
var _location: Location
var _preview_camera: Camera3D
var _was_paused := false
var _ui_visible := false
var _mouse_mode: Input.MouseMode
var _overlay: CanvasLayer
var _instructions: Label
var _slate: Label
var _subtitle: Label
var _hud_mode := 0
var _movie_notice := ""

func setup(host: Node) -> void:
	game = host
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	set_process_input(false)
	add_child(recorder)
	recorder.finished.connect(func(path: String):
		_movie_notice = "影片已保存 · " + path.get_file()
		if active: _refresh_overlay()
	)
	recorder.failed.connect(func(reason: String):
		_movie_notice = reason
		last_error = reason
		if active: _refresh_overlay()
	)

func get_scripts() -> Array:
	return _library.all_plays()

func presets() -> Array:
	return Plays.presets()

func save_script(play_data: Dictionary) -> bool:
	var ok := _library.save(play_data)
	last_error = _library.last_error
	return ok

func available_models() -> Array:
	var models := [{"id":"sample:gura", "name":"Gura"}, {"id":"sample:pomni", "name":"Pomni"}]
	for entry in game.library_entries():
		if entry.get("kind") == "prop" and not str(entry.id).begins_with("builtin:"):
			models.append({"id":entry.id, "name":entry.name})
	return models

func play(play_data: Dictionary, record_now := false) -> bool:
	if active: return false
	last_error = Plays.validate(play_data)
	if not last_error.is_empty(): return false
	_show = play_data.duplicate(true)
	var location: String = _show.get("location","stage")
	if location != "stage" and not game.playing:
		last_error = "进入沙盒后可以实景拍摄。也可在取景栏选择内置舞台。"
		return false
	_location = null
	_stage = TheaterSet.new() if location == "stage" else Node3D.new()
	_stage.name = "Stage"
	if location == "stage":
		var bounds: AABB = game.map_root.get_meta("bounds", AABB())
		_stage.position = Vector3(0,maxf(1250,bounds.end.y+80),0)
	add_child(_stage)
	_stage.hide()
	for index in _show.cast.size():
		if not _add_actor(index):
			_stage.free()
			actors.clear()
			return false
	if location == "stage":
		_stage.build()
	else:
		_location = Location.new()
		if not _location.prepare(game,_stage,actors,location,_wide_distance()):
			last_error = "露天剧场不可用，请选择当前地图或内置舞台。" if location == "park" else "前方没有足够的平地和镜头空间。请面向空地重试，或切换到内置舞台。"
			_stage.free()
			actors.clear()
			_location = null
			return false
		_location.hide_interruptions(game)
	_preview_camera = get_viewport().get_camera_3d()
	camera = Camera3D.new()
	camera.far = 700 if _location else 35
	camera.near = 0.03
	_stage.add_child(camera)
	_stage.show()
	camera.make_current()
	_ui_visible = game.ui.visible
	_was_paused = get_tree().paused
	_mouse_mode = Input.mouse_mode
	game.ui.hide()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	get_tree().paused = true
	_make_overlay()
	_movie_notice = ""
	_hud_mode = 0
	camera_override = SCRIPTED
	active = true
	paused = false
	_start_cue(0)
	set_process_input(true)
	set_process(true)
	if record_now and not recorder.start():
		last_error = recorder.last_error
		stop()
		return false
	_refresh_overlay()
	return true

func _add_actor(index: int) -> bool:
	var role: Dictionary = _show.cast[index]
	var id: String = role.model
	if SAMPLES.has(id): id = game.bundled_character(SAMPLES[id])
	var visual: Node3D
	if not id.is_empty() and game.assets.get_entry(id).get("kind") == "prop":
		visual = game.assets.make_character(id, true)
	if not visual:
		last_error = "找不到「%s」的模型 %s，请在演员表重新选择。" % [role.name, role.model]
		return false
	var bounds: AABB = game.assets.get_bounds(visual)
	if bounds.size.y < 0.00001:
		last_error = "「%s」的模型高度无效。" % role.name
		visual.free()
		return false
	var body := Node3D.new()
	_stage.add_child(body)
	body.name = "Actor%d" % (index + 1)
	var rig := Rig.new()
	body.add_child(rig)
	visual.name = "Visual"
	# Keep long or unusually wide models in their own lane.
	var scale_factor := minf(1.70 / bounds.size.y, 1.6 / maxf(bounds.size.x, bounds.size.z))
	visual.position = -Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z) * scale_factor
	visual.scale *= scale_factor
	rig.add_child(visual)
	var animated := rig.build(visual, id, true)
	if animated:
		rig.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var offset: float = (index - (_show.cast.size()-1)*0.5) * 1.67
	var mark := Vector3(offset, 0, absf(offset)*0.075)
	body.position = mark
	body.rotation.y = clampf(-offset*0.28, -0.42, 0.42)
	actors.append({"body":body, "rig":rig, "animated":animated, "origin":mark, "height":bounds.size.y*scale_factor})
	return true

func stop() -> void:
	if not active: return
	recorder.stop()
	active = false
	paused = false
	set_process(false)
	set_process_input(false)
	if is_instance_valid(_preview_camera): _preview_camera.make_current()
	_overlay.free()
	if _location:
		_location.restore()
		_location = null
	_stage.free()
	actors.clear()
	_show = {}
	get_tree().paused = _was_paused
	game.ui.visible = _ui_visible
	Input.mouse_mode = _mouse_mode
	finished.emit()
	if not _movie_notice.is_empty(): game.ui.toast(_movie_notice, not last_error.is_empty())

func _input(event: InputEvent) -> void:
	if not active: return
	get_viewport().set_input_as_handled()
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	match key:
		KEY_ESCAPE:
			stop()
			return
		KEY_SPACE: paused = not paused
		KEY_LEFT: _start_cue(maxi(cue_index-1, 0))
		KEY_RIGHT: _start_cue(mini(cue_index+1, _show.cues.size()-1))
		KEY_H: _hud_mode = (_hud_mode+1)%3
		KEY_C: camera_override = SCRIPTED
		KEY_0: camera_override = MASTER
		KEY_F9:
			_movie_notice = ""
			recorder.toggle()
		_:
			if key >= KEY_1 and key < KEY_1 + actors.size(): camera_override = key - KEY_1
	_update_camera()
	_refresh_overlay()

func _process(delta: float) -> void:
	if not active or paused: return
	elapsed += delta
	while elapsed >= float(_show.cues[cue_index].duration):
		if cue_index + 1 >= _show.cues.size():
			stop()
			return
		var excess := elapsed - float(_show.cues[cue_index].duration)
		_start_cue(cue_index + 1)
		elapsed = excess
	_pose_cast()
	_update_camera()

func _start_cue(index: int) -> void:
	cue_index = index
	elapsed = 0
	var cue: Dictionary = _show.cues[index]
	# Replay blocking up to this cut so jumping back through the script is exact.
	for i in actors.size():
		var actor: Dictionary = actors[i]
		var forward := false
		for previous in index:
			var step: Dictionary = _show.cues[previous]
			if step.actor == i and step.action in ["walk","run"]: forward = not forward
		actor.start_z = 0.55 if forward else -0.25
		actor.motion = cue.action if i == cue.actor else "idle"
		if actor.animated:
			var rig: Node3D = actor.rig
			var state := str(actor.motion) if rig.clips.has_animation(actor.motion) else "idle"
			rig.play_state(state, true)
			rig.player.advance(0.0)
	_pose_cast()
	_update_camera()
	_refresh_overlay()

func _pose_cast() -> void:
	var cue: Dictionary = _show.cues[cue_index]
	for actor in actors:
		var body: Node3D = actor.body
		var rig: Node3D = actor.rig
		var motion: String = actor.motion
		var phase := clampf(elapsed / cue.duration, 0, 1)
		var local: Vector3 = actor.origin
		local.z += float(actor.start_z)
		var time := elapsed
		# Listeners turn a little toward the speaker, keeping faces visible to the audience.
		var facing := clampf(-local.x*0.28, -0.42, 0.42)
		if actor != actors[int(cue.actor)]:
			var speaker_x: float = actors[int(cue.actor)].origin.x
			facing = clampf((speaker_x - local.x) * 0.24, -0.70, 0.70)
		body.rotation.y = facing
		if motion in ["walk", "run"]:
			var stride := minf(0.9 if motion == "walk" else 0.52, cue.duration)
			var progress := smoothstep(0, stride, elapsed)
			local.z += (-0.8 if actor.start_z > 0 else 0.8) * progress
			if progress >= 1 and actor.animated and rig.slot != "idle":
				rig.play_state("idle")
			if progress >= 1: time -= stride
			elif actor.animated:
				var motion_clip: Animation = rig.clips.get_animation(motion)
				if motion_clip.has_meta("stride_ratio") and rig.gait.rise > 0.0:
					var distance: float = motion_clip.get_meta("stride_ratio") * rig.gait.rise
					# Use actual blocking distance, even on a reversed cue or seek.
					time = (local.z-actor.origin.z-actor.start_z)*motion_clip.length/distance
		elif motion == "jump":
			var t := clampf(elapsed / minf(0.9, cue.duration), 0, 1)
			local.y += 2.55*t*(1-t)
		elif motion == "crouch":
			if actor.animated:
				local.y -= Rig.Poses.crouch_drop(rig)
			else:
				local.y -= 0.12 * smoothstep(0, 0.14, elapsed)
		body.position = local
		if actor.animated:
			if motion in ["jump", "volley", "hit", "punch"] and time > Rig.LENGTHS.get(motion, 0.9) + 0.24:
				if rig.slot != "idle": rig.play_state("idle", true)
				time -= float(Rig.LENGTHS.get(motion, 0.9)) + 0.24
			var clip: Animation = rig.clips.get_animation(rig.slot)
			if clip.loop_mode == Animation.LOOP_NONE: time = minf(time, clip.length)
			else: time = fposmod(time, maxf(clip.length,0.001))
			rig.player.seek(time,true)
		else:
			# Props without bones can still be cast as animated puppets.
			var nod := sin(phase * TAU * 2) if motion != "idle" else 0.0
			rig.rotation.z = nod * 0.13
			rig.rotation.x = absf(nod) * 0.09

func _wide_distance() -> float:
	var aspect := get_viewport().get_visible_rect().size.aspect()
	return maxf(4.45, (actors.size()*0.835 + 0.38) / (aspect * tan(deg_to_rad(18.5))) + 1.0)

func _update_camera() -> void:
	var cue: Dictionary = _show.cues[cue_index]
	var shot: String = cue.camera
	var target: int = int(cue.target)
	if camera_override == MASTER: shot = "wide"
	elif camera_override >= 0:
		shot = "medium"
		target = camera_override
	var actor: Dictionary = actors[target]
	var focus: Vector3 = actor.body.position
	var height: float = actor.height
	var progress := smoothstep(0,1,elapsed / cue.duration)
	var distance := 2.2
	var angle: float = actor.body.rotation.y * 0.4
	camera.fov = 37
	focus.y += height * 0.69
	match shot:
		"wide":
			focus = Vector3(0, 0.94, 0.12)
			distance = _wide_distance()
			angle = 0
		"close":
			distance = 1.58
			focus.y += height * 0.095
		"side":
			angle = 0.62 if focus.x <= 0 else -0.62
			distance = 3.37
			focus.y -= height * 0.10
		"dolly":
			distance = lerpf(3.22, 1.65, progress)
			focus.y += height * (0.13*progress - 0.055)
		"orbit":
			distance = 3.43
			angle = lerpf(-0.63, 0.63, progress)
			focus.y -= height * 0.12
	var desired := focus + Vector3(sin(angle)*distance,distance*0.095,cos(angle)*distance)
	if _location:
		# Retract for a side wall and widen the field of view to keep the
		# same subject framing. A straight shot is safer in a narrow room.
		var fraction: float = _location.clear_frame(_stage,focus,desired)
		if fraction < 0.65:
			var straight := focus + Vector3(0,distance*0.095,distance)
			var other: float = _location.clear_frame(_stage,focus,straight)
			if other > fraction:
				fraction = other
				desired = straight
		desired = focus.lerp(desired,fraction)
		camera.fov = minf(78,rad_to_deg(2*atan(tan(deg_to_rad(18.5))/maxf(fraction,0.01))))
	camera.position = desired
	camera.look_at(_stage.to_global(focus), Vector3.UP)

func _label(size: int, color: String) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color(color))
	label.add_theme_color_override("font_outline_color", Color("0b1121e0"))
	label.add_theme_constant_override("outline_size", 7)
	if ResourceLoader.exists("res://assets/fonts/NotoSansCJK-Regular.ttc"):
		label.add_theme_font_override("font", load("res://assets/fonts/NotoSansCJK-Regular.ttc"))
	_overlay.add_child(label)
	return label

func _make_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 40
	add_child(_overlay)
	_slate = _label(18, "fff0cc")
	_slate.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_slate.offset_top = 18
	_slate.offset_bottom = 56
	_instructions = _label(17, "dfebf8")
	_instructions.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_instructions.offset_top = -53
	_instructions.offset_bottom = -14
	_subtitle = _label(32, "ffffff")
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_subtitle.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_subtitle.offset_left = 88
	_subtitle.offset_right = -88
	_subtitle.offset_top = -177
	_subtitle.offset_bottom = -71

func _refresh_overlay() -> void:
	var cue: Dictionary = _show.cues[cue_index]
	var info: bool = _hud_mode == 0 and not recorder.recording
	_slate.visible = info
	_instructions.visible = info
	var view := "剧本镜头"
	if camera_override == MASTER: view = "全景"
	if camera_override >= 0: view = _show.cast[camera_override].name + " 机位"
	_slate.text = "%s    ·    %s    %d / %d    ·    %s" % [_show.title, "已暂停" if paused else "演出中", cue_index+1, _show.cues.size(), view]
	if not _movie_notice.is_empty(): _slate.text += "    ·    " + _movie_notice
	_instructions.text = "空格 暂停    ← → 跳段    1–%d 演员    0 全景    C 跟随剧本    H 字幕 / 纯画面    F9 录制    Esc 返回" % actors.size()
	_subtitle.visible = _hud_mode != 2 and not cue.line.is_empty()
	_subtitle.add_theme_font_size_override("font_size", 26 if cue.line.length() > 70 else 32)
	_subtitle.text = "【%s】  %s" % [_show.cast[int(cue.actor)].name, cue.line]
