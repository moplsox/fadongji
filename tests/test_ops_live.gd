extends SceneTree
## Let all nine AI operators play from spawn to the score screen in real
## simulation time. No enemy moves, damage, objectives or clocks are scripted.
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,name:String) -> void:
	if not ok:
		printerr("FAIL ",name)
		errors += 1

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	current_scene._on_action("arc_ops",{})
	var g = current_scene.ops.match_game
	g.rng.seed = 245
	g.start("custom",0,1,2,{"rounds":1,"buy":5,"time":90,"cash":4000,"defend":true})
	check(g.actors.size()==10 and g.bots.minds.size()==9,"9 minds")
	var stages := []
	var samples := {}
	var lane := {}
	var bought := 0
	for a in g.actors:
		if a.inventory[0]>=0: bought+=1
	for step in 18000:
		await physics_frame
		if g.phase not in stages: stages.append(g.phase)
		if step%30==0:
			for b in g.bots.minds:
				samples[b.state]=true
				lane[b.lane]=true
		if g.phase=="over": break
	var kills := 0
	for a in g.actors: kills+=a.kills
	check(g.phase=="over" and g.history.size()>0,"natural match conclusion")
	check(stages.has("buy") and stages.has("live") and stages.has("end"),"round sequence")
	check(lane.size()>=3 and bought>=6,"AI lanes and purchases")
	check(kills>0 and samples.size()>=4,"battle occurred")
	print("OPS_LIVE ",stages," ",samples.keys()," kills=",kills," result=",g.scores," ",g.reason)
	g.leave()
	# Fixed FPS advances faster than the audio thread releases stopped voices.
	for frame in 6:
		OS.delay_msec(35)
		await process_frame
	quit(1 if errors else 0)
