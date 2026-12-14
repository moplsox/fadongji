extends Node3D
## A small night-sky proscenium. The set contains no physics bodies.

var _materials := {}

func _piece(mesh: PrimitiveMesh, at: Vector3, color: String, flat := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	var key := color + str(flat)
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color)
		if flat: material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[key] = material
	node.material_override = _materials[key]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _box(at: Vector3, size: Vector3, color: String, flat := true) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_piece(mesh, at, color, flat)

func _disc(at: Vector3, radius: float, color: String) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.02
	mesh.radial_segments = 64 if radius > 0.2 else 12
	_piece(mesh, at, color).rotation.x = PI / 2

func _drape(x: float, depth: float, width: float, height: float, color: String) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = width
	mesh.bottom_radius = width
	mesh.height = height
	mesh.radial_segments = 20
	_piece(mesh, Vector3(x, height / 2.0 - 0.04, depth), color, false)

func build() -> void:
	# Layered cut-paper hills lit by a rising moon, under a star cloth.
	_box(Vector3(0, 3, -5.4), Vector3(38, 14, 0.12), "152740")
	_disc(Vector3(1.85, 2.55, -5.3), 1.22, "244260")
	_disc(Vector3(1.85, 2.55, -5.25), 1.1, "ffdb91")
	_disc(Vector3(1.96, 2.66, -5.21), 0.92, "ffe6af")
	var stars := RandomNumberGenerator.new()
	stars.seed = 77
	for index in 83:
		var at := Vector3(stars.randf_range(-9,9), stars.randf_range(1.2,5.2), -5.11)
		if Vector2(at.x-1.85, at.y-2.55).length() > 1.23:
			_disc(at, stars.randf_range(0.012, 0.035), "d5f6f3")
	for hill in [[-6, 3.6, -4.95, "285077"], [-1.7, 2.7, -4.9, "315e7e"], [4.6, 3.3, -4.9, "315e7e"],
			[0.6, 2.45, -4.7, "287581"], [-4, 3.1, -4.6, "246273"], [6.6, 3.2, -4.53, "23606e"]]:
		_disc(Vector3(hill[0], -1.0, hill[2]), hill[1], hill[3])
	_box(Vector3(0,0.28,-4.1), Vector3(34,0.69,0.3), "123849")
	_box(Vector3(0,0.64,-4.1), Vector3(34,0.025,0.32), "56afaf")
	# Backdrop footlights and folds along either side of the stage.
	for index in range(-17,18):
		_disc(Vector3(index*0.38,0.16,-3.925),0.038,"ffda93")
	for side in [-1,1]:
		for index in 14:
			_drape(side*(4.5 + index*0.304), -3.3+sin(index*2.7)*0.09, 0.245, 7.2, "b53f51" if index%2 else "942d48")
		_drape(side*4.46,-3.05,0.047,7.2,"edb169")
		_box(Vector3(side*8.0,2.8,0),Vector3(0.3,10,15),"192b45")
	_box(Vector3(0, 5.3, -3.1), Vector3(16, 2.15, 0.25), "722b42")
	_box(Vector3(0, 4.22, -3.05), Vector3(16, 0.06, 0.28), "ffbd76")
	for index in range(-8,9):
		_box(Vector3(0, -0.051, index * 0.47), Vector3(16, 0.102, 0.47), ["826055","936a5a","856052"][posmod(index,3)], false)
	_box(Vector3(0,0.003,1.8), Vector3(16,0.005,0.045), "f2bb78")
	_box(Vector3(0,0.003,1.91), Vector3(16,0.005,0.014), "ffc987")
	var key := OmniLight3D.new()
	key.position = Vector3(-2.5, 3.2, 3.5)
	key.light_color = Color("fff1df")
	key.light_energy = 1.3
	key.omni_range = 11
	add_child(key)
