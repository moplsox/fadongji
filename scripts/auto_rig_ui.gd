extends HBoxContainer
## Direct manipulation of automatically estimated joints. The user can refine
## either horizontal axis before regenerating the skin and trying a motion.

const Binder = preload("res://scripts/auto_rig.gd")
const Rig = preload("res://scripts/npc_rig.gd")
const NAMES := ["骨盆","腰部","颈部","左肩","左肘","左腕","右肩","右肘","右腕",
	"左髋","左膝","左踝","右髋","右膝","右踝"]
const MOTIONS := ["walk","run","wave","punch","jump","hold"]

var ui: CanvasLayer
var model: Node3D
var asset_id: String
var signature: String
var joints: PackedVector3Array
var canvas: Control
var camera: Camera3D
var selection: OptionButton
var mirror: CheckButton
var change_view: Button
var trial: Button
var status: Label
var motion: OptionButton
var puppet: Node3D
var side := false
var dragging := false
var character_height := 1.0
var base := Vector3.ZERO

func setup(host: CanvasLayer, game: Node, id: String, raw: Node3D) -> void:
	name = "AutoRig"
	ui = host
	model = raw
	asset_id = id
	signature = game.assets.rig_signature(id)
	joints = Binder.read(id,signature,model)
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",20)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(left)
	ui._make_preview(left)
	var container: SubViewportContainer = left.get_child(0)
	ui._preview_pivot.add_child(model)
	var bounds: AABB = model.get_meta("preview_bounds")
	character_height = bounds.size.y
	base = -bounds.get_center()/character_height
	model.position = base
	model.scale = Vector3.ONE/character_height
	camera = ui._preview_camera
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.20
	camera.position = Vector3.BACK * 2.0
	camera.rotation = Vector3.ZERO
	canvas = Control.new()
	container.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_default_cursor_shape = CURSOR_CROSS
	canvas.draw.connect(_draw_points)
	canvas.gui_input.connect(_input_point)
	canvas.resized.connect(_resize)
	var outer := PanelContainer.new()
	add_child(outer)
	outer.custom_minimum_size.x = 330
	outer.add_theme_stylebox_override("panel",ui._box(ui.PANEL,ui.BORDER))
	var controls := VBoxContainer.new()
	controls.add_theme_constant_override("separation",12)
	outer.add_child(controls)
	controls.add_child(ui._label("自动绑骨   /   15 个关节",22,ui.ACCENT))
	controls.add_child(ui._label("拖动圆点对齐关节。正面调整左右，\n侧面调整前后。左右按角色自身区分。",15,ui.MUTED))
	selection = OptionButton.new()
	selection.custom_minimum_size.y = 41
	for label in NAMES: selection.add_item(label)
	selection.item_selected.connect(func(_i): canvas.queue_redraw())
	controls.add_child(selection)
	mirror = CheckButton.new()
	mirror.text = "同步另一侧"
	mirror.button_pressed = true
	controls.add_child(mirror)
	change_view = ui._local_button("切换到侧面", _swap_view)
	controls.add_child(change_view)
	controls.add_child(ui._local_button("重置为自动估计", _reset))
	controls.add_child(HSeparator.new())
	controls.add_child(ui._label("蒙皮试演",17,ui.MUTED))
	motion = OptionButton.new()
	motion.custom_minimum_size.y = 41
	for title in ["行走","奔跑","招手","挥拳","跳跃","持枪"]: motion.add_item(title)
	motion.item_selected.connect(func(i):
		if puppet: puppet.play_state(MOTIONS[i],true)
	)
	controls.add_child(motion)
	trial = ui._local_button("试演动作", _toggle)
	controls.add_child(trial)
	status = ui._label("",15)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.size_flags_vertical = SIZE_EXPAND_FILL
	controls.add_child(status)
	var save_button: Button = ui._local_button("保存关节位置",_save)
	save_button.add_theme_color_override("font_color",ui.ACCENT)
	controls.add_child(save_button)
	_status()

func _resize() -> void:
	if not canvas.size.x or not canvas.size.y: return
	var bounds: AABB = model.get_meta("preview_bounds")
	camera.size = 1.20 * maxf(1.0,bounds.size.x/character_height * canvas.size.y/canvas.size.x)
	canvas.queue_redraw()

func _project(i: int) -> Vector2:
	var p := joints[i]
	return canvas.size*0.5 + Vector2(p.z if side else p.x,0.5-p.y) * (canvas.size.y/camera.size)

func _draw_points() -> void:
	for i in range(1,joints.size()):
		var a := _project(Binder.PARENT[i])
		var b := _project(i)
		canvas.draw_line(a,b,Color("0b1822cd"),5.0,true)
		canvas.draw_line(a,b,ui.ACCENT,2.0,true)
	for i in joints.size():
		canvas.draw_circle(_project(i),7.0,ui.INK)
		canvas.draw_circle(_project(i),5.0,ui.ACCENT)
	var focus := _project(selection.selected)
	canvas.draw_circle(focus,5.0,ui.ORANGE)
	canvas.draw_circle(focus,11.0,ui.ORANGE,false,2.4,true)

func _input_point(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = false
		if not event.pressed: return
		var distance := 19.0
		var chosen := selection.selected
		if _project(chosen).distance_to(event.position) > distance:
			chosen = -1
			for i in joints.size():
				var d := _project(i).distance_to(event.position)
				if d < distance:
					chosen = i
					distance = d
		if chosen < 0: return
		selection.select(chosen)
		dragging = true
		canvas.queue_redraw()
	if dragging and event is InputEventMouseMotion:
		var index := selection.selected
		var point: Vector2 = (event.position-canvas.size*0.5) * camera.size/canvas.size.y
		var p := joints[index]
		if side: p.z = point.x
		else: p.x = point.x
		p.y = clampf(0.5-point.y,0.0,1.0)
		joints[index] = p
		var other: int = Binder.MIRROR[index]
		if mirror.button_pressed and other != index: joints[other] = Vector3(-p.x,p.y,p.z)
		canvas.queue_redraw()
		_status()

func _status() -> void:
	var error := Binder.validate(joints)
	status.text = error if error != "" else "保存后重新选择角色或生成 NPC 即可使用。不会修改源文件。"
	status.add_theme_color_override("font_color",ui.ORANGE if error != "" else ui.MUTED)

func _swap_view() -> void:
	side = not side
	ui._preview_pivot.rotation.y = PI/2.0 if side else 0.0
	change_view.text = "切换到正面" if side else "切换到侧面"
	canvas.queue_redraw()

func _reset() -> void:
	if puppet: _toggle()
	joints = Binder.estimate(model)
	canvas.queue_redraw()
	_status()

func _toggle() -> void:
	if puppet:
		puppet.free()
		puppet = null
	else:
		var copy := model.duplicate() as Node3D
		var problem := Binder.bind(copy,joints,{})
		if problem != "":
			copy.free()
			ui.toast(problem,true)
			return
		puppet = Rig.new()
		ui._preview_pivot.add_child(puppet)
		copy.name = "Visual"
		puppet.add_child(copy)
		puppet.build(copy,"")
		puppet.play_state(MOTIONS[motion.selected],true)
	dragging = false
	selection.disabled = puppet != null
	mirror.disabled = puppet != null
	canvas.visible = puppet == null
	model.visible = puppet == null
	trial.text = "返回调整关节" if puppet else "试演动作"

func _save() -> void:
	var problem := Binder.save(asset_id,signature,joints)
	if problem != "":
		ui.toast(problem,true)
		return
	ui.action.emit("open_avatar",{"id":asset_id})
	ui.toast("关节位置已保存。请重新选择角色或生成 NPC。")
