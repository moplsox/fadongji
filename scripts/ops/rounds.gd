extends "res://scripts/ops/loadout.gd"
## All game time is advanced here, including the race between the fuse and defuse.
const Shots = preload("res://scripts/ops/ballistics.gd")
const Actor = preload("res://scripts/ops/actor.gd")
const Heroes = preload("res://scripts/ops/heroes.gd")
var site_radius := 4.2
var scores := [0,0]
var round_no := 0
var clock := 0.
var elapsed := 0.
var winner := -1
var reason := ""
var checkpoint := 0.
var target := 13
var buy_time := 30.
var live_time := 100.
var feed := []
var spotted := []
var defuser
var armer
var overtime := false
var settle := 0
var _next_scan := 0.
var _ending := false

func configure(options: Dictionary) -> void:
	target = {"quick":5,"ranked":13,"deathmatch":40,"training":0}.get(mode,clampi(options.get("rounds",5),1,13))
	attacking = 1 if mode=="custom" and options.get("defend",false) else 0
	buy_time = clampf(options.get("buy",30),5,60) if mode=="custom" else T.BUY
	live_time = clampf(options.get("time",100),30,180) if mode=="custom" else T.LIVE
	initial = clampi(options.get("cash",800),800,T.LIMIT) if mode=="custom" else T.INITIAL
	if practice(): initial = T.LIMIT
	round_no = 0
	scores = [0,0]
	elapsed = 0.
	_next_scan = 0.
	overtime = false
	_ending = false
	var labels := ["你","流沙","夏至","磁针","露珀","银环","海隼","夜舟","银杏","灯塔"]
	for i in 10:
		var a = Actor.new()
		add_child(a)
		var hero := (hero_id + i) % 8
		a.setup(self,i,hero,labels[i]+" · "+Heroes.info(hero).name)
		actors.append(a)
	me = actors[0]
	device = Models.build(19,true)
	arena.add_child(device)
	new_round()

func _spawn(a, reset:bool) -> void:
	var p:Vector3 = arena.spawns[0 if a.team==attacking else 1][a.id%5]
	if map_id>=CUSTOM_START:
		if mode=="training" and a.team==1 and arena.training_spawns.size()==5:
			p = arena.training_spawns[a.id%5]
	elif mode=="training":
		if a.team==1: p = Vector3((a.id-7)*2.35,0,25.5+abs(a.id-7)*.8)
		elif a.id>0: p = Vector3((a.id-2.5)*3.,0,35.5)
	a.spawn(p,reset)
	if map_id>=CUSTOM_START:
		var point:Vector3 = arena.spawns[1 if a.team==attacking else 0][0]
		if mode=="training" and a.team==0 and arena.training_spawns.size()==5:
			point = arena.training_spawns[2]
		a.rotation.y = atan2(p.x-point.x,p.z-point.z)
	if practice():
		a.cash = T.LIMIT
		a.armor = 50.
		a.ult = 7 if mode=="training" else a.ult
		a.charges.assign([1,1,1,0])
		_issue(a,0,9 if a==me or mode=="training" else [9,10,5,6,11][a.id%5],25,75)
		a.ammo = a.gun.mag
		a.reserve = a.gun.reserve
		a.equipping = 0.
	if a==me: viewer = a

func new_round() -> void:
	powers.reset()
	arms.reset()
	arena.reset_round()
	for item in drop_list: item.model.queue_free()
	drop_list.clear()
	feed.clear()
	spotted.clear()
	reason = ""
	winner = -1
	armer = null
	defuser = null
	carrier = null
	round_no += 1
	var half := round_no==target and target>1
	overtime = not practice() and target>1 and mini(scores[0],scores[1])>=target-1
	if half or overtime:
		attacking = 1-attacking
		note("加时 · 每局交换攻守，领先两分取胜" if overtime else "半场换边 · 装备与经济重置")
		if overtime: initial = 5000
	phase = "live" if practice() else "buy"
	clock = (480. if mode=="deathmatch" else 0.) if practice() else buy_time
	checkpoint = 0.
	planted = false
	device.hide()
	for a in actors: _spawn(a,round_no==1 or half or overtime)
	if not practice(): _carry(actors[0 if attacking==0 else 5])
	bots.reset()
	settle = 2

func skip_buy() -> void:
	if phase!="buy": return
	for a in actors:
		a.refunds.clear()
		a.prior.clear()
	phase = "live"
	clock = live_time
	if ui and ui.page=="shop": ui.g.open_panel("")
	note("进攻 · 夺取目标区并安装相位核心" if attacking==0 else "防守 · 守住目标区，阻止引爆")

func site(p:Vector3) -> int:
	for i in arena.sites.size():
		var q:Vector3 = arena.sites[i]
		if absf(p.y-q.y)<1.65 and Vector2(p.x-q.x,p.z-q.z).length()<=site_radius: return i
	return -1

func clear_line(p:Vector3,q:Vector3) -> bool:
	if p.is_equal_approx(q): return true
	if powers.blocks(p,q): return false
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p,q,1)).is_empty()

func visible_to(a,b) -> bool:
	if not a.alive or not b.alive or a.blind>=.39: return false
	if a.forward().dot(a.eye().direction_to(b.eye()))<.485: return false
	return clear_line(a.eye(),b.eye()) or clear_line(a.eye(),b.eye()-Vector3.UP*.32)

func scan() -> void:
	while feed and elapsed-feed[0].time > 6.: feed.pop_front()
	if elapsed < _next_scan: return
	_next_scan = elapsed+.09
	spotted.clear()
	for foe in actors:
		if foe.team==0 or not foe.alive: continue
		for ally in actors:
			if ally.team==0 and (foe.revealed>0 or visible_to(ally,foe)):
				spotted.append(foe)
				break

func cast(a,index:int) -> bool:
	if a.interaction!="" or not a.alive: return false
	if powers.cast(a,index):
		a.inspecting = 0.
		a.reloading = 0.
		a.ads = 0
		a.burst_left = 0
		return true
	return false

func fire(a) -> void:
	Shots.fire(self,a)

func sound(at:Vector3,source,radius:float) -> void:
	bots.hear(at,source,radius)

func hurt(victim,source,amount:float,zone: String="技能",weapon:String="",through:bool=false) -> void:
	if not victim.alive or phase not in ["live","planted"] or amount<=0: return
	if source!=null and source.team==victim.team and source!=victim: return
	var taken := minf(ceilf(amount),victim.hp+victim.armor)
	var absorb := minf(victim.armor,floorf(taken*2./3.))
	victim.armor -= absorb
	victim.hp = maxf(0.,victim.hp-(taken-absorb))
	victim.hit_time = .43
	var killer:String = source.title if source else "环境"
	var entry := {"attacker":killer,"victim":victim.title,"amount":int(taken),"zone":zone,"weapon":weapon}
	victim.report.append(entry)
	if source!=null and source!=victim:
		source.confirm = .16
		source.report.append(entry)
		victim.assist_ids[source.id] = true
		var dir:Vector3 = victim.global_basis.inverse()*(source.global_position-victim.global_position)
		victim.hit_angle = atan2(dir.x,-dir.z)
	if victim.hp>0 or powers.prevent_death(victim): return
	victim.killer = killer
	victim.alive = false
	victim.deaths += 1
	victim.ult = mini(7,victim.ult+1)
	victim.dead_time = 0.
	victim.enable_body(false)
	victim.ads = 0
	victim.interaction = ""
	victim.progress = 0.
	if carrier==victim: _drop(victim,3,0.)
	if not practice(): _drop(victim,0 if victim.inventory[0]>=0 else 1,.22)
	if source and source!=victim:
		source.kills += 1
		source.cash = mini(T.LIMIT,source.cash+T.KILL)
		source.ult = mini(7,source.ult+1)
		source.frag = .65
		if mode=="deathmatch": scores[source.team] += 1
	for ix in victim.assist_ids:
		if actors[ix]!=source: actors[ix].assists += 1
	feed.append({"killer":killer,"dead":victim.title,"team":source.team if source else -1,"weapon":weapon,
		"head":zone=="头部","through":through,"time":elapsed})
	if feed.size()>5: feed.pop_front()

func _action(a) -> String:
	if practice() or not a.alive or not a.grounded or a.casting>0 or a.status.get("remote",false): return ""
	if phase=="live" and a==carrier and site(a.global_position)>=0:
		return "plant"
	if phase=="planted" and a.team!=attacking and can_take(a,bomb):
		return "defuse"
	return ""

func prompt() -> String:
	if not me or not me.alive or phase=="end": return ""
	var key := key_text("use")+"  "
	match _action(me):
		"plant": return key+"长按安装相位核心"
		"defuse": return key+"长按拆除相位核心"
	if not practice() and not planted and carrier==null and me.team==attacking and can_take(me,bomb):
		return key+"拾取相位核心"
	var cue:String = powers.prompt(me)
	if not cue.is_empty(): return key+cue
	cue = arena.prompt(me)
	if not cue.is_empty(): return key+cue
	var item := nearby(me)
	if item: return key+"拾取 "+guns[item.id].name
	if phase=="buy": return key_text("shop")+"  购买装备     "+key_text("skip")+"  提前开局"
	return ""

func interact(a) -> void:
	if not a.alive or _action(a)!="": return
	if not practice() and not planted and carrier==null and a.team==attacking and can_take(a,bomb):
		pickup(a)
		return
	if powers.interact(a) or arena.interact(a): return
	pickup(a)

func _channel(a,dt:float) -> bool:
	var what := _action(a) if a.use or a.plant else ""
	if what=="defuse" and (not a.use or (defuser and defuser!=a)): what = ""
	if what=="":
		a.interaction = ""
		a.progress = 0.
		return false
	if what=="defuse": defuser = a
	if a.interaction!=what:
		a.interaction = what
		a.progress = checkpoint if what=="defuse" else 0.
		a.reloading = 0.
		a.ads = 0
		a.inspecting = 0.
		a.burst_left = 0
		arms.event(a,what)
		sound(a.global_position,a,25.)
	var duration := T.PLANT if what=="plant" else T.DEFUSE
	var remaining:float = duration-a.progress
	a.progress += dt
	if what=="defuse" and a.progress>=T.DEFUSE*.5-.00001: checkpoint = T.DEFUSE*.5
	if remaining > dt+.00001: return false
	# Compare actual time-to-finish, independent of physics tick order. Fuse wins ties.
	if remaining>=clock-.00001: return false
	a.interaction = ""
	a.progress = 0.
	a.ult = mini(7,a.ult+1)
	if what=="defuse":
		round_end(1-attacking,"相位核心已拆除")
	else:
		armer = a
		carrier = null
		a.inventory[3] = -1
		if a.slot==3: a.select(0 if a.inventory[0]>=0 else (1 if a.inventory[1]>=0 else 2),true)
		_device_at(a.global_position)
		planted = true
		phase = "planted"
		clock = T.FUSE
		for mate in actors:
			if mate.team==attacking: mate.cash = mini(T.LIMIT,mate.cash+T.PLANT_PAY)
		note("核心已安装 · "+char(65+site(bomb))+" 区")
	return true

func round_end(team:int,why:String) -> void:
	if phase in ["over","end"]: return
	winner = team
	reason = why
	phase = "end"
	clock = T.END
	if practice():
		_ending = true
		return
	scores[team] += 1
	_ending = scores[team]>=target and (target==1 or absi(scores[0]-scores[1])>=2)
	for a in actors:
		a.interaction = ""
		a.progress = 0.
		var pay:int = T.WIN if a.team==winner else T.LOSS[mini(2,a.streak)]
		a.cash = mini(T.LIMIT,a.cash+pay)
		a.streak = 0 if a.team==winner else a.streak+1

func finish_match() -> void:
	phase = "over"
	history.push_front({"date":Time.get_datetime_string_from_system(false,true),"map":map_id,"map_title":map_title(map_id),"mode":mode,"hero":hero_id,
		"score":"%d – %d"%scores,"kills":me.kills,"deaths":me.deaths,"assists":me.assists,"won":winner==0})
	history.resize(mini(32,history.size()))
	save_settings()
	if ui: ui.g.open_panel("over")

func advance(dt:float) -> void:
	if phase=="end":
		clock -= dt
		if clock<=.00001:
			if _ending: finish_match()
			else: new_round()
		return
	if phase=="buy":
		clock -= dt
		if clock<=.00001: skip_buy()
		return
	if practice():
		for a in actors:
			if not a.alive and a.dead_time>=3.: _spawn(a,false)
		if mode=="deathmatch":
			clock -= dt
			if scores.max()>=target or clock<=0.:
				if scores[0]==scores[1]: clock = 30.
				else: round_end(0 if scores[0]>scores[1] else 1,"团队击杀结算")
		return
	var living := [0,0]
	for a in actors:
		if a.alive: living[a.team]+=1
	if living[1-attacking]==0: round_end(attacking,"防守方全灭")
	elif not planted and living[attacking]==0: round_end(1-attacking,"进攻方全灭")
	if phase=="end": return
	defuser = null
	for a in actors:
		if _channel(a,dt): return
	clock -= dt
	if clock<=.00001:
		if planted:
			for a in actors:
				var d:float = a.global_position.distance_to(bomb)
				if d<19.: hurt(a,null,420.*(1.-d/19.),"爆炸","相位核心")
			round_end(attacking,"相位核心引爆")
		else: round_end(1-attacking,"防守方守住目标区")
