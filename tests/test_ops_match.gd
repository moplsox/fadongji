extends SceneTree
## Main scene integration and rules fixtures. Always use disposable user data.
var g
var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,label:String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",label)
		errors += 1
	else: print("ok ",label)

func frames(n:int) -> void:
	for i in n: await physics_frame

func key(code:int,down := true) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	root.push_input(ev)

func tap(k:int) -> void:
	key(k)
	key(k,false)

func click(index:int,down := true) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = down
	e.position = root.size*.5
	root.push_input(e)

func press(label:String) -> bool:
	for button in current_scene.find_children("*","Button",true,false):
		if button.text.begins_with(label) and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	check(press("弧光行动"),"main entry")
	g = current_scene.ops.match_game
	g.defaults()
	check(press("训练场") and press("开始游戏"),"lobby entry")
	await frames(30)
	var a = g.me
	check(g.actors.size()==10 and g.viewer==a and g.mode=="training","5v5 roster")
	var target = g.actors[7]
	check(g.visible_to(a,target) and target.armor==50.,"visible heavy target")
	g.rng.seed = 27
	click(1)
	await frames(3)
	click(1,false)
	check(a.ammo==24 and not target.alive and a.kills==1,"input AR-27 first bullet through armour")
	check(a.report and a.report[0].zone=="头部" and a.confirm>0.,"hitscan feedback")
	tap(KEY_R)
	await frames(3)
	check(a.reloading>2.,"reload started")
	await frames(300)
	check(a.ammo==25 and a.reserve==74 and a.reloading==0.,"reload completed")
	tap(KEY_3)
	await frames(50)
	check(a.gun.id==18,"knife")
	key(KEY_D)
	await frames(37)
	check(absf(a.velocity.x-6.5)<.05,"knife speed")
	key(KEY_SHIFT)
	await frames(30)
	check(a.quiet and absf(a.velocity.x-2.8)<.05,"walk speed")
	key(KEY_CTRL)
	await frames(28)
	check(a.crouched and absf(a.velocity.x-2.)<.05,"crouch speed")
	key(KEY_CTRL,false)
	key(KEY_D,false)
	key(KEY_SHIFT,false)
	await frames(26)
	tap(KEY_SPACE)
	await frames(5)
	check(not a.grounded and a.velocity.y>5.,"jump impulse")
	await frames(111)
	check(a.grounded and target.alive and target.hp==100.,"ground and respawn")
	tap(KEY_ESCAPE)
	await frames(3)
	var saved:Vector3 = a.position
	var saved_time:float = g.elapsed
	key(KEY_W)
	await frames(14)
	key(KEY_W,false)
	check(g.freeze and a.position==saved and saved_time==g.elapsed,"pause stops time and motion")
	tap(KEY_ESCAPE)
	check(g.buy(a,14),"equip Titan")
	await frames(150)
	click(2)
	click(2,false)
	await frames(4)
	check(a.ads==1,"single zoom")
	click(2)
	click(2,false)
	await frames(4)
	check(a.ads==2,"second zoom")
	tap(KEY_Y)
	await frames(2)
	check(a.ads==0 and a.inspecting>0.,"inspect exits scope")
	click(1)
	await frames(8)
	click(1,false)
	check(a.firing>1. and a.ammo==4,"bolt lock")
	g.lobby()
	await frames(3)
	g.start("ranked",0,0,1)
	g.rng.seed = 49
	await frames(10)
	a = g.me
	check(g.phase=="buy" and g.clock>29.8 and g.clock<=30. and g.me.cash==800 and g.bots.minds.size()==9,"ranked initial state")
	check(not g.buy(a,9) and g.buy(a,2) and a.cash==0,"cannot overdraw")
	check(g.sell(a,2) and a.cash==800 and a.gun.id==0,"sale restores previous weapon")
	a.cash = 9000
	check(g.buy(a,21) and g.buy(a,22) and a.armor==50 and a.cash==8000,"buy armour upgrade")
	check(g.buy(a,9) and g.buy(a,10) and a.cash==5100,"switch refunds purchase")
	var mate = g.actors[1]
	mate.cash = 3500
	check(g.request_gun(12) and a.inventory[0]==12 and mate.cash==1150,"request from AI")
	check(g.gift(mate,10) and mate.inventory[0]==10 and a.cash==5100,"buy for AI")
	tap(KEY_G)
	await frames(4)
	check(a.inventory[0]==-1 and g.nearby(a).id==12 and not g.sell(a,12),"throw keeps identity")
	tap(KEY_F)
	await frames(4)
	check(a.inventory[0]==12 and g.drop_list.is_empty(),"pick up weapon")
	tap(KEY_ENTER)
	check(g.phase=="live" and g.clock==100. and not g.buy(a,9),"buy locks at live")
	# Keep using the real mode, but isolate deterministic tie and interruption cases.
	g.bots.minds.clear()
	a.global_position = g.arena.sites[0]
	await frames(16)
	key(KEY_F)
	await frames(95)
	check(a.interaction=="plant" and a.progress>.65 and not g.planted,"plant begins")
	key(KEY_F,false)
	await frames(3)
	check(a.progress==0. and not g.planted,"plant cancels")
	tap(KEY_4)
	await frames(53)
	click(1)
	await frames(485)
	click(1,false)
	check(g.planted and g.clock>44.8 and g.carrier==null and a.cash==5400,"left hold installs and awards team")
	for ally in g.actors.slice(0,5): g.hurt(ally,g.actors[5],200.,"胸部","Titan")
	await frames(110)
	check(g.phase=="planted" and not g.me.alive,"planted round survives attacker wipe")
	var d = g.actors[5]
	d.global_position = g.bomb + Vector3.RIGHT
	await frames(12)
	g.freeze = true
	d.use = true
	g.advance(3.72)
	d.use = false
	g.advance(.1)
	check(g.checkpoint==3.5 and d.progress==0. and d.interaction=="","defuse checkpoint")
	d.use = true
	g.advance(3.51)
	check(g.phase=="end" and g.winner==1 and g.clock==5.,"reconnect defuse")
	g.advance(5.)
	check(g.round_no==2 and g.phase=="buy" and a.cash==7300 and a.inventory[0]==-1 and a.armor==0,"death clears loadout")
	g.skip_buy()
	g.hurt(g.carrier,g.actors[7],200.,"胸部","Titan")
	check(g.carrier==null and g.device.visible,"death drops device")
	mate.global_position = g.bomb
	check(g.pickup(mate) and g.carrier==mate and mate.inventory[3]==19,"teammate recovers device")
	g.hurt(g.actors[8],g.actors[2],20.)
	g.hurt(g.actors[8],g.actors[3],180.)
	check(g.actors[2].assists==1 and g.actors[3].kills==1,"assist credit")
	g.advance(100.1)
	check(g.winner==1 and g.reason.contains("守住"),"round timeout")
	g.advance(5.)
	check(g.buy(a,9),"purchase after loss")
	g.skip_buy()
	for foe in g.actors.slice(5,10): g.hurt(foe,a,220.)
	g.advance(.1)
	g.advance(5.)
	check(a.inventory[0]==9 and a.ammo==25 and g.scores==[1,2],"win by wipe and keep primary")
	g.round_no = 12
	g.scores = [6,5]
	g.round_end(0,"半场")
	g.advance(5.)
	check(g.round_no==13 and g.attacking==1 and a.cash==800 and a.inventory[0]==-1 and a.armor==0,"halftime reset")
	g.skip_buy()
	g.carrier = null
	g.planted = true
	g.phase = "planted"
	g.bomb = a.global_position
	a.grounded = true
	a.use = true
	g.clock = 7.
	g.advance(7.)
	check(g.winner==1 and g.reason.contains("引爆"),"simultaneous fuse tie")
	g.round_no = 24
	g.scores = [12,12]
	g.advance(5.)
	check(g.overtime and g.round_no==25 and g.attacking==0 and a.cash==5000,"overtime")
	g.round_end(0,"一分")
	g.advance(5.)
	check(g.phase=="buy" and g.attacking==1,"overtime requires two")
	g.round_end(0,"两分")
	g.advance(5.)
	check(g.phase=="over" and g.history[0].won and g.scores==[14,12],"win by two and record")
	g.lobby()
	await frames(2)
	g.start("deathmatch",2,4,0)
	await frames(20)
	check(g.phase=="live" and g.clock>479. and g.bots.minds.size()==9,"team deathmatch")
	g.scores[0]=39
	g.hurt(g.actors[6],g.me,200.)
	await frames(2)
	check(g.winner==0 and g.phase=="end","deathmatch kill limit")
	g.leave()
	await frames(3)
	check(not current_scene.ops and current_scene.ui.visible and current_scene.visible,"restore sandbox")
	print("OPS_MATCH ",checks-errors,"/",checks)
	# Fixed FPS advances faster than the audio thread releases stopped voices.
	for frame in 6:
		OS.delay_msec(35)
		await process_frame
	quit(1 if errors else 0)
