extends CharacterBody3D
## Grounded arcade kart. All acceleration, coasting, steering and collisions run on physics ticks.
const Fit = preload("res://scripts/model_fit.gd")
const CANDY_SHA := "92e065e55b5ffd77faccbec82700932761782c9cfb28f18c0c86e9d2780925bf"
const TOP_SPEED := 18.0
const REVERSE_SPEED := 5.0

var asset_id := ""
var speed := 0.0
var yaw := 0.0
var first_person := false
var steering := 0.0
var eye: Vector3
var dimensions: Vector3
var hull: BoxShape3D
var wheel_pivots: Array[Node3D] = []
var wheel_spin := 0.0
var road_normal := Vector3.UP

func fit_model(id: String, visual: Node3D, bounds: AABB, digest: String) -> bool:
	var span := maxf(bounds.size.z, bounds.size.x)
	if not bounds.size.is_finite() or span < 0.001 or bounds.size.y < 0.0001:
		visual.free()
		return false
	asset_id = id
	var candy := digest == CANDY_SHA
	var factor := minf(3.45 / span, 2.15 / bounds.size.y)
	dimensions = bounds.size * factor
	var placement := Node3D.new()
	add_child(placement)
	placement.rotation.y = PI if candy else 0.0
	placement.scale = Vector3.ONE * factor
	placement.position = -(placement.basis * Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z))
	placement.add_child(visual)
	# For user models, Blender authors may put a DriverEye empty at the actual eye point.
	var marker := visual.find_child("DriverEye", true, false) as Node3D
	eye = Vector3(0.0, clampf(dimensions.y * 0.84, 0.45, 1.7), dimensions.z * 0.13)
	if marker:
		eye = Fit.local_to_root(marker, self).origin
	elif candy:
		eye = placement.transform * Vector3(0, 1.40, -0.38)
	if candy: _rig_wheels(visual)
	collision_layer = 2
	collision_mask = 11
	floor_snap_length = 0.38
	floor_max_angle = deg_to_rad(42)
	floor_constant_speed = true
	safe_margin = 0.012
	hull = BoxShape3D.new()
	hull.size = Vector3(maxf(0.35,dimensions.x * 0.94), clampf(dimensions.y * 0.78, 0.25, 1.6), maxf(0.6,dimensions.z * 0.86))
	var shape := CollisionShape3D.new()
	# A bevel under the front/rear bumpers lets the wheels enter a ramp or
	# pass a shallow seam without catching the vertical edge of a box.
	var convex := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	var bevel := minf(0.32,hull.size.y*0.42)
	for side in [-1.0,1.0]:
		for end in [-1.0,1.0]:
			var x: float = hull.size.x*0.5*side
			var z: float = hull.size.z*0.5*end
			points.append(Vector3(x,hull.size.y,z))
			points.append(Vector3(x,bevel,z))
			points.append(Vector3(x*0.88,0,z*0.68))
	convex.points = points
	convex.margin = 0.012
	shape.shape = convex
	add_child(shape)
	return true

func _rig_wheels(visual: Node3D) -> void:
	# This GLB exports each wheel as a separate narrow mesh. Keep its source transform
	# relative to the axle, including Blender's nested scale and axis conversions.
	for child: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var frame := Fit.local_to_root(child, self)
		var box: AABB = frame * child.get_aabb()
		var center := box.get_center()
		if absf(center.x) < dimensions.x * 0.25 or box.size.x > dimensions.x * 0.25: continue
		var axle := Node3D.new()
		axle.position = center
		add_child(axle)
		child.owner = null
		child.get_parent().remove_child(child)
		axle.add_child(child)
		child.transform = axle.transform.affine_inverse() * frame
		axle.set_meta("radius", maxf(box.size.y * 0.5, 0.1))
		wheel_pivots.append(axle)

func drive(delta: float, throttle: float, turn: float, brake: bool) -> void:
	var was_grounded := is_on_floor()
	steering = move_toward(steering, turn, delta * 4.5)
	if was_grounded:
		if brake:
			speed = move_toward(speed, 0.0, 24.0 * delta)
		elif throttle != 0.0:
			var target := TOP_SPEED if throttle > 0 else -REVERSE_SPEED
			var rate := 17.0 if speed * throttle < 0 else (8.4 if throttle > 0 else 5.8)
			speed = move_toward(speed, target, rate * delta)
		else:
			speed = move_toward(speed, 0.0, (1.5 + absf(speed) * 0.10) * delta)
		var cornering := clampf(speed / 3.8, -1.0, 1.0) * lerpf(1.64, 0.82, absf(speed)/TOP_SPEED)
		yaw = wrapf(yaw - steering * cornering * delta, -PI, PI)
	var normal := get_floor_normal() if was_grounded else Vector3.UP
	road_normal = road_normal.lerp(normal, 1.0-exp(-delta*11.0)).normalized()
	var forward := (Basis(Vector3.UP, yaw) * Vector3.FORWARD).slide(road_normal).normalized()
	var right := forward.cross(road_normal).normalized()
	basis = Basis(right, road_normal, -forward).orthonormalized()
	if was_grounded:
		var horizontal := Vector3(velocity.x,0,velocity.z)
		var desired := forward * speed
		horizontal = horizontal.lerp(Vector3(desired.x,0,desired.z), 1.0-exp(-delta*13.0))
		velocity = Vector3(horizontal.x, minf(velocity.y, desired.y) - 0.2, horizontal.z)
	else:
		velocity.y = maxf(velocity.y-18.0*delta, -35)
	var incoming := velocity
	move_and_slide()
	var pushed := {}
	var solid_impact := 0.0
	for i in get_slide_collision_count():
		var slide := get_slide_collision(i)
		for contact in slide.get_collision_count():
			var contact_normal := slide.get_normal(contact)
			if contact_normal.y >= cos(floor_max_angle): continue
			var into := -incoming.dot(contact_normal)
			var body := slide.get_collider(contact)
			if body is RigidBody3D and not body.freeze:
				if pushed.has(body): continue
				var drive_against: float = maxf(0,-contact_normal.dot(forward * throttle))
				var force: float = clampf(into*6 + drive_against*24,0,36)
				body.apply_central_impulse(-contact_normal * minf(body.mass,30) * force*delta)
				pushed[body] = true
			elif into > 0.001:
				solid_impact = maxf(solid_impact,absf(forward.dot(contact_normal)))
	if solid_impact > 0.0:
		speed *= 1.0-solid_impact*solid_impact
	if is_on_wall() and pushed.is_empty():
		# A parked bumper must not show engine wheel speed on the dashboard.
		var progress := absf(get_real_velocity().dot(forward))
		speed = signf(speed)*minf(absf(speed),progress+0.2)
	wheel_spin -= speed * delta
	for wheel in wheel_pivots:
		var angle := wheel_spin / float(wheel.get_meta("radius"))
		var steer := -steering*0.48 if wheel.position.z < 0 else 0.0
		wheel.basis = Basis(Vector3.UP,steer) * Basis(Vector3.RIGHT,angle)
