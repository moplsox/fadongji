extends Node3D
## Tactical map backed by the same collision triangles used for movement.
const KEYS := ["SpawnAttack", "SpawnDefense", "SiteA", "SiteB", "SiteC"]
const UP := Vector3.UP
var overhead_preview := false
var bounds := Rect2()
var spawns := []
var sites := []
var training_spawns: Array = []
var kill_y := -8.0
var walls: Array[Rect2] = []
var cover: Array[Vector3] = []
var routes := []
var zones := {}
var index := -1
var _map := RID()
var _region := RID()
var _mesh := NavigationMesh.new()
var _space: PhysicsDirectSpaceState3D
var _test := PhysicsShapeQueryParameters3D.new()
var _center := Vector3.ZERO
var _floor := Rect2()

func build_custom(assets, asset_id: String, markers: Dictionary = {}) -> String:
	if assets.get_entry(asset_id).get("kind") != "map":
		return "找不到地图资源，请重新导入 GLB。"
	var level: Node3D = assets.make_map(asset_id)
	if not level: return assets.last_error
	add_child(level)
	var body := level.get_child(-1) as StaticBody3D
	var shape := body.get_child(0).shape as ConcavePolygonShape3D
	var faces := shape.get_faces()
	var box := AABB(faces[0],Vector3.ZERO)
	for p in faces: box = box.expand(p)
	bounds = Rect2(_xz(box.position),_xz(box.size))
	kill_y = box.position.y-8.
	# The importer's visual bounds exclude hidden COLLIDER_ meshes.
	var visual: AABB = level.get_meta("bounds")
	if visual.size == Vector3.ZERO:
		return "地图缺少可见网格。请同时导出地面模型和 COLLIDER_ 碰撞网格。"
	if minf(bounds.size.x,bounds.size.y)<5. or bounds.size.length()>440. or box.size.y>200.:
		return "地图碰撞尺寸不适合 5v5，请按 1 米为单位检查 Blender 导出比例。"
	var hints := {}
	var anchors := []
	for key in KEYS:
		var marker := level.find_child(key,true,false) as Node3D
		# A top-view click overrides the position, but carries no floor information.
		if marker:
			hints[key] = to_local(marker.global_position)
			anchors.append(hints[key])
		if markers.has(key):
			if not markers[key] is Vector3 or not markers[key].is_finite():
				return "%s 坐标无效，请重新标记。" % key
			hints[key] = markers[key]
	if not _navigation(faces, anchors):
		return "没有可连通的地面，请检查地面法线、通道宽度和 COLLIDER_ 网格。"
	# Match startup can coincide with a previous map being queued for deletion.
	# Query only the imported geometry, even when invoked in the lobby.
	var space := PhysicsServer3D.space_create()
	var probe := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(probe,PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_add_shape(probe,shape.get_rid())
	PhysicsServer3D.body_set_space(probe,space)
	_space = PhysicsServer3D.space_get_direct_state(space)
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.85
	capsule.radius = .36
	_test.shape = capsule
	_radar()
	var error := _layout(hints,markers)
	if error.is_empty():
		_training_positions()
		_light(level)
	_space = null
	PhysicsServer3D.free_rid(probe)
	PhysicsServer3D.free_rid(space)
	return error

func _light(level: Node3D) -> void:
	var authored := not level.find_children("*","Light3D",true,false).is_empty()
	var env := Environment.new()
	# A fresh orthographic preview is built for every edit. No sky is visible
	# from above, so avoid allocating a new radiance map for each click.
	if overhead_preview:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("13273a")
	else:
		var sky := Sky.new()
		var sky_material := ProceduralSkyMaterial.new()
		sky_material.sky_top_color = Color("598cc9")
		sky_material.sky_horizon_color = Color("d9e8f1")
		sky_material.ground_horizon_color = sky_material.sky_horizon_color
		sky.sky_material = sky_material
		sky.radiance_size = Sky.RADIANCE_SIZE_64
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d3e4ff")
	env.ambient_light_energy = .3 if authored else .65
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	if authored: return
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-53,34,0)
	sun.light_color = Color("ffe5c6")
	sun.light_energy = .86
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 70.
	add_child(sun)

func _training_positions() -> void:
	var origin: Vector3 = spawns[0][0]
	var forward: Vector3 = spawns[1][0]-origin
	forward.y = 0.
	forward = forward.normalized()
	var side := forward.cross(UP)
	var eye := origin+UP*1.6
	for i in [2,1,3,0,4]:
		var target := Vector3.INF
		for distance in [9.,7.,11.,5.5]:
			var p := _pick(origin+forward*distance+side*(i-2)*2.1,training_spawns+spawns[0],1.4,1.5)
			if not p.is_finite(): continue
			if _space.intersect_ray(PhysicsRayQueryParameters3D.create(eye,p+UP*1.45,1)).is_empty():
				target = p
				break
		if not target.is_finite():
			training_spawns.clear()
			return
		training_spawns.append(target)
	# The original range puts its center target in slot 2.
	training_spawns = [training_spawns[3],training_spawns[1],training_spawns[0],training_spawns[2],training_spawns[4]]

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

func _navigation(faces: PackedVector3Array, anchors: Array) -> bool:
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(faces,Transform3D.IDENTITY)
	_mesh.cell_size = .2
	_mesh.cell_height = .05
	_mesh.agent_radius = .4
	_mesh.agent_height = 1.9
	_mesh.agent_max_climb = .25
	_mesh.agent_max_slope = 40.
	_mesh.edge_max_error = .65
	NavigationServer3D.bake_from_source_geometry_data(_mesh,source)
	# Partition the baked mesh by shared edges. Ignore rooftops and disconnected
	# decorations unless the artist explicitly put a spawn on that island.
	var verts := _mesh.vertices
	var polygons := []
	var links := []
	var edges := {}
	for i in _mesh.get_polygon_count():
		var poly := _mesh.get_polygon(i)
		polygons.append(poly)
		links.append([])
		for j in poly.size():
			var a := poly[j-1]
			var b := poly[j]
			var edge := Vector2i(mini(a,b),maxi(a,b))
			if edges.has(edge):
				links[i].append(edges[edge])
				links[edges[edge]].append(i)
			edges[edge] = i
	var visited := {}
	var best := []
	var score := 0.
	var floor_y := 0.
	for seed in polygons.size():
		if visited.has(seed): continue
		var island := [seed]
		visited[seed] = true
		var area := 0.
		var elevation := 0.
		var matches := {}
		var cursor := 0
		while cursor<island.size():
			var i: int = island[cursor]
			cursor += 1
			var poly: PackedInt32Array = polygons[i]
			for k in range(2,poly.size()):
				var a := verts[poly[0]]
				var b := verts[poly[k-1]]
				var c := verts[poly[k]]
				var weight := absf((b-a).cross(c-a).y)*.5
				area += weight
				elevation += weight*(a.y+b.y+c.y)/3.
				for p: Vector3 in anchors:
					if not matches.has(p) and Geometry3D.segment_intersects_triangle(p+UP*.6,p-UP*2.,a,b,c)!=null:
						matches[p] = true
			for neighbor in links[i]:
				if not visited.has(neighbor):
					visited[neighbor] = true
					island.append(neighbor)
		if area<45.: continue
		# Every matching named point outweighs the largest permitted footprint.
		var rank := matches.size()*100000.+area
		if rank>score:
			score = rank
			best = island
			floor_y = elevation/area
	if best.is_empty(): return false
	_mesh.clear_polygons()
	_floor = Rect2(_xz(verts[polygons[best[0]][0]]),Vector2.ZERO)
	for i in best:
		_mesh.add_polygon(polygons[i])
		for v in polygons[i]:
			_floor = _floor.expand(_xz(verts[v]))
	_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_use_async_iterations(_map,false)
	NavigationServer3D.map_set_active(_map,true)
	_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(_region,false)
	NavigationServer3D.map_set_cell_size(_map,_mesh.cell_size)
	NavigationServer3D.map_set_cell_height(_map,_mesh.cell_height)
	NavigationServer3D.region_set_navigation_mesh(_region,_mesh)
	NavigationServer3D.region_set_map(_region,_map)
	NavigationServer3D.map_force_update(_map)
	var c := _floor.get_center()
	_center = Vector3(c.x,floor_y,c.y)
	return true

func _exit_tree() -> void:
	if _region.is_valid(): NavigationServer3D.free_rid(_region)
	if _map.is_valid(): NavigationServer3D.free_rid(_map)

func _near(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(_map,p)

func _stand(p: Vector3) -> Vector3:
	var q := _near(p)
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(q+UP*.35,q-UP*.55,1))
	if hit.is_empty() or hit.normal.y<.75: return Vector3.INF
	q = hit.position
	_test.transform = Transform3D(Basis.IDENTITY,q+UP*.98)
	if not _space.intersect_shape(_test,1).is_empty(): return Vector3.INF
	return q

func _radar() -> void:
	# Project each walkable polygon once. Nearest-point searches from a single
	# reference height would mislabel ramps and elevated walkways as walls.
	var size := Vector2i((bounds.size / maxf(.7,maxf(bounds.size.x,bounds.size.y)/100.)).ceil())
	var step := bounds.size/Vector2(size)
	var cells := PackedByteArray()
	cells.resize(size.x*size.y)
	var vertices := _mesh.vertices
	for i in _mesh.get_polygon_count():
		var polygon := PackedVector2Array()
		var first := size
		var last := Vector2i.ZERO
		for id in _mesh.get_polygon(i):
			var cell := (_xz(vertices[id])-bounds.position)/step
			polygon.append(cell)
			first = first.min(Vector2i(cell.floor()))
			last = last.max(Vector2i(cell.ceil()))
		first = first.max(Vector2i.ZERO)
		last = last.min(size)
		for z in range(first.y,last.y):
			for x in range(first.x,last.x):
				if Geometry2D.is_point_in_polygon(Vector2(x+.5,z+.5),polygon):
					cells[z*size.x+x] = 1
	var candidates: Array[Vector2] = []
	for z in size.y:
		var start := -1
		for x in size.x+1:
			var blocked := x<size.x and not cells[z*size.x+x]
			if blocked and start<0:
				start = x
				if x>0: candidates.append(Vector2(x-.5,z+.5))
			elif not blocked and start>=0:
				walls.append(Rect2(bounds.position+Vector2(start,z)*step,Vector2(x-start,1)*step))
				if x<size.x: candidates.append(Vector2(x+.5,z+.5))
				start = -1
	for i in range(0,candidates.size(),maxi(1,ceili(candidates.size()/160.))):
		var pos := bounds.position+candidates[i]*step
		cover.append(_near(Vector3(pos.x,_center.y,pos.y)))

func _pick(p: Vector3, used: Array, gap: float, limit: float, exclusion: Array = []) -> Vector3:
	for ring in range(0,ceili(limit/.5)+1):
		var count := maxi(1,ring*6)
		for i in count:
			var d := Vector3.RIGHT.rotated(UP,TAU*i/count)
			var candidate := _stand(p+d*ring*.5)
			if not candidate.is_finite() or _xz(candidate-p).length()>limit: continue
			var good := true
			for other in used:
				if _xz(candidate-other).length()<gap:
					good = false
					break
			for other in exclusion:
				if _xz(candidate-other).length()<5.:
					good = false
					break
			if good: return candidate
	return Vector3.INF

func _sheltered_spawn(p: Vector3, enemy: Vector3, side: Vector3, exclusion: Array) -> Vector3:
	# Favor starting positions where the teams cannot see one another at the
	# buy barrier. An open field remains usable when there is no such cover.
	var best := p
	var score := -INF
	for offset in [0.,.14,-.14,.26,-.26,.37,-.37]:
		var target: Vector3 = p+side*offset
		var candidate := _stand(target)
		if not candidate.is_finite() or _xz(candidate-target).length()>2.: continue
		if _xz(candidate-enemy).length()<10.: continue
		var valid := true
		for site in exclusion:
			if _xz(site-candidate).length()<5.: valid = false
		if not valid: continue
		var lateral := (candidate-enemy).normalized().cross(UP)
		var weight := -candidate.distance_to(p)
		for a in [-2.5,0.,2.5]:
			for b in [-2.5,0.,2.5]:
				var origin: Vector3 = candidate+UP*1.65+lateral*a
				var aim: Vector3 = enemy+UP*1.65+lateral*b
				if not _space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,aim,1)).is_empty():
					weight += 32. if a==0. and b==0. else 8.
		if weight>score:
			score = weight
			best = candidate
	return best

func _top_floor(p: Vector3) -> Vector3:
	# Project a top-view click through non-walkable roofs and decorations.
	# Restrict the result to the previously selected connected component.
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,kill_y+210.,p.z),Vector3(p.x,kill_y,p.z),1)
	for layer in 16:
		var hit := _space.intersect_ray(ray)
		if hit.is_empty(): break
		var q: Vector3 = hit.position
		if hit.normal.y>.75 and _near(q).distance_to(q)<.35: return q
		ray.from = q-UP*.05
	return Vector3(p.x,_center.y,p.z)

func _span(direction: Vector3) -> Vector3:
	var scale := minf(_floor.size.x/maxf(.001,absf(direction.x)),_floor.size.y/maxf(.001,absf(direction.z)))
	return direction*scale

func _layout(hints: Dictionary, manual: Dictionary) -> String:
	var wide := _floor.size.x>_floor.size.y*1.5
	var end := Vector3.RIGHT*_floor.size.x if wide else Vector3.BACK*_floor.size.y
	var side := Vector3.BACK*_floor.size.y if wide else Vector3.RIGHT*_floor.size.x
	var axis: Vector3 = hints.get("SpawnAttack",_center)-hints.get("SpawnDefense",_center)
	axis.y = 0.
	if axis.length()>1.:
		end = _span(axis.normalized())
		side = _span(UP.cross(axis.normalized()))
	var count := 5 if hints.has("SiteC") else 4
	var targets := [_center+end*.38,_center-end*.38,_center-side*.27-end*.14,
		_center+side*.27-end*.14,_center-end*.14]
	var placed := {}
	for explicit in [true,false]:
		for i in count:
			var key: String = KEYS[i]
			if hints.has(key)!=explicit: continue
			var p: Vector3 = hints.get(key,targets[i])
			if manual.has(key): p = _top_floor(p)
			var used := []
			var exclusion := []
			for j in placed:
				if (j<2)==(i<2): used.append(placed[j])
				else: exclusion.append(placed[j])
			var point := _pick(p,used,10. if i<2 else 8.5,2. if explicit else 10.,exclusion)
			if not point.is_finite():
				return "%s 无可用位置，请在同一片平坦地面标记。两队间隔至少 10 米，站点间隔至少 8.5 米，基地距站点至少 5 米。" % key
			if explicit and not manual.has(key) and absf(p.y-point.y)>2.:
				return "%s 高度与可到达的地面不符，请核对楼层或手动选点。" % key
			if not explicit and i<2 and placed.has(1-i):
				point = _sheltered_spawn(point,placed[1-i],side,exclusion)
			placed[i] = point
	for team in 2:
		var group := [placed[team]]
		var forward: Vector3 = placed[1-team]-placed[team]
		forward.y = 0.
		forward = forward.normalized()
		for offset in [-1.6,1.6,-3.2,3.2]:
			var target: Vector3 = group[0]+forward.cross(UP)*offset-forward*.7
			var pos := _pick(target,group,1.4,1.)
			if not pos.is_finite() or _xz(pos-group[0]).length()>4.:
				pos = _pick(group[0],group,1.4,4.)
			if not pos.is_finite(): return "%s 周围没有五人出生空间，请选择开阔地面。" % KEYS[team]
			group.append(pos)
		spawns.append(group)
		zones["进攻方基地" if team==0 else "防守方基地"] = group[0]
	for i in range(2,count):
		sites.append(placed[i])
		zones[char(63+i)+" 点"] = placed[i]
		_mark(i-2,placed[i])
	var mid := _near(_center)
	zones["中路"] = mid
	for via in [sites.front(),sites[2] if count==5 else mid,sites[1],_near(_center-side*.43),_near(_center+side*.43)]:
		var route := path(placed[0],via)
		var approach := path(via,placed[1])
		if route.is_empty() or approach.is_empty(): return "两队之间没有可行路线，请检查地面连通性。"
		route.pop_back()
		route.append_array(approach)
		routes.append(route)
	return ""

func _mark(i: int, p: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = [Color("ffcb56"),Color("35f4c6"),Color("81c6ff")][i]
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := ImmediateMesh.new()
	var started := false
	for j in 64:
		var a := Vector3.RIGHT.rotated(UP,TAU*j/64.)
		var b := Vector3.RIGHT.rotated(UP,TAU*(j+.8)/64.)
		# Clip each dash to actual terrain to avoid a hovering halo over ledges.
		var dash := PackedVector3Array()
		for v in [a*4.08,b*4.08,a*4.2,b*4.2]:
			var ground: Vector3 = p+v
			var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(ground+UP*1.6,ground-UP*1.6,1))
			if hit.is_empty() or hit.normal.y<.7: break
			dash.append(hit.position-p)
		if dash.size()==4 and absf(dash[0].y-dash[3].y)<.45:
			if not started:
				mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,material)
				started = true
			for v in [0,1,2,1,3,2]: mesh.surface_add_vertex(dash[v])
	if started:
		mesh.surface_end()
		var ring := MeshInstance3D.new()
		ring.mesh = mesh
		ring.position = p+UP*.04
		add_child(ring)
	var floor_letter := Label3D.new()
	floor_letter.text = char(65+i)
	floor_letter.font_size = 180
	floor_letter.pixel_size = .013
	floor_letter.modulate = material.albedo_color
	floor_letter.rotation.x = -PI*.5
	floor_letter.position = p+UP*.045
	add_child(floor_letter)
	var signpost := Label3D.new()
	signpost.text = char(65+i)
	signpost.font_size = 120
	signpost.modulate = material.albedo_color
	signpost.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signpost.position = p+UP*2.5
	add_child(signpost)

func path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var output: Array[Vector3] = []
	output.assign(NavigationServer3D.map_get_path(_map,from,to,true))
	return output

func region(pos: Vector3) -> String:
	var closest := "中路"
	var distance := INF
	for key in zones:
		var d := pos.distance_squared_to(zones[key])
		if d<distance:
			distance = d
			closest = key
	return closest

func prompt(_actor) -> String: return ""
func interact(_actor) -> bool: return false
func tick(_dt: float,_game) -> void: pass
func reset_round() -> void: pass
