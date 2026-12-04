extends Node3D
## Owns drivable ground vehicles, boarding and the two driving cameras.
const Car = preload("res://scripts/ground_car.gd")
const CAPACITY := 8

var game: Node
var fleet: Array[Car] = []
var car: Car
var camera: Camera3D
var last_error := ""
var _look_yaw := 0.0
var _look_pitch := 0.0
var _look_timer := 0.0
var _player_mask := 3
var _player_layer := 4

func setup(owner_game: Node) -> void:
	game = owner_game
	camera = Camera3D.new()
	camera.name = "DrivingCamera"
	camera.near = 0.035
	camera.far = 1200
	add_child(camera)
	camera.current = false

func mounted() -> bool:
	return is_instance_valid(car)

func _fail(message: String) -> bool:
	last_error = message
	return false

func _new_car(id: String) -> Car:
	var visual: Node3D = game.assets.make_visual(id)
	if not visual:
		last_error = game.assets.last_error
		return null
	var result := Car.new()
	if not result.fit_model(id,visual,game.assets.get_bounds(visual),game.assets.get_entry(id).get("sha256","")):
		result.free()
		last_error = "汽车模型没有可用的三维尺寸。"
		return null
	return result

func summon(id: String) -> bool:
	last_error = ""
	if fleet.size() >= CAPACITY: return _fail("已达到本场景的 8 辆汽车上限。")
	var vehicle := _new_car(id)
	if not vehicle: return false
	var yaw: float = game.player.rotation.y
	var heading := Basis(Vector3.UP,yaw)
	var space := get_world_3d().direct_space_state
	for offset in [Vector3(0,0,-3.5),Vector3(3.1,0,-1),Vector3(-3.1,0,-1),Vector3(0,0,3.5)]:
		var near_pos: Vector3 = game.player.global_position + heading * offset
		var ray := PhysicsRayQueryParameters3D.create(near_pos+Vector3.UP*2, near_pos-Vector3.UP*7, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.92: continue
		var position_on_floor: Vector3 = hit.position + Vector3.UP * 0.075
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = vehicle.hull
		query.transform = Transform3D(heading, position_on_floor + Vector3.UP * vehicle.hull.size.y * 0.5)
		query.collision_mask = 15
		if not space.intersect_shape(query,1).is_empty(): continue
		vehicle.yaw = yaw
		vehicle.transform = Transform3D(heading,position_on_floor)
		add_child(vehicle)
		fleet.append(vehicle)
		return true
	vehicle.free()
	return _fail("附近没有足够宽的平地，请换一个位置召唤汽车。")

func _nearest() -> Car:
	if mounted() or game.flight.mounted(): return null
	var chosen: Car
	var distance := 3.85
	var space := get_world_3d().direct_space_state
	for vehicle in fleet:
		var dst: float = game.player.global_position.distance_to(vehicle.global_position)
		if dst >= distance: continue
		var ray := PhysicsRayQueryParameters3D.create(game.player.camera.global_position, vehicle.to_global(vehicle.eye), 11, [vehicle.get_rid(),game.player.get_rid()])
		if not space.intersect_ray(ray).is_empty(): continue
		distance = dst
		chosen = vehicle
	return chosen

func nearby() -> bool:
	return _nearest() != null

func try_board() -> bool:
	var vehicle := _nearest()
	if not vehicle: return false
	_board(vehicle)
	return true

func _board(vehicle: Car) -> void:
	car = vehicle
	game.release_grab()
	_player_mask = game.player.collision_mask
	_player_layer = game.player.collision_layer
	game.player.collision_mask = 0
	game.player.collision_layer = 0
	game.player.velocity = Vector3.ZERO
	game.player.active = false
	game.melee.set_riding(true)
	_reset_look()
	_update_camera(0,true)
	camera.current = true

func _reset_look() -> void:
	_look_pitch = 0
	_look_yaw = 0
	_look_timer = 0

func _exit_position() -> Variant:
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.31
	capsule.height = 1.77
	var side := car.hull.size.x*0.5 + 0.65
	var end := car.hull.size.z*0.5 + 0.65
	for local in [Vector3(side,0,0),Vector3(-side,0,0),Vector3(0,0,end),Vector3(0,0,-end),Vector3.UP*(car.hull.size.y+0.1)]:
		var point := car.to_global(local)
		var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*0.6,point-Vector3.UP*1.5,3)
		var ground := space.intersect_ray(ray)
		if not ground.is_empty(): point.y = ground.position.y + 0.08
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform.origin = point + Vector3.UP * 0.9
		query.collision_mask = 11
		if space.intersect_shape(query,1).is_empty(): return point
	return null

func dismount(require_space := false) -> void:
	if not mounted(): return
	var point = _exit_position()
	if point == null and require_space:
		game.ui.toast("两侧没有下车空间，请将车开到开阔处。",true)
		return
	game.player.global_position = point if point != null else car.global_position+Vector3.UP*(car.hull.size.y+0.1)
	game.player.rotation = Vector3(0,car.yaw,0)
	game.player.pitch = 0.0
	game.player.camera.rotation = Vector3.ZERO
	game.player.velocity = Vector3.ZERO
	game.player.collision_mask = _player_mask
	game.player.collision_layer = _player_layer
	game.player.camera.current = true
	game.player.active = game.playing and not game.ui.is_open()
	car = null
	game.melee.set_riding(false)

func handle_input(event: InputEvent) -> bool:
	if not mounted() or game.ui.is_open(): return false
	if event is InputEventMouseMotion:
		_look_yaw = clampf(_look_yaw-event.relative.x*0.003, -1.5, 1.5)
		_look_pitch = clampf(_look_pitch-event.relative.y*0.0025,-0.6,0.72)
		_look_timer = 1.25
		return true
	if event is InputEventKey:
		if event.physical_keycode in [KEY_ESCAPE, KEY_Q]: return false
		if event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_E: dismount(true)
				KEY_V:
					car.first_person = not car.first_person
					_reset_look()
					_update_camera(0,true)
		return true
	return event is InputEventMouseButton

func _physics_process(delta: float) -> void:
	if not game or not game.playing or game.ui.is_open(): return
	for vehicle in fleet.duplicate():
		if vehicle.global_position.y < -45:
			if vehicle == car:
				dismount()
				game.player.respawn()
			_remove(vehicle)
		elif vehicle == car:
			var throttle := float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
			var steer := float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A))
			vehicle.drive(delta,throttle,steer,Input.is_physical_key_pressed(KEY_SPACE))
			_update_camera(delta)
		else:
			vehicle.drive(delta,0,0,true)

func _update_camera(delta: float, snap := false) -> void:
	game.player.global_position = car.to_global(car.eye)
	_look_timer = maxf(0,_look_timer-delta)
	if _look_timer <= 0 and absf(car.speed)>1.0:
		_look_yaw = move_toward(_look_yaw,0,delta*1.7)
		_look_pitch = move_toward(_look_pitch,0,delta*1.3)
	var car_frame := car.global_basis.orthonormalized()
	var gaze := car_frame * Basis(Vector3.UP,_look_yaw) * Basis(Vector3.RIGHT,_look_pitch)
	if car.first_person:
		camera.global_transform = Transform3D(gaze*Basis(Vector3.RIGHT,-0.07),car.to_global(car.eye))
	else:
		var target := car.global_position + car_frame.y*(car.eye.y*0.8)
		var wanted := target + gaze.z*(car.dimensions.z*0.78+2.2) + Vector3.UP*(car.eye.y*0.5+1.05)
		var ray := PhysicsRayQueryParameters3D.create(target,wanted,3,[car.get_rid()])
		var obstruction := get_world_3d().direct_space_state.intersect_ray(ray)
		if obstruction:
			wanted = obstruction.position + obstruction.normal*0.14
		# In clear space, horizontal movement and turning ease into the chase frame.
		camera.global_position = wanted if snap or obstruction else camera.global_position.lerp(wanted,1.0-exp(-delta*14.0))
		var safe_ray := PhysicsRayQueryParameters3D.create(target,camera.global_position,3,[car.get_rid()])
		var near_wall := get_world_3d().direct_space_state.intersect_ray(safe_ray)
		if near_wall: camera.global_position = near_wall.position + near_wall.normal*0.14
		var look_point := target-gaze.z*0.9
		if camera.global_position.distance_squared_to(look_point) > 0.001: camera.look_at(look_point,Vector3.UP)
	camera.fov = (79.0 if car.first_person else 66.0) + absf(car.speed)*0.30

func hud_text() -> String:
	if not mounted(): return ""
	return "%s   %d km/h   ·   %s" % ["车内" if car.first_person else "追尾", roundi(absf(car.speed)*3.6), "倒车" if car.speed < -0.1 else "前进"]

func _remove(vehicle: Car) -> void:
	fleet.erase(vehicle)
	remove_child(vehicle)
	vehicle.queue_free()

func clear_all() -> void:
	dismount()
	for vehicle in fleet.duplicate(): _remove(vehicle)

func snapshot() -> Array:
	var entries := []
	for vehicle in fleet:
		entries.append({"asset_id":vehicle.asset_id,"position":game._vec(vehicle.position),"yaw":vehicle.yaw,"speed":vehicle.speed,"velocity":game._vec(vehicle.velocity),"first_person":vehicle.first_person,"ridden":vehicle==car})
	return entries

func restore(entries: Array) -> bool:
	# SaveService validates all numeric fields and rider uniqueness before staging.
	if entries.size() > CAPACITY: return _fail("存档汽车数量超限。")
	var prepared: Array[Car] = []
	var rider: Car
	for entry in entries:
		var vehicle := _new_car(entry.asset_id)
		if not vehicle:
			for previous in prepared: previous.free()
			return false
		vehicle.position = game._v(entry.position)
		vehicle.yaw = wrapf(entry.yaw,-PI,PI)
		vehicle.rotation.y = vehicle.yaw
		vehicle.velocity = game._v(entry.velocity)
		vehicle.speed = clampf(entry.speed,-Car.REVERSE_SPEED,Car.TOP_SPEED)
		vehicle.first_person = entry.first_person
		prepared.append(vehicle)
		if entry.ridden: rider = vehicle
	clear_all()
	for vehicle in prepared:
		add_child(vehicle)
		fleet.append(vehicle)
	if rider: _board(rider)
	return true

func resume_rider(index: int) -> void:
	if not mounted() and index >= 0 and index < fleet.size(): _board(fleet[index])
