extends SceneTree
## UI round trip with real profile, weapon and match callbacks.
## Run under a temporary XDG_DATA_HOME to isolate settings and score history.
var game
var g
var ui
var bad := 0
var capture := false

func _initialize() -> void:
	run.call_deferred()

func check(tag: String, ok: bool) -> void:
	if not ok:
		bad += 1
		push_error("ARC UI "+tag)
	else: print("ARC UI ",tag)

func press(title: String) -> void:
	for b: Button in ui.screen.find_children("*","Button",true,false):
		if b.text==title:
			b.pressed.emit()
			return
	check("missing button "+title,false)

func key(code: Key,down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	root.push_input(e)

func click_at(point: Vector2,button := MOUSE_BUTTON_LEFT) -> void:
	var pos: Vector2 = ui.screen.get_global_transform_with_canvas()*point
	var move := InputEventMouseMotion.new()
	move.position = pos
	root.push_input(move,true)
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.button_index = button
		e.pressed = down
		root.push_input(e,true)

func snap(tag: String) -> void:
	await process_frame
	if not capture: return
	if ui._fade and ui._fade.is_valid(): ui._fade.custom_step(.5)
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("/tmp/arc_ui_"+tag+".jpg",.95)
	RenderingServer.render_loop_enabled = false

func run() -> void:
	capture = DisplayServer.get_name()!="headless" and "--capture" in OS.get_cmdline_user_args()
	if capture: RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game._on_action("arc_ops",{})
	g = game.ops.match_game
	ui = g.ui
	check("lobby",ui.page=="lobby")
	await snap("lobby")
	click_at(Vector2(536,43))
	check("mouse navigation",ui.page=="heroes")
	press("IRIS")
	check("hero",ui.hero==6 and ui.screen.stage.subject!=null)
	press("导入 GLB")
	check("glb picker",ui.dialog.visible)
	ui.dialog.hide()
	var sample := "res://samples/models/tern_unrigged.glb"
	if FileAccess.file_exists(sample):
		ui.dialog.file_selected.emit(ProjectSettings.globalize_path(sample))
		check("import hero",g.skins.has(6) and ui.screen.stage.subject.get("avatar")!=null)
		await snap("glb")
		press("恢复原装")
		check("reset hero",not g.skins.has(6) and ui.screen.stage.subject.get("avatar")==null)
	press("确定英雄")
	press("武器库")
	press("Titan")
	check("weapon gallery",ui.shop_item==14 and ui.screen.stage.subject!=null)
	await snap("gallery")
	press("返回大厅")
	press("设置")
	press("恢复默认")
	click_at(Vector2(398,169))
	check("sensitivity slider",absf(g.sensitivity-.0042)<.0001)
	press("检视")
	key(KEY_I)
	check("rebinding",g.bindings.inspect==KEY_I)
	press("恢复默认")
	press("完成")
	press("自定义比赛")
	for i in 4: press("减少目标分数")
	for i in 10: press("增加初始资金")
	press("开始游戏")
	check("custom match",g.target==1 and g.me.cash==3800 and g.me.hero==6)
	await snap("buy")
	key(KEY_B)
	check("shop",ui.page=="shop")
	click_at(Vector2(581,302))
	check("purchase",g.me.cash==900 and g.me.inventory[0]==10)
	click_at(Vector2(581,302),MOUSE_BUTTON_RIGHT)
	check("refund",g.me.cash==3800 and g.me.inventory[0]==-1)
	press("轻型护甲")
	press("AR-27")
	press("晶体减速")
	await snap("shop")
	press("提前开局")
	check("start round",g.phase=="live" and g.me.gun.id==9 and g.me.armor==25 and g.me.charges[0]==1)
	g.notice = ""
	ui._remaining = 0.
	g.hurt(g.actors[5],g.me,180.,"头部",g.me.gun.name,true)
	g.hurt(g.me,g.actors[7],15.,"胸部","Whisper")
	g.me.step_radius = 20.
	g.spotted.append(g.actors[6])
	g.freeze = true
	await snap("live")
	key(KEY_M)
	check("tactical",g.tactical)
	await snap("tactical")
	key(KEY_M,false)
	key(KEY_TAB)
	check("scoreboard",g.board and not g.tactical)
	await snap("board")
	key(KEY_TAB,false)
	g.hurt(g.me,g.actors[7],150.,"头部","Whisper")
	g.viewer = g.actors[1]
	await snap("report")
	check("report",not g.me.alive and g.me.report.size()==3)
	key(KEY_ESCAPE)
	press("设置")
	key(KEY_ESCAPE)
	check("from settings",ui.page=="pause")
	press("继续比赛")
	check("resume",ui.page=="" and not g.freeze)
	g.round_end(0,"防守方全灭")
	g.finish_match()
	check("results",ui.page=="over" and g.history[0].won)
	await snap("over")
	press("再来一局")
	check("rematch",g.phase=="buy" and g.me.kills==0)
	key(KEY_ESCAPE)
	press("返回大厅")
	press("放弃比赛")
	press("战绩")
	await snap("history")
	press("大厅")
	press("训练场")
	press("开始游戏")
	key(KEY_B)
	check("free shop",g.freeze and ui.screen._free)
	press("Titan")
	press("关闭商店")
	check("free equipment",g.me.gun.id==14 and g.me.cash==9000)
	await snap("range")
	g.lobby()
	press("返回造物场")
	await process_frame
	check("sandbox",game.ops==null and game.ui.visible)
	if capture:
		RenderingServer.render_loop_enabled = true
		for i in 2: await RenderingServer.frame_post_draw
	print("ARC UI FAILURES ",bad)
	if capture:
		RenderingServer.render_loop_enabled = true
		for frame in 3: await RenderingServer.frame_post_draw
	for frame in 12: await process_frame
	quit(1 if bad else 0)
