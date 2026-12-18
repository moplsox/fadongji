extends TextureRect
## A live, isolated character/armoury turntable. Visible pixels never come
## from the arena. There is no gameplay camera or audio listener here.
var view: SubViewport
var pivot: Node3D
var subject: Node3D
var lens: Camera3D
var fill: DirectionalLight3D
var _hero := false
var _yaw := .0
var _turn := .0
var _clock := .0
var _drag := false

func setup(box: Rect2, as_hero: bool) -> void:
	_hero = as_hero
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = box.position
	size = box.size
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view = SubViewport.new()
	view.size = Vector2i(size)
	view.msaa_3d = Viewport.MSAA_2X
	view.own_world_3d = true
	view.transparent_bg = true
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(view)
	texture = view.get_texture()
	pivot = Node3D.new()
	view.add_child(pivot)
	lens = Camera3D.new()
	lens.environment = Environment.new()
	lens.environment.background_mode = Environment.BG_COLOR
	lens.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lens.environment.ambient_light_color = Color("e6f0ff")
	lens.environment.ambient_light_energy = .55
	lens.fov = 24.0
	lens.near = .01
	view.add_child(lens)
	lens.current = true
	_light(Color("fff5ed"), 1.16, Vector3(-36,40,0))
	fill = _light(Color("aaf9ff"), 2.4, Vector3(-28, -144,0))
	_light(Color("ff736c"), 1.8, Vector3(12, 126,0))

func _light(ink: Color, power: float, angles: Vector3) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.light_color = ink
	sun.light_energy = power
	sun.rotation_degrees = angles
	view.add_child(sun)
	return sun

func set_subject(model: Node3D) -> void:
	if is_instance_valid(subject): subject.queue_free()
	subject = model
	if not model: return
	if model.get_parent(): model.get_parent().remove_child(model)
	pivot.add_child(model)
	_drag = false
	if _hero:
		pivot.position.y = -.90
		_yaw = PI + .05
		_turn = PI + .42
		lens.position = Vector3(0,.015,4.87)
	else:
		var bounds := AABB()
		for piece: MeshInstance3D in subject.find_children("*","MeshInstance3D",true,false):
			if not piece.mesh or not piece.visible: continue
			var tr := pivot.global_transform.affine_inverse() * piece.global_transform
			var aabb: AABB = tr * piece.get_aabb()
			bounds = aabb if bounds.size == Vector3.ZERO else bounds.merge(aabb)
		model.position -= bounds.get_center()
		var fit := maxf(bounds.size.y*1.32, bounds.size.z*1.2*size.y/size.x)
		lens.position = Vector3(0,.04,maxf(.72,fit*2.45))
		lens.look_at(Vector3.ZERO)
		_yaw = 1.29
		_turn = 1.43
		pivot.rotation.z = -.075
	pivot.rotation.y = _yaw

func _process(dt: float) -> void:
	if not is_instance_valid(subject) or not is_visible_in_tree(): return
	_clock += dt
	_yaw = lerpf(_yaw,_turn,1.0-exp(-dt*13.0))
	pivot.rotation.y = _yaw + (0.0 if _drag else sin(_clock*.77)*.044)
	fill.light_energy = 2.36 + .22*cos(_clock*1.3)
	if _hero: subject.pose(dt,null)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed
	if _drag and event is InputEventMouseMotion:
		if not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag = false
		else:
			_turn += event.relative.x * .012
