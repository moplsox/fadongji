extends Node3D
## Round-local ability controller. Actors own charges and status, the world
## owns deployed objects. No hidden cooldowns in engine timers or animations.
const Fx = preload("res://scripts/ops/powers_fx.gd")
# id, title, hint, price, max, cooldown, windup, range, radius, life, power
# Everything in seconds, metres and HP (slow zones use a speed multiplier).
const KIT := [
	[
		["pulse","动能弹","沿准星投掷，触敌或反弹延时引爆，冲击敌人",200,2,1.8,.22,16.,3.8,1.32,54.],
		["lift","升力场","脚下升力井，短暂托起范围内角色",150,2,2.,.16,0.,2.6,1.9,9.5],
		["dash","矢量突进","沿移动方向冲刺，静止时向前",0,1,21.,.08,5.,.7,.25,26.],
		["zero","零重力核心","腾空，低重力机动并装备脉冲武器",0,1,1.,.4,0.,1.,11.,.21],
	],[
		["burn","灼热焰池","引燃瞄准区域，灼烧站在火中的敌人",200,2,2.,.3,18.,3.6,6.,22.],
		["flare","高亮闪光","近距离闪光，遮挡物和背身会减轻致盲",250,2,2.,.33,7.,13.,1.95,1.],
		["heat","热能屏障","竖起可击碎的高热壁，灼伤近身敌人",0,1,30.,.36,10.,2.7,8.,285.],
		["overload","过载","临时提高射速和移动速度",0,1,1.,.26,0.,.8,13.,1.32],
	],[
		["rift","折叠缓域","在落点降低敌人的移动速度",150,2,2.,.21,20.,4.1,7.,.48],
		["blink","相位转移","短距传送到可站立的落点",250,2,2.,.38,8.,.6,.3,0.],
		["nebula","深空烟幕","远程制造遮挡双方视线的空间球",0,1,25.,.29,36.,4.,13.,0.],
		["gate","双向通道","连接脚下与目标位置，靠近端点互动传送",0,1,1.,.54,25.,1.3,21.,0.],
	],[
		["acid","纳米腐蚀","溶解敌人的护甲和生命",200,2,1.8,.32,18.,3.5,6.,18.],
		["mist","重雾","在目标地点释放不透明金属雾",200,2,1.5,.2,21.,3.6,11.,0.],
		["veil","粒子幕墙","竖起遮蔽视线的雾墙，再按可升降",0,1,27.,.29,16.,5.8,16.,0.],
		["storm","纳米风暴","大范围遮蔽、减速与持续伤害",0,1,1.,.62,16.,8.2,13.,12.],
	],[
		["probe","声标","遥控侦察球，鼠标转向引导飞行，再按退出",250,1,1.5,.25,2.2,11.,10.,55.],
		["shock","震荡脉冲","冲击区内敌人，干扰移动与射击",200,2,2.5,.27,13.,4.6,2.5,15.],
		["scan","声波扫描","发出声波，短暂标记范围内敌人",0,1,24.,.32,0.,18.,2.1,0.],
		["echo","回声定位","在选定区域持续回传敌人方位",0,1,1.,.45,24.,16.,12.,1.25],
	],[
		["drone","侦察无人机","自动巡航，标记机身视线内的敌人",250,1,2.,.32,13.,15.,10.,65.],
		["nova","定点致盲","向瞄准点投射定向闪光，需目标处于视线内",200,2,2.4,.42,23.,9.5,1.52,1.],
		["scanner","区域探测器","部署可摧毁的探测器，标记暴露的敌人",0,1,29.,.38,17.,13.,19.,80.],
		["jam","轨道干扰","瘫痪电子装置，干扰敌人的技能与移动",0,1,1.,.7,27.,8.2,10.,.7],
	],[
		["ice","晶体减速","在地面生成阻碍移动的结晶",200,2,2.,.28,20.,4.2,7.,.37],
		["crystal","晶体屏障","部署实体晶墙，可以开枪击碎",300,1,1.,.41,10.,3.2,25.,620.],
		["heal","重构","瞄准受伤的队友，恢复最多 65 生命",0,1,26.,.28,22.,.75,.55,65.],
		["protect","镜盾","使选定队友在时限内免受一次致命伤害",0,1,1.,.32,24.,.85,14.,35.],
	],[
		["trap","感应陷阱","感应敌人后束缚并标记，可射击或靠近拆除",150,2,2.,.26,9.,1.65,95.,40.],
		["camera","遥控监视","安放监视器并接入镜头，再按切换观察",250,1,1.,.34,12.,17.,65.,60.],
		["turret","自动防御","部署瞄准视野内敌人的可摧毁防御塔",0,1,33.,.42,10.,17.,27.,155.],
		["emp","电子封锁","大范围禁用敌方装置，阻止敌人使用技能",0,1,1.,.64,28.,13.,12.,0.],
	]
]
const GEAR := ["camera","probe","trap","scanner","drone","turret"]
const CONTROL := ["camera","probe","veil"]
const WALL := ["heat","crystal","veil"]
const FOG := ["nebula","mist","storm","veil"]
const INSIDE_SIGHT := 2.2
const BODY_HEIGHT := 1.8
const SAFE := Color("37e6da")
const DANGER := Color("ff665a")
var game
var fields: Array = []
var _scheduled: Array = []
var _flashes: Array = []
var _aim: Node3D
var _aim_key := ""
var _trajectory := ImmediateMesh.new()
var _interior: Node3D
var _interior_kind := ""
var preview_radius := 0.0
var preview_pos := Vector3.ZERO
var _capsule := CapsuleShape3D.new()
var _volume := BoxShape3D.new()
var _drone := SphereShape3D.new()
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0

static func info(hero: int, index: int) -> Dictionary:
	var spec: Array = KIT[hero][index]
	return {"id":spec[0], "name":spec[1], "desc":spec[2], "price":spec[3], "max":spec[4],
		"cooldown":spec[5], "cast":spec[6], "reach":spec[7], "radius":spec[8], "duration":spec[9],
		"power":spec[10], "hero":hero, "slot":index}

func setup(host) -> void:
	game = host
	_capsule.radius = .355
	_capsule.height = BODY_HEIGHT
	_drone.radius = .3
	for i in 8:
		var player := AudioStreamPlayer3D.new()
		player.unit_size = 6.0
		player.max_distance = 48.
		player.volume_db = -6.
		add_child(player)
		_voices.append(player)

func reset() -> void:
	for a in game.actors:
		if not is_instance_valid(a): continue
		if a.status.has("zero"): a.energy(false)
		_clear(a)
	for field in fields: _remove(field)
	fields.clear()
	for f in _flashes: f.node.free()
	_flashes.clear()
	for p in _voices: p.stop()
	_scheduled.clear()
	if is_instance_valid(_interior): _interior.free()
	_interior = null
	_interior_kind = ""
	preview(null,-1)

func _clear(a) -> void:
	for status in ["remote","zero","excess","bound","concussed","protected","lock","light","light_time","chill"]:
		a.status.erase(status)
	a.blind = 0.
	a.slow = 1.
	a.jammed = 0.
	a.gravity_scale = 1.
	a.buff = 1.
	a.revealed = 0.
	a.casting = 0.
	a.cooldowns.fill(0.)

func _tone(a, spec: Dictionary, pos: Vector3) -> void:
	var p := _voices[_voice]
	_voice = (_voice+1)%_voices.size()
	p.stop()
	p.global_position = pos
	p.stream = Fx.sound(a.hero, spec.slot)
	p.play()
	game.sound(pos, a, 22. if spec.slot==3 else 12.)

func _note(a, text: String) -> void:
	if a == game.me: game.note(text)

func _color(a) -> Color:
	return SAFE if a.team==0 else DANGER

func _ray(start: Vector3, end: Vector3, mask := 1, skip: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(start, end, mask, skip)
	q.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(q)

func _empty(shape: Shape3D, pos: Vector3, basis: Basis, skip: Array[RID] = [], mask := 3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(basis,pos)
	q.exclude = skip
	q.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func _flat(dir: Vector3) -> Vector3:
	return Vector3(dir.x,0,dir.z).normalized()

func _space(a, pos: Vector3) -> bool:
	# Recheck the support separately. An empty capsule can also mean the
	# platform under the chosen point has moved since the preview.
	var ground := _ray(pos+Vector3.UP*.10,pos-Vector3.UP*.12)
	if ground.is_empty() or ground.normal.y<.67 or ground.collider.has_meta("power_device"): return false
	return _empty(_capsule,pos+Vector3.UP*(BODY_HEIGHT*.5+.05),Basis.IDENTITY,[a.get_rid()])

func _transfer_ok(a, spec: Dictionary, pos: Vector3) -> bool:
	var here: Vector3 = a.global_position
	if pos.distance_to(here)<=1.35 or absf(pos.y-here.y)>3.4: return false
	if Vector2(here.x-pos.x,here.z-pos.z).length()>spec.reach+.01: return false
	if spec.id=="gate" and (not a.grounded or not _space(a,here)): return false
	return _space(a,pos) and _ray(a.eye(),pos+Vector3.UP*1.3).is_empty()

func _size(spec: Dictionary) -> Vector3:
	if spec.id=="veil": return Vector3(2.*spec.radius,4.1,.50)
	return Vector3(2.*spec.radius,2.56,.42)

func _friendly(a, spec: Dictionary):
	var best = null
	var alignment := .91
	for b in game.actors:
		if a==b or not b.alive or a.team != b.team: continue
		if spec.id=="heal" and b.hp>=100.: continue
		var delta: Vector3 = b.eye()-a.eye()
		var score: float = delta.normalized().dot(a.forward())
		if score < alignment or delta.length()>spec.reach: continue
		if not game.clear_line(a.eye(),b.eye()): continue
		best = b
		alignment = score
	return best

func _target(a, spec: Dictionary) -> Dictionary:
	var origin: Vector3 = a.eye()
	var here: Vector3 = a.global_position
	var direction: Vector3 = a.forward()
	var facing := _flat(direction)
	var result := {"ok":true,"pos":here,"target":null,"dir":direction,"yaw":a.rotation.y}
	if spec.id in ["heal","protect"]:
		result.target = _friendly(a,spec)
		result.ok = result.target != null
		result.pos = result.target.global_position if result.ok else here
		return result
	if spec.reach<=0.: return result
	if spec.id=="dash":
		facing = _flat(a.wish) if a.wish.length_squared()>.01 else facing
		result.dir = facing
		direction = facing
	var limit: Vector3 = origin + direction*spec.reach
	var hit := _ray(origin,limit)
	if not hit.is_empty():
		var distance := origin.distance_to(hit.position)
		limit = origin + direction*maxf(.0, distance-.08)
		if hit.normal.y < .65 and spec.id not in ["flare","nova"]:
			limit = origin + direction*maxf(.0,distance-.62)
	result.pos = limit
	if spec.id in ["flare","nova","probe"]:
		if spec.id=="probe":
			result.ok = _empty(_drone,limit,Basis.IDENTITY,[a.get_rid()])
		return result
	if spec.id=="pulse":
		# Same fixed gravity and launch velocity used in _projectile().
		result.path = _predict(a,spec)
		result.pos = result.path[-1]
		return result
	var floor_hit := _ray(limit+Vector3.UP*.05,limit+Vector3.DOWN*10.)
	if floor_hit.is_empty() or floor_hit.normal.y<.67:
		result.ok = false
		return result
	var pos: Vector3 = floor_hit.position
	result.pos = pos
	if spec.id in ["blink","gate"]:
		# Need a clear landing footprint AND headroom. Never blindly use a
		# ray end as a destination or accept points on the far side of a wall.
		result.ok = _transfer_ok(a,spec,pos)
	elif spec.id in WALL and spec.id!="veil":
		var size := _size(spec)
		_volume.size = size
		result.ok = _empty(_volume,pos+Vector3.UP*(size.y*.5+.04),Basis(Vector3.UP,a.rotation.y))
	elif spec.id in GEAR:
		var center := pos + Vector3.UP*_elevation(spec.id)
		_volume.size = _dimensions(spec.id)
		result.ok = _empty(_volume,center,Basis.IDENTITY) and _ray(pos+Vector3.UP*.04,center).is_empty()
	return result

func _toggle(a, id: String) -> Dictionary:
	if id not in CONTROL: return {}
	for field in fields:
		if field.actor==a and field.kind==id and _exists(field): return field
	return {}

func preview(a, index: int) -> void:
	if a==null or index<0 or index>3 or not a.alive:
		if is_instance_valid(_aim): _aim.queue_free()
		_aim = null
		_aim_key = ""
		preview_radius = 0.
		return
	var spec := info(a.hero,index)
	var remote := _toggle(a,spec.id)
	if not remote.is_empty() or a.status.get("remote",false):
		preview(null,-1)
		return
	var t := _target(a,spec)
	var key: String = str(spec.id) + str(t.ok)
	var c: Color = _color(a) if t.ok else DANGER
	if key!=_aim_key:
		if is_instance_valid(_aim): _aim.queue_free()
		_aim = _node(t.pos)
		_aim_key = key
		Fx.disc(_aim,spec.radius,c,a.hero,spec.slot,1.2)
		if spec.id in WALL:
			var size := _size(spec)
			Fx._piece(_aim,"box",size,Vector3.UP*(size.y*.5),Fx._paint(Color(c,.22)))
		elif spec.id in ["flare","nova","probe","pulse","heal","protect"]:
			Fx.orb(_aim,.19,Color(c,.74))
		if spec.id=="pulse":
			var path := MeshInstance3D.new()
			path.mesh = _trajectory
			path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_aim.add_child(path)
	_aim.global_position = t.pos
	_aim.rotation.y = t.yaw
	if spec.id=="pulse":
		_trajectory.clear_surfaces()
		_trajectory.surface_begin(Mesh.PRIMITIVE_LINES,Fx._paint(c.lightened(.38)))
		for i in range(1,t.path.size()):
			var end: Vector3 = _aim.to_local(t.path[i])
			var start: Vector3 = _aim.to_local(t.path[i-1])
			_trajectory.surface_add_vertex(start.lerp(end,.18))
			_trajectory.surface_add_vertex(end)
		_trajectory.surface_end()
	preview_pos = t.pos
	preview_radius = spec.radius

func cast(a, index: int) -> bool:
	if index<0 or index>3 or not a.alive or game.phase not in ["live","planted"]: return false
	if a.casting>0. or a.jammed>0. or a.interaction!="": return false
	var spec := info(a.hero,index)
	var toggle := _toggle(a,spec.id)
	if not toggle.is_empty():
		if toggle.switch>0. or toggle.disabled: return false
		toggle.switch = .55
		if spec.id=="veil":
			toggle.raised = not toggle.raised
		else:
			a.status.remote = not a.status.get("remote",false)
		_tone(a,spec,toggle.pos)
		return true
	if a.status.get("remote",false): return false
	if a.cooldowns[index]>.0: return false
	if index==3:
		if a.ult<7:
			_note(a,"终极技能需 7 点充能")
			return false
	elif a.charges[index]<=0:
		_note(a,"技能次数不足")
		return false
	var t := _target(a,spec)
	if not t.ok:
		_note(a,"请瞄准可见的队友" if spec.id in ["heal","protect"] else "落点被占用或没有可站立的地面")
		return false
	if index==3: a.ult -= 7
	else: a.charges[index] -= 1
	a.cooldowns[index] = spec.cooldown
	a.casting = spec.cast
	a.last_cast = index
	a.ads = 0
	_scheduled.append({"actor":a,"spec":spec,"t":t})
	game.arms.event(a,"skill")
	_tone(a,spec,a.eye())
	return true

func _node(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = pos
	return n

func _burst(pos: Vector3, radius: float, a, life := .32, slot := -1) -> void:
	var ring := _node(pos)
	var c := _color(a)
	Fx.impact(ring,radius,c,a.hero,a.last_cast if slot<0 else slot)
	_flashes.append({"node":ring,"life":life,"left":life,"expand":true})

func _beam(start: Vector3, end: Vector3, a) -> void:
	var beam := _node(start)
	Fx.beam(beam,Vector3.ZERO,end-start,_color(a))
	_flashes.append({"node":beam,"left":.10,"expand":false})

func _device(pos: Vector3, size: Vector3, hp: float) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 2
	b.set_meta("surface","steel")
	b.set_meta("hp",hp)
	b.set_meta("power_device",true)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	add_child(b)
	b.global_position = pos
	return b

func _dimensions(kind: String) -> Vector3:
	match kind:
		"trap": return Vector3(.46,.13,.46)
		"drone": return Vector3(.72,.22,.32)
		"turret": return Vector3(.49,.66,.60)
		_: return Vector3(.37,.37,.37)

func _elevation(kind: String) -> float:
	match kind:
		"trap": return .085
		"turret","scanner": return .36
		"camera": return 1.72
		"drone": return 2.37
		_: return 0.

func _field(a, spec: Dictionary, node: Node3D) -> Dictionary:
	var f := {"actor":a,"team":a.team,"kind":spec.id,"spec":spec,"node":node,"pos":node.global_position,
		"left":spec.duration,"age":0.,"next":0.,"switch":0.,"disabled":false,"peer":null}
	fields.append(f)
	return f

func _exists(f: Dictionary) -> bool:
	return f.left>0. and is_instance_valid(f.node) and not f.node.is_queued_for_deletion() \
		and is_instance_valid(f.actor) and float(f.node.get_meta("hp",1.))>0.

func _remove(f: Dictionary) -> void:
	if f.kind in ["camera","probe"] and is_instance_valid(f.actor): f.actor.status.erase("remote")
	if is_instance_valid(f.node): f.node.free()
	if is_instance_valid(f.peer): f.peer.free()

func _cancel(a, spec: Dictionary) -> void:
	a.cooldowns[spec.slot] = 0.
	if spec.slot==3: a.ult = 7
	else: a.charges[spec.slot] += 1
	_note(a,"目标已失效，返还技能次数")

func _resolve(a, spec: Dictionary, t: Dictionary) -> void:
	var c := _color(a)
	var pos: Vector3 = t.pos
	var here: Vector3 = a.global_position
	var kind: String = spec.id
	var amount: float = spec.power
	var radius: float = spec.radius
	match kind:
		"dash":
			a.impulse = t.dir*amount
			_beam(a.eye(),pos+Vector3.UP,a)
			_burst(here,radius,a)
		"zero":
			a.status.zero = spec.duration
			a.gravity_scale = amount
			a.velocity.y = 5.1
			a.energy(true)
			_burst(here,radius,a)
		"overload":
			a.status.excess = spec.duration
			a.buff = amount
			_burst(here,radius,a)
		"heal","protect":
			var b = t.target
			if not is_instance_valid(b) or not b.alive or not game.clear_line(a.eye(),b.eye()) or a.eye().distance_to(b.eye())>spec.reach or (kind=="heal" and b.hp>=100.):
				_cancel(a,spec)
				return
			if kind=="heal": b.hp = minf(100.,b.hp+amount)
			else: b.status.protected = spec.duration
			_beam(a.eye(),b.eye(),a)
			_burst(b.global_position+Vector3.UP,radius,a,.52)
		"blink","gate":
			if not _transfer_ok(a,spec,pos):
				_cancel(a,spec)
				return
			if kind=="blink":
				_teleport(a,pos)
			else:
				var f := _field(a,spec,_node(here))
				f.peer = _node(pos)
				Fx.gate(f.node,radius,c)
				Fx.gate(f.peer,radius,c)
		"flare","nova":
			_flash(a,spec,pos)
		"pulse":
			var f := _field(a,spec,_node(a.eye()))
			Fx.orb(f.node,.11,c)
			f.speed = _launch(t.dir)
			f.bounces = 0
		"heat","crystal","veil":
			var size := _size(spec)
			var center := pos + Vector3.UP*(size.y*.5+.04)
			var n: Node3D
			if kind=="veil":
				n = _node(center)
				Fx.smoke(n,size,c,a.hero,spec.slot,false)
			else:
				_volume.size = size
				if not _empty(_volume,center,Basis(Vector3.UP,t.yaw)):
					_cancel(a,spec)
					return
				n = _device(center,size,amount)
				Fx.barrier(n,size,c,kind=="crystal")
			n.rotation.y = t.yaw
			var f := _field(a,spec,n)
			f.half = size*.5
			f.raised = true
			f.switch = .45
		"nebula","mist","storm":
			var n := _node(pos+Vector3.UP*1.05)
			Fx.smoke(n,Vector3.ONE*(radius*2.),c,a.hero,spec.slot,true)
			_field(a,spec,n)
		"probe","camera","trap","drone","scanner","turret":
			var center := pos + Vector3.UP*_elevation(kind)
			_volume.size = _dimensions(kind)
			if not _empty(_volume,center,Basis.IDENTITY):
				_cancel(a,spec)
				return
			var n := _device(center,_volume.size,amount)
			var f := _field(a,spec,n)
			f.top = Fx.gadget(n,kind,c)
			f.top.rotation.y = t.yaw
			f.direction = t.dir
			f.switch = .21
			f.spawn = center
			f.next = .48
			f.check_at = 0.
			if kind in ["probe","camera"] and a==game.me:
				a.status.remote = true
			if kind=="trap":
				var ring := Fx.disc(n,radius,c,a.hero,spec.slot,.24)
				ring.position.y = -.05
		"scan","shock":
			_burst(pos,radius,a,.6)
			for b in game.actors:
				if b.team==a.team or not b.alive: continue
				if b.global_position.distance_to(pos)>radius: continue
				if kind=="scan": b.revealed = maxf(b.revealed,spec.duration)
				elif _ray(pos+Vector3.UP*.27,b.eye()).is_empty():
					b.status.concussed = spec.duration
					game.hurt(b,a,amount,"技能",spec.name)
		_:
			var n := _node(pos)
			_field(a,spec,n)
			Fx.disc(n,radius,c,a.hero,spec.slot)
			if kind in ["ice","burn","acid","rift"]:
				Fx.hazard(n,kind,radius,c)

func _teleport(a, pos: Vector3) -> void:
	_burst(a.global_position,.78,a)
	a.global_position = pos+Vector3.UP*.055
	a.velocity = Vector3.ZERO
	a.impulse = Vector3.ZERO
	a.status.lock = .68
	a.reset_physics_interpolation()
	_burst(pos,.78,a)

func _flash(a, spec: Dictionary, pos: Vector3) -> void:
	_burst(pos,.84,a,.24)
	for b in game.actors:
		if b.team==a.team or not b.alive: continue
		var delta: Vector3 = pos-b.eye()
		var length := delta.length()
		if length>spec.radius or not game.clear_line(b.eye(),pos): continue
		var alignment := clampf(delta.normalized().dot(b.forward()),-.75,.72)
		var facing := smoothstep(-.76,.69,alignment)
		var intensity := (1.-.57*smoothstep(spec.radius*.45,spec.radius,length))*(.08+.92*facing)
		if intensity<b.blind: continue
		b.status.light = intensity
		b.status.light_time = spec.duration*intensity
		b.blind = intensity

func prevent_death(victim) -> bool:
	if victim.status.get("protected",0.)<=0.: return false
	victim.status.erase("protected")
	victim.hp = info(6,3).power
	_burst(victim.global_position+Vector3.UP,1.,victim,.34,3)
	_note(victim,"镜盾破碎，抵挡了一次致命伤害")
	return true

func _launch(direction: Vector3) -> Vector3:
	return direction*15. + Vector3.UP*2.

func _arc(pos: Vector3, speed: Vector3, step: float, a) -> Dictionary:
	speed.y -= 14.*step
	var hit := _ray(pos,pos+speed*step,3,[a.get_rid()])
	if hit.is_empty():
		return {"pos":pos+speed*step,"speed":speed,"bounce":false,"contact":false}
	if hit.normal.is_zero_approx():
		return {"pos":pos,"speed":Vector3.ZERO,"bounce":false,"contact":true}
	return {"pos":hit.position+hit.normal*.034,"speed":speed.bounce(hit.normal)*.68,
		"bounce":true,"contact":(hit.collider.collision_layer&2)!=0}

func _predict(a, spec: Dictionary) -> PackedVector3Array:
	var p: Vector3 = a.eye()
	var path := PackedVector3Array([p])
	var v := _launch(a.forward())
	var bounce := 0
	for i in 40:
		var step := _arc(p,v,spec.duration/40.,a)
		p = step.pos
		path.append(p)
		v = step.speed
		if step.bounce: bounce += 1
		if bounce>=3 or step.contact: break
	return path

func _projectile(f: Dictionary, dt: float) -> void:
	var step := _arc(f.pos,f.speed,dt,f.actor)
	f.speed = step.speed
	f.pos = step.pos
	f.node.global_position = f.pos
	if step.bounce: f.bounces += 1
	if f.bounces<3 and not step.contact and f.left>0.: return
	f.left = 0.
	_burst(f.pos,f.spec.radius,f.actor,.32,f.spec.slot)
	_tone(f.actor,f.spec,f.pos)
	for b in game.actors:
		if not b.alive or b.team==f.team: continue
		var dir: Vector3 = b.global_position + Vector3.UP - f.pos
		if dir.length()>f.spec.radius or not _ray(f.pos,b.eye()).is_empty(): continue
		var falloff: float = 1.-.65*dir.length()/f.spec.radius
		b.impulse += _flat(dir)*falloff*15.
		b.velocity.y = 4.*falloff
		game.hurt(b,f.actor,f.spec.power*falloff,"技能",f.spec.name)

func _inside(f: Dictionary, pos: Vector3) -> bool:
	if f.kind=="veil":
		return f.node.visible and AABB(-f.half,f.half*2.).has_point(f.node.to_local(pos))
	return pos.distance_squared_to(f.pos)<f.spec.radius*f.spec.radius

func blocks(start: Vector3, end: Vector3) -> bool:
	for f in fields:
		if f.kind not in FOG or not _exists(f) or not f.node.visible: continue
		if _inside(f,start) and _inside(f,end):
			if start.distance_squared_to(end)>INSIDE_SIGHT*INSIDE_SIGHT: return true
			continue
		if f.kind=="veil":
			var box := AABB(-f.half,f.half*2.)
			if box.intersects_segment(f.node.to_local(start),f.node.to_local(end))!=null: return true
		else:
			var r2: float = f.spec.radius*f.spec.radius
			var near := Geometry3D.get_closest_point_to_segment(f.pos,start,end)
			if near.distance_squared_to(f.pos)<r2: return true
	return false

# The opaque shell cuts off sight across the cloud boundary. A smaller
# opaque surface around the lens matches the same range limit inside it.
func _fog_view(eye: Vector3) -> void:
	for f in fields:
		if f.kind not in FOG or not _exists(f) or not _inside(f,eye): continue
		var key: String = f.kind+str(f.team)
		if key!=_interior_kind:
			if is_instance_valid(_interior): _interior.free()
			_interior = _node(eye)
			_interior_kind = key
			Fx.smoke(_interior,Vector3.ONE*(2.*INSIDE_SIGHT),_color(f.actor),f.spec.hero,f.spec.slot,true,true)
		_interior.global_position = eye
		_interior.show()
		return
	if is_instance_valid(_interior): _interior.hide()

func _near(a) -> Dictionary:
	if not a.alive or a.status.get("remote",false) or a.casting>0. or a.interaction!="": return {}
	for f in fields:
		if f.kind not in ["gate","trap"] or not _exists(f): continue
		if f.kind=="gate":
			if a.status.get("lock",0.)>0.: continue
			for side in [f.node,f.peer]:
				if a.global_position.distance_to(side.global_position)<f.spec.radius and _ray(a.eye(),side.global_position+Vector3.UP).is_empty():
					return {"field":f,"to":f.pos if side==f.peer else f.peer.global_position}
		elif f.team!=a.team and a.global_position.distance_to(f.pos)<2.5:
			if _ray(a.eye(),f.pos,1,[f.node.get_rid()]).is_empty(): return {"field":f}
	return {}

func prompt(a) -> String:
	var hit := _near(a)
	if hit.is_empty(): return ""
	return "使用双向通道" if hit.has("to") else "拆除感应陷阱"

func interact(a) -> bool:
	var hit := _near(a)
	if hit.is_empty(): return false
	if hit.has("to"):
		if not _space(a,hit.to):
			_note(a,"通道出口被占用")
			return true
		_teleport(a,hit.to)
	else:
		hit.field.left = 0.
		_note(a,"陷阱已拆除")
	return true

func _disabled(f: Dictionary) -> bool:
	for zone in fields:
		if zone.kind not in ["emp","jam"] or zone.team==f.team or not _exists(zone): continue
		if zone.pos.distance_to(f.pos)<zone.spec.radius: return true
	return false

func _watch(f: Dictionary, dt: float) -> void:
	var remote: bool = f.actor.alive and f.actor.status.get("remote",false)
	if remote:
		f.direction = f.actor.forward()
		f.top.rotation = Vector3(f.actor.pitch,f.actor.rotation.y,0)
	if f.kind=="camera": return
	var speed := 3.8 if remote else 2.45
	var flight: Vector3 = f.direction
	if not remote:
		flight = _flat(f.direction)
	if f.kind=="drone":
		flight = _flat(f.direction).rotated(Vector3.UP,f.age*.7)
	var pos: Vector3 = f.pos + flight*speed*dt
	if _empty(_drone,pos,Basis.IDENTITY,[f.node.get_rid()],3):
		f.pos = pos
		f.node.global_position = pos
	elif not remote:
		f.direction = f.direction.rotated(Vector3.UP,PI*.38)

func adjust_camera(camera: Camera3D, viewer) -> void:
	if is_instance_valid(viewer) and viewer.alive and viewer.status.get("remote",false):
		for f in fields:
			if f.actor!=viewer or f.kind not in ["camera","probe"] or not _exists(f) or f.disabled: continue
			camera.global_position = f.pos
			camera.global_rotation = Vector3(viewer.pitch,viewer.rotation.y,0)
			# Hide own casing while looking through its lens.
			f.top.hide()
			break
	_fog_view(camera.global_position)

func _gear(f: Dictionary, dt: float) -> void:
	if f.kind in ["probe","camera"]:
		f.top.visible = not (f.actor==game.me and f.actor.status.get("remote",false))
	if f.age>=f.check_at:
		f.disabled = _disabled(f)
		f.check_at = f.age+.1
		if f.disabled and f.kind in ["probe","camera"]: f.actor.status.erase("remote")
	if f.disabled: return
	if f.kind in ["probe","drone","camera"]: _watch(f,dt)
	if f.age<f.next: return
	f.next = f.age + (.10 if f.kind=="trap" else .32)
	var best = null
	var distance: float = f.spec.radius
	for b in game.actors:
		if b.team==f.team or not b.alive: continue
		var dst: Vector3 = b.eye() if f.kind!="trap" else b.global_position + Vector3.UP*.22
		var dir: Vector3 = dst-f.pos
		if dir.length()>distance: continue
		if f.kind in ["camera","probe"] and f.direction.dot(dir.normalized())<.49: continue
		if not _ray(f.pos,dst,1,[f.node.get_rid()]).is_empty(): continue
		if f.kind!="trap" and blocks(f.pos,dst): continue
		if f.kind=="turret":
			best = b
			distance = dir.length()
		elif f.kind=="trap":
			b.status.bound = 2.5
			b.revealed = maxf(b.revealed,3.)
			game.hurt(b,f.actor,16.,"技能",f.spec.name)
			_burst(f.pos,f.spec.radius,f.actor,.32,f.spec.slot)
			_tone(f.actor,f.spec,f.pos)
			f.left = 0.
			return
		else:
			b.revealed = maxf(b.revealed,.9)
	if best!=null:
		f.top.look_at(best.eye(),Vector3.UP if _flat(best.eye()-f.pos)!=Vector3.ZERO else Vector3.RIGHT)
		_beam(f.pos,best.eye(),f.actor)
		_tone(f.actor,f.spec,f.pos)
		game.hurt(best,f.actor,9.,"技能",f.spec.name)
		f.next = f.age+.52

func _zone(f: Dictionary) -> void:
	if f.age<f.next: return
	var interval := .25
	if f.kind=="echo":
		interval = f.spec.power
		_burst(f.pos,f.spec.radius,f.actor,.52,f.spec.slot)
	f.next = f.age+interval
	for b in game.actors:
		if not b.alive: continue
		if b.team==f.team and f.kind!="lift": continue
		var dist: float = f.pos.distance_to(b.global_position)
		if f.kind=="heat":
			var local: Vector3 = f.node.to_local(b.global_position+Vector3.UP)
			if absf(local.x)>f.half.x+.7 or absf(local.z)>1.02 or absf(local.y)>f.half.y: continue
			game.hurt(b,f.actor,6.,"技能",f.spec.name)
			continue
		if dist>f.spec.radius: continue
		if f.kind in ["ice","burn","acid","rift","lift"]:
			if absf(b.global_position.y-f.pos.y)>1.4 or not _ray(f.pos+Vector3.UP*.23,b.eye()).is_empty(): continue
		match f.kind:
			"lift":
				if b.velocity.y<=.2: b.velocity.y = f.spec.power
			"jam","emp":
				b.jammed = maxf(b.jammed,.41)
				if f.kind=="jam": _slow(b,f.spec.power)
			"ice","rift":
				_slow(b,f.spec.power)
			"burn","acid","storm":
				if f.kind=="storm": _slow(b,.74)
				if f.kind=="acid": b.armor = maxf(0.,b.armor-3.)
				game.hurt(b,f.actor,f.spec.power*interval,"技能",f.spec.name)
			"echo":
				b.revealed = maxf(b.revealed,.94)

func _slow(a, factor: float) -> void:
	# Overlapping fields refresh only their own multiplier. Leaving ice
	# while still in a weaker rift must release the stronger effect.
	if not a.status.has("chill"): a.status.chill = {}
	a.status.chill[factor] = .4
	a.slow = minf(a.slow,factor)

func _status(a, dt: float) -> void:
	a.casting = maxf(0.,a.casting-dt)
	a.jammed = maxf(0.,a.jammed-dt)
	a.revealed = maxf(0.,a.revealed-dt)
	for i in 4:
		if a.cooldowns[i]<=0.: continue
		a.cooldowns[i] = maxf(0.,a.cooldowns[i]-dt)
		if i==2 and a.cooldowns[i]<=0.: a.charges[i] = 1
	var s: Dictionary = a.status
	if not a.alive:
		if s.has("zero"): a.energy(false)
		for key in ["zero","chill","bound","concussed","excess","protected","light","light_time","remote"]:
			s.erase(key)
		a.blind = 0.
		a.gravity_scale = 1.
		a.slow = 1.
		a.buff = 1.
		return
	for tag in ["zero","excess","bound","concussed","protected","lock","light_time"]:
		if not s.has(tag): continue
		s[tag] -= dt
		if s[tag]<=.0:
			s.erase(tag)
			if tag=="zero": a.energy(false)
			if tag=="light_time": s.erase("light")
	a.blind = s.get("light",0.)*smoothstep(0.,.8,s.get("light_time",0.))
	a.slow = 1.
	if s.has("chill"):
		for factor in s.chill.keys():
			s.chill[factor] -= dt
			if s.chill[factor]<=0.: s.chill.erase(factor)
			else: a.slow = minf(a.slow,factor)
		if s.chill.is_empty(): s.erase("chill")
	a.buff = 1.
	a.gravity_scale = 1.
	if s.has("zero"):
		a.gravity_scale = KIT[0][3][10]
		if not a.grounded:
			a.velocity.x = move_toward(a.velocity.x,a.wish.x*7.,dt*18.)
			a.velocity.z = move_toward(a.velocity.z,a.wish.z*7.,dt*18.)
	if s.has("excess"):
		a.buff = KIT[1][3][10]
		a.slow *= 1.14
	if s.has("concussed"):
		a.slow *= .46
		a.buff *= .58
	if s.has("bound"): a.slow *= .18
	if a.jammed>0.: s.erase("remote")

func tick(dt: float) -> void:
	for a in game.actors:
		_status(a,dt)
	for i in range(_scheduled.size()-1,-1,-1):
		var job: Dictionary = _scheduled[i]
		var a = job.actor
		if not is_instance_valid(a) or not a.alive:
			_scheduled.remove_at(i)
			continue
		if a.casting>0.: continue
		_scheduled.remove_at(i)
		if a.jammed>0.: _cancel(a,job.spec)
		else: _resolve(a,job.spec,job.t)
	for i in range(fields.size()-1,-1,-1):
		var f: Dictionary = fields[i]
		if not _exists(f):
			_remove(f)
			fields.remove_at(i)
			continue
		f.left -= dt
		f.age += dt
		f.switch -= dt
		match f.kind:
			"pulse":
				_projectile(f,dt)
			"camera","turret","drone","scanner","trap","probe":
				_gear(f,dt)
			"veil":
				var y: float = f.pos.y if f.raised else f.pos.y - f.half.y*2.15
				f.node.global_position.y = move_toward(f.node.global_position.y,y,dt*12.)
				f.node.visible = f.raised or f.node.global_position.y>y
			"gate","nebula","mist","crystal":
				pass
			_:
				_zone(f)
	for i in range(_flashes.size()-1,-1,-1):
		var flash: Dictionary = _flashes[i]
		flash.left -= dt
		if flash.left<=0.:
			flash.node.free()
			_flashes.remove_at(i)
		elif flash.expand:
			flash.node.scale = Vector3.ONE*maxf(.01,1.-pow(flash.left/flash.life,2.))
