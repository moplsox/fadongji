extends Node3D
## Public tactical map contract. Collision, grades, bot paths, minimap and
## render geometry all share the same source surveys in maps_plans.gd.
const Plans = preload("res://scripts/ops/maps_plans.gd")
const Nav = preload("res://scripts/ops/maps_nav.gd")
const Art = preload("res://scripts/ops/maps_art.gd")
const Sound = preload("res://scripts/ops/maps_audio.gd")
const U := Vector3.UP
var bounds := Plans.BOUNDS
var spawns := Plans.BASES.duplicate(true)
var sites: Array = []
var walls: Array[Rect2] = []
var cover: Array[Vector3] = []
var routes: Array = []
var zones := {}
var index := 0
var deck := Vector3(-28.6,0,-6.0)
var _nav := Nav.new()
var _art
var _door: StaticBody3D
var _shut := Vector3.ZERO
var _opening := Rect2()
var _closed := false
var _lift: StaticBody3D
var _rise := false
var _climbing := {}
var _window: StaticBody3D
var _glass := Rect2()
var _last_broken := false
var _motor: AudioStreamPlayer3D

func build(id: int) -> void:
	index = id
	name = ["NeonHarbor","Solaris","Frostline"][id]
	sites = Plans.SITES[id].duplicate()
	_art = Art.new()
	add_child(_art)
	_art.init(id)
	_terrain()
	_buildings()
	_link()
	_window_create()
	_refresh()
	_survey()
	_art.finish(self)
	if DisplayServer.get_name() != "headless":
		var bed := AudioStreamPlayer.new()
		bed.stream = Sound.ambient(index)
		bed.volume_db = -23.0
		add_child(bed)
		bed.play()
		_motor = AudioStreamPlayer3D.new()
		_motor.stream = Sound.servo()
		_motor.volume_db = -10.0
		_motor.unit_size = 4.
		_motor.max_distance = 26.
		add_child(_motor)

func _solid(center: Vector3, size: Vector3, surface: String, incline := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 2
	body.set_meta("surface",surface)
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.position = center
	body.rotation.x = incline
	add_child(body)
	return body

func _terrain() -> void:
	# Separate the sloped bypass decks from the main floor, so shots and
	# characters can pass beneath the rail line without a hidden flat plane.
	for z in [27.0,-27.0,0.0]:
		var w := 60.0 if z == 0.0 else 68.0
		var length := 32.0 if z == 0.0 else 22.0
		var p := Vector3(0,-0.3,z)
		var size := Vector3(w,0.6,length)
		_solid(p,size,"concrete")
		_art.floor_slab(p,size,0)
	for side in [-1.0,1.0]:
		var h := 2.45 if side < 0 else -1.65
		var x: float = 32*side
		var p := Vector3(x,h-0.17,0)
		var size := Vector3(4,0.34,16)
		_solid(p,size,"metal")
		_art.floor_slab(p,size,0)
		for end in [-1.0,1.0]:
			var angle := atan2(end*h,8)
			var center := Vector3(x,h*0.5,12*end) - U.rotated(Vector3.RIGHT,angle)*0.17
			var extent := Vector3(4,0.34,sqrt(64+h*h))
			_solid(center,extent,"metal",angle)
			_art.floor_slab(center,extent,angle)
		walls.append(Rect2(30*side-0.14,-16,0.28,32))
		_solid(Vector3(side*34.25,2.6,0),Vector3(0.5,11,76),"steel")
		_solid(Vector3(0,2.6,38.25*side),Vector3(68,11,0.5),"steel")
	# Structural sides below deck. The westerly deck leaves the centre open
	# under its platform for the lift landing.
	_solid(Vector3(30,-0.9,0),Vector3(0.28,1.8,32),"concrete")
	for z in [-1.0,1.0]:
		_solid(Vector3(-30,0.9,12*z),Vector3(0.22,1.8,8),"metal")
	_solid(Vector3(-30,1.12,0),Vector3(0.22,2.24,16),"metal")
	# Ceiling above dropped tunnel with a central skylight.
	for z in [-4.5,4.5]:
		_solid(Vector3(32,1.35,z),Vector3(4,0.25,5.8),"steel")
	# Glazed safety edge along the cut.
	for z in [-7.8,7.8]:
		_solid(Vector3(30,0.46,z),Vector3(0.18,0.92,15.6),"metal")
	_art.terrain()

func _buildings() -> void:
	for block: Array in Plans.BLOCKS[index] + Plans.CARGO[index]:
		var rect := Rect2(block[0],block[1],block[2]-block[0],block[3]-block[1])
		var p := rect.get_center()
		var h: float = block[4]
		var center := Vector3(p.x,h*0.5,p.y)
		var size := Vector3(rect.size.x,h,rect.size.y)
		walls.append(rect)
		if block.size() == 6:
			_solid(center,size,"concrete" if block[5] != "shop" else "plaster")
			_art.building(center,size,block[5])
		else:
			_solid(center,size,"metal" if h > 1.4 else "wood")
			_art.cargo(center,size)
	for i in sites.size():
		_art.marker(i,sites[i])
	# Indoor research hall spans the full east bomb pad.
	_solid(Vector3(23.5,5.7,-12),Vector3(13.0,0.44,12),"concrete")
	if index != 0:
		deck.z = -6.4 if index == 1 else 7.8
		if index == 1:
			_lift = _solid(deck-U*0.105,Vector3(2.55,0.24,2.55),"metal")
			_art.lift(_lift)
		else:
			_art.cable(deck)
		# Keep bots off the moving platform.
		walls.append(Rect2(deck.x-1.4,deck.z-1.4,2.8,2.8))

func _link() -> void:
	var opening: Array = Plans.DOOR[index]
	_opening = Rect2(float(opening[0])-0.11,opening[1],0.22,opening[2]-opening[1])
	var width := _opening.size.y
	_shut = Vector3(opening[0],1.6,_opening.get_center().y)
	_solid(_shut+U*1.98,Vector3(3.3,0.76,width),"steel")
	_door = _solid(_shut+U*3.2,Vector3(0.22,3.2,width),"steel")
	_door.name = "MechanicalDoor"
	_door.set_meta("thickness",0.22)
	_art.door(_door,_shut,width)

func _window_create() -> void:
	var pane: Array = Plans.GLASS[index]
	_glass = Rect2(pane[0],float(pane[1])-0.07,pane[2],0.14)
	var center := _glass.get_center()
	var size := Vector3(_glass.size.x,2.65,0.14)
	_window = _solid(Vector3(center.x,1.325,center.y),size,"glass")
	_window.name = "BreakableWindow"
	_window.set_meta("thickness",0.14)
	_window.set_meta("hp",30.0)
	_art.glass(_window,size)
	_last_broken = false

func _refresh() -> void:
	var boxes := walls.duplicate()
	if _closed: boxes.append(_opening)
	if not _last_broken: boxes.append(_glass)
	_nav.refresh(bounds,boxes)

func _survey() -> void:
	var names: Array = Plans.NAMES[index]
	zones = {"进攻方基地":spawns[0][0],"防守方基地":spawns[1][0]}
	var centers := [_shut-U*1.6,sites.front(),sites.back(),Vector3(-32,2.45,0),Vector3(32,-1.65,0),
		Vector3(-22,0,16),Vector3(24,0,13),Vector3.ZERO,Vector3(10,0,-23)]
	for i in centers.size():
		zones[names[i]] = centers[i]
	for i in sites.size():
		zones[char(65+i)+" 点"] = sites[i]
	var lanes: Array = Plans.ROUTES[index].duplicate(true)
	for side in [-1,1]:
		lanes.append([[32*side,29],[32*side,17],[32*side,0],[32*side,-17],[23*side,-12],[11*side,-26]])
	for lane: Array in lanes:
		var route: Array[Vector3] = [spawns[0][0]]
		for v in lane:
			var target := Nav.floor_point(Vector2(v[0],v[1]))
			if not _nav.usable(target):
				target = Nav.floor_point(Vector2(_nav.nearest(Vector2(target.x,target.z)))/Nav.SCALE)
			route.append(target)
		route.append(spawns[1][0])
		routes.append(route)
	for wall in walls:
		if wall.size.x < 1: continue
		for offset: Vector2 in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			var p := Nav.floor_point(wall.get_center()+offset*(wall.size/2+Vector2.ONE))
			if _nav.usable(p): cover.append(p)

func path(from: Vector3, to: Vector3) -> Array[Vector3]:
	return _nav.path(from,to)

func region(pos: Vector3) -> String:
	var names: Array = Plans.NAMES[index]
	if absf(pos.x)>30 and absf(pos.z)<16: return names[3 if pos.x<0 else 4]
	if absf(pos.x)<14 and absf(pos.z)>27: return "进攻方基地" if pos.z>0 else "防守方基地"
	for i in sites.size():
		if absf(pos.x-sites[i].x)<=6.8 and absf(pos.z-sites[i].z)<=6:
			return char(65+i)+" 点 · "+str(names[1 if i==0 else (2 if i==sites.size()-1 else 7)])
	if pos.z < -19: return names[8]
	if pos.x < -6: return names[0 if absf(pos.z)<7 else 5]
	if pos.x > 6: return names[6]
	return names[7]

func _station(actor) -> String:
	var p: Vector3 = actor.position
	var delta := p - _shut
	if absf(delta.x)<2.5 and absf(delta.z)<_opening.size.y*0.5 and absf(delta.y)<2.3:
		return "door"
	if index > 0 and Vector2(p.x-deck.x,p.z-deck.z).length() < 2:
		return "lift" if index == 1 else "cable"
	return ""

func prompt(actor) -> String:
	match _station(actor):
		"door": return "开启闸门" if _closed else "关闭闸门"
		"lift": return "下降平台" if _rise else "升起平台"
		"cable": return "脱离缆绳" if _climbing.has(actor) else "攀爬缆绳"
	return ""

func interact(actor) -> bool:
	var station := _station(actor)
	match station:
		"door":
			_closed = not _closed
			_refresh()
		"lift": _rise = not _rise
		"cable":
			if _climbing.has(actor): _climbing.erase(actor)
			else: _climbing[actor] = true
		_: return false
	if _motor:
		_motor.position = _shut if station=="door" else deck
		_motor.pitch_scale = 1. if station=="door" else (.6 if station=="lift" else 1.35)
		_motor.play()
	return true

func tick(dt: float, game) -> void:
	if not _last_broken and (not is_instance_valid(_window) or _window.is_queued_for_deletion()):
		_last_broken = true
		_refresh()
	var height := _shut.y if _closed else _shut.y+3.2
	if _door.position.y != height:
		if _closed:
			for a in game.actors:
				if a.alive and _opening.grow(0.52).has_point(Vector2(a.position.x,a.position.z)):
					_closed = false
					_refresh()
					return
		_door.position.y = move_toward(_door.position.y,height,3.8*dt)
	if index == 1:
		var y := 2.33 if _rise else -0.105
		var shift := move_toward(_lift.position.y,y,dt*1.65) - _lift.position.y
		if is_zero_approx(shift): return
		for a in game.actors:
			if not a.alive: continue
			var offset: Vector3 = a.position-_lift.position
			if absf(offset.x)>1.51 or absf(offset.z)>1.51: continue
			if offset.y <= 0 and offset.y > -2.2 and shift < 0:
				_rise = true
				return
		for a in game.actors:
			if not a.alive: continue
			var offset: Vector3 = a.position-_lift.position
			if absf(offset.x)<1.51 and absf(offset.z)<1.51 and absf(offset.y-0.12)<0.06:
				a.position.y += shift
		_lift.position.y += shift
	elif index == 2:
		for a in _climbing.keys():
			if not is_instance_valid(a) or not a.alive or a.jump or a.position.distance_to(deck)>4.2:
				_climbing.erase(a)
				continue
			var target := deck + U*2.85
			if a.position.y >= 2.68: target += Vector3.LEFT*2.15
			var direction: Vector3 = a.position.direction_to(target)
			a.velocity = direction*3.8
			a.wish = Vector3(direction.x,0,direction.z)
			if a.position.x < -30.5: _climbing.erase(a)

func reset_round() -> void:
	_closed = false
	_door.position = _shut+U*3.2
	_rise = false
	if _lift: _lift.position = deck-U*0.105
	_climbing.clear()
	if not is_instance_valid(_window) or _window.is_queued_for_deletion():
		_window_create()
	else:
		_window.set_meta("hp",30.0)
	_refresh()
