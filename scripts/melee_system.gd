extends Node3D
## Local arcade melee. Timed viewmodel poses and a swept world-space strike use
## the same active interval. World geometry and props participate in sight tests.
const HeldModel = preload("res://scripts/held_model.gd")
const REACH := 2.05
const ATTACKS := [
	{"name":"横挥", "duration":0.52, "damage":18, "from":Vector3(-26, 8,-66), "to":Vector3(-65,-38,88), "start_angle":0.52, "end_angle":-0.48},
	{"name":"回挥", "duration":0.54, "damage":20, "from":Vector3(-40,-20,62), "to":Vector3(-58,34,-72), "start_angle":-0.48, "end_angle":0.51},
	{"name":"下挥", "duration":0.66, "damage":26, "from":Vector3(24,18,-23), "to":Vector3(-95,-5,13), "start_angle":0.12, "end_angle":-0.12}
]
const REST_ROTATION := Vector3(-27.0, -5.0, -17.0)
const REST_POSITION := Vector3(0.26, -0.34, -0.56)
const WINDUP_END := 0.26
const STRIKE_END := 0.58

var asset_id := ""
var kind := "melee"
var gun = preload("res://scripts/ranged_system.gd").new()
var _focus_lost := false
var _suspended := false
var last_error := ""
var game: Node
var _hand: Node3D
var _visual: Node3D
var _overlay: CanvasLayer
var _viewport: SubViewport
var _view_camera: Camera3D
var _attack := -1
var _next_attack := 0
var _age := 0.0
var _combo_remaining := 0.0
var _ready_again := false
var _swing_hit: Dictionary = {}
var _feedback := ""
var _feedback_time := 0.0
var _riding := false

func setup(owner_game: Node) -> void:
	game = owner_game
	_overlay = CanvasLayer.new()
	_overlay.layer = 2
	game.player.camera.add_child(_overlay)
	var display := SubViewportContainer.new()
	display.stretch = true
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	display.add_child(_viewport)
	_view_camera = Camera3D.new()
	_view_camera.near = 0.035
	_viewport.add_child(_view_camera)
	_hand = Node3D.new()
	_view_camera.add_child(_hand)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -32, 0)
	light.light_energy = 0.95
	_viewport.add_child(light)
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.55
	_view_camera.environment = environment
	_overlay.hide()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(gun)
	gun.setup(game, _hand)

func equip(id: String, weapon_kind: String = "melee") -> bool:
	last_error = ""
	if weapon_kind not in ["melee", "gun"]:
		last_error = "该武器类别无法装备。"
		return false
	if not game.assets.has_asset(id) or game.assets.get_entry(id).get("kind", "") != "prop":
		last_error = "请选择导入为道具的 GLB 武器模型。"
		return false
	var model: Node3D = game.assets.make_visual(id)
	if not model:
		last_error = game.assets.last_error
		return false
	var bounds: AABB = game.assets.get_bounds(model)
	if not bounds.size.is_finite() or bounds.size.length_squared() < 0.000001:
		model.free()
		last_error = "模型没有有效的可见尺寸。"
		return false
	var prepared: Node3D
	if weapon_kind == "gun":
		prepared = gun.fit_visual(model,bounds)
	else:
		prepared = HeldModel.fit(model, bounds)
	unequip()
	_visual = prepared
	asset_id = id
	kind = weapon_kind
	_hand.add_child(_visual)
	_view_camera.fov = game.player.camera.fov
	_hand.position = REST_POSITION
	_hand.rotation_degrees = REST_ROTATION
	if kind == "gun": gun.start(prepared)
	refresh_views()
	return true

func equipped() -> bool:
	return not asset_id.is_empty()

func gun_state() -> Dictionary:
	return gun.state() if equipped() and kind == "gun" else {}

func restore_gun_state(data: Dictionary) -> bool:
	return gun.restore(data) if equipped() and kind == "gun" else data.is_empty()

func unequip() -> void:
	if kind == "gun": gun.cancel()
	kind = "melee"
	_suspended = false
	if is_instance_valid(_visual):
		_visual.free()
	_visual = null
	asset_id = ""
	_attack = -1
	_next_attack = 0
	_combo_remaining = 0
	_feedback_time = 0
	_ready_again = false
	_swing_hit.clear()
	refresh_views()

func set_riding(value: bool) -> void:
	_riding = value
	refresh_views()

func suspend_views() -> void:
	_overlay.hide()
	if kind == "gun": gun.cancel()

func refresh_views() -> void:
	var grab_model := game.player.camera.get_node_or_null("GrabViewModel") as Node3D
	if grab_model:
		grab_model.visible = not _riding and not equipped() and not game.player.third_person
	if is_instance_valid(_overlay):
		_overlay.visible = equipped() and _on_foot() and not game.player.third_person
		_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if equipped() else SubViewport.UPDATE_DISABLED

func clear_all() -> void:
	unequip()

func handle_input(event: InputEvent) -> bool:
	if not equipped() or not _on_foot(): return false
	if kind == "gun": return gun.handle_event(event)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _attack == -1:
				_start_attack()
			elif _age / float(ATTACKS[_attack].duration) >= WINDUP_END:
				_ready_again = true
		return true
	return false

func _start_attack() -> void:
	_attack = _next_attack
	_next_attack = (_next_attack + 1) % ATTACKS.size()
	_age = 0
	_swing_hit.clear()
	_ready_again = false

func _on_foot() -> bool:
	return not _riding and not _focus_lost and game.player.active and game.player.camera.current and not game.player.orbiting and not game.ui.is_open()

func _physics_process(delta: float) -> void:
	if not equipped(): return
	var on_foot := _on_foot()
	_overlay.visible = on_foot and not game.player.third_person
	if kind == "gun":
		if on_foot:
			gun.tick(delta)
		elif not _suspended:
			gun.cancel()
		_suspended = not on_foot
		return
	if not on_foot:
		# Cancel pending hits when a menu captures input, including buffered clicks.
		_attack = -1
		_next_attack = 0
		_ready_again = false
		_hand.rotation_degrees = REST_ROTATION
		_hand.position = REST_POSITION
		return
	_feedback_time = maxf(0, _feedback_time - delta)
	if _attack == -1:
		_combo_remaining = maxf(0, _combo_remaining - delta)
		if _combo_remaining == 0: _next_attack = 0
		return
	var style: Dictionary = ATTACKS[_attack]
	var old_t := _age / float(style.duration)
	_age += delta
	var t := minf(1.0, _age / float(style.duration))
	_pose(t, style)
	if t >= WINDUP_END and old_t <= STRIKE_END:
		_sample_arc(old_t, t, style)
	if t >= 1.0:
		_attack = -1
		_combo_remaining = 0.6
		if _ready_again: _start_attack()

func _pose(t: float, style: Dictionary) -> void:
	var windup: Vector3 = style.from
	var follow: Vector3 = style.to
	var center := REST_POSITION
	if t < WINDUP_END:
		var k := smoothstep(0, WINDUP_END, t)
		_hand.rotation_degrees = REST_ROTATION.lerp(windup, k)
		_hand.position = center.lerp(center + Vector3(0.10, 0.04, 0.07), k)
	elif t <= STRIKE_END:
		var k := smoothstep(WINDUP_END, STRIKE_END, t)
		_hand.rotation_degrees = windup.lerp(follow, k)
		_hand.position = (center + Vector3(0.10,0.04,0.07)).lerp(center + Vector3(-0.22,0.02,-0.20), k)
	else:
		var k := smoothstep(STRIKE_END, 1.0, t)
		_hand.rotation_degrees = follow.lerp(REST_ROTATION,k)
		_hand.position = (center + Vector3(-0.22,0.02,-0.20)).lerp(center,k)

func _sample_arc(old_t: float, t: float, style: Dictionary) -> void:
	var cam := game.player.camera as Camera3D
	var a := smoothstep(WINDUP_END, STRIKE_END, old_t)
	var b := smoothstep(WINDUP_END, STRIKE_END, t)
	# Subsample even on long physics frames, so a thin target cannot fall between ticks.
	var samples := maxi(1, ceili((b - a) / 0.04))
	var space := cam.get_world_3d().direct_space_state
	for i in samples:
		var phase := lerpf(a,b,float(i+1)/samples)
		var horizontal := lerpf(style.start_angle,style.end_angle,phase)
		var vertical := lerpf(0.18,-0.23,phase) if _attack == 2 else -0.075
		var direction := cam.global_basis * Vector3(sin(horizontal), vertical, -cos(horizontal)).normalized()
		var origin := cam.global_position
		if game.player.third_person:
			origin = game.player.global_position + Vector3.UP * (0.92 if game.player.crouching else 1.4)
		var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * REACH)
		query.exclude = [game.player.get_rid()]
		query.hit_from_inside = true
		var hit := space.intersect_ray(query)
		if hit.is_empty(): continue
		var body: Node = hit.collider
		while body and not body.has_method("take_hit"):
			body = body.get_parent()
		if body == null or _swing_hit.has(body.get_instance_id()): continue
		_swing_hit[body.get_instance_id()] = true
		if body.is_in_group("sandbox_npc"):
			body.call("take_hit", int(style.damage), game.player)
		else:
			body.call("take_hit", int(style.damage))
		_feedback = "%s命中  −%d" % [style.name,style.damage]
		_feedback_time = 0.60

func hud_text() -> String:
	if kind == "gun": return gun.status()
	if _feedback_time > 0: return _feedback
	if _attack >= 0: return str(ATTACKS[_attack].name) + "  ·  再点左键衔接"
	return "左键挥击  ·  连点衔接三段  ·  1 返回抓取工具"

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focus_lost = true
		if kind == "gun" and is_instance_valid(gun): gun.cancel()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focus_lost = false

func _exit_tree() -> void:
	if is_instance_valid(_overlay): _overlay.queue_free()
