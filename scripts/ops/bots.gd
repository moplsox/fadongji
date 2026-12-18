extends Node
## Staggered visual scans feed a finite state controller. The steering and
## trigger loops run on every simulation tick; all commands go through Actor.
const UP := Vector3.UP
const NONE := Vector3.INF
# Reaction, angular dispersion, sight refresh, turn speed, skill probability,
# recoil correction, head targeting, squad radio delay.
const LEVELS := [
	[.67,2.10,.166,2.68,.20,.17,.03,1.42],
	[.45,1.34,.129,3.61,.39,.37,.08,.96],
	[.32,.92,.102,4.57,.56,.60,.18,.63],
	[.23,.64,.081,5.71,.72,.76,.27,.44],
	[.17,.40,.068,7.21,.90,.93,.42,.29],
]

class Brain:
	var unit
	var state := "buy"
	var lane := 0
	var site := 0
	var route := []
	var station := 0
	var goal := Vector3.INF
	var facing := Vector3.INF
	var path := []
	var waypoint := 0
	var timeout := 0.0
	var last := Vector3.ZERO
	var stuck := 0.0
	var sidestep := 1.0
	var escape := 0.0
	var sprint := false
	var silent := false
	var focus = null
	var memory := Vector3.INF
	var aim := Vector3.INF
	var heard := Vector3.INF
	var report := Vector3.INF
	var seen_time := -100.0
	var heard_time := -100.0
	var shared_time := -100.0
	var reaction := 0.0
	var plan := 0.0
	var scan := 0.0
	var skill := 0.0
	var aim_error := Vector2.ZERO
	var aim_refresh := 0.0
	var headshot := false
	var burst := 0
	var cease := 0.0
	var stash := false
	var hold_until := 0.0
	var initial := true
	var dead := false
	var patrol := 0
	var shield := Vector3.INF

var game
var minds: Array = []
var _profile: Array
var _time := 0.0
var _radio := [[],[]]
var _site := 0
var _defuser = null
var _retriever = null
var _next_order := 0.0
var _last_phase := ""
var _deathmatch := false
var _base := Vector3.ZERO
var _back := Vector3.BACK
var _right := Vector3.RIGHT
var _separation := 64.
var _center := Vector3.ZERO

func setup(host) -> void:
	game = host

func reset() -> void:
	minds.clear()
	_radio = [[],[]]
	_time = 0.0
	_next_order = 0.0
	_last_phase = ""
	_defuser = null
	_retriever = null
	_deathmatch = game.mode == "deathmatch"
	if game.mode == "training" or game.actors.is_empty(): return
	_base = game.arena.spawns[0][0]
	var defense:Vector3 = game.arena.spawns[1][0]
	_back = _flat(_base-defense).normalized()
	_right = UP.cross(_back)
	_center = (_base+defense)*.5
	_separation = maxf(10.,_flat(_base-defense).length())
	_profile = LEVELS[clampi(game.difficulty,0,4)]
	_site = game.rng.randi_range(0,game.arena.sites.size()-1)
	for a in game.actors:
		if a == game.me: continue
		var b := Brain.new()
		b.unit = a
		_prepare(b)
		minds.append(b)
		if game.phase=="buy": _purchase(a)

func _prepare(b:Brain) -> void:
	var a = b.unit
	var slot:int = a.id%5
	var sites:Array = game.arena.sites
	var attack:bool = a.team==game.attacking
	b.site = _site if attack else slot % sites.size()
	var main := 0 if b.site==0 else (2 if b.site==sites.size()-1 else 1)
	b.lane = main
	if _deathmatch:
		b.lane = (slot+a.deaths)%5
	elif attack:
		if slot==3: b.lane = 1 if main!=1 else game.rng.randi_range(0,1)*2
		if slot==4: b.lane = 3 if main==0 else 4
		if slot==0 and a!=game.carrier: b.lane = 2 if main==0 else 0
	elif slot==4: b.lane = 1
	b.route = game.arena.routes[b.lane].duplicate()
	if not attack: b.route.reverse()
	b.station = 1
	b.sidestep = -1 if a.id%2==0 else 1
	b.last = a.global_position
	b.skill = game.rng.randf_range(2.6,5.4)
	b.scan = a.id*.009
	b.plan = a.id*.011
	b.state = "deploy"
	b.patrol = 0
	b.initial = true

## Reserve a full buy when the team is short. Rich players spend on armour
## and utility after filling their primary slot. Retained guns have priority.
func _purchase(a) -> void:
	if a.inventory[0]<0:
		var preference:Array = [[9,10,6,5],[10,17,8,6],[12,11,16,5],[10,9,8,7],[11,12,6,13],[14,15,12,13],[10,9,11,5],[17,9,16,7]][a.hero]
		var saving:bool = game.difficulty>=2 and a.cash>=1400 and a.cash<2200 and a.streak==1 and a.id%2==0
		if not saving:
			for id in preference:
				if a.cash>=game.guns[id].price and game.buy(a,id): break
	if a.inventory[0]<0 and a.inventory[1]<=0 and a.cash>=450:
		if a.id%3==1: game.buy(a,1)
		elif a.id%3==2: game.buy(a,2 if a.cash>=800 else 3)
	if a.armor<50 and a.cash>=1000: game.buy(a,22)
	elif a.armor<25 and a.cash>=400: game.buy(a,21)
	for i in ([24,23] if a.hero in [1,3,4,5,6] else [23,24]):
		if a.cash>=150 and a.charges[i-23]<1: game.buy(a,i)
	if a.inventory[0]>=0: a.select(0)

func hear(at:Vector3,source,radius:float) -> void:
	if not is_instance_valid(source) or radius<=0.0: return
	for b in minds:
		var a = b.unit
		if not is_instance_valid(a) or a.team==source.team or not a.alive: continue
		var d:float = a.global_position.distance_to(at)
		if d>radius: continue
		# Do not keep a pointer to the emitter. Sound yields a single noisy
		# estimate, attenuated by walls, with no velocity or pose attached.
		var muffled:bool = not game.clear_line(a.eye(),at+UP*.7)
		if muffled and d>radius*.68: continue
		var err := (0.65+d*.063)*(1.55 if muffled else 1.0)
		b.heard = at+Vector3(game.rng.randf_range(-err,err),0,game.rng.randf_range(-err,err))
		b.heard_time = _time

func _see(b:Brain) -> void:
	var a = b.unit
	var best = null
	var score := INF
	if a.blind<0.39:
		for foe in game.actors:
			if foe.team==a.team or not foe.alive or not game.visible_to(a,foe): continue
			var delta:Vector3 = foe.eye()-a.eye()
			var value := delta.length() + (1.0-delta.normalized().dot(a.forward()))*14.0
			if foe==b.focus: value-=5.0
			if value<score:
				score = value
				best = foe
	if best!=b.focus:
		b.focus = best
		b.burst = 0
		b.aim_refresh = 0.
		b.plan = 0.
		if best:
			b.reaction = _time+_profile[0]*game.rng.randf_range(.84,1.21)
			b.headshot = game.rng.randf()<_profile[6] and a.gun.category!="狙击枪"
			b.shield = NONE
	if best==null: return
	b.memory = best.global_position
	b.seen_time = _time
	var head:Vector3 = best.eye()
	var chest := head-UP*(.24 if best.crouched else .34)
	b.aim = head if b.headshot or not game.clear_line(a.eye(),chest) else chest
	if b.shared_time<_time-.58:
		b.shared_time = _time
		_radio[a.team].append([_time+_profile[7],b.memory])

func _orders() -> void:
	_defuser = null
	_retriever = null
	if _deathmatch or (not game.planted and game.carrier!=null): return
	var best := INF
	for b in minds:
		var a = b.unit
		if not a.alive or (a.team==game.attacking)==game.planted: continue
		var cost:float = a.global_position.distance_to(game.bomb)
		if a.interaction=="defuse": cost-=100.0
		elif b.focus!=null: cost+=2.0
		if cost<best:
			best=cost
			if game.planted: _defuser=a
			else: _retriever=a

func tick(dt:float) -> void:
	if game.mode=="training" or game.phase not in ["live","planted"]: return
	_time += dt
	if _time>=_next_order or _last_phase!=game.phase:
		_orders()
		_next_order=_time+.27
		if _last_phase!=game.phase:
			for b in minds:
				b.plan=0.0
				b.goal=NONE
				b.shield=NONE
		_last_phase=game.phase
	for team in 2:
		var reports:Array=_radio[team]
		while not reports.is_empty() and reports.front()[0]<=_time:
			var msg = reports.pop_front()
			for b in minds:
				if b.unit.team==team and b.seen_time<msg[0]-_profile[7]:
					b.report=msg[1]
					b.shared_time=msg[0]
	for i in minds.size():
		var b:Brain=minds[i]
		var a=b.unit
		if not a.alive:
			b.dead=true
			continue
		if b.dead:
			b=Brain.new()
			b.unit=a
			_prepare(b)
			minds[i]=b
		if _time>=b.scan:
			b.scan=_time+_profile[2]
			_see(b)
		if b.focus!=null and not b.focus.alive:
			b.focus=null
			b.plan=0.
		if _time>=b.plan:
			b.plan=_time+game.rng.randf_range(.16,.25)
			_decide(b)
		_act(b,dt)

func _flat(v:Vector3) -> Vector3:
	return Vector3(v.x,0,v.z)

## Resolve objective actions every frame to avoid cancelling progress between
## thoughts. A planting attacker must stay at a site; the defuser can be
## replaced by the next closest survivor and keeps the game's checkpoint.
func _interact(b:Brain) -> bool:
	if _deathmatch: return false
	var a=b.unit
	if a==_defuser and game.planted and a.global_position.distance_to(game.bomb)<1.45:
		if game.me.alive and game.me.interaction=="defuse" and a.team==game.me.team: return false
		if b.focus==null or game.clock<9.0-game.checkpoint or a.progress>5.7:
			a.use=true
			b.state="defuse"
			return true
	if a.team!=game.attacking or game.planted: return false
	if game.carrier==null and a.global_position.distance_to(game.bomb)<1.28:
		game.pickup(a)
	if game.carrier==a and game.site(a.global_position)>=0:
		if b.focus==null or game.clock<6.0 or a.progress>3.0:
			a.plant=true
			b.state="plant"
			return true
	return false

func _act(b:Brain,dt:float) -> void:
	var a=b.unit
	a.ads=0
	if _interact(b): return
	if a.casting>0.: return
	if a.blind>.39:
		a.duck=true
		b.state="blind"
		return
	var contact:bool=b.focus!=null
	if contact:
		if b.state in ["reload","cover","save"]: _follow(b,dt)
		_engage(b,dt)
		return
	_follow(b,dt)
	var look:Vector3 = b.facing
	if look==NONE and b.waypoint<b.path.size():
		look=b.path[b.waypoint]+UP*1.58
		# Check the exit of a bend before reaching the corner.
		if b.waypoint+1<b.path.size() and a.global_position.distance_to(b.path[b.waypoint])<2.7:
			look=b.path[b.waypoint+1]+UP*1.56
	if look==NONE:
		look = a.eye()+Vector3.FORWARD.rotated(UP,a.rotation.y)*9.
	if b.state in ["hold","guard","ambush"]:
		var axis:Vector3=look-a.eye()
		var amplitude:float=.77 if b.state=="hold" else .39
		look=a.eye()+axis.rotated(UP,sin(_time*1.28+a.id)*amplitude)
		a.duck=b.state=="guard" and sin(_time*1.57+a.id)<-.43
	_turn(a,look,dt)
	if a.reloading<=0.0 and _time>b.skill: _ability(b,false)

func _turn(a,look:Vector3,dt:float,offset:=Vector2.ZERO) -> float:
	var dir:Vector3=look-a.eye()
	if dir.length_squared()<.0001: return PI
	var yaw:=atan2(-dir.x,-dir.z)+offset.x
	var tilt:=clampf(atan2(dir.y,_flat(dir).length())+offset.y,-1.32,1.32)
	var speed:float=_profile[3]*dt
	a.rotation.y=rotate_toward(a.rotation.y,yaw,speed)
	a.pitch=move_toward(a.pitch,tilt,speed)
	return absf(angle_difference(a.rotation.y,yaw))+absf(a.pitch-tilt)

func _engage(b:Brain,dt:float) -> void:
	var a=b.unit
	var distance:float=a.eye().distance_to(b.aim)
	if _time>=b.aim_refresh:
		b.aim_refresh=_time+game.rng.randf_range(.11,.23)
		var radius:float=deg_to_rad(_profile[1])*lerpf(1.,.62,smoothstep(10.,36.,distance))
		b.aim_error=Vector2(game.rng.randfn(0.,radius),game.rng.randfn(0.,radius*.84))
	var counter:=Vector2(a.recoil.x,-a.recoil.y)*deg_to_rad(1.0)*float(_profile[5])
	var error:=_turn(a,b.aim,dt,b.aim_error+counter)
	if b.reaction>_time or a.equipping>0. or a.reloading>0.: return
	if a.ammo<=0 and a.slot!=2: return
	var sniper:bool=a.gun.category=="狙击枪"
	a.ads=int(sniper or distance>17.)
	if b.cease>_time:
		if b.cease>_time+.18 and b.state=="fight" and not sniper:
			a.wish=a.global_basis.x*b.sidestep
		return
	if a.slot==2 and distance>1.99:
		a.wish=_flat(b.memory-a.global_position).normalized()
		return
	if _time>b.skill and error<.12 and _ability(b,true): return
	if a.firing>0.0 or a.burst_left>0: return
	if _flat(a.velocity).length()>(.34 if sniper else 1.25) and distance>4.0: return
	if error>.075 or not game.visible_to(a,b.focus): return
	if b.burst<=0:
		b.burst=1 if sniper or distance>31 else (game.rng.randi_range(2,3) if distance>14 else game.rng.randi_range(4,7))
		if a.gun.burst>1: b.burst=1
	a.shoot=true
	b.burst-=1
	if b.burst==0:
		var pause:float=maxf(1.0/a.gun.rate,a.gun.recover*.92)
		b.cease=_time+pause+game.rng.randf_range(.024,.17)
		b.sidestep=-b.sidestep

func _decide(b:Brain) -> void:
	var a=b.unit
	var p:Vector3=a.global_position
	var attacking:bool=a.team==game.attacking
	b.silent=false
	b.facing=NONE
	if a.slot==3 and a.interaction=="":
		a.select(0 if a.inventory[0]>=0 else 1)
	if a.slot not in [2,3,4] and a.ammo==0 and a.reserve==0:
		var other:int=1-a.slot
		if a.inventory[other]>=0 and a.magazines[other]+a.pockets[other]>0: a.select(other)
		else: a.select(2)
	if a.slot==0 and a.ammo==0 and b.focus and a.magazines[1]>0 and p.distance_to(b.memory)<8.:
		a.select(1)
	if a.reloading>0. or (a.slot not in [2,3] and a.reserve>0 and (a.ammo<1 or (a.ammo<a.gun.mag*.31 and b.focus==null and _time-b.seen_time>1.))):
		if a.reloading<=0.: a.reload()
		if b.state!="reload":
			b.shield=_cover(b,p,b.memory if b.memory!=NONE else b.heard,9.5)
		if b.memory!=NONE: b.facing=b.memory+UP*1.44
		_move(b,"reload",b.shield)
		return
	if b.focus!=null:
		if a.hp<34 and _time-b.hold_until>4. and game.difficulty>0:
			b.shield=_cover(b,p,b.memory,6.0)
			b.hold_until=_time+.79
		if b.shield!=NONE and _time<b.hold_until:
			_move(b,"cover",b.shield)
		else:
			_move(b,"fight",NONE)
		return
	if a.inventory[0]<0 and a.interaction=="":
		var near:Dictionary=game.nearby(a)
		if not near.is_empty() and near.id>=5 and near.id<18 and game.pickup(a):
			a.select(0)
	if not _deathmatch:
		if game.planted:
			if a==_defuser:
				var needed:float=7.-game.checkpoint
				var distance:=p.distance_to(game.bomb)
				if game.clock<distance/6.5+needed-.45 and distance>5. and a.gun.price>=2100 and game.difficulty>=1:
					_move(b,"save",game.arena.spawns[1][a.id%5])
					return
				_move(b,"retake",game.bomb)
				return
			_guard(b,game.bomb,attacking)
			return
		if a==_retriever and game.carrier==null:
			_move(b,"recover",game.bomb)
			return
		if game.carrier==a and (game.clock<28. or p.distance_to(game.arena.sites[b.site])<11.):
			_move(b,"deliver",game.arena.sites[b.site])
			return
	var age:=_time-b.seen_time
	var clue:=NONE
	if age<2.95: clue=b.memory
	elif _time-b.heard_time<1.51: clue=b.heard
	elif _time-b.shared_time<2.65 and b.report!=NONE and game.difficulty>0: clue=b.report
	if clue!=NONE and a!=game.carrier:
		b.facing=clue+UP*1.38
		b.silent=true
		if p.distance_to(clue)<4.35:
			_move(b,"ambush",NONE)
		else:
			_move(b,"search",clue)
		return
	if _deathmatch:
		_advance(b,true)
	elif attacking:
		_attack(b)
	else:
		_defend(b)

func _guard(b:Brain,point:Vector3,attack:bool) -> void:
	# Reserve the centre for the defuser. Others occupy separate angles and
	# watch the objective, approaching from the side of their assigned lane.
	var a=b.unit
	var p:Vector3=a.global_position
	if _time-b.seen_time<2.45: b.facing=b.memory+UP*1.44
	elif _time-b.heard_time<1.6: b.facing=b.heard+UP*1.39
	elif p.distance_to(point)<13.: b.facing=point+UP*1.13
	if b.shield==NONE or b.state not in ["guard","lockdown","retake"]:
		var flank:=Vector3(0,0,5.4).rotated(UP,TAU*(a.id%5)/5.)
		b.shield=_cover(b,point+flank,NONE,6.8,point)
		if b.shield==NONE: b.shield=point+flank*.50
	if p.distance_to(b.shield)<1.18 or (p.distance_to(point)<9. and b.waypoint>=b.path.size() and b.shield==b.goal):
		if b.facing==NONE: b.facing=point+UP*1.25
		_move(b,"guard",NONE)
	else:
		b.silent=attack and p.distance_to(point)<11.
		_move(b,"lockdown" if attack else "retake",b.shield)

func _cover(b:Brain,center:Vector3,danger:Vector3,limit:float,watch:=Vector3.INF) -> Vector3:
	var best:=NONE
	var score:=INF
	for pt:Vector3 in game.arena.cover:
		var cost:=pt.distance_to(center)
		if cost>limit: continue
		if watch!=NONE:
			if pt.distance_to(watch)<2.6 or not game.clear_line(pt+UP*1.56,watch+UP*.85): continue
		if danger!=NONE and game.clear_line(pt+UP, danger+UP*1.36): cost+=9.0
		for ally in game.actors:
			if ally==b.unit or not ally.alive or ally.team!=b.unit.team: continue
			if ally.global_position.distance_squared_to(pt)<3.: cost+=4.
		if cost<score:
			best=pt
			score=cost
	return best

func _advance(b:Brain,patrol:=false) -> void:
	var p:Vector3=b.unit.global_position
	while b.station<b.route.size() and (p.distance_to(b.route[b.station])<1.43 or (b.goal==b.route[b.station] and b.waypoint>=b.path.size())):
		b.station+=1
	if b.station>=b.route.size():
		if patrol:
			b.route.reverse()
			b.station=1
		else:
			_move(b,"deliver",game.arena.sites[b.site])
			return
	var side_route:bool=b.lane>=3 or b.lane==1
	b.silent=side_route and absf((p-_center).dot(_back))<_separation*.11 and game.difficulty>0
	_move(b,"flank" if side_route else "advance",b.route[b.station])

func _attack(b:Brain) -> void:
	var a=b.unit
	var p:Vector3=a.global_position
	var objective:Vector3=game.arena.sites[b.site]
	if game.carrier==a:
		if (p-_center).dot(_back)<0. or b.station>=b.route.size()-3:
			_move(b,"deliver",objective)
		else: _advance(b)
		return
	# An escort sticks with a moving human or AI carrier. It never derives
	# a position from an opponent or from an unrevealed enemy-held device.
	if game.carrier!=null and a.id%5==2 and game.difficulty>0:
		var ally=game.carrier
		if ally.global_position.distance_to(_base)>_separation*.08:
			var follow:Vector3=ally.global_position-_right*1.5*b.sidestep+_back*1.3
			if p.distance_to(follow)>2.4:
				_move(b,"escort",follow)
			else:
				b.facing=ally.eye()+ally.forward()*8.
				_move(b,"hold",NONE)
			return
	if p.distance_to(objective)<7. or (b.lane in [1,3,4] and (p-_center).dot(_back)< -_separation*.125) or _time>27.:
		if a.id%5 in [0,3] and _time<28. and game.difficulty>0:
			_advance(b,true)
		else:
			_guard(b,objective,true)
		return
	_advance(b)

func _defend(b:Brain) -> void:
	var a=b.unit
	var p:Vector3=a.global_position
	var site:Vector3=game.arena.sites[b.site]
	var entry:=site+_right*2.1*b.sidestep+_back*8.3
	if a.id%5==4:
		site=_center-_back*_separation*.09
		entry=_center+_back*_separation*.075
	if b.shield==NONE or b.shield.distance_to(site)>14.:
		var offset:=_right*2.75*b.sidestep+_back*(-3.5+2.*float(a.id%3))
		b.shield=_cover(b,site+offset,NONE,7.8,site)
		if b.shield==NONE: b.shield=site+offset*.6
	if _time>19.0 and (a.id%5 in [3,4] or _time>42.):
		_advance(b,true)
		return
	if p.distance_to(b.shield)<1.0 or (b.goal==b.shield and b.waypoint>=b.path.size()):
		b.facing=entry+UP*1.51
		_move(b,"hold",NONE)
		return
	b.silent=p.distance_to(site)<10. and _time>7.
	_move(b,"rotate",b.shield)

func _move(b:Brain,state:String,destination:Vector3) -> void:
	b.state=state
	if destination==NONE:
		b.path.clear()
		b.waypoint=0
		b.goal=NONE
		return
	if b.goal!=NONE and destination.distance_to(b.goal)<1.05 and b.timeout>_time: return
	b.goal=destination
	b.path=game.arena.path(b.unit.global_position,destination)
	b.waypoint=0
	b.timeout=_time+3.0

func _follow(b:Brain,dt:float) -> void:
	var a=b.unit
	var p:Vector3=a.global_position
	while b.waypoint<b.path.size() and _flat(p-b.path[b.waypoint]).length()<.33:
		b.waypoint+=1
	if b.waypoint>=b.path.size():
		b.stuck=0.
		return
	var dir:=_flat(b.path[b.waypoint]-p).normalized()
	# Resolve head-on traffic with right-of-way and a short lateral step.
	if b.stuck>.35:
		b.timeout=0.0
		b.escape=_time+.37
		b.sidestep = -b.sidestep
		b.stuck=0.
		var hint:String=game.arena.prompt(a)
		if hint=="开启闸门": game.arena.interact(a)
	if b.escape>_time:
		dir=(dir*.32+dir.cross(UP)*b.sidestep).normalized()
	else:
		for ally in game.actors:
			if ally==a or ally.team!=a.team or not ally.alive: continue
			var rel:=_flat(ally.global_position-p)
			if rel.length_squared()>.93 or rel.dot(dir)<.22: continue
			if a==game.carrier or a==_defuser: continue
			dir=(dir+dir.cross(UP)*.92*b.sidestep).normalized()
			break
	if p.distance_to(b.last)<.12:
		b.stuck+=dt
	else:
		b.stuck=0.
		b.last=p
	a.walk=b.silent
	a.wish=dir

func _ability(b:Brain,combat:bool) -> bool:
	var a=b.unit
	b.skill=_time+game.rng.randf_range(.72,1.63)
	if a.casting>0. or a.jammed>0. or a.interaction!="" or a.slot==4: return false
	if game.rng.randf()>_profile[4]: return false
	var candidates:Array=[]
	if a.ult>=7 and (combat or a.hero==6): candidates.append(3)
	if combat:
		match a.hero:
			0: candidates.append_array([0,2])
			1: candidates.append_array([1,0,2])
			2: candidates.append_array([0,2])
			3: candidates.append_array([0,1])
			4: candidates.append_array([1,2])
			5: candidates.append_array([1,2])
			6: candidates.append_array([0,1])
			7: candidates.append_array([2,0])
	elif a!=game.carrier and a!=_defuser:
		match a.hero:
			0:
				if b.state in ["flank","advance"]: candidates.append(2)
			1:
				if b.state=="hold": candidates.append(2)
			2:
				if b.state in ["search","retake","ambush"]: candidates.append(2)
			3:
				if b.state in ["search","retake","ambush"]: candidates.append(1)
			4: candidates.append(2)
			5: candidates.append_array([0,2])
			6: candidates.append(2)
			7:
				if b.state in ["guard","hold","rotate"]: candidates.append_array([0,2])
	for i in candidates:
		if i<3 and (a.charges[i]<1 or a.cooldowns[i]>0.): continue
		var pitch:float=a.pitch
		if combat and ((i==0 and a.hero!=0) or (i==2 and a.hero in [2,5,7]) or (i==1 and a.hero==3)):
			a.pitch=atan2(b.memory.y-a.eye().y,_flat(b.memory-a.global_position).length())
		var ok:bool=game.cast(a,i)
		a.pitch=pitch
		if ok:
			b.skill=_time+game.rng.randf_range(3.3,6.1)
			return true
	return false
