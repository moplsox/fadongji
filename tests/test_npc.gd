extends SceneTree
## Run with the bundled sample GLBs: godot --headless --path . --script tests/test_npc.gd
var checks := []
var failed := 0
func _initialize(): run.call_deferred()
func check(label: String, passed: bool, detail = "") -> void:
	checks.append({"check":label,"passed":passed,"detail":detail})
	if not passed: failed += 1
	print("NPC_CHECK ",label," ",passed," ",detail)
func frames(n: int):
	for i in n: await physics_frame
func run():
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.start_builtin()
	game.ui.show_game()
	await frames(15)
	var ids := {}
	for label in ["gawr_gura","pomni-no-labels","naotas_bat_from_flcl_pbr"]:
		var mode := "weapon" if label.begins_with("naotas") else "npc"
		var path := ProjectSettings.globalize_path("res://samples/models/"+label+".glb")
		ids[label] = game.import_asset(path,mode)
		check("import "+label, not str(ids[label]).is_empty(),game.assets.last_error)
	if failed: return finish()
	var first: bool = game.npcs.spawn_npc(ids["gawr_gura"],ids["naotas_bat_from_flcl_pbr"])
	check("spawn Gura with legacy requested weapon",first,game.npcs.last_error)
	if not first: return finish()
	game.ui.show_game()
	var g = game.npcs.get_child(0)
	var leg: int = g.rig.bones.get("leg_l",-1)
	var start: Vector3 = g.position
	g.wander = g.position+Vector3(2,0,1)
	g.change_in=3.0
	var delta_angle := 0.0
	var ref: Quaternion = g.rig.skeleton.get_bone_pose_rotation(leg)
	for i in 100:
		await physics_frame
		delta_angle = maxf(delta_angle,ref.angle_to(g.rig.skeleton.get_bone_pose_rotation(leg)))
	check("Gura walked on ground",g.position.distance_to(start)>0.3 and g.is_on_floor(),g.position.distance_to(start))
	check("Gura leg bone animated",delta_angle>0.07,delta_angle)
	check("Gura always has empty hands",g.weapon_id.is_empty() and g.weapon_node==null and g.uses_fists)
	var second: bool = game.npcs.spawn_npc(ids["pomni-no-labels"],ids["naotas_bat_from_flcl_pbr"])
	check("spawn Pomni",second,game.npcs.last_error)
	if not second: return finish()
	var p = game.npcs.get_child(1)
	check("Pomni can wield the bat",is_instance_valid(p.weapon_node) and p.weapon_id==ids["naotas_bat_from_flcl_pbr"] and not p.uses_fists)
	var supplied_clip := ProjectSettings.globalize_path("res://samples/models/pomni-no-labels.glb")
	check("external animation imported",game.npcs.import_motion(supplied_clip,ids["pomni-no-labels"],"idle"),game.npcs.last_error)
	check("Pomni external clip has bone tracks",p.rig.clips.get_animation("idle").get_track_count()>20,p.rig.clips.get_animation("idle").get_track_count())
	check("animation cache exists",FileAccess.file_exists(p.rig.motion_path(ids["pomni-no-labels"],"idle")))
	var knee: int = p.rig.bones["knee_r"]
	var knee_rest: Quaternion = p.rig.skeleton.get_bone_pose_rotation(knee)
	var knee_delta := 0.0
	p.position = Vector3(5,0.1,8)
	p.home = p.position
	p.wander = p.position+Vector3(1,0,1)
	p.change_in = 3.0
	for i in 80:
		await physics_frame
		knee_delta = maxf(knee_delta,knee_rest.angle_to(p.rig.skeleton.get_bone_pose_rotation(knee)))
	check("Pomni knee animated",knee_delta>0.05,knee_delta)
	# Place both back in a clear training area. The armed NPC does target
	# selection, approach and swing timing itself.
	g.position = Vector3(-4,0.06,7)
	p.position = Vector3(-3,0.06,7)
	p.wander = p.position
	p.change_in = 4
	p.cooldown = 4
	g.cooldown = 0
	var hand_baseline: Vector3 = g.rig.skeleton.to_global(g.rig.skeleton.get_bone_global_pose(g.rig.bones.hand_r).origin)
	var hand_origin: Vector3 = g.to_local(hand_baseline)
	var punch_motion := 0.0
	var punch_slot := false
	var before_target: int = p.hp
	for frame in 120:
		await physics_frame
		if g.rig.slot=="punch":
			punch_slot=true
			var local_hand: Vector3 = g.to_local(g.rig.skeleton.to_global(g.rig.skeleton.get_bone_global_pose(g.rig.bones.hand_r).origin))
			punch_motion = maxf(punch_motion,local_hand.z-hand_origin.z)
	check("unarmed punch reaches forward",punch_slot and punch_motion>0.12,punch_motion)
	check("Gura punch deals eight damage",before_target-p.hp==8,{"before":before_target,"after":p.hp})

	var snapshots: Array = game.npcs.snapshot()
	check("snapshot includes hp and weapon",snapshots.size()==2 and snapshots[1].hp==p.hp and snapshots[0].weapon_id=="" and snapshots[1].weapon_id==ids["naotas_bat_from_flcl_pbr"])
	snapshots[0].weapon_id = "missing_legacy_gura_bat"
	game.npcs.clear_all()
	check("NPC restore discards missing legacy Gura bat",game.npcs.restore(snapshots),game.npcs.last_error)
	p=game.npcs.get_child(1)
	check("restored hp and imported animation",p.hp==snapshots[1].hp and p.rig.clips.get_animation("idle").get_track_count()>20)
	p.take_hit(100,game.player)
	await frames(3)
	check("defeated actor removed",game.npcs.get_child_count()==1)
	# Arrange an unobstructed duel, then use the game's regular mouse event.
	g = game.npcs.get_child(0)
	game.player.global_position = Vector3(-8,0.02,8)
	game.player.rotation.y = 0
	game.player.pitch = -0.22
	game.player.camera.rotation.x = -0.22
	g.global_position = Vector3(-8,0.03,6.85)
	g.home = g.position
	g.wander = g.position
	g.change_in = 20
	game._on_action("equip_weapon",{"id":ids["naotas_bat_from_flcl_pbr"]})
	await frames(12)
	var before: int = g.hp
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._unhandled_input(click)
	# A punch requires closing the distance after the longer bat contact.
	for frame in 310:
		await physics_frame
		if game.player.health < 100: break
	check("FPS swing hits actual Gura",g.hp<before,g.hp)
	check("unarmed Gura retaliates against player",game.player.health==92,game.player.health)
	game.ui.show_pause()
	var paused_hp: int = game.player.health
	var paused_pos: Vector3 = g.position
	await frames(230)
	check("menu blocks NPC movement and damage",game.player.health==paused_hp and g.position.is_equal_approx(paused_pos))
	game.ui.show_game()
	game.player.health = 8
	await frames(235)
	var revived: bool = game.player.health==100 and game.player.position.distance_to(game.player.spawn_transform.origin)<0.35
	check("NPC hit depletes HP and player respawns",revived,game.player.health)
	check("revived player has no attacker",g.aggressor == null and g.aim_for == null)
	finish()
func finish():
	var f := FileAccess.open("res://evidence/npc_system.json",FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"checks":checks,"failures":failed},"\t"))
	quit(int(failed>0))
