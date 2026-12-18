extends CanvasLayer
## Keep the live sandbox in its own physics world and restore it unchanged.
var host
var view:SubViewport
var match_game
var _saved_mode:ProcessMode
var _saved_mouse:Input.MouseMode
var _saved_buffering:bool
var _saved_aspect:Window.ContentScaleAspect

func start(game) -> void:
	host = game
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_saved_mode = host.process_mode
	_saved_mouse = Input.mouse_mode
	_saved_buffering = Input.use_accumulated_input
	host.melee.suspend_views()
	host.process_mode = Node.PROCESS_MODE_DISABLED
	host.hide()
	host.ui.hide()
	_saved_aspect = get_window().content_scale_aspect
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.use_accumulated_input = false
	view = SubViewport.new()
	view.own_world_3d = true
	view.gui_disable_input = true
	view.msaa_3d = Viewport.MSAA_2X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.audio_listener_enable_3d = true
	add_child(view)
	_resize()
	get_window().size_changed.connect(_resize)
	var image := TextureRect.new()
	image.texture = view.get_texture()
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(image)
	match_game = preload("res://scripts/ops/match.gd").new()
	view.add_child(match_game)
	match_game.setup(host,self)

func _resize() -> void:
	var size := Vector2(get_window().size)
	view.size = Vector2i(size*minf(1.,1920./maxf(1.,size.x))).maxi(2)

func _input(event: InputEvent) -> void:
	if match_game and match_game.ui and match_game.handle(event):
		get_viewport().set_input_as_handled()

func _notification(what:int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and match_game and match_game.panel=="":
		match_game.open_panel("pause")

func leave() -> void:
	set_process_input(false)
	host.ops = null
	get_window().content_scale_aspect = _saved_aspect
	host.process_mode = _saved_mode
	host.show()
	host.ui.show()
	host.melee.refresh_views()
	Input.mouse_mode = _saved_mouse
	Input.use_accumulated_input = _saved_buffering
	queue_free()
