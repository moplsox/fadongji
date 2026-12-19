extends RefCounted
## Fit an upright, unskinned humanoid in the model's corrected frame (+Z forward).
## Joint positions are expressed in units of full height, measured from the floor.
## Only character instances receive a skeleton. Original GLBs and props stay intact.

const OsakaFit = preload("res://scripts/osaka_fit.gd")
const Fit = preload("res://scripts/model_fit.gd")
const JOINTS := ["Hips", "Spine", "Head",
	"Arm.L", "Forearm.L", "Hand.L", "Arm.R", "Forearm.R", "Hand.R",
	"Leg.L", "Knee.L", "Foot.L", "Leg.R", "Knee.R", "Foot.R"]
const PARENT := [-1,0,1, 1,3,4, 1,6,7, 0,9,10, 0,12,13]
const MIRROR := [0,1,2, 6,7,8, 3,4,5, 12,13,14, 9,10,11]
const DIR := "user://auto_rigs"
const ERROR := "未识别出直立人形。请先作为道具导入，调整为双脚朝下、正面朝向镜头后再作为主角导入。建议用双臂分开的 A 或 T 站姿。"

static func floor_center(box: AABB) -> Vector3:
	var v := box.get_center()
	v.y = box.position.y
	return v

static func plausible(box: AABB, points: PackedVector3Array) -> bool:
	var h := box.size.y
	if h < 0.001 or points.size() < 36: return false
	if box.size.x/h < 0.17 or box.size.x/h > 1.65: return false
	if box.size.z/h < 0.025 or box.size.z/h > 0.66: return false
	var center := floor_center(box)
	var feet := 0
	var arms := 0
	for v in points:
		var p := (v - center)/h
		var side := 1 if p.x < 0 else 2
		if p.y < 0.23 and absf(p.x) > 0.015: feet |= side
		if p.y > 0.40 and p.y < 0.91 and absf(p.x) > 0.08: arms |= side
		if feet == 3 and arms == 3: return true
	return false

static func estimate(model: Node3D) -> PackedVector3Array:
	if model.get_meta("osaka_fit",false): return OsakaFit.joints()
	var box: AABB = model.get_meta("preview_bounds")
	var vertices: PackedVector3Array = model.get_meta("collision_points")
	var center := floor_center(box)
	var outer := PackedFloat32Array()
	var inner := PackedFloat32Array()
	var counts := PackedInt32Array()
	outer.resize(50)
	inner.resize(50)
	counts.resize(50)
	inner.fill(1.0)
	var hips_z := 0.0
	var hip_count := 0
	for v in vertices:
		var p := (v - center)/box.size.y
		var i := clampi(int(p.y*50),0,49)
		outer[i] = maxf(outer[i],absf(p.x))
		inner[i] = minf(inner[i],absf(p.x))
		counts[i] += 1
		if i >= 18 and i <= 30 and absf(p.x) < 0.11:
			hips_z += p.z
			hip_count += 1
	# Gap closing between the legs locates the crotch. A skirt may hide it.
	var hip := 0.49
	var gap := 0
	for i in range(9,25):
		if counts[i] == 0: continue
		if inner[i] > 0.003: gap += 1
		elif gap >= 3:
			hip = clampf(float(i)*0.02+0.065,0.30,0.52)
			break
	var z := clampf(hips_z/maxi(hip_count,1)*0.38,-0.12,0.12)
	var sole := 0.052
	for i in range(2,9):
		if counts[i] > 2:
			sole = clampf((outer[i]+inner[i])*0.50,0.035,0.115)
			break
	# Fit the shoulder line at a broad slice below the neck. Account for
	# compact cartoon proportions in addition to a conventional human T-pose.
	var shoulder := hip + 0.30
	var half_width := 0.0
	var tip_y := 0.0
	for i in range(19,44):
		if outer[i] > half_width:
			half_width = outer[i]
			tip_y = float(i)*0.02 + 0.01
	if half_width > 0.32:
		shoulder = clampf(maxf(shoulder,tip_y),hip+0.22,0.835)
	var arm_x := clampf(half_width * 0.29,0.091,0.115)
	var wrist := Vector3(maxf(half_width-0.035,arm_x+0.024), shoulder-0.31,z+0.008)
	if half_width > 0.21:
		# The farthest few percent can include fingertips, props and loose cuffs.
		var fingertip := Vector3(half_width,tip_y,z)
		var base := Vector3(arm_x,shoulder,z)
		var out := base.direction_to(fingertip)
		wrist = base + out * clampf(base.distance_to(fingertip)*0.81,0.22,0.41)
	var upper := Vector3(arm_x,shoulder,z)
	var elbow := upper.lerp(wrist,0.51) - Vector3.BACK*0.009
	var pelvis := Vector3(0,hip,z)
	var foot := Vector3(sole,0.048,z)
	var thigh := pelvis+Vector3.RIGHT*clampf(sole*0.86,0.047,0.086)
	var knee := thigh.lerp(foot,0.515)+Vector3.BACK*0.011
	var points := PackedVector3Array([pelvis,pelvis+Vector3.UP*0.067,Vector3(0,shoulder+0.051,z),
		upper,elbow,wrist,upper,elbow,wrist,thigh,knee,foot,thigh,knee,foot])
	for i in [6,7,8,12,13,14]: points[i].x *= -1
	return points

static func validate(points: PackedVector3Array) -> String:
	if points.size() != JOINTS.size(): return "关节点数量不完整。"
	for i in points.size():
		var p := points[i]
		if not p.is_finite() or absf(p.x)>1 or absf(p.z)>1 or p.y < 0 or p.y > 1:
			return "请把关节点放在人物轮廓内。"
		if i > 0 and p.distance_to(points[PARENT[i]]) < 0.012: return "相邻关节点不能重叠。"
		if (i in [3,4,5,9,10,11] and p.x < 0.005) or (i in [6,7,8,12,13,14] and p.x > -0.005):
			return "请勿将左右四肢交叉。"
	for chain in [[0,1,2],[11,10,9],[14,13,12]]:
		if points[chain[0]].y+0.03 >= points[chain[1]].y or points[chain[1]].y+0.03 >= points[chain[2]].y:
			return "请检查髋、膝、踝和躯干的高低顺序。"
	return ""

static func _path(id: String) -> String:
	return DIR.path_join(id.sha256_text()+".json")

static func read(id: String, signature: String, model: Node3D) -> PackedVector3Array:
	if FileAccess.file_exists(_path(id)):
		var data = JSON.parse_string(FileAccess.get_file_as_string(_path(id)))
		if data is Dictionary and data.get("version") == 1 and data.get("signature") == signature and data.get("points") is Array:
			var points := PackedVector3Array()
			for row in data.points:
				if not row is Array or row.size() != 3 or not row.all(func(n): return n is float or n is int): break
				points.append(Vector3(row[0],row[1],row[2]))
			if validate(points).is_empty(): return points
	return estimate(model)

static func save(id: String, signature: String, points: PackedVector3Array) -> String:
	var error := validate(points)
	if error != "": return error
	if DirAccess.make_dir_recursive_absolute(DIR) != OK: return "无法创建自动绑骨目录。"
	var rows := []
	for p in points: rows.append([p.x,p.y,p.z])
	var tmp := _path(id)+".pending"
	var file := FileAccess.open(tmp,FileAccess.WRITE)
	if not file: return "无法创建校准文件。"
	file.store_string(JSON.stringify({"version":1,"signature":signature,"points":rows}))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(tmp,_path(id)) != OK:
		DirAccess.remove_absolute(tmp)
		return "写入关节点失败，已保留原来的校准。"
	return ""

# Blend successive links near a hinge. The arm mask fades near the shoulder,
# keeping sleeves with the arm and nearby ribs with the torso.
static func _weights(vertices: PackedVector3Array, joints: PackedVector3Array, arrays: Array) -> void:
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(vertices.size()*4)
	weights.resize(vertices.size()*4)
	var waist := joints[1].y
	var neck := joints[2].y
	for i in vertices.size():
		var p := vertices[i]
		var arm := 3 if p.x >= 0 else 6
		var leg := arm+6
		var shoulder := joints[arm]
		var elbow := joints[arm+1]
		var hand := joints[arm+2]
		var mask := 0.0
		var n := i*4
		if p.y > minf(elbow.y,hand.y)-0.135 and p.y < maxf(shoulder.y,hand.y)+0.087:
			var forearm := (hand-elbow).normalized()
			var upper := (elbow-shoulder).normalized()
			var arm_pos := (p-elbow).dot(upper)
			var lower_pos := (p-elbow).dot(forearm)
			var along := maxf(arm_pos,lower_pos)
			var axis := forearm if lower_pos > 0.0 else upper
			var distance := (p-elbow).slide(axis).length()
			var min_x := minf(absf(shoulder.x)*0.72,absf((elbow+axis*along).x)-0.026)
			# Avoid a lateral hand mask crossing the waist on hanging-arm poses.
			min_x = maxf(min_x, absf((elbow+axis*along).x)-0.050)
			mask = smoothstep(min_x,min_x+0.029,absf(p.x)) * (1.0-smoothstep(0.061,0.094,distance))
			mask *= smoothstep(-0.038,0.043,arm_pos+elbow.distance_to(shoulder))
			mask *= 1.0-smoothstep(0.089,0.129,lower_pos-hand.distance_to(elbow))
			# Splayed arms can have bulky gloves and wide cuffs outside the capsule.
			# A soft Euclidean falloff here would stretch those vertices into the ribs.
			if absf(hand.x) > 0.205:
				var outboard := smoothstep(0.102,0.154,absf(p.x))
				outboard *= 1.0-smoothstep(0.091,0.144,distance)
				mask = maxf(mask,outboard)
			# Fade at the search limits too. A hard cutoff here can split a
			# cuff across duplicated vertices on adjacent material surfaces.
			mask *= smoothstep(-.135,-.105,p.y-minf(elbow.y,hand.y))
			mask *= 1.-smoothstep(.064,.087,p.y-maxf(shoulder.y,hand.y))
			if mask > 0.0:
				var start := arm
				var mix := smoothstep(-0.036,0.036,(arm_pos+lower_pos)*0.5)
				if lower_pos > 0.5*hand.distance_to(elbow):
					start += 1
					mix = smoothstep(-0.021,0.021,lower_pos-hand.distance_to(elbow))
				bones[n] = start
				bones[n+1] = start+1
				weights[n] = mask*(1.0-mix)
				weights[n+1] = mask*mix
		var first := 0
		var second := 1
		var amount := 0.0
		if p.y < joints[leg+1].y-0.055:
			first = leg+2
			second = leg+1
			amount = smoothstep(-0.025,0.024,p.y-joints[leg+2].y)
		elif p.y < joints[leg].y-0.066:
			first = leg+1
			second = leg
			amount = smoothstep(-0.043,0.046,p.y-joints[leg+1].y)
		elif p.y < waist-0.047:
			first = leg
			second = 0
			amount = smoothstep(-0.065,0.016,p.y-joints[leg].y)
		elif p.y > neck-0.057:
			first = 1
			second = 2
			amount = smoothstep(-0.023,0.025,p.y-neck)
		else:
			amount = smoothstep(-0.045,0.055,p.y-waist)
		bones[n+2] = first
		bones[n+3] = second
		weights[n+2] = (1.0-mask)*(1.0-amount)
		weights[n+3] = (1.0-mask)*amount
		# A sign switch at x=0 can send adjacent vertices on a skirt or
		# trouser seam to opposite thighs. Fade into a shared pelvis anchor.
		var half_width := clampf(absf(joints[leg].x)*.42,.012,.027)
		if absf(p.x)<half_width and p.y<joints[leg].y+.016 and mask==0.:
			var inner := 1.-smoothstep(.0,half_width,absf(p.x))
			var seam := inner*smoothstep(joints[leg+1].y-.04,joints[leg+1].y+.03,p.y)
			bones[n] = 0
			weights[n] = seam
			weights[n+2] *= 1.-seam
			weights[n+3] *= 1.-seam
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights

static func _skin_mesh(src: Mesh, to_unit: Transform3D, joints: PackedVector3Array, osaka: bool) -> ArrayMesh:
	var result := ArrayMesh.new()
	for b in src.get_blend_shape_count():
		result.add_blend_shape(src.get_blend_shape_name(b))
	for surface in src.get_surface_count():
		var arrays := src.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if vertices.is_empty(): return null
		var points := to_unit * vertices
		_weights(points,joints,arrays)
		if osaka: OsakaFit.finish_weights(points,arrays)
		result.add_surface_from_arrays(src.surface_get_primitive_type(surface),arrays,src.surface_get_blend_shape_arrays(surface))
		if result.get_surface_count() <= surface: return null
		result.surface_set_material(surface,src.surface_get_material(surface))
	return result

static func bind(model: Node3D, joints: PackedVector3Array, cache: Dictionary) -> String:
	var box: AABB = model.get_meta("preview_bounds")
	var problem := validate(joints)
	if problem != "": return problem
	var origin := floor_center(box)
	var unit := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * box.size.y),origin)
	var sk := Skeleton3D.new()
	sk.name = "FieldworksRig"
	for i in JOINTS.size():
		sk.add_bone(JOINTS[i])
		var local := unit * joints[i]
		if i != 0:
			sk.set_bone_parent(i,PARENT[i])
			local -= unit * joints[PARENT[i]]
		sk.set_bone_rest(i,Transform3D(Basis.IDENTITY,local))
	sk.reset_bone_poses()
	var meshes := []
	for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not node.visible or not node.mesh: continue
		var to_root := Fit.local_to_root(node,model)
		var key := meshes.size()
		if not cache.has(key):
			var mesh := _skin_mesh(node.mesh,unit.affine_inverse()*to_root,joints,model.get_meta("osaka_fit",false))
			if not mesh:
				sk.free()
				return "无法为这个网格生成蒙皮。请导出三角形网格后重试。"
			var skin := Skin.new()
			for i in JOINTS.size():
				skin.add_bind(i,Transform3D(Basis.IDENTITY,-(unit*joints[i]))*to_root)
			cache[key] = [mesh,skin]
		meshes.append(node)
	if meshes.is_empty():
		sk.free()
		return "角色没有可蒙皮的可见网格。"
	model.add_child(sk)
	for i in meshes.size():
		var node: MeshInstance3D = meshes[i]
		node.owner = null
		node.reparent(sk,false)
		node.transform = Transform3D.IDENTITY
		node.mesh = cache[i][0]
		node.skin = cache[i][1]
		node.skeleton = NodePath("..")
		node.custom_aabb = box.grow(box.size.y*0.5)
	return ""
