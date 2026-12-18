extends "res://scripts/ops/ui_canvas.gd"
var _target := ""
var _timeout := 0.
var _actions := []
var _drag := -1
var _confirm := false

func setup(owner_ui) -> void:
	super(owner_ui)
	match ui.page:
		"exit":
			hit(Rect2(467,503,245,58),"返回大厅",ui.show_page.bind("lobby"))
			hit(Rect2(728,503,245,58),"退出游戏",g.exit_app)
		"pause": _pause_options()
		"settings":
			hit(Rect2(1107,51,225,57),"完成",_close)
			hit(Rect2(1107,141,225,57),"恢复默认",_restore)
			_actions = g.bindings.keys()
			for i in _actions.size():
				hit(Rect2(108+(i/10)*412,269+(i%10)*55,398,50),str(g.labels.get(_actions[i],_actions[i])),_record.bind(_actions[i]))

func _pause_options() -> void:
	clear_buttons()
	if _confirm:
		hit(Rect2(467,503,245,58),"取消",_toggle)
		hit(Rect2(728,503,245,58),"放弃比赛",g.lobby)
	else:
		hit(Rect2(506,392,428,60),"继续比赛",g.open_panel.bind(""))
		hit(Rect2(506,462,428,60),"设置",ui.show_page.bind("settings"))
		hit(Rect2(506,532,428,60),"返回大厅",_toggle)

func _toggle() -> void:
	_confirm = not _confirm
	_pause_options()

func _close() -> void:
	g.save_settings()
	ui.show_page("pause" if ui.in_match else "lobby")

func _restore() -> void:
	g.defaults()
	g.save_settings()
	ui.note("已恢复弧光行动的默认设置")

func _record(action: String) -> void:
	_target = action
	_timeout = 6.

func consume(event: InputEvent) -> bool:
	if ui.page=="pause" and _confirm and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		_toggle()
		return true
	if ui.page!="settings": return false
	if _target!="":
		if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed):
			if g.rebind(_target,event):
				ui.note(str(g.labels.get(_target,_target)) + "  →  " + g.key_text(_target))
				_target = ""
				g.save_settings()
			else: ui.note("该按键不可用")
			return true
		return false
	if not (event is InputEventMouseMotion or event is InputEventMouseButton): return false
	# Input is forwarded in viewport coordinates before Control._gui_input.
	var p: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if not event.pressed:
			if _drag<0: return false
			_finish_drag()
			return true
		if Rect2(232,143,333,52).has_point(p): _drag = 0
		elif Rect2(730,143,333,52).has_point(p): _drag = 1
	if _drag>=0:
		var pos := clampf((p.x-242-_drag*498.)/313.,0.,1.)
		if _drag==0: g.sensitivity = .0004 + pos*.0076
		else:
			g.volume = pos
			AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.00001,pos)))
		return true
	return false

func _finish_drag() -> void:
	if _drag<0: return
	_drag = -1
	g.save_settings()

func _notification(what: int) -> void:
	if what==NOTIFICATION_WM_WINDOW_FOCUS_OUT or what==NOTIFICATION_EXIT_TREE:
		if is_instance_valid(g): _finish_drag()

func _process(dt: float) -> void:
	super(dt)
	if _target:
		_timeout -= dt
		if _timeout<0.: _target = ""

func _draw() -> void:
	if ui.page=="settings":
		_settings()
		return
	var exit: bool = ui.page=="exit"
	if exit or _confirm:
		plate(422,296,596,308,INK,30)
		rect(422,296,596,4,FIRE)
		center(446,379,548,"退出造物场？" if exit else "放弃本场比赛？",32,SALT,true)
		center(446,433,548,"游戏将会关闭。" if exit else "返回大厅后，本场比赛将无法继续。",18,DIM)
		badge(467,503,245,58,"返回大厅" if exit else "取消",SALT,CARD,18)
		badge(728,503,245,58,"退出游戏" if exit else "放弃比赛",INK,FIRE,18)
	else:
		plate(460,216,520,444,INK,30)
		rect(460,216,520,4,SEA)
		center(491,299,458,"比赛暂停",32,SALT,true)
		center(491,350,458,"%s     /     %s     /     %s" % [g.map_title(g.map_id).left(14),MATCH[MODES.find(g.mode)],AI[g.difficulty]],18,DIM)
		badge(506,392,428,60,"继续比赛",INK,SEA,20)
		badge(506,462,428,60,"设置",SALT,CARD,19)
		badge(506,532,428,60,"返回大厅",SALT,CARD,19)

func _settings() -> void:
	rect(0,0,1440,900,Color(INK,.89))
	label(108,96,"操作设置",34,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	badge(1107,51,225,57,"完成",INK,SEA,18)
	badge(1107,141,225,57,"恢复默认",SALT,CARD,18)
	label(108,163,"瞄准灵敏度",16,SALT)
	label(108,187,"%.2f mrad / px" % (1000.*g.sensitivity),15,DIM)
	label(605,163,"音量",16,SALT)
	label(605,187,"%d%%" % roundi(100.*g.volume),15,DIM)
	for i in 2:
		var v: float = (g.sensitivity-.0004)/.0076 if i==0 else g.volume
		meter(242+498*i,167,313,4,v,SEA)
		draw_circle(Vector2(242+498*i+313*v,169),8,SALT)
	label(108,243,"选择任一操作，再按键盘、鼠标键或滚动滚轮。若发生冲突，将交换两个操作的按键。",16,DIM)
	for i in _actions.size():
		var k: String = _actions[i]
		var x := 108+(i/10)*412
		var y := 269+(i%10)*55
		plate(x,y,398,50,CARD if k==_target else NIGHT)
		label(x+20,y+32,str(g.labels.get(k,k)),17,SALT)
		right(x+172,y+32,202,g.key_text(k),17,SEA,true)
	if _target:
		rect(0,0,1440,900,Color(INK,.87))
		center(250,402,940,"更改按键     /     %s" % g.labels.get(_target,_target),24,SEA,true)
		center(250,475,940,"请按下新按键",34,SALT,true)
		center(250,523,940,"%d 秒后自动取消" % ceili(_timeout),18,DIM)
