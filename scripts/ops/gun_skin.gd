extends RefCounted
## Imported models are purely visual. Store one immutable, unparented source
## per asset revision and instance it for each player, preview or world drop.
const Fit = preload("res://scripts/model_fit.gd")
const LENGTHS := [.22,.35,.29,.25,.18,.56,.64,.84,.75,.91,.92,.91,.76,1.,1.13,1.02,.86,.94,.36]
const PARTS := {
	"mag":"Magazine","magazine":"Magazine","弹匣":"Magazine",
	"trigger":"Trigger","扳机":"Trigger","bolt":"Bolt","枪机":"Bolt",
	"slide":"Slide","套筒":"Slide","ejection":"Ejection","pump":"Pump",
	"optic":"Optic","scope":"Optic","muzzle":"Muzzle","枪口":"Muzzle",
}
static var _store
static var _skins := {}
static var _sources := {}

static func setup(assets, gun_skins:Dictionary) -> void:
	clear()
	_store = assets
	_skins = gun_skins

static func clear() -> void:
	for data in _sources.values(): data.model.free()
	_sources.clear()
	_store = null
	_skins = {}

static func defaults(id:int,asset_id:String) -> Dictionary:
	return {"asset":asset_id,"turns":Vector3i.ZERO,"length":LENGTHS[clampi(id,0,18)],
		"offset":Vector3.ZERO,"muzzle":Vector3.ZERO,"support":Vector3.ZERO}

static func build(id:int) -> Node3D:
	return preview(id,_skins[id]) if _skins.has(id) else null

# Compare barrel and stock profiles. Use the longer of the two other
# dimensions as height, with the grip hanging below the thinner end.
static func _align(box:AABB, points:PackedVector3Array, markers:Dictionary = {}) -> Basis:
	var axis := box.size.max_axis_index()
	var up := (axis+1)%3
	if box.size[(axis+2)%3]>box.size[up]: up = (axis+2)%3
	# The muzzle can be bulkier than the stock. Prefer the authored direction
	# when it has a clear projection along the barrel, without tilting the gun.
	if markers.has("GripPoint") and (markers.has("MuzzlePoint") or markers.has("TipPoint")):
		var barrel:Vector3 = markers.get("MuzzlePoint",markers.get("TipPoint"))-markers.GripPoint
		var rise:Vector3 = markers.get("SightPoint",markers.GripPoint+barrel)-markers.GripPoint
		if absf(barrel[axis])>.12*box.size[axis] and absf(rise[up])>.03*box.size[up]:
			var direction := Vector3.ZERO
			var vertical := Vector3.ZERO
			direction[axis] = signf(barrel[axis])
			vertical[up] = signf(rise[up])
			return Basis.looking_at(direction,vertical).transposed()
	var lo := box.end
	var hi := box.position
	var lo_max := box.position
	var hi_min := box.end
	for p in points:
		if p[axis]<box.position[axis]+box.size[axis]*.16:
			lo = lo.min(p)
			lo_max = lo_max.max(p)
		if p[axis]>box.end[axis]-box.size[axis]*.16:
			hi = hi.max(p)
			hi_min = hi_min.min(p)
	var lower := (lo_max-lo).length_squared()<(hi-hi_min).length_squared()
	var tip := (lo+lo_max)*.5 if lower else (hi+hi_min)*.5
	var front := Vector3.ZERO
	front[axis] = -1 if lower else 1
	var top := Vector3.ZERO
	top[up] = -1 if tip[up]<box.get_center()[up] else 1
	return Basis.looking_at(front,top).transposed()

static func _source(asset:String) -> Dictionary:
	if not _store or not _store.has_asset(asset) or _store.entries[asset].kind!="prop": return {}
	var version:String = _store.rig_signature(asset)
	if _sources.has(asset):
		if _sources[asset].version==version: return _sources[asset]
		_sources[asset].model.free()
		_sources.erase(asset)
	var model:Node3D = _store.make_visual(asset)
	if not model: return {}
	var bounds:AABB = _store.get_bounds(model)
	var points:PackedVector3Array = model.get_meta("collision_points")
	# Limit repeated fitting work while the calibration sliders are dragged.
	var samples := PackedVector3Array()
	for i in range(0,points.size(),maxi(1,points.size()/8192)):
		samples.append(points[i])
	model.remove_meta("collision_points")
	for player in model.find_children("*","AnimationPlayer",true,false):
		player.autoplay = ""
		player.active = false
	for light in model.find_children("*","Light3D",true,false): light.visible = false
	for camera in model.find_children("*","Camera3D",true,false): camera.current = false
	var markers := {}
	for key in ["GripPoint","MuzzlePoint","TipPoint","SupportPoint","SightPoint"]:
		var mark := model.find_child(key,true,false) as Node3D
		if mark: markers[key] = Fit.local_to_root(mark,model).origin
	var align := _align(bounds,points,markers)
	_sources[asset] = {"version":version,"model":model,"bounds":bounds,"points":samples,
		"align":align,"markers":markers}
	return _sources[asset]

static func preview(id:int, config:Dictionary) -> Node3D:
	if id<0 or id>18: return null
	var data := _source(config.get("asset",""))
	if data.is_empty(): return null
	var turns := Vector3(config.get("turns",Vector3i.ZERO))
	var rotation:Basis = Basis.from_euler(turns*PI*.5)*data.align
	var span:float = data.bounds.size[data.bounds.size.max_axis_index()]
	var scale_factor := clampf(config.get("length",LENGTHS[id]),.05,2.)/maxf(.0001,span)
	var basis := rotation.scaled(Vector3.ONE*scale_factor)
	var box:AABB = Transform3D(basis,Vector3.ZERO)*data.bounds
	var marker := {}
	for key in data.markers: marker[key] = basis*data.markers[key]
	var tip := box.get_center()
	var front := AABB()
	var found := false
	for p in data.points:
		var v:Vector3 = basis*p
		if v.z<box.position.z+.06*box.size.z:
			front = front.expand(v) if found else AABB(v,Vector3.ZERO)
			found = true
	if found: tip = front.get_center()
	tip.z = box.position.z
	tip = marker.get("MuzzlePoint",marker.get("TipPoint",tip))
	var grip := box.get_center()
	grip.z = box.end.z-box.size.z*(.2 if id<5 or id==18 else .307)
	if id!=18: grip.y = tip.y-minf(box.size.y*.42,.054 if id>=5 else .052)
	var shift:Vector3 = config.get("offset",Vector3.ZERO)-marker.get("GripPoint",grip)
	var muzzle:Vector3 = tip+shift+config.get("muzzle",Vector3.ZERO)
	# Sample the actual fore-end instead of assuming the barrel height.
	var support:Vector3 = Vector3(0,.04,maxf(-.30,(tip.z+shift.z)*.46))
	var cross_section := PackedFloat32Array()
	for point in data.points:
		var local:Vector3 = basis*point+shift
		if absf(local.z-support.z)<.033: cross_section.append(local.y)
	if cross_section.size()>4:
		cross_section.sort()
		support.y=clampf(cross_section[cross_section.size()/3],-.045,.145)
	if marker.has("SupportPoint"): support = marker.SupportPoint+shift
	var sight:Vector3 = Vector3(0,box.end.y+shift.y+.014,0)
	if marker.has("SightPoint"): sight = marker.SightPoint+shift
	var result := Node3D.new()
	result.name = "Armament%02d"%id
	result.set_meta("skin",config.asset)
	result.set_meta("muzzle",muzzle)
	result.set_meta("reticle",sight)
	result.set_meta("support",support+config.get("support",Vector3.ZERO))
	result.set_meta("bounds",AABB(box.position+shift,box.size))
	var model:Node3D = data.model.duplicate(0)
	model.name = "Frame"
	model.transform = Transform3D(basis,shift)
	result.add_child(model)
	if id!=18: _mechanism(result,model,id,muzzle)
	return result

static func _mechanism(root:Node3D, model:Node3D, id:int, muzzle:Vector3) -> void:
	var anchors := {"Bolt":Vector3(0,.068,-.036),"Slide":Vector3(0,.072,.023),
		"Optic":Vector3.ZERO,"Muzzle":muzzle,"Ejection":Vector3(.028,.068,-.059),
		"Trigger":Vector3(0,.04,-.041),"Pump":Vector3(0,.04,-.29),
		"Magazine":Vector3(0,-.05,.015 if id<5 else -.129)}
	for key in anchors:
		var pivot := Node3D.new()
		pivot.name = key
		pivot.position = anchors[key]
		root.add_child(pivot)
	# Keep skeleton paths intact. Bind named rigid subtrees in grip space.
	if model.get_meta("is_rig",false): return
	for node in model.find_children("*","Node3D",true,false):
		var label := str(node.name).to_lower().get_slice("_",0)
		if not PARTS.has(label): continue
		var pivot:Node3D = root.get_node(PARTS[label])
		var pose := Fit.local_to_root(node,root)
		if pivot.get_child_count()==0 and node is MeshInstance3D and node.mesh:
			var bounds:AABB = pose*node.get_aabb()
			if label in ["trigger","扳机"]:
				pivot.position = bounds.get_center()+Vector3.UP*bounds.size.y*.5
			elif pivot.name in [&"Magazine",&"Bolt"]: pivot.position = bounds.get_center()
		node.reparent(pivot,false)
		node.transform = pivot.transform.affine_inverse()*pose
