extends SceneTree
## Run twice, in a fresh XDG_DATA_HOME. Only temporary copies are removed.
var game
var g
var ui
var count := 0
var failures := 0
var capture := false

func _initialize() -> void:
	run.call_deferred()

func check(value:bool, label:String) -> void:
	count += 1
	if value: print("ok ",label)
	else:
		failures += 1
		printerr("FAIL ",label)

func frames(n:int) -> void:
	for i in n: await physics_frame

func press(label:String) -> void:
	for b in ui.screen.find_children("*","Button",true,false):
		if b.text==label:
			b.pressed.emit()
			return
	check(false,"missing "+label)

func click(point:Vector2) -> void:
	var pos:Vector2 = ui.screen.get_global_transform_with_canvas()*point
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion,true)
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = pos
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func pick(path:String) -> void:
	check(ui.dialog.visible,"FileDialog")
	if capture:
		for i in 3: await RenderingServer.frame_post_draw
	ui.dialog.hide()
	if capture:
		for i in 2: await RenderingServer.frame_post_draw
	ui.dialog.file_selected.emit(ProjectSettings.globalize_path(path))

func snap(tag:String, settle := true) -> void:
	if not capture: return
	if settle: await frames(28)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("/tmp/arc_fit_"+tag+".jpg",.95)

func run() -> void:
	capture = DisplayServer.get_name()!="headless" and "--capture" in OS.get_cmdline_user_args()
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	if capture:
		for frame in 3: await RenderingServer.frame_post_draw
	game = current_scene
	game._on_action("arc_ops",{})
	g = game.ops.match_game
	ui = g.ui
	var map := "user://qa-fit-yard.glb"
	var gun := "user://qa-fit-gun.glb"
	var reload := "--reload" in OS.get_cmdline_user_args()
	if not reload:
		DirAccess.copy_absolute("res://assets/maps/test_yard.glb",map)
		DirAccess.copy_absolute("res://samples/models/ak47_asuka__blood_strike.glb",gun)
		await process_frame
		click(Vector2(144,607))
		await pick(map)
		check(ui.page=="mapfit" and ui.screen.failure=="" and ui.screen.pins.size()==4,"preview")
		await snap("map")
		press("切换平面图")
		press("A 目标区")
		var editor = ui.screen
		var p:Vector3 = editor.pins[2]
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = editor.origin + Vector2(p.x,p.z)*editor.scale_px-editor.FRAME.position
		ev.pressed = true
		editor.texture.gui_input.emit(ev)
		check(editor.markers.has("SiteA") and not editor.failure,"manual pin")
		await snap("pins")
		press("应用地图")
		check(ui.page=="lobby" and ui.arena>=3,"save map")
		var old:int = ui.arena
		press("导入地图 GLB")
		await pick(map)
		check(ui.screen.markers.has("SiteA"),"same asset reimport preserves edited points")
		press("应用地图")
		press("地图点位")
		check(ui.screen.markers.has("SiteA"),"edit saved markers")
		press("取消校准")
		press("导入地图 GLB")
		await pick("res://samples/models/tern_unrigged.glb")
		check(ui.page=="mapfit" and not ui.screen.failure.is_empty(),"reject undersized level")
		press("应用地图")
		press("取消校准")
		check(ui.arena==old and g.map_count()==4,"preserve existing map")
		press("武器库")
		press("AR-27")
		await process_frame
		click(Vector2(1068,790))
		await pick(gun)
		check(ui.page=="gunfit" and ui.screen.failure.is_empty(),"gun preview")
		press("旋转 X")
		check(ui.screen.settings.turns.x==1,"quarter turn")
		press("重置校准")
		press("增加长度")
		press("增加模型高度 Y")
		press("切换左手和枪口")
		press("增加枪口高度 Y")
		check(ui.screen.settings.support.y>0. and ui.screen.settings.muzzle.y==0.,"adjust support hand independently")
		press("切换左手和枪口")
		press("减少枪口纵深 Z")
		check(is_equal_approx(ui.screen.settings.length,.915) and ui.screen.settings.muzzle.z<0.,"adjust grip, scale and muzzle")
		await snap("gun")
		press("应用外观")
		check(ui.page=="armory" and g.gun_skins.has(9),"save custom gun")
		check(ui.screen.stage.subject.has_meta("skin"),"armory preview")
		await snap("library")
		press("Eclipse")
		press("试装本地枪模")
		check(ui.page=="gunfit" and is_equal_approx(ui.screen.settings.length,.92),"per-slot defaults")
		press("增加长度")
		press("应用外观")
		check(g.gun_skins.has(10) and not is_equal_approx(g.gun_skins[9].length,g.gun_skins[10].length),"independent per-slot fits")
		press("返回大厅")
		DirAccess.remove_absolute(map)
		DirAccess.remove_absolute(gun)
	check(not FileAccess.file_exists(map) and not FileAccess.file_exists(gun),"originals absent")
	check(g.gun_skins.has(9) and g.custom_maps.size()==1 and ui.arena==3,"profile restored")
	check(g.host.assets.has_asset(g.gun_skins[9].asset) and g.host.assets.has_asset(g.custom_maps[0].asset),"local cache")
	press("训练场")
	press("开始游戏")
	await frames(35)
	check(g.phase=="live" and g.map_id==3 and g.me.grounded and g.arena.sites.size()==2,"play imported map")
	check(g.arms.gun.has_meta("skin") and g.me.gun.id==9,"custom first person")
	await snap("range")
	var left:int = g.me.ammo
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click)
	await frames(3)
	click.pressed = false
	root.push_input(click)
	check(g.me.ammo==left-1,"custom shot")
	check(g.me.reload(),"reload custom")
	await frames(118)
	await snap("reload")
	await frames(190)
	check(g.me.ammo==25,"complete reload")
	g.throw_gun(g.me)
	check(g.drop_list.size()==1 and g.drop_list.front().model.has_meta("skin"),"custom dropped weapon")
	check(g.pickup(g.me),"custom pickup")
	g.lobby()
	await frames(3)
	if reload:
		press("武器库")
		press("AR-27")
		await process_frame
		click(Vector2(1265,790))
		press("恢复原装武器")
		check(not g.gun_skins.has(9) and not ui.screen.stage.subject.has_meta("skin"),"restore stock")
		press("试装本地枪模")
		check(ui.page=="gunfit" and is_equal_approx(ui.screen.settings.length,.915) and ui.screen.settings.muzzle.z<0. and ui.screen.settings.support.y>0.,"saved fitting after restore")
		press("应用外观")
		check(g.gun_skins.has(9) and g.gun_skins.has(10),"re-equip local model without original")
		var first:String = g.gun_skins[9].asset
		press("导入枪械 GLB")
		await pick("res://samples/models/signal_27.glb")
		var signal_id := "author_prop_signal_27_v1"
		var assembly:Node3D = ui.screen.stage.subject
		check(assembly.get_meta("skin")==signal_id and assembly.get_node("Magazine").get_child_count()==2,"segmented magazine")
		check(assembly.get_node("Bolt").get_child_count()==1 and assembly.get_node("Trigger").get_child_count()==1,"named parts")
		var trigger:MeshInstance3D = assembly.get_node("Trigger").get_child(0)
		var paint:StandardMaterial3D = trigger.get_active_material(0)
		check(paint.vertex_color_use_as_albedo and not paint.vertex_color_is_srgb,"GLB linear vertex paint")
		var muzzle:Vector3 = assembly.get_meta("muzzle")
		var support:Vector3 = assembly.get_meta("support")
		var sight:Vector3 = assembly.get_meta("reticle")
		check(muzzle.z<support.z and support.z<0 and sight.y>muzzle.y and muzzle.y>0,"anchor orientation")
		press("应用外观")
		check(g.gun_skins[9].asset==signal_id and g.gun_skins[10].asset==first and g.local_guns().size()==2,"replace one of two slots")
		press("上一个枪模")
		press("试装本地枪模")
		check(ui.screen.settings.asset==first and is_equal_approx(ui.screen.settings.length,.915),"cycle back to previous skin")
		press("取消校准")
		check(g.gun_skins[9].asset==signal_id,"cancel preserves selected skin")
		await snap("signal_library")
		press("返回大厅")
		press("训练场")
		press("开始游戏")
		await frames(50)
		click.pressed = true
		root.push_input(click)
		await frames(3)
		click.pressed = false
		root.push_input(click)
		await frames(15)
		check(g.me.ammo==24 and g.me.reload(),"segmented model shot and reload")
		await frames(66)
		var fresh:Node3D = g.arms.gun.get_node("Magazine")
		var seat:Vector3 = g.arms.parts.Magazine
		check(g.arms.old_mag.visible and not fresh.visible and g.arms.old_mag.position.distance_to(seat)>.05,"old magazine removed")
		await snap("signal_old",false)
		await frames(71)
		check(not g.arms.old_mag.visible and fresh.visible and fresh.position.distance_to(seat)>.05,"new magazine in hand")
		await snap("signal_reload",false)
		await frames(70)
		check(fresh.visible and fresh.position.is_equal_approx(seat) and g.me.reloading>0,"new magazine seated during reload")
		await frames(100)
		check(g.me.ammo==25 and not g.arms.old_mag.visible and g.me.reloading==0,"segmented model ready")
		g.lobby()
		await frames(3)
		press("武器库")
		press("AR-27")
		press("校准枪械")
		press("恢复原装武器")
		press("返回大厅")
		press("下一张地图")
		check(ui.arena==0,"restore built-in")
	else:
		press("快速模式")
		press("开始游戏")
		g.skip_buy()
		await frames(340)
		check(g.bots.minds.size()==9 and g.actors[5].position.distance_to(g.arena.spawns[1][0])>.5,"custom map autonomous AI")
	g.leave()
	await frames(3)
	print("OPS_CUSTOM ",count-failures,"/",count)
	if capture:
		for frame in 3: await RenderingServer.frame_post_draw
	# Fixed FPS advances faster than the audio thread releases stopped voices.
	for frame in 6:
		OS.delay_msec(35)
		await process_frame
	quit(1 if failures else 0)
