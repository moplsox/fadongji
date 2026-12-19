extends RefCounted
## Fit for the specific static OBJ conversion supplied with this issue. Never
## infer a character from a filename or flip the mesh of an existing prop.
const SHA := "33f9fbc479ef6d2b8a0bb94e1e381974ba9c188871c66bda1201bb7857816765"
const Fit := preload("res://scripts/model_fit.gd")

static func prepare(model: Node3D, turns: Array) -> void:
	# In the source, shoes, collar and face all point to -Z. Our procedural
	# skeleton faces +Z. Honour an existing manual orientation correction.
	if Vector3(turns[0],turns[1],turns[2]).is_zero_approx():
		var turn := Transform3D(Basis(Vector3.LEFT,Vector3.UP,Vector3.FORWARD),Vector3.ZERO)
		var visual := model.get_child(0) as Node3D
		visual.transform = turn * visual.transform
		var points: PackedVector3Array = turn * model.get_meta("collision_points")
		model.set_meta("collision_points",points)
		model.set_meta("preview_bounds",Fit.bounds_of(points))
	elif not Basis.from_euler(Vector3(turns[0],turns[1],turns[2])*(PI/2.)).is_equal_approx(Basis(Vector3.LEFT,Vector3.UP,Vector3.FORWARD)):
		return
	model.set_meta("osaka_fit",true)

static func joints() -> PackedVector3Array:
	# Relative to the centre of the sole plane, normalized by total height.
	# The arms are horizontal. The hair reaches below the shoulder line.
	var points := PackedVector3Array([
		Vector3(0,.37,.010),Vector3(0,.447,.010),Vector3(0,.638,.011),
		Vector3(.101,.578,.002),Vector3(.233,.575,.001),Vector3(.353,.575,.0),
		Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,
		Vector3(.047,.37,.010),Vector3(.048,.185,.014),Vector3(.048,.056,.009),
		Vector3.ZERO,Vector3.ZERO,Vector3.ZERO])
	for i in [6,7,8,12,13,14]:
		points[i] = points[i-3]
		points[i].x *= -1.
	return points

static func finish_weights(points: PackedVector3Array, arrays: Array) -> void:
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	for i in points.size():
		var pos := points[i]
		var n := 4*i
		# Hair and hem are separate islands with flat swatches in the atlas.
		# Keep the hair with the skull, even where it overlaps the sleeves.
		var hair := uvs[i].distance_squared_to(Vector2(.86836,.91992)) < .000001
		var skirt := uvs[i].distance_squared_to(Vector2(.87254,.14648)) < .000001
		if hair or pos.y>.649:
			bones[n] = 2
			weights[n] = 1.
			weights[n+1] = 0.
			weights[n+2] = 0.
			weights[n+3] = 0.
		elif skirt and pos.y < .30:
			# The hem spans both legs. Balance its centre about the hips.
			var left := smoothstep(-.072,.072,pos.x)
			bones[n] = 0
			bones[n+1] = 9
			bones[n+2] = 12
			weights[n] = .34
			weights[n+1] = .66*left
			weights[n+2] = .66*(1.-left)
			weights[n+3] = 0.
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
