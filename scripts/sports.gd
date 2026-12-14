extends CanvasLayer
## Match lifecycle and keyboard focus stay separate from the workbench and theatre.
const World = preload("res://scripts/sport_world.gd")
const MatchHud = preload("res://scripts/match_hud.gd")
var game: Node
var world: Node3D
var view: SubViewport
var hud: Control
var panel: Control
var ui: Node
var stopped := false
var directing := false
var _entered_from_play := false
var _ui_mode: ProcessMode
var ready_to_play := false
var kind := ""
var _saved_mode: ProcessMode
var _saved_mouse: Input.MouseMode
var _screen: TextureRect

func start(host: Node, sport: String, model: String) -> void:
	game = host
	ui = game.ui
	kind = sport
	_entered_from_play = ui._mode == "game"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_saved_mouse = Input.mouse_mode
	_saved_mode = game.process_mode
	game.melee.suspend_views()
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.hide()
	ui.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Keep the main window's UI scaling but render the actual 3D game in
	# device pixels. A separate physics space avoids collisions with the saved map.
	view = SubViewport.new()
	view.own_world_3d = true
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_2X
	view.audio_listener_enable_3d = true
	add_child(view)
	_resize()
	get_window().size_changed.connect(_resize)
	_screen = TextureRect.new()
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.texture = view.get_texture()
	add_child(_screen)
	var loading := ColorRect.new()
	loading.color = ui.INK
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.theme = ui._root.theme
	add_child(loading)
	var line: Label = ui._label("海港运动公园     /     球员入场中…",26,ui.ACCENT)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.add_child(line)
	await get_tree().process_frame
	await get_tree().process_frame
	world = World.new()
	view.add_child(world)
	if not world.setup(game,kind,model):
		var reason: String = world.error
		leave()
		ui.toast("无法开始比赛 · " + reason,true)
		return
	loading.queue_free()
	hud = MatchHud.new()
	hud.theme = ui._root.theme
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	hud.world = world
	ready_to_play = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _resize() -> void:
	var size := get_window().size
	var scale_factor := minf(1.0, minf(1920.0/maxi(1,size.x),1200.0/maxi(1,size.y)))
	view.size = Vector2i((Vector2(size) * scale_factor).round()).maxi(2)

func _input(event: InputEvent) -> void:
	if not ready_to_play: return
	if directing:
		if world.theater.active:
			world.theater._input(event)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6:
		get_viewport().set_input_as_handled()
		open_editor()
		return
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if world.rules.finished: leave()
		elif stopped: resume()
		else: pause_match()
		return
	if stopped: return
	if event is InputEventKey and event.physical_keycode == KEY_TAB and event.pressed and not event.echo:
		hud.compact = not hud.compact
	else:
		world.input(event)
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and ready_to_play and not stopped:
		pause_match()

func _physics_process(delta: float) -> void:
	if not ready_to_play or stopped: return
	world.tick(delta)
	if world.rules.finished: pause_match()

func _process(_delta: float) -> void:
	if ready_to_play and not stopped: hud.queue_redraw()

func pause_match() -> void:
	if stopped or not ready_to_play: return
	stopped = true
	world.set_stopped(true)
	hud.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var result: bool = world.rules.finished
	var score: Vector2i = world.rules.score
	var dim := ColorRect.new()
	panel = dim
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.theme = ui._root.theme
	dim.color = Color(0.025,0.055,0.07,0.71)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel",ui._box(ui.INK,ui.BORDER,12))
	center.add_child(frame)
	var stack := VBoxContainer.new()
	stack.custom_minimum_size.x = 440
	stack.add_theme_constant_override("separation",14)
	frame.add_child(stack)
	var title := "比赛暂停"
	if result:
		title = "比赛结束  ·  " + ("蓝队获胜" if score.x > score.y else ("平局" if score.x == score.y else "橙队获胜"))
	stack.add_child(ui._label(title,25,ui.ACCENT))
	var board: Label = ui._label("蓝队      %d    –    %d      橙队" % [score.x,score.y],32)
	board.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(board)
	if world.futsal:
		var r: Node = world.rules
		stack.add_child(ui._label("射门  %d / %d        传球  %d / %d" % [r.shots.x,r.shots.y,r.passes.x,r.passes.y],16,ui.MUTED))
	if not result: stack.add_child(ui._local_button("继续比赛    /    Esc",resume))
	stack.add_child(ui._local_button("再来一局",restart))
	stack.add_child(ui._local_button("小剧场    /    F6",open_editor))
	stack.add_child(ui._local_button("退出比赛",leave))

func open_editor() -> void:
	if not stopped: pause_match()
	directing = true
	panel.hide()
	layer = 5
	_ui_mode = ui.process_mode
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	ui.show()
	ui.show_theater(world.theater)

func close_editor() -> void:
	directing = false
	if world.theater.has_meta("editor_drafts"):
		game.theater.set_meta("editor_drafts",world.theater.get_meta("editor_drafts"))
	ui.hide()
	if _entered_from_play: ui.show_game()
	else: ui.show_sports(game)
	ui.process_mode = _ui_mode
	layer = 50
	panel.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func resume() -> void:
	if not stopped or world.rules.finished: return
	if is_instance_valid(panel): panel.queue_free()
	stopped = false
	world.set_stopped(false)
	hud.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func restart() -> void:
	if not stopped: return
	world.kickoff()
	resume()

func leave() -> void:
	ready_to_play = false
	hide()
	game.sports = null
	game.process_mode = _saved_mode
	game.show()
	ui.show()
	game.melee.refresh_views()
	Input.mouse_mode = _saved_mouse
	queue_free()

