extends Node3D
## The muzzle is rendered with the held model. Traces and surface sparks stay
## in the map's world, so cover can occlude them and the camera can move freely.
const SoundBank = preload("res://scripts/gun_sounds.gd")

class HitMarker extends Control:
	func _draw() -> void:
		for direction in [Vector2(1,1), Vector2(1,-1), Vector2(-1,1), Vector2(-1,-1)]:
			draw_line(direction*5, direction*10, Color(0.11,0.075,0.06,0.8), 3.5, true)
			draw_line(direction*5, direction*10, Color(1.0,0.87,0.55), 1.8, true)

var _game: Node
var _hand: Node3D
var _world_fx := Node3D.new()
var _flash: Node3D
var _marker := HitMarker.new()
var _marker_tween: Tween
var _shot_voices: Array[AudioStreamPlayer] = []
var _action_voice: AudioStreamPlayer
var _confirm_voice: AudioStreamPlayer
var _next_voice := 0
var _sound_bank: Dictionary
var _unit_box := BoxMesh.new()
var _flash_quad := QuadMesh.new()
var _trace_mat: StandardMaterial3D
var _spark_mat: StandardMaterial3D
var _actor_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _random := RandomNumberGenerator.new()

func setup(host: Node, hand: Node3D) -> void:
	_game = host
	_hand = hand
	_world_fx.name = "TransientShotEffects"
	add_child(_world_fx)
	_world_fx.top_level = true
	_world_fx.global_transform = Transform3D.IDENTITY
	_unit_box.size = Vector3.ONE
	_trace_mat = _unshaded(Color("#ffde96"))
	_spark_mat = _unshaded(Color("#9af5ee"))
	_actor_mat = _unshaded(Color("#ffbc74"))
	_flash_mat = _unshaded(Color.WHITE)
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_texture = _make_flare_texture()
	_flash_quad.size = Vector2(0.22,0.22)
	_sound_bank = SoundBank.clips()
	for i in range(4):
		_shot_voices.append(_voice(-6.0))
	_action_voice = _voice(-4.0)
	_confirm_voice = _voice(-6.5)
	var canvas := CanvasLayer.new()
	canvas.layer = 4
	add_child(canvas)
	canvas.add_child(_marker)
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_marker.hide()

func _voice(volume: float) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.volume_db = volume
	add_child(voice)
	return voice

func _unshaded(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat

func _make_flare_texture() -> Texture2D:
	# A six-point angular halo around a soft hot core.
	var pixels := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var uv := (Vector2(x,y) + Vector2(0.5,0.5) - Vector2(32,32))/32.0
			var radius := uv.length()
			var spokes := pow(absf(cos(3.0*uv.angle()+0.39)), 12.0)
			var core := clampf(1-radius*2.8,0,1)
			var glow := pow(maxf(0,1-radius),3.6)*0.68
			var ray := spokes * pow(maxf(0,1-radius),1.4)
			var color := Color("#ff9533").lerp(Color("#ffffd7"),core)
			color.a = clampf(core+glow+ray,0,1)
			pixels.set_pixel(x,y,color)
	return ImageTexture.create_from_image(pixels)

func fire(muzzle_world: Vector3, endpoint: Vector3, normal: Vector3, did_hit: bool, hit_actor: bool) -> void:
	var voice := _shot_voices[_next_voice]
	_next_voice = (_next_voice+1) % _shot_voices.size()
	voice.stream = _sound_bank.shot
	voice.pitch_scale = _random.randf_range(0.95,1.04)
	voice.play()
	_muzzle_flash(muzzle_world)
	_trace(muzzle_world, endpoint)
	if did_hit:
		_impact(endpoint, normal, hit_actor)
	if hit_actor:
		_confirm_voice.stream = _sound_bank.confirm
		_confirm_voice.play()
		_marker.show()
		_marker.modulate.a = 1.0
		if _marker_tween: _marker_tween.kill()
		_marker_tween = _marker.create_tween()
		_marker_tween.tween_property(_marker, "modulate:a", 0.0, 0.15)
		_marker_tween.tween_callback(_marker.hide)

func _mesh(parent: Node3D, shape: Mesh, mat: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = shape
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = mat
	parent.add_child(instance)
	return instance

func _muzzle_flash(muzzle_world: Vector3) -> void:
	if not is_instance_valid(_hand): return
	var muzzle := _hand.get_node_or_null("GunMuzzle") as Node3D
	if not muzzle: return
	if is_instance_valid(_flash): _flash.free()
	_flash = Node3D.new()
	_flash.name = "MuzzleFlare"
	if _game.player.third_person:
		_world_fx.add_child(_flash)
		_flash.global_position = muzzle_world
	else:
		muzzle.add_child(_flash)
	_mesh(_flash, _flash_quad, _flash_mat)
	var light := OmniLight3D.new()
	light.light_color = Color("#ffbb75")
	light.light_energy = 1.15
	light.omni_range = 0.85
	_flash.add_child(light)
	var lifetime := _flash.create_tween()
	lifetime.tween_interval(0.025)
	lifetime.tween_property(_flash,"scale", Vector3.ONE*0.02,0.042)
	lifetime.tween_callback(_flash.queue_free)

func _trace(start: Vector3, finish: Vector3) -> void:
	var delta := finish - start
	if delta.length_squared() < 0.000001: return
	var trace := _mesh(_world_fx, _unit_box, _trace_mat)
	trace.name = "Trace"
	trace.position = (start+finish)*0.5
	var direction := delta.normalized()
	trace.basis = Basis.looking_at(direction, Vector3.RIGHT if absf(direction.y)>0.98 else Vector3.UP)
	var width := clampf(delta.length()*0.0008,0.015,0.045)
	trace.scale = Vector3(width,width,delta.length())
	var lifetime := trace.create_tween()
	lifetime.tween_interval(0.025)
	lifetime.tween_property(trace,"scale",Vector3(width*0.1,width*0.1,delta.length()*0.03),0.055)
	lifetime.parallel().tween_property(trace,"position",finish-delta*0.015,0.055)
	lifetime.tween_callback(trace.queue_free)

func _impact(point: Vector3, normal: Vector3, actor: bool) -> void:
	var group := Node3D.new()
	group.name = "Contact"
	_world_fx.add_child(group)
	var outward := normal.normalized()
	if outward.is_zero_approx(): outward = Vector3.UP
	group.position = point + outward * 0.008
	var surface_x := outward.cross(Vector3.UP if absf(outward.y)<0.9 else Vector3.RIGHT).normalized()
	var surface_y := outward.cross(surface_x)
	var phase := _random.randf() * TAU
	var lifetime := group.create_tween().set_parallel(true)
	for n in 5:
		var angle := phase + TAU*n/5.0
		var direction := (surface_x*cos(angle)+surface_y*sin(angle)+outward*_random.randf_range(0.3,1.0)).normalized()
		var shard := _mesh(group,_unit_box,_actor_mat if actor else _spark_mat)
		shard.basis = Basis.looking_at(direction, Vector3.RIGHT if absf(direction.y)>0.98 else Vector3.UP)
		shard.scale = Vector3(0.019,0.019,0.080)
		var span := _random.randf_range(0.15,0.36)
		lifetime.tween_property(shard,"position",direction*span,0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lifetime.tween_property(shard,"scale",Vector3.ONE*0.001,0.18)
	lifetime.chain().tween_callback(group.queue_free)

func reload_started() -> void:
	_play_action("reload_open")

func reload_finished() -> void:
	_play_action("reload_close")

func empty_click() -> void:
	_play_action("empty")

func _play_action(cue: String) -> void:
	_action_voice.stream = _sound_bank[cue]
	_action_voice.play()

func clear_all() -> void:
	for voice in _shot_voices: voice.stop()
	if _action_voice: _action_voice.stop()
	if _confirm_voice: _confirm_voice.stop()
	if _marker_tween: _marker_tween.kill()
	_marker.hide()
	if is_instance_valid(_flash): _flash.free()
	for effect in _world_fx.get_children(): effect.free()

func _exit_tree() -> void:
	# The first-person world is not a descendant of this world-effects node.
	if is_instance_valid(_flash): _flash.queue_free()
