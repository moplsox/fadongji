extends "res://scripts/ops/rounds.gd"
## Owns the round clock and input snapshots. UI events stay in the main window.
var panel := "lobby"
var freeze := false
var board := false
var tactical := false
var preview := -1
var _held := {}
var _taps := {}
var _pending := []
var _zoom := 1.
var _jump := 0.
var _pulse := 0.
var _beep:AudioStreamPlayer3D

func setup(parent,container) -> void:
	host = parent
	shell = container
	read_settings()
	GunSkin.setup(host.assets,gun_skins)
	camera = Camera3D.new()
	camera.near = .035
	camera.far = 360.
	camera.fov = 73.
	add_child(camera)
	camera.current = true
	arms = load("res://scripts/ops/arms.gd").new()
	add_child(arms)
	arms.setup(self)
	powers = load("res://scripts/ops/powers.gd").new()
	add_child(powers)
	powers.setup(self)
	bots = load("res://scripts/ops/bots.gd").new()
	add_child(bots)
	bots.setup(self)
	_beep = AudioStreamPlayer3D.new()
	add_child(_beep)
	_beep.unit_size = 10.
	_beep.stream = _tone()
	ui = load("res://scripts/ops/ui.gd").new()
	container.add_child(ui)
	ui.setup(self)

func _tone() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(4800)
	for i in 2400:
		var wave := sin(.32*i)*exp(-i*.0018)*smoothstep(0.,60.,i)
		data.encode_s16(2*i,int(13500.*wave))
	var sample := AudioStreamWAV.new()
	sample.mix_rate = 24000
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.data = data
	return sample

func start(kind:String,index:int,pick:int,level:int,options:Dictionary={}) -> void:
	if index<0 or index>=map_count():
		ui.note("请选择一张可用的地图")
		return
	var next
	if index>=CUSTOM_START:
		var info:Dictionary = custom_maps[index-CUSTOM_START]
		next = preload("res://scripts/ops/custom_map.gd").new()
		add_child(next)
		var error:String = next.build_custom(host.assets,info.asset,info.markers)
		if error:
			next.free()
			ui.note(info.name+" · "+error)
			return
	if phase!="lobby": _cleanup()
	mode = kind
	map_id = index
	hero_id = pick
	difficulty = level
	save_settings()
	if next: arena = next
	else:
		arena = load("res://scripts/ops/maps.gd").new()
		add_child(arena)
		arena.build(index)
	configure(options)
	_pulse = 0.
	_zoom = 1.
	notice = ""
	open_panel("")
	_render(0.)

func _cleanup() -> void:
	phase = "lobby"
	_beep.stop()
	arms.reset()
	powers.reset()
	for a in actors: a.queue_free()
	actors.clear()
	bots.reset()
	spotted.clear()
	drop_list.clear()
	if is_instance_valid(arena): arena.queue_free()
	arena = null
	me = null
	viewer = null
	carrier = null
	device = null
	defuser = null
	armer = null

func lobby() -> void:
	_cleanup()
	notice = ""
	open_panel("lobby")

func leave() -> void:
	_cleanup()
	AudioServer.set_bus_volume_db(0,previous_db)
	shell.leave()

func exit_app() -> void:
	get_tree().quit()

func open_panel(next:String) -> void:
	panel = next
	freeze = next in ["pause","over"] or (next=="shop" and practice())
	_held.clear()
	_taps.clear()
	_pending.clear()
	_jump = 0.
	preview = -1
	board = false
	tactical = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if next=="" else Input.MOUSE_MODE_VISIBLE
	ui.show_panel(next)

func _cycle(direction:int) -> void:
	if not me.alive:
		for i in range(1,6):
			var who = actors[posmod(viewer.id+i*direction,5)]
			if who.alive:
				viewer = who
				return
		return
	for i in range(1,5):
		var idx := posmod(me.slot+direction*i,4)
		if me.inventory[idx]!=-1:
			me.select(idx)
			return

func handle(event:InputEvent) -> bool:
	if ui.handle(event): return true
	if phase=="lobby": return false
	if phase=="over":
		if event.is_pressed() and input_code(event)==bindings.pause:
			lobby()
			return true
		return false
	if event is InputEventMouseMotion:
		if panel!="": return false
		if me.alive:
			me.rotation.y -= event.relative.x*sensitivity/_zoom
			me.pitch = clampf(me.pitch-event.relative.y*sensitivity/_zoom,-1.525,1.525)
		return true
	if event.is_echo(): return false
	var code := input_code(event)
	if not code: return false
	var action = bindings.find_key(code)
	if action==null: return false
	var down := event.is_pressed()
	if down and action=="pause":
		if ui.page=="settings": ui.show_page("pause")
		else: open_panel("pause" if panel=="" else "")
		return true
	if down and action=="shop" and panel in ["","shop"]:
		if panel=="shop": open_panel("")
		elif trading(me): open_panel("shop")
		else: note("仅在购买阶段开放商店")
		return true
	if panel!="" and not (panel=="shop" and action=="skip"): return false
	if down and action=="skip":
		skip_buy()
		return true
	var wheel := code in [-4,-5]
	_held[action] = down and not wheel
	if down: _taps[action] = true
	board = _held.get("board",false)
	tactical = _held.get("map",false)
	if not me.alive:
		if down and action in ["next","prev","shoot","aim"]: _cycle(-1 if action in ["prev","aim"] else 1)
		return true
	if action in ["c","q","e","x"]:
		var index := ["c","q","e","x"].find(action)
		if down: preview = index
		if (not down or wheel) and preview==index:
			_pending.append(action)
			preview = -1
	elif down: _pending.append(action)
	return true

func _control() -> void:
	if panel!="" or not me.alive:
		_pending.clear()
		_taps.clear()
		preview = -1
		return
	var move := Vector3(float(_pressed("right"))-float(_pressed("left")),0,float(_pressed("back"))-float(_pressed("forward")))
	me.wish = me.global_basis*move.normalized()
	me.walk = _pressed("walk")
	me.duck = _pressed("duck")
	me.use = _pressed("use")
	me.shoot = _pressed("shoot")
	for action in _pending:
		match action:
			"jump": _jump = .10
			"primary","pistol","knife","device": me.select(["primary","pistol","knife","device"].find(action))
			"prev","next": _cycle(1 if action=="next" else -1)
			"aim":
				if me.reloading<=0 and me.casting<=0 and me.interaction=="" and (me.gun.id<18 or me.gun.id==20):
					me.inspecting = 0.
					me.ads = (me.ads+1)%(3 if me.gun.id==14 else 2)
			"inspect":
				if me.reloading<=0 and me.casting<=0 and me.interaction=="":
					me.ads = 0
					me.inspecting = 2.
					arms.event(me,"inspect")
			"reload": me.reload()
			"drop": throw_gun(me)
			"use": interact(me)
			"c","q","e","x": cast(me,["c","q","e","x"].find(action))
	me.jump = _jump>0
	if me.grounded: _jump = 0.
	me.plant = me.slot==3 and me.shoot
	if preview>=0: me.shoot = false
	_pending.clear()
	_taps.clear()

func _pressed(key:String) -> bool:
	return _held.get(key,false) or _taps.has(key)

func _physics_process(dt:float) -> void:
	if freeze or phase in ["lobby","over"] or not is_instance_valid(me): return
	if settle>0:
		settle -= 1
		return
	elapsed += dt
	_jump = maxf(0.,_jump-dt)
	if phase=="end":
		for a in actors:
			if not a.alive: a.dead_time += dt
		advance(dt)
		return
	_control()
	bots.tick(dt)
	arena.tick(dt,self)
	powers.tick(dt)
	powers.preview(me,preview)
	for a in actors:
		if mode=="training" and a==me:
			a.ult = 7
			for i in 3:
				if a.cooldowns[i]<=0.: a.charges[i]=1
		a.simulate(dt)
		if a.alive and a.global_position.y < (arena.kill_y if map_id>=CUSTOM_START else -8.): hurt(a,null,1000.,"坠落","坠落")
		if a==me and not a.alive and panel=="shop": open_panel("")
	scan()
	advance(dt)
	for a in actors: a.reset_controls()
	if not viewer.alive and viewer.dead_time>.8: _cycle(1)
	if planted and phase=="planted":
		_pulse -= dt
		if _pulse<=0.:
			_pulse = clampf(clock/24.,.13,1.)
			_beep.global_position = bomb+Vector3.UP*.42
			_beep.pitch_scale = 1.12 if clock < 8. else .94
			_beep.play()
		device.rotation.y += dt*1.75

func _process(dt:float) -> void:
	if notice_left>0.:
		notice_left -= dt
		if notice_left<=0.: notice = ""
	if not freeze and phase!="lobby" and is_instance_valid(viewer): _render(dt)

func _render(dt:float) -> void:
	for a in actors:
		a.skin.visible = a!=viewer or not a.alive
		if a.skin.visible and (a.alive or a.dead_time<1.4): a.skin.pose(dt,a)
	var a = viewer
	var zoom:float = a.gun.zoom if a.ads==1 else (4.5 if a.ads==2 else 1.)
	_zoom = lerpf(_zoom,zoom,1.-exp(-dt*23.))
	camera.fov = rad_to_deg(2.*atan(tan(deg_to_rad(36.5))/_zoom))
	var aim:Vector3 = a.forward().rotated(a.global_basis.x,deg_to_rad(a.recoil.y)).rotated(Vector3.UP,-deg_to_rad(a.recoil.x))
	camera.global_position = a.eye() - Vector3.UP * (a.rise+.054*sin(PI*a.landing/.24))
	if not a.alive: camera.position.y -= smoothstep(0.,.55,a.dead_time)*.99
	camera.global_basis = Basis.looking_at(aim,Vector3.UP)
	if not a.alive: camera.rotate_object_local(Vector3.FORWARD,.24*smoothstep(0.,.55,a.dead_time))
	powers.adjust_camera(camera,a)
	arms.tick(dt,a)

func _exit_tree() -> void:
	GunSkin.clear()
