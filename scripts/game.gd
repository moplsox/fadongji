extends Node3D
## All player-facing actions converge here; import/load prepare complete replacements first.

const Assets = preload("res://scripts/asset_store.gd")
const Saves = preload("res://scripts/save_service.gd")
const Connections = preload("res://scripts/connection_service.gd")
const UI = preload("res://scripts/sandbox_ui.gd")
const Player = preload("res://scripts/player.gd")
const FlightSystem = preload("res://scripts/flight_system.gd")
const KartSystem = preload("res://scripts/kart_system.gd")
const MeleeSystem = preload("res://scripts/melee_system.gd")
const NpcSystem = preload("res://scripts/npc_system.gd")
const Harbor = preload("res://scripts/harbor_field.gd")
const ROLE_CONFIG := "user://asset_roles.cfg"
const Builtin = preload("res://scripts/builtin.gd")

var assets = Assets.new()
var saves = Saves.new()
var connections: Node3D
var flight = FlightSystem.new()
var karts = KartSystem.new()
var melee = MeleeSystem.new()
var npcs = NpcSystem.new()
var theater = preload("res://scripts/theater.gd").new()
var avatar: Node3D
var sports: CanvasLayer
var ops: CanvasLayer
var gates: Node3D
var _punch_cooldown := 0.0
var _character_ids := {}
var model_roles := ConfigFile.new()
var ui: CanvasLayer
var player: CharacterBody3D
var map_root: Node3D
var props_root: Node3D
var current_map_id := "builtin:yard"
var playing := false
var tool := "grab"
var selected_asset := "builtin:crate"
var grabbed: RigidBody3D
var grab_distance := 3.0
var grab_local := Vector3.ZERO
var grab_basis := Basis.IDENTITY
var grab_bounds := AABB()
var grab_was_frozen := false
var grabbed_can_sleep := true
var preview: RigidBody3D
var preview_valid := false
var preview_yaw := 0.0
var preview_scale := 1.0
var preview_mode := "convex"
var placing := false
var undo_stack: Array[Dictionary] = []
var first_connection: RigidBody3D
var hinge_axis := Vector3.UP
var serial := 0
var beam: MeshInstance3D
var menu_was_open := true
var last_load_error := ""

func _ready() -> void:
	assets.configure()
	if FileAccess.file_exists(ROLE_CONFIG):
		model_roles.load(ROLE_CONFIG)
	_environment()
	props_root = Node3D.new()
	props_root.name = "Props"
	add_child(props_root)
	connections = Connections.new()
	connections.name = "Connections"
	add_child(connections)
	player = Player.new()
	player.name = "Player"
	add_child(player)
	ui = UI.new()
	add_child(ui)
	ui.setup()
	ui.action.connect(_on_action)
	for system in [flight, karts, melee, npcs, theater]:
		add_child(system)
		system.setup(self)
	avatar = _new_avatar()
	player.damaged.connect(_on_player_damaged)
	start_builtin()
	playing = false
	ui.show_main()
	if "--acceptance" in OS.get_cmdline_user_args():
		add_child(load("res://tests/acceptance.gd").new())

func _environment() -> void:
	var env := WorldEnvironment.new()
	var resource := Environment.new()
	resource.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color("33526b")
	material.sky_horizon_color = Color("b0c4c7")
	material.ground_bottom_color = Color("20313c")
	material.ground_horizon_color = Color("9aacae")
	sky.sky_material = material
	resource.sky = sky
	resource.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	resource.ambient_light_color = Color("c0d5df")
	resource.ambient_light_energy = 0.32
	resource.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = resource
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48,-30,0)
	sun.light_color = Color("ffefda")
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70
	add_child(sun)
	beam = MeshInstance3D.new()
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)

func bundled_character(filename: String) -> String:
	if filename not in ["gawr_gura.glb", "pomni-no-labels.glb"]:
		assets.last_error = "未找到随附角色 " + filename
		return ""
	var id: String = _character_ids.get(filename, "")
	if not id.is_empty() and assets.has_asset(id): return id
	var path := "res://samples/models/" + filename
	var hash_value := FileAccess.get_sha256(path)
	id = "glb_prop_" + hash_value.left(24)
	if not assets.has_asset(id): id = assets.import_glb(path, "prop")
	if not id.is_empty():
		_character_ids[filename] = id
		if not model_roles.has_section_key("roles", id):
			model_roles.set_value("roles", id, "npc")
			model_roles.save(ROLE_CONFIG)
	return id

func _new_avatar() -> Node3D:
	var body = preload("res://scripts/player_avatar.gd").new()
	body.hide()
	player.add_child(body)
	body.setup(self)
	return body

func _choose_avatar(id: String) -> bool:
	if id.is_empty() or not avatar.set_model(id):
		ui.toast(assets.last_error if id.is_empty() else avatar.last_error, true)
		return false
	_leave_vehicle()
	_set_view(true)
	ui.show_game()
	ui.toast("主角已切换为 %s  ·  V 切换视角" % assets.get_entry(id).name)
	return true

func _set_view(enabled: bool) -> void:
	player.set_third_person(enabled)
	avatar.visible = enabled and not is_riding() and not player.camera_obstructed()
	melee.refresh_views()

func _toggle_view() -> void:
	if not player.third_person and avatar.asset_id.is_empty():
		_choose_avatar(bundled_character("gawr_gura.glb"))
		return
	_set_view(not player.third_person)
	ui.toast("第三人称  ·  Q → 主角 可更换模型" if player.third_person else "第一人称")

func _open_avatar(preferred := "") -> void:
	if preferred.is_empty(): preferred = avatar.asset_id
	for sample in ["gawr_gura.glb", "pomni-no-labels.glb"]:
		var id := bundled_character(sample)
		if preferred.is_empty(): preferred = id
	ui.show_library(library_entries(), "avatar", preferred)

func library_entries() -> Array:
	var entries: Array = []
	for item in [["crate","木箱 / Crate"],["sphere","试验球 / Sphere"],["plank","长板 / Plank"],["cylinder","圆柱 / Cylinder"]]:
		entries.append({"id":"builtin:"+item[0],"name":item[1],"kind":"prop"})
	for entry in assets.entries.values():
		var view: Dictionary = entry.duplicate()
		view.role = model_roles.get_value("roles", entry.id, "prop")
		view.unarmed_only = NpcSystem.is_gura_entry(entry)
		entries.append(view)
	return entries

func has_asset(id: String) -> bool:
	return id in ["builtin:yard","builtin:crate","builtin:sphere","builtin:plank","builtin:cylinder"] or assets.has_asset(id)

func make_prop(asset_id: String, collision_mode := "convex", uniform_scale := 1.0) -> RigidBody3D:
	if asset_id.begins_with("builtin:"):
		return Builtin.prop(asset_id,collision_mode,uniform_scale)
	return assets.make_prop(asset_id,collision_mode,uniform_scale)

func spawn_prop(asset_id: String, pose: Transform3D, uniform_scale := 1.0, collision_mode := "convex", instance_id := "") -> RigidBody3D:
	var body := make_prop(asset_id,collision_mode,uniform_scale)
	if body == null: return null
	if instance_id.is_empty(): instance_id = _id("p")
	body.name = instance_id.validate_node_name()
	body.set_meta("instance_id",instance_id)
	props_root.add_child(body)
	body.global_transform = pose
	return body

func _id(prefix: String) -> String:
	serial += 1
	return "%s_%x_%d" % [prefix,Time.get_ticks_usec(),serial]

func find_body(instance_id: String) -> RigidBody3D:
	for child in props_root.get_children():
		if child.get_meta("instance_id","") == instance_id: return child
	return null

func start_builtin() -> void:
	player.health = 100
	_replace_map(Builtin.yard(),"builtin:yard")
	for item in [["crate",Vector3(-2,1,3)],["crate",Vector3(-2,2.2,3)],["sphere",Vector3(2,1,3)],["plank",Vector3(0,0.8,0)],["cylinder",Vector3(4,1,2)]]:
		spawn_prop("builtin:"+item[0],Transform3D(Basis.IDENTITY,item[1]))
	playing = true

func import_asset(path: String, kind: String) -> String:
	var role_import := kind in ["vehicle", "car", "weapon", "gun", "npc", "avatar"]
	var id: String = assets.import_glb(path, "prop" if role_import else kind, "", kind == "avatar")
	if id.is_empty():
		ui.toast(assets.last_error,true)
		return ""
	if kind == "map":
		var candidate: Node3D = assets.make_map(id)
		if candidate == null:
			ui.toast(assets.last_error,true)
			return ""
		_replace_map(candidate,id)
		playing = true
		ui.show_game()
		ui.toast("地图已导入 · 已从本机资源副本加载")
	else:
		selected_asset = id
		ui.collision_mode = assets.get_entry(id).get("suggested_collision","convex")
		if role_import:
			model_roles.set_value("roles", id, "npc" if kind == "avatar" else kind)
			model_roles.save(ROLE_CONFIG)
		if ui._mode == "theater":
			ui.show_theater(_current_stage())
			ui.toast("已加入演员库 · 请为角色选择新模型")
			return id
		if not playing:
			start_builtin()
		ui.show_library(library_entries(), kind, id)
		ui.toast("模型已加入本机资源库")
	return id

func is_riding() -> bool:
	return flight.mounted() or karts.mounted()

func _leave_vehicle() -> void:
	if flight.mounted(): flight.dismount()
	elif karts.mounted(): karts.dismount()

func _clear_world(preserve_weapon := false) -> void:
	flight.clear_all()
	karts.clear_all()
	if not preserve_weapon: melee.clear_all()
	npcs.clear_all()
	release_grab()
	_cancel_placement()
	first_connection = null
	connections.clear_all()
	for child in props_root.get_children():
		props_root.remove_child(child)
		child.queue_free()
	undo_stack.clear()

func _replace_map(candidate: Node3D, id: String, preserve_weapon := false, enter_at_spawn := true) -> void:
	_clear_world(preserve_weapon)
	tool = "grab"
	if is_instance_valid(map_root):
		remove_child(map_root)
		map_root.queue_free()
	map_root = candidate
	add_child(map_root)
	current_map_id = id
	gates = null
	if id == Harbor.ID:
		Harbor.dress(self, map_root)
		gates = preload("res://scripts/harbor_gates.gd").new()
		map_root.add_child(gates)
		gates.setup(self)
	_set_map_spawn(candidate.get_instance_id(), enter_at_spawn)

func _set_map_spawn(map_instance_id: int, enter_at_spawn: bool) -> void:
	var marker := map_root.find_child("SpawnPoint",true,false) as Node3D
	var spawn := Transform3D.IDENTITY
	if marker:
		spawn = marker.global_transform.orthonormalized()
		spawn.origin.y += 0.1
	else:
		# Unmarked maps need their collision registered before querying the floor.
		# A second map change while we wait invalidates this query.
		await get_tree().physics_frame
		if not is_instance_valid(map_root) or map_root.get_instance_id() != map_instance_id:
			return
		var bounds: AABB = assets.get_bounds(map_root)
		var found := false
		for x in [0.0,0.25,-0.25,0.5,-0.5]:
			for z in [0.0,0.25,-0.25]:
				var at := bounds.get_center() + Vector3(x*bounds.size.x,0,z*bounds.size.z)
				var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x,bounds.end.y+5,at.z),Vector3(at.x,bounds.position.y-5,at.z),1)
				var hit := get_world_3d().direct_space_state.intersect_ray(ray)
				if hit and hit.normal.dot(Vector3.UP)>0.72 and _standing_clear(hit.position+Vector3.UP*0.12):
					spawn.origin = hit.position+Vector3.UP*0.15
					found = true
					break
			if found: break
		if not found:
			spawn.origin = Vector3(bounds.get_center().x,bounds.end.y+2,bounds.get_center().z)
			ui.toast("未找到可靠落脚点；已放到地图上方，可用菜单回到出生点。",true)
	player.spawn_transform = spawn
	if enter_at_spawn and not is_riding():
		player.respawn()

func _standing_clear(at: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at+Vector3.UP*0.93
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _process(delta: float) -> void:
	if not is_instance_valid(ui): return
	var open: bool = ui.is_open() or not playing
	if open != menu_was_open:
		if open:
			release_grab()
			if preview: preview.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
		menu_was_open = open
	player.active = not open and not is_riding()
	avatar.visible = player.third_person and not is_riding() and not player.camera_obstructed()
	if player.orbiting and (not player.active or not Input.is_physical_key_pressed(KEY_ALT)):
		player.set_orbit(false)
	if player.active:
		_punch_cooldown = maxf(0.0, _punch_cooldown - delta)
		if player.third_person: avatar.update_pose(delta, player.crouching)
	if open:
		beam.visible = false
		return
	if placing:
		_update_placement()
	_update_hud()
	_draw_beam()

func _gate_press(event: InputEvent) -> bool:
	if event is InputEventKey: return event.physical_keycode == KEY_E and event.pressed and not event.echo
	return event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			if playing:
				if ui.is_open(): ui.show_game()
				elif placing: _cancel_placement()
				else: ui.show_pause()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_M and playing and gates and ui._mode in ["game","park_guide"]:
			if ui.is_open(): ui.show_game()
			else: preload("res://scripts/park_guide.gd").open(self)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_F6 and playing and not ui.is_open():
			ui.show_theater(_current_stage())
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_Q and playing and ui._mode not in ["theater", "rig_mapping", "sports"]:
			if ui.is_open(): ui.show_game()
			else: ui.show_library(library_entries())
			get_viewport().set_input_as_handled()
			return
	if ui.is_open() or not playing: return
	if flight.mounted():
		flight.handle_input(event)
		return
	if karts.mounted():
		karts.handle_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_V:
		_toggle_view()
		return
	if event is InputEventKey and event.physical_keycode == KEY_ALT and player.third_person and not placing and not is_instance_valid(grabbed):
		if not event.echo:
			player.set_orbit(event.pressed)
			if event.pressed: melee.suspend_views()
		return
	if player.orbiting:
		if event is InputEventMouseMotion: player.look(event.relative)
		return
	if gates and _gate_press(event):
		var sport: String = gates.nearby()
		if not sport.is_empty():
			get_viewport().set_input_as_handled()
			_on_action("play_sport", {"kind":sport,"actor":avatar.asset_id})
			return
	if not placing and not is_instance_valid(grabbed) and npcs.handle_social_input(event):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if karts.try_board():
			release_grab()
			_cancel_placement()
			first_connection = null
			return
	if melee.equipped() and melee.handle_input(event):
		return
	if event is InputEventMouseMotion:
		if is_instance_valid(grabbed) and Input.is_physical_key_pressed(KEY_R):
			grab_basis = Basis(Vector3.UP,-event.relative.x*0.009) * grab_basis
			grab_basis = Basis(player.camera.global_basis.x,-event.relative.y*0.009) * grab_basis
		else:
			player.look(event.relative)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and player.third_person and not melee.equipped() and not placing and not is_instance_valid(grabbed):
			_punch()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if placing: _place()
				elif tool == "grab":
					var hit := _aim()
					if hit and hit.collider is RigidBody3D: grab_body(hit.collider,hit.position)
				else: _connect_click()
			else: release_grab()
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if placing:
				preview_yaw += direction*deg_to_rad(15 if ui.angle_enabled else 3)
			else:
				grab_distance = clampf(grab_distance+direction*0.4,1.3,9)
	if event is InputEventKey and event.pressed and not event.echo:
		if melee.equipped() and event.physical_keycode not in [KEY_1, KEY_2, KEY_3]:
			return
		match event.physical_keycode:
			KEY_F: _toggle_freeze()
			KEY_DELETE,KEY_BACKSPACE: _delete_target()
			KEY_C: _copy_target()
			KEY_Z:
				if event.ctrl_pressed or event.meta_pressed: undo()
			KEY_X:
				hinge_axis = Vector3.RIGHT
				ui.toast("铰链转轴：世界 X")
			KEY_Y:
				hinge_axis = Vector3.UP
				ui.toast("铰链转轴：世界 Y")
			KEY_T:
				hinge_axis = Vector3.BACK
				ui.toast("铰链转轴：世界 Z")
			KEY_1: _set_tool("grab")
			KEY_2: _set_tool("weld")
			KEY_3: _set_tool("hinge")

func _punch() -> void:
	if _punch_cooldown > 0.0: return
	_punch_cooldown = 0.56
	avatar.trigger_punch()
	var actor := avatar
	await get_tree().create_timer(0.19).timeout
	if not is_instance_valid(actor) or actor != avatar or not player.active or ui.is_open() or melee.equipped() or is_riding(): return
	var start: Vector3 = player.global_position + Vector3.UP * (0.83 if player.crouching else 1.25)
	var query := PhysicsRayQueryParameters3D.create(start, start - player.camera.global_basis.z * 1.4, 11)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and hit.collider.is_in_group("sandbox_npc"): hit.collider.take_hit(8, player)

func _aim(distance := 12.0, mask := 3) -> Dictionary:
	var camera: Camera3D = player.camera
	var query := PhysicsRayQueryParameters3D.create(camera.global_position,camera.global_position-camera.global_basis.z*(distance + player.camera_back_distance()),mask)
	query.exclude = [player.get_rid()]
	if is_instance_valid(preview): query.exclude.append(preview.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(query)

func grab_body(body: RigidBody3D, world_hit: Vector3) -> void:
	release_grab()
	grabbed = body
	grab_distance = clampf(player.camera.global_position.distance_to(world_hit) - player.camera_back_distance(),1.3,9)
	grab_local = body.to_local(world_hit)
	grab_basis = body.global_basis.orthonormalized()
	grab_bounds = assets.get_bounds(body)
	grab_was_frozen = body.freeze
	grabbed_can_sleep = body.can_sleep
	body.can_sleep = false
	body.freeze = false
	body.sleeping = false

func release_grab() -> void:
	if is_instance_valid(grabbed):
		grabbed.sleeping = false
		_restore_sleep_later(grabbed,grabbed_can_sleep)
	grabbed = null

func _restore_sleep_later(body: RigidBody3D, allow_sleep: bool) -> void:
	# A held body may have accumulated the solver's sleep timer while resting.
	# Let gravity establish motion before enabling sleep again on release.
	for i in range(8): await get_tree().physics_frame
	if is_instance_valid(body) and body != grabbed:
		body.can_sleep = allow_sleep

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(grabbed): return
	if ui.is_open():
		release_grab()
		return
	var camera: Camera3D = player.camera
	var target: Vector3 = camera.global_position-camera.global_basis.z*(grab_distance + player.camera_back_distance())
	# Shorten the anchor at static occluders; continuous collision and capped PD force
	# let the solver handle the body volume and neighbouring dynamic props.
	var wall := PhysicsRayQueryParameters3D.create(camera.global_position,target,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(wall)
	var desired := target-grabbed.global_basis*grab_local
	if hit:
		# Keep the complete visible volume clear of the blocking plane instead of
		# continuously pressing the grab anchor (which may lie inside the model).
		var minimum := INF
		for i in range(8):
			minimum = minf(minimum,(grabbed.global_basis*grab_bounds.get_endpoint(i)).dot(hit.normal))
		var clearance: float = (desired-hit.position).dot(hit.normal)+minimum
		if clearance < 0.06: desired += hit.normal*(0.06-clearance)
	var error := desired-grabbed.global_position
	if error.length()>6.5:
		release_grab()
		ui.toast("抓取已松开：目标距离过远")
		return
	var acceleration := (error*48.0-grabbed.linear_velocity*12.0).limit_length(75)
	grabbed.apply_central_force(acceleration*grabbed.mass)
	var difference := (grab_basis*grabbed.global_basis.inverse()).get_rotation_quaternion().normalized()
	if difference.w<0: difference = -difference
	var angle := difference.get_angle()
	var axis := difference.get_axis()
	if axis.is_finite() and is_finite(angle):
		var torque := (axis*angle*22.0-grabbed.angular_velocity*7.0).limit_length(38.0)
		grabbed.apply_torque(torque*grabbed.mass)
	grabbed.linear_velocity = grabbed.linear_velocity.limit_length(12)
	grabbed.angular_velocity = grabbed.angular_velocity.limit_length(9)

func _draw_beam() -> void:
	beam.visible = is_instance_valid(grabbed)
	if not beam.visible: return
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("6ce6d1")
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,material)
	var origin: Vector3 = player.camera.to_global(Vector3(0.36,-0.3,-0.95))
	if player.third_person:
		origin = player.to_global(Vector3(0.25, 0.85 if player.crouching else 1.2, -0.36))
	mesh.surface_add_vertex(origin)
	mesh.surface_add_vertex(grabbed.to_global(grab_local))
	mesh.surface_end()
	beam.mesh = mesh

func _target_body() -> RigidBody3D:
	if is_instance_valid(grabbed): return grabbed
	var hit := _aim()
	return hit.collider as RigidBody3D if hit else null

func _toggle_freeze() -> void:
	var body := _target_body()
	if not body: return
	var before: bool = body.freeze
	if body == grabbed: release_grab()
	body.freeze = not before
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = false
	_push_undo({"op":"freeze","id":body.get_meta("instance_id"),"value":before})
	ui.toast("已冻结" if body.freeze else "已解冻")

func _copy_target() -> void:
	var body := _target_body()
	if not body: return
	selected_asset = body.get_meta("asset_id")
	ui.scale_value = body.get_meta("asset_scale",1.0)
	ui.collision_mode = body.get_meta("collision_mode","convex")
	preview_yaw = body.rotation.y
	begin_placement(selected_asset)

func _delete_target() -> void:
	var body := _target_body()
	if not body: return
	var record := _prop_record(body)
	var removed: Array = connections.remove_for_prop(record.instance_id)
	if body == grabbed: release_grab()
	if body == first_connection: first_connection = null
	props_root.remove_child(body)
	body.queue_free()
	_push_undo({"op":"delete","prop":record,"connections":removed})
	ui.toast("已删除 · Ctrl/Cmd + Z 撤销")

func _push_undo(record: Dictionary) -> void:
	undo_stack.append(record)
	if undo_stack.size()>64: undo_stack.pop_front()

func undo() -> void:
	if undo_stack.is_empty():
		ui.toast("暂无可撤销的建造操作")
		return
	release_grab()
	var record: Dictionary = undo_stack.pop_back()
	match record.op:
		"spawn":
			var body := find_body(record.id)
			if body:
				connections.remove_for_prop(record.id)
				props_root.remove_child(body)
				body.queue_free()
		"delete":
			_restore_prop(record.prop)
			for link in record.connections: _restore_connection(link)
		"freeze":
			var body := find_body(record.id)
			if body:
				body.freeze = record.value
				body.sleeping = false
		"connection": connections.remove_connection(record.id)
	ui.toast("已撤销最近的建造操作")

func begin_placement(id: String) -> void:
	_leave_vehicle()
	melee.unequip()
	release_grab()
	_cancel_placement()
	selected_asset = id
	preview_scale = ui.scale_value
	preview_mode = ui.collision_mode
	preview = make_prop(id,preview_mode,preview_scale)
	if not preview:
		ui.toast(assets.last_error,true)
		return
	preview.set_meta("placement_bounds",assets.get_bounds(preview))
	preview.freeze = true
	preview.collision_layer = 0
	preview.collision_mask = 0
	add_child(preview)
	placing = true
	ui.show_game()

func _cancel_placement() -> void:
	if is_instance_valid(preview):
		remove_child(preview)
		preview.queue_free()
	preview = null
	placing = false

func _update_placement() -> void:
	if not is_instance_valid(preview): return
	preview.visible = true
	var hit := _aim(12)
	preview_valid = not hit.is_empty()
	var basis := Basis(Vector3.UP,preview_yaw)
	var bounds: AABB = preview.get_meta("placement_bounds")
	var point: Vector3 = hit.position if hit else player.camera.global_position-player.camera.global_basis.z*(4 + player.camera_back_distance())
	var normal: Vector3 = hit.normal if hit else Vector3.UP
	var min_dot := INF
	for i in range(8):
		min_dot = minf(min_dot,(basis*bounds.get_endpoint(i)).dot(normal))
	var origin := point-normal*min_dot+normal*0.012
	if ui.grid_enabled:
		# Snap tangential coordinates while retaining the exact support plane.
		var snapped := origin.snapped(Vector3.ONE*0.25)
		origin = snapped+normal*(origin-snapped).dot(normal)
	preview.global_transform = Transform3D(basis,origin)
	if preview_valid:
		for child in preview.get_children():
			if child is CollisionShape3D and child.shape:
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = child.shape
				query.transform = preview.global_transform*child.transform
				query.collision_mask = 7
				query.exclude = [preview.get_rid()]
				query.margin = 0.001
				if not get_world_3d().direct_space_state.intersect_shape(query,1).is_empty():
					preview_valid = false
					break
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.2,0.95,0.78,0.38) if preview_valid else Color(1,0.28,0.22,0.4)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for child in preview.find_children("*","MeshInstance3D",true,false):
		child.material_override = material

func _place() -> void:
	if not preview_valid:
		ui.toast("此处重叠或没有支撑表面，请调整位置。",true)
		return
	var body := spawn_prop(selected_asset,preview.global_transform,preview_scale,preview_mode)
	if body:
		_push_undo({"op":"spawn","id":body.get_meta("instance_id")})
		ui.toast("已放置 · 可继续放置，Esc 结束")

func _set_tool(value: String) -> void:
	_leave_vehicle()
	melee.unequip()
	release_grab()
	_cancel_placement()
	first_connection = null
	tool = value

func _connect_click() -> void:
	var hit := _aim()
	if not hit or not hit.collider is RigidBody3D:
		ui.toast("请瞄准两个不同的道具")
		return
	var body: RigidBody3D = hit.collider
	if not is_instance_valid(first_connection):
		first_connection = body
		ui.toast("已选第一个道具；瞄准第二个，在连接点点击。")
		return
	if first_connection == body:
		ui.toast("第二个道具需要与第一个不同")
		return
	var result: Dictionary = connections.connect_props(first_connection,body,tool,hit.position,hinge_axis)
	first_connection = null
	if result:
		_push_undo({"op":"connection","id":result.id})
		ui.toast("焊接完成" if tool == "weld" else "铰链完成 · X / Y / T 切换转轴")
	else: ui.toast(connections.last_error,true)

func _update_hud() -> void:
	var spread: float = melee.gun.dispersion() if melee.kind == "gun" and not is_riding() else 0.0
	ui.set_reticle_spread(spread, player.camera.fov)
	var status := "生命 %d  ·  %d 道具 / %d 连接" % [player.health, props_root.get_child_count(), connections.records.size()]
	if flight.mounted():
		ui.set_hud("飞行 / FLIGHT", flight.hud_text(), status)
		return
	if karts.mounted():
		ui.set_hud("汽车 / CAR", karts.hud_text(), status)
		return
	if player.orbiting:
		ui.set_hud("环视", "松开 Alt / Option 回到肩后视角", status)
		return
	if gates:
		var sport: String = gates.nearby()
		if not sport.is_empty():
			ui.set_hud("球场入口", "单击左键或按 E   ·   参加" + gates.TITLES[sport], status)
			return
	var social_hint: String = npcs.social_hint()
	if not social_hint.is_empty() and not placing and not is_instance_valid(grabbed):
		ui.set_hud("互动 / SOCIAL", social_hint, status)
		return
	var boarding_hint := "E 上车" if karts.nearby() else ""
	if melee.equipped():
		var hint: String = melee.hud_text()
		if not boarding_hint.is_empty():
			hint = boarding_hint if hint.is_empty() else boarding_hint + "   ·   " + hint
		if melee.kind == "gun":
			var counter := "弹匣  %02d     备用  %02d" % [melee.gun.ammo, melee.gun.reserve]
			ui.set_hud("枪械 / GUN", hint, status, counter)
		else:
			ui.set_hud("武器 / MELEE", hint, status)
		return
	var hint := ""
	var hit := _aim()
	if placing:
		hint = "左键放置 · 滚轮旋转 · Esc 结束" if preview_valid else "无法放置 · 避免重叠并瞄准支撑表面"
	elif is_instance_valid(grabbed): hint = "松开左键释放 · 滚轮调距 · 按住 R + 鼠标旋转 · F 冻结"
	elif tool in ["weld","hinge"]:
		hint = "点击第二个道具的连接点" if is_instance_valid(first_connection) else "点击第一个道具"
	elif hit and hit.collider is RigidBody3D:
		hint = "按住左键抓取 · F 冻结/解冻 · C 复制 · Delete 删除"
	var title: String = {"grab":"抓取器 / GRAB","weld":"焊接 / WELD","hinge":"铰链 / HINGE"}.get(tool,"抓取器")
	ui.set_hud(title, boarding_hint if not boarding_hint.is_empty() and not placing else hint, status, "", player.third_person)

func _current_stage() -> Node:
	if is_instance_valid(sports) and sports.directing: return sports.world.theater
	return theater

func _on_action(action: String,payload: Dictionary) -> void:
	match action:
		"new_builtin":
			start_builtin()
			ui.show_game()
		"resume":
			if is_instance_valid(sports) and sports.directing: sports.close_editor()
			elif playing: ui.show_game()
			else: ui.show_main()
		"open_avatar": _open_avatar(payload.get("id", ""))
		"rig_mapping":
			if payload.id.is_empty(): return
			ui._clear_page("rig_mapping")
			var editor = load("res://scripts/rig_mapping_ui.gd").new()
			ui._page.add_child(editor)
			editor.setup(ui, self, payload.id)
		"choose_avatar": _choose_avatar(payload.id)
		"explore_park":
			if current_map_id == Harbor.ID and playing:
				ui.show_game()
			else:
				var id := import_asset("res://assets/maps/harbor_sports.glb","map")
				if not id.is_empty():
					ui.toast("走进球场光圈，单击左键参赛    ·    M 海港导览    ·    F6 小剧场")
		"arc_ops":
			if is_instance_valid(ops) or is_instance_valid(sports): return
			ops = preload("res://scripts/ops/entry.gd").new()
			add_child(ops)
			ops.start(self)
		"sports": ui.show_sports(self)
		"play_sport":
			if is_instance_valid(sports) or payload.kind not in ["futsal","volleyball"]: return
			var id: String = payload.actor
			if id == "sample:gura": id = ""
			if id == "sample:pomni":
				id = bundled_character("pomni-no-labels.glb")
				if id.is_empty():
					ui.toast(assets.last_error,true)
					return
			sports = preload("res://scripts/sports.gd").new()
			add_child(sports)
			sports.start(self,payload.kind,id)
		"theater": ui.show_theater(_current_stage())
		"theater_play":
			if _current_stage().play(payload.script, payload.get("record", false)):
				melee.suspend_views()
			else: ui.toast(_current_stage().last_error, true)
		"library": ui.show_library(library_entries())
		"import_map": ui.show_import("map")
		"import_prop": ui.show_import("prop")
		"import_file": import_asset(payload.path,payload.kind)
		"select_asset":
			selected_asset = payload.id
			_set_preview_ui(selected_asset)
		"place_asset": begin_placement(payload.id)
		"tool":
			_set_tool(payload.tool)
			ui.show_game()
		"orient_asset": _orient_asset(payload)
		"summon_vehicle", "summon_car":
			if flight.fleet.size() + karts.fleet.size() >= Saves.MAX_VEHICLES:
				ui.toast("场内最多同时停放 %d 辆载具" % Saves.MAX_VEHICLES, true)
				return
			var vehicle_system: Node = karts if action == "summon_car" else flight
			if vehicle_system.summon(payload.id):
				release_grab()
				_cancel_placement()
				first_connection = null
				ui.show_game()
				ui.toast("汽车已就位，靠近后按 E 上车" if action == "summon_car" else "载具已就位，跳到背上登乘")
			else: ui.toast(vehicle_system.last_error, true)
		"equip_weapon", "equip_gun":
			_leave_vehicle()
			release_grab()
			_cancel_placement()
			first_connection = null
			var kind := "gun" if action == "equip_gun" else "melee"
			if melee.equip(payload.id, kind):
				ui.show_game()
				ui.toast("已装备 · 左键开火，R 装填" if kind == "gun" else "武器已装备，左键挥击")
			else: ui.toast(melee.last_error,true)
		"unequip_weapon":
			_set_tool("grab")
			ui.show_game()
		"spawn_npc":
			if npcs.spawn_npc(payload.id,payload.get("weapon_id","")):
				ui.show_game()
				ui.toast("NPC 已加入  ·  靠近后 E 交谈，B 邀请打排球")
			else: ui.toast(npcs.last_error,true)
		"import_motion_file":
			var ok: bool = npcs.import_motion(payload.path, payload.id, payload.slot)
			ui.toast("动作已载入" if ok else npcs.last_error, not ok)
		"respawn":
			_leave_vehicle()
			release_grab()
			player.respawn()
			ui.show_game()
		"save", "save_new":
			if not playing: return
			var slot: Dictionary = saves.create_save(str(payload.get("name","")), serialize_world())
			if slot.is_empty():
				ui.toast(saves.last_error, true)
			else:
				ui.show_saves(saves.list_saves(), true, slot.path)
				ui.toast("已新建存档「%s」" % slot.name)
		"save_overwrite":
			if not playing: return
			var path := str(payload.get("path",""))
			if saves.overwrite_save(path, serialize_world()):
				ui.show_saves(saves.list_saves(), true, path)
				ui.toast("已覆盖选中存档，上一版已备份")
			else: ui.toast(saves.last_error, true)
		"open_saves": ui.show_saves(saves.list_saves(), playing)
		"load": load_world(payload.path)
		"back_pause":
			if playing: ui.show_pause()
			else: ui.show_main()
		"main_menu":
			playing = false
			ui.show_main()
		"quit": get_tree().quit()

func _orient_asset(payload: Dictionary) -> void:
	var id: String = payload.id
	var prior: Array = assets.get_entry(id).get("orientation_quarters", [0,0,0])
	var turns := Vector3i(int(prior[0]), int(prior[1]), int(prior[2]))
	match str(payload.axis):
		"x": turns.x = (turns.x + 1) % 4
		"y": turns.y = (turns.y + 1) % 4
		"z": turns.z = (turns.z + 1) % 4
		"reset": turns = Vector3i.ZERO
	if assets.set_orientation(id, turns):
		_set_preview_ui(id)
		ui.toast("朝向已保存，将用于新实例和下次读档")
	else: ui.toast(assets.last_error,true)

func _on_player_damaged(amount: float) -> void:
	if player.health <= 0:
		_leave_vehicle()
		release_grab()
		npcs.forget_target(player)
		player.health = 100
		player.respawn()
		ui.toast("生命耗尽，已回到出生点",true)
	else:
		ui.toast("受击 −%d · 剩余生命 %d" % [roundi(amount), player.health],true)

func _set_preview_ui(id: String) -> void:
	selected_asset = id
	# Visual-only preview also works for models whose source units need a large
	# scale correction before a valid dynamic collision can be built.
	var node: Node3D
	if id.begins_with("builtin:"): node = Builtin.prop(id,ui.collision_mode,1.0)
	elif ui._library_role in ["avatar","npc"]: node = assets.character_source(id)
	else: node = assets.make_visual(id)
	if node:
		node.set_meta("asset_id",id)
		node.set_meta("preview_bounds",assets.get_bounds(node))
		if node is RigidBody3D:
			node.freeze = true
			node.collision_layer = 0
			node.collision_mask = 0
		ui.set_preview(node)
	else:
		ui.toast(assets.last_error,true)

func _vec(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

func _v(value: Array) -> Vector3:
	return Vector3(value[0],value[1],value[2])

func _prop_record(body: RigidBody3D) -> Dictionary:
	return {"instance_id":body.get_meta("instance_id"),"asset_id":body.get_meta("asset_id"),"position":_vec(body.position),"rotation":_vec(body.rotation),"scale":body.get_meta("asset_scale",1.0),"frozen":body.freeze,"collision_mode":body.get_meta("collision_mode","convex")}

func serialize_world() -> Dictionary:
	var props: Array = []
	for body in props_root.get_children(): props.append(_prop_record(body))
	# Resolve current joint anchors from body A rather than using stale world positions.
	var links: Array = connections.records.duplicate(true)
	for record in links:
		var a := find_body(record.a)
		if a and record.has("local_anchor"):
			record.position = _vec(a.to_global(_v(record.local_anchor)))
			if record.has("local_axis"): record.axis = _vec((a.global_basis*_v(record.local_axis)).normalized())
	return {
		"version": 2, "map_id": current_map_id, "props": props, "connections": links,
		"vehicles": flight.snapshot(), "cars": karts.snapshot(), "npcs": npcs.snapshot(),
		"equipped_weapon": melee.asset_id, "weapon_kind": melee.kind, "gun_state": melee.gun_state(),
		"player": {"health":player.health,"position":_vec(player.global_position),"yaw":player.rotation.y,"pitch":player.pitch,
			"avatar_id":avatar.asset_id,"third_person":player.third_person,"crouching":player.crouching}
	}

func save_world(slot: String) -> bool:
	var success: bool = saves.write_save(slot,serialize_world())
	ui.toast("已安全保存："+slot if success else saves.last_error,not success)
	return success

func _restore_prop(record: Dictionary, parent: Node3D = null) -> RigidBody3D:
	var body := make_prop(record.asset_id,record.get("collision_mode","convex"),record.scale)
	if not body: return null
	body.set_meta("instance_id",record.instance_id)
	body.name = str(record.instance_id).validate_node_name()
	(parent if parent else props_root).add_child(body)
	body.transform = Transform3D(Basis.from_euler(_v(record.rotation)),_v(record.position))
	body.freeze = record.frozen
	return body

func _restore_connection(record: Dictionary) -> bool:
	var a := find_body(record.a)
	var b := find_body(record.b)
	if not a or not b: return false
	var position: Vector3 = a.to_global(_v(record.local_anchor)) if record.has("local_anchor") else _v(record.position)
	var axis: Vector3 = (a.global_basis*_v(record.local_axis)).normalized() if record.has("local_axis") else _v(record.axis)
	return not connections.connect_props(a,b,record.type,position,axis,record.id).is_empty()

func load_world(path: String) -> bool:
	var data: Dictionary = saves.read_save(path,has_asset,npcs.is_unarmed_only)
	if data.is_empty():
		last_load_error = saves.last_error
		ui.toast(last_load_error,true)
		return false
	# Prepare every asset and body off-tree before committing to the new scene.
	var candidate: Node3D = Builtin.yard() if data.map_id == "builtin:yard" else assets.make_map(data.map_id)
	if not candidate:
		last_load_error = "地图无法恢复："+data.map_id+" · "+assets.last_error
		ui.toast(last_load_error,true)
		return false
	var prepared := Node3D.new()
	for record in data.props:
		if not _restore_prop(record,prepared):
			candidate.free()
			prepared.free()
			last_load_error = "道具无法恢复："+record.asset_id+" · "+assets.last_error
			ui.toast(last_load_error,true)
			return false
	# Build the optional systems while the active scene is still intact. Never
	# let a missing skeleton or an unusable vehicle destroy the player's scene.
	var next_npcs = NpcSystem.new()
	var next_flight = FlightSystem.new()
	var next_karts = KartSystem.new()
	for system in [next_npcs, next_flight, next_karts]:
		add_child(system)
		system.setup(self)
	var air_records: Array = data.vehicles
	var car_records: Array = data.cars
	var pilot := _detach_saved_rider(air_records)
	var driver := _detach_saved_rider(car_records)
	var ok: bool = next_npcs.restore(data.npcs) and next_flight.restore(air_records) and next_karts.restore(car_records)
	var next_avatar := _new_avatar()
	var weapon_id: String = data.equipped_weapon
	var role_error: String = next_npcs.last_error + next_flight.last_error + next_karts.last_error
	if ok and not data.player.avatar_id.is_empty():
		ok = next_avatar.set_model(data.player.avatar_id)
		if not ok: role_error = "主角 " + data.player.avatar_id + " · " + next_avatar.last_error
	if ok and not weapon_id.is_empty():
		ok = melee.equip(weapon_id, data.weapon_kind)
		if ok and data.weapon_kind == "gun": ok = melee.restore_gun_state(data.gun_state)
		role_error = melee.last_error
	if not ok:
		next_avatar.free()
		next_npcs.free()
		next_flight.free()
		next_karts.free()
		prepared.free()
		candidate.free()
		last_load_error = "无法恢复场景：" + role_error
		ui.toast(last_load_error,true)
		return false
	_replace_map(candidate,data.map_id,not weapon_id.is_empty(),false)
	npcs.free()
	flight.free()
	karts.free()
	avatar.free()
	avatar = next_avatar
	npcs = next_npcs
	flight = next_flight
	karts = next_karts
	if pilot >= 0: flight.resume_rider(pilot)
	elif driver >= 0: karts.resume_rider(driver)
	for body in prepared.get_children():
		prepared.remove_child(body)
		props_root.add_child(body)
	prepared.free()
	for record in data.connections:
		if not _restore_connection(record):
			last_load_error = connections.last_error
			ui.toast("连接恢复失败："+last_load_error,true)
			return false
	playing = true
	ui.show_game()
	player.health = int(data.player.get("health", 100))
	if not is_riding(): _restore_saved_player(data.player)
	player.set_crouching(data.player.crouching)
	_set_view(data.player.third_person)
	ui.toast("存档已恢复 · 地图、道具及连接已重建")
	return true

# Stage parked vehicles first. Their cameras take control only after the
# complete save has been validated and the new map is active.
func _detach_saved_rider(records: Array) -> int:
	for index in records.size():
		if records[index].ridden:
			records[index].ridden = false
			return index
	return -1

func _restore_saved_player(data: Dictionary) -> void:
	# The saved pose is authoritative as soon as load_world returns.
	player.global_transform = Transform3D(Basis(Vector3.UP, float(data.yaw)), _v(data.position))
	player.pitch = data.pitch
	player.camera.rotation.x = data.pitch
	player.velocity = Vector3.ZERO

