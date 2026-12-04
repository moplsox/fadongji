extends RefCounted
class_name SandboxBuiltin

static func material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat

static func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid := true, rot := Vector3.ZERO) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.material_override = material(color)
	mesh.position = pos
	mesh.rotation = rot
	parent.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 7
		mesh.add_child(body)
		var collision := CollisionShape3D.new()
		var form := BoxShape3D.new()
		form.size = size
		collision.shape = form
		body.add_child(collision)
	return mesh

static func yard() -> Node3D:
	var root := Node3D.new()
	root.name = "BuiltinYard"
	box(root, Vector3(0,-0.35,0),Vector3(32,0.7,32),Color("455b65"))
	# Grid inlaid in the floor: geometry has no collision.
	for n in range(-16,17,2):
		box(root,Vector3(n,0.006,0),Vector3(0.018,0.008,32),Color("657a80"),false)
		box(root,Vector3(0,0.007,n),Vector3(32,0.008,0.018),Color("657a80"),false)
	box(root,Vector3(0,2,-16),Vector3(32,4,0.5),Color("2d444f"))
	box(root,Vector3(-16,1.5,0),Vector3(0.5,3,32),Color("2d444f"))
	box(root,Vector3(16,1.5,0),Vector3(0.5,3,32),Color("2d444f"))
	box(root,Vector3(0,0.15,16),Vector3(32,0.3,0.4),Color("ffb55d"))
	# Ramp rises toward the rear, to a two-metre platform.
	box(root,Vector3(-6,0.95,-4.9),Vector3(4,0.25,6.4),Color("c6d1cd"),true,Vector3(deg_to_rad(18),0,0))
	box(root,Vector3(-6,1.9,-10.2),Vector3(6,0.3,4.5),Color("8dacae"))
	for i in range(8):
		box(root,Vector3(4,0.125*(i+1),-2.0-i*0.45),Vector3(3,0.25*(i+1),0.45),Color("a2b6b5"))
	box(root,Vector3(4,1,-7),Vector3(5,2,3),Color("536f78"))
	# Doorway with visible clear passage.
	box(root,Vector3(8.2,1.4,2),Vector3(1.5,2.8,0.6),Color("7d9295"))
	box(root,Vector3(12.8,1.4,2),Vector3(1.5,2.8,0.6),Color("7d9295"))
	box(root,Vector3(10.5,3.0,2),Vector3(6.1,0.5,0.6),Color("ffb55d"))
	for i in range(3):
		box(root,Vector3(-13+i*0.34,0.015,10),Vector3(0.17,0.02,2.2),Color("ffb55d"),false,Vector3(0,0.35,0))
	var marker := Marker3D.new()
	marker.name = "SpawnPoint"
	marker.position = Vector3(0,0.15,9)
	root.add_child(marker)
	root.set_meta("has_spawn",true)
	for spec in [["01  /  FIELDWORKS",Vector3(0,3.0,-15.7),1.0], ["RAMP / 18°",Vector3(-6,2.8,-12.3),0.4], ["BUILD. MOVE. CONNECT.",Vector3(8,3.3,-15.7),0.35]]:
		var label := Label3D.new()
		label.text = spec[0]
		label.font_size = 64
		label.pixel_size = 0.011 * spec[2]
		label.position = spec[1]
		label.modulate = Color("b4e3d9")
		root.add_child(label)
	_add_flight_range(root)
	_add_test_drive_loop(root)
	return root

static func _add_test_drive_loop(root: Node3D) -> void:
	# A finite, connected road beyond the low south kerb. The two shallow ramps
	# cross over the existing kerb rather than changing the walking test course.
	var route := Node3D.new()
	route.name = "TestDriveLoop"
	root.add_child(route)
	var asphalt := Color("364c53")
	box(route,Vector3(0,0.15,14.75),Vector3(12,0.18,5.5),asphalt,true,Vector3(-0.06,0,0))
	box(route,Vector3(0,0.15,20.25),Vector3(12,0.18,5.5),asphalt,true,Vector3(0.06,0,0))
	box(route,Vector3(0,0.36,17.5),Vector3(12,0.10,0.3),asphalt)
	box(route,Vector3(0,-0.2,39.5),Vector3(12,0.4,33),asphalt)
	# An elliptical loop has a real open infield and void outside its boundary.
	# Triangle collision keeps those holes open for the existing fall recovery.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 64
	var center := Vector3(40,0,56)
	for i in range(steps):
		var angle_a := TAU * float(i) / float(steps)
		var angle_b := TAU * float(i+1) / float(steps)
		var outer_a := center + Vector3(cos(angle_a) * 46,0,sin(angle_a) * 39)
		var inner_a := center + Vector3(cos(angle_a) * 34,0,sin(angle_a) * 27)
		var outer_b := center + Vector3(cos(angle_b) * 46,0,sin(angle_b) * 39)
		var inner_b := center + Vector3(cos(angle_b) * 34,0,sin(angle_b) * 27)
		_flight_triangle(surface,outer_a,inner_a,outer_b)
		_flight_triangle(surface,inner_a,inner_b,outer_b)
		if i % 2 == 0:
			var at := center + Vector3(cos(angle_a) * 40,0.016,sin(angle_a) * 33)
			var tangent := Vector3(-40*sin(angle_a),0,33*cos(angle_a)).normalized()
			var yaw := atan2(tangent.x,tangent.z)
			box(route,at,Vector3(0.16,0.025,1.8),Color("d9d9b6"),false,Vector3(0,yaw,0))
		if i % 4 == 0:
			var rim := center + Vector3(cos(angle_a) * 47.3,0,sin(angle_a) * 40.3)
			# Leave the entry quadrant clear so the straight joins without a barrier.
			if i < 32 or i > 43:
				box(route,rim+Vector3.UP*0.9,Vector3(0.55,1.8,0.55),Color("a4bab0"))
				box(route,rim+Vector3.UP*1.8,Vector3(0.7,0.25,0.7),Color("eba254"))
			var support := center + Vector3(cos(angle_a) * 40,-3.7,sin(angle_a) * 33)
			box(route,support,Vector3(1.6,7,1.6),Color("405f66"))
	var road := MeshInstance3D.new()
	road.name = "FiniteRoadSurface"
	road.mesh = surface.commit()
	road.material_override = material(asphalt)
	route.add_child(road)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 7
	road.add_child(body)
	var collider := CollisionShape3D.new()
	var road_shape := ConcavePolygonShape3D.new()
	road_shape.set_faces(road.mesh.get_faces())
	road_shape.backface_collision = true
	collider.shape = road_shape
	body.add_child(collider)
	# Strong near references make steering and speed readable from the seat.
	for x in [-7.2,7.2]:
		box(route,Vector3(x,2.5,25),Vector3(0.65,5,0.8),Color("698b89"))
		for z in [31.0,39.0]:
			box(route,Vector3(x,0.8,z),Vector3(0.55,1.6,0.55),Color("81aaa4"))
			box(route,Vector3(x,1.7,z),Vector3(0.75,0.25,0.75),Color("e9a254"))
	box(route,Vector3(0,5.1,25),Vector3(15,0.7,1.0),Color("e7a15b"))
	for i in range(3):
		box(route,Vector3(30+i*8,3+i*1.4,56),Vector3(2.5,6+i*2.8,2.5),Color("567b7f"))
		box(route,Vector3(30+i*8,6.2+i*2.8,56),Vector3(3,0.4,3),Color("e5a45f"))
	var label := Label3D.new()
	label.text = "TEST LOOP  /  01"
	label.font_size = 72
	label.pixel_size = 0.016
	label.position = Vector3(0,5.1,24.45)
	label.rotation.y = PI
	label.modulate = Color("273f47")
	route.add_child(label)

static func _add_flight_range(root: Node3D) -> void:
	# Keep all new scenery outside the original 32 m walking course. The open
	# centre of each gantry is a real passage; only its visible beams collide.
	for z in [-43.0, -82.0]:
		for side in [-1.0, 1.0]:
			var x: float = side * 24.0
			_flight_rock(root, Vector3(x, -6, z), Vector3(12, 18, 15), Color("3c5960"), 0.3 + side)
			box(root, Vector3(x,7,z), Vector3(1.8,26,2.2),Color("496d73"))
			box(root, Vector3(x,18.8,z), Vector3(2.6,2.4,2.8),Color("e79046"))
			box(root, Vector3(x - side * 2,16,z), Vector3(5.6,0.8,1.4),Color("b8ccbf"),true,Vector3(0,0,side * 0.42))
		box(root, Vector3(0,20.6,z), Vector3(50,1.1,2.1),Color("547b7c"))
		for x in [-17.0, -8.5, 0.0, 8.5, 17.0]:
			box(root, Vector3(x,20.5,z + 1.08), Vector3(2.8,0.6,0.06),Color("efad60"),false)

	# Marked destinations form a broad circuit. Sculpted skirts replace the
	# floating-block silhouette without changing any existing landing surface.
	var runway_number := 0
	for data in [[Vector3(0, -3, -145), 0.0], [Vector3(192, 9, -235), -0.8], [Vector3(278, 2, 65), 0.9], [Vector3(-160, 20, 130), 0.4]]:
		runway_number += 1
		var island := Node3D.new()
		island.name = "FlightLanding_%02d" % runway_number
		root.add_child(island)
		island.position = data[0]
		island.rotation.y = data[1]
		_flight_rock(island,Vector3(0,-22,0),Vector3(68,33,112),Color("38565d"),float(runway_number))
		box(island, Vector3(0,-6,0), Vector3(38,12,86),Color("485f64"))
		box(island, Vector3(-4,-16,3),Vector3(26,16,62),Color("374c51"))
		box(island,Vector3(0,0.05,0),Vector3(16,0.1,80),Color("334952"))
		for z in range(-32,33,8):
			box(island,Vector3(0,0.112,z),Vector3(0.28,0.02,3.5),Color("dce5ca"), false)
		for x in [-9,9]:
			box(island,Vector3(x,0.08,0),Vector3(0.22,0.16,80),Color("efa755"),false)
		for z in [-31,27]:
			box(island,Vector3(-15,3,z),Vector3(3,6,3),Color("59747a"))
			box(island,Vector3(-15,6.35,z),Vector3(3.3,0.7,3.3),Color("e39955"))
		# Threshold bars and tall open frames make the touchdown direction legible.
		for z in [-35.0, 35.0]:
			for x in [-6.0,-4.0,-2.0,2.0,4.0,6.0]:
				box(island,Vector3(x,0.115,z),Vector3(0.85,0.02,3.0),Color("d8dfc8"),false)
			for side in [-1.0,1.0]:
				box(island,Vector3(side * 12.5,6,z),Vector3(1.1,12,1.4),Color("91aaa3"))
				box(island,Vector3(side * 12.5,11.8,z),Vector3(2.1,1.0,2.0),Color("ee9d51"))
			box(island,Vector3(0,12.4,z),Vector3(26,0.8,1.6),Color("e9a057"))
		# Low hangars stay to one side, leaving the full runway width unobstructed.
		for z in [-14.0, 8.0]:
			box(island,Vector3(-14.5,2.4,z),Vector3(6.5,4.8,11),Color("607d7b"))
			box(island,Vector3(-14.5,5.1,z),Vector3(7.4,0.6,12),Color("b4c4ae"),true,Vector3(0,0,-0.12))
		var sign := Label3D.new()
		sign.text = "FIELD / %02d" % runway_number
		sign.font_size = 96
		sign.pixel_size = 0.035
		sign.position = Vector3(-14.5,3,-20.0)
		sign.modulate = Color("e9d7a5")
		island.add_child(sign)

	# Faceted peaks give the pilot a horizon, turning reference and depth cues.
	# Nothing fills the abyss beneath the starting yard: fall recovery still works.
	for peak in [
		[Vector3(-120,-12,-235),Vector3(112,112,136),Color("45636b"),0.2],
		[Vector3(-205,-18,-330),Vector3(170,154,154),Color("3b5863"),1.4],
		[Vector3(80,-20,-350),Vector3(150,126,140),Color("4c7074"),2.5],
		[Vector3(345,-16,-132),Vector3(130,142,160),Color("3f6069"),3.6],
		[Vector3(380,-18,232),Vector3(170,108,144),Color("516c71"),4.2],
		[Vector3(-290,-8,35),Vector3(118,122,155),Color("45686c"),5.3],
		[Vector3(-64,-24,290),Vector3(154,96,140),Color("527274"),6.2],
	]:
		_flight_rock(root,peak[0],peak[1],peak[2],peak[3])

static func _flight_rock(parent: Node3D, pos: Vector3, size: Vector3, color: Color, phase: float) -> void:
	# Three irregular octagonal rings and an offset summit; flat face normals
	# keep this inexpensive and readable in the Compatibility renderer.
	var points := PackedVector3Array()
	for ring in range(3):
		var radius: float = [0.48,1.0,0.61][ring]
		var height: float = [-0.65,-0.18,0.20][ring]
		for i in range(8):
			var angle := TAU * float(i) / 8.0
			var wobble := 1.0 + 0.11 * sin(float(i) * 2.7 + phase)
			points.append(Vector3(cos(angle) * size.x * 0.5 * radius * wobble, size.y * height, sin(angle) * size.z * 0.5 * radius * wobble))
	points.append(Vector3(-0.13 * size.x,size.y * 0.58,0.07 * size.z))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in range(2):
		for i in range(8):
			var a := ring * 8 + i
			var b := ring * 8 + (i + 1) % 8
			var c := b + 8
			var d := a + 8
			_flight_triangle(surface,points[a],points[c],points[b])
			_flight_triangle(surface,points[a],points[d],points[c])
	for i in range(8):
		_flight_triangle(surface,points[16+i],points[24],points[16+(i+1)%8])
		_flight_triangle(surface,points[0],points[i],points[(i+1)%8])
	var mesh := MeshInstance3D.new()
	mesh.name = "FacetedFlightIsland"
	mesh.mesh = surface.commit()
	mesh.material_override = material(color)
	mesh.position = pos
	parent.add_child(mesh)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 7
	mesh.add_child(body)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)

static func _flight_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b-a).cross(c-a).length_squared() < 0.000001:
		return
	var normal := (b-a).cross(c-a).normalized()
	# Godot's visible triangle winding is clockwise; the supplied normal stays
	# outward even though the vertex order is reversed for back-face culling.
	for vertex in [a,c,b]:
		surface.set_normal(normal)
		surface.add_vertex(vertex)

static func prop(id: String, collision_mode := "convex", uniform_scale := 1.0) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 7
	body.continuous_cd = true
	body.linear_damp = 0.4
	body.angular_damp = 0.7
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.7
	body.physics_material_override.bounce = 0.03
	var mesh := MeshInstance3D.new()
	var form: Shape3D
	var size := Vector3.ONE
	match id:
		"builtin:sphere":
			var sphere := SphereMesh.new()
			sphere.radius = 0.48 * uniform_scale
			sphere.height = 0.96 * uniform_scale
			mesh.mesh = sphere
			var s := SphereShape3D.new()
			s.radius = sphere.radius
			form = s
			mesh.material_override = material(Color("71c5bd"))
			body.mass = 3
		"builtin:cylinder":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.32 * uniform_scale
			cylinder.bottom_radius = cylinder.top_radius
			cylinder.height = 1.3 * uniform_scale
			mesh.mesh = cylinder
			var s := CylinderShape3D.new()
			s.radius = cylinder.top_radius
			s.height = cylinder.height
			form = s
			size = Vector3(0.64,1.3,0.64) * uniform_scale
			mesh.material_override = material(Color("dd9a50"))
			body.mass = 5
		_:
			size = Vector3(2.8,0.16,0.6) if id == "builtin:plank" else Vector3(1,1,1)
			size *= uniform_scale
			var cube := BoxMesh.new()
			cube.size = size
			mesh.mesh = cube
			var s := BoxShape3D.new()
			s.size = size
			form = s
			mesh.material_override = material(Color("b98c5c") if id == "builtin:crate" else Color("d6c2a0"))
			body.mass = 7 if id == "builtin:crate" else 4
	if collision_mode == "box":
		var s := BoxShape3D.new()
		if id == "builtin:sphere": size = Vector3.ONE * 0.96 * uniform_scale
		s.size = size
		form = s
	body.add_child(mesh)
	var collider := CollisionShape3D.new()
	collider.shape = form
	body.add_child(collider)
	body.set_meta("asset_id", id)
	body.set_meta("asset_scale", uniform_scale)
	body.set_meta("collision_mode", collision_mode)
	return body
