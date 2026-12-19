extends MarginContainer
## Use the preview as a picker even when the source rig has anonymous bone names.

const Rig := preload("res://scripts/npc_rig.gd")
const Mapping := preload("res://scripts/rig_mapping.gd")

var ui: CanvasLayer
var asset_id: String
var skeleton: Skeleton3D
var joints: Dictionary
var current := "arm_l"
var selected := -1
var slots := {}
var search: LineEdit
var bones: ItemList
var markers: Control
var status: Label
var bind_button: Button
var points := PackedVector3Array()

func setup(host: CanvasLayer, game: Node, id: String) -> void:
	ui = host
	asset_id = id
	name = "RigMapping"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]: add_theme_constant_override("margin_" + edge, 32)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)
	header.add_child(ui._label("匹配骨骼", 30))
	var model_name: Label = ui._label(game.assets.get_entry(id).get("name", ""), 17, ui.MUTED)
	model_name.size_flags_horizontal = SIZE_EXPAND_FILL
	model_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(model_name)
	header.add_child(ui._local_button("返回主角  /  Esc", _back))
	var model: Node3D = game.assets.character_source(id)
	if not model:
		layout.add_child(ui._label(game.assets.last_error, 18, ui.ORANGE))
		return
	skeleton = Rig.skeleton_of(model)
	if not skeleton:
		var binder = preload("res://scripts/auto_rig.gd")
		if not binder.plausible(model.get_meta("preview_bounds"),model.get_meta("collision_points")):
			layout.add_child(ui._label(binder.ERROR,16,ui.ORANGE))
			model.free()
			return
		var fit = preload("res://scripts/auto_rig_ui.gd").new()
		layout.add_child(fit)
		fit.setup(ui,game,id,model)
		return
	joints = Rig.identify(skeleton, id)
	layout.add_child(ui._label("先选左侧关节，再点模型上的骨点或右侧骨骼名。左右以角色自身为准。", 16, ui.MUTED))
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	layout.add_child(row)
	var left := _panel(row, 315)
	var scroller := ScrollContainer.new()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(scroller)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroller.add_child(list)
	for role: String in Mapping.ROLES:
		if role == "foot_l": list.add_child(ui._label("可选关节", 15, ui.MUTED))
		var button: Button = ui._local_button("", _pick_role.bind(role))
		button.clip_text = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		slots[role] = button
		list.add_child(button)
	left.add_child(ui._local_button("取消当前匹配", _erase))
	var center := _panel(row, 0)
	center.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	_setup_preview(center, model, game.assets.get_bounds(model))
	var right := _panel(row, 345)
	search = LineEdit.new()
	search.placeholder_text = "按骨骼名称或序号搜索"
	search.custom_minimum_size.y = 44
	search.text_changed.connect(_filter)
	right.add_child(search)
	bones = ItemList.new()
	bones.size_flags_vertical = SIZE_EXPAND_FILL
	bones.item_selected.connect(_select_row)
	bones.item_activated.connect(func(index: int): _select_row(index); _assign())
	right.add_child(bones)
	bind_button = ui._local_button("匹配所选骨骼", _assign)
	right.add_child(bind_button)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	layout.add_child(footer)
	status = ui._label("", 16)
	status.size_flags_horizontal = SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(status)
	footer.add_child(ui._local_button("自动识别", _auto))
	footer.add_child(ui._local_button("清除保存的匹配", _reset))
	var save_button: Button = ui._local_button("保存匹配", _save)
	save_button.add_theme_color_override("font_color", ui.ACCENT)
	footer.add_child(save_button)
	_pick_role(current)

func _panel(row: HBoxContainer, width: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", ui._box(ui.PANEL, ui.BORDER))
	row.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	return col

func _setup_preview(center: VBoxContainer, model: Node3D, bounds: AABB) -> void:
	ui._make_preview(center)
	var view: SubViewportContainer = center.get_child(0)
	view.mouse_filter = MOUSE_FILTER_STOP
	ui._preview_pivot.add_child(model)
	model.position = -bounds.get_center()
	for player in model.find_children("*","AnimationPlayer",true,false):
		player.active = false
	var camera: Camera3D = ui._preview_camera
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.22 * maxf(bounds.size.y, bounds.size.x * 1.15)
	camera.position = Vector3.BACK * maxf(bounds.size.length()*2, 1.0)
	camera.rotation = Vector3.ZERO
	camera.far = maxf(100.0, camera.position.z*2)
	for i in skeleton.get_bone_count():
		points.append(ui._preview_pivot.to_local(skeleton.to_global(skeleton.get_bone_global_pose(i).origin)))
	markers = Control.new()
	view.add_child(markers)
	markers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	markers.draw.connect(_draw_joints)
	markers.gui_input.connect(_pick_joint)
	var rotate := HSlider.new()
	rotate.min_value = -180.0
	rotate.max_value = 180.0
	rotate.value_changed.connect(func(angle: float):
		ui._preview_pivot.rotation_degrees.y = angle
		markers.queue_redraw()
	)
	center.add_child(ui._label("拖动滑杆旋转模型", 15, ui.MUTED))
	center.add_child(rotate)

func _project(i: int) -> Vector2:
	var at: Vector3 = ui._preview_pivot.to_global(points[i])
	return ui._preview_camera.unproject_position(at) * markers.size / Vector2(ui._preview_viewport.size)

func _draw_joints() -> void:
	if not is_instance_valid(ui._preview_pivot): return
	for i in points.size():
		var color := Color("e6f8ff88")
		if i in joints.values(): color = ui.ACCENT
		markers.draw_circle(_project(i), 3.1, color)
	if selected >= 0:
		markers.draw_circle(_project(selected), 10, ui.ORANGE, false, 3.0, true)
		markers.draw_circle(_project(selected), 4, ui.ORANGE)

func _pick_joint(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or not event.pressed: return
	var nearest := -1
	var distance := 15.0
	for i in points.size():
		var d := _project(i).distance_to(event.position)
		if d < distance:
			distance = d
			nearest = i
	if nearest < 0: return
	selected = nearest
	search.clear()
	_filter("")

func _pick_role(role: String) -> void:
	current = role
	selected = joints.get(current, -1)
	for key: String in slots:
		var button: Button = slots[key]
		var label := str(skeleton.get_bone_name(joints[key])) if joints.has(key) else "未指定"
		button.text = Mapping.ROLES[key] + "    " + label
		button.tooltip_text = button.text
		button.button_pressed = key == current
	search.clear()
	_filter("")
	var error := Mapping.validate(skeleton, joints)
	status.text = "关节已匹配。保存后重新选择主角或生成角色即可使用。" if error.is_empty() else error
	status.add_theme_color_override("font_color", ui.ACCENT if error.is_empty() else ui.ORANGE)

func _filter(query: String) -> void:
	bones.clear()
	for i in skeleton.get_bone_count():
		var text := "%d   %s" % [i, skeleton.get_bone_name(i)]
		if not query.is_empty() and text.findn(query) < 0: continue
		var row := bones.add_item(text)
		bones.set_item_metadata(row, i)
		if selected == i: bones.select(row)
	if not bones.is_anything_selected(): selected = -1
	else: bones.ensure_current_is_visible()
	_update_selection()

func _select_row(index: int) -> void:
	selected = bones.get_item_metadata(index)
	_update_selection()

func _update_selection() -> void:
	bind_button.text = "匹配到" + Mapping.ROLES[current]
	bind_button.disabled = selected < 0
	markers.queue_redraw()

func _assign() -> void:
	if selected < 0: return
	joints[current] = selected
	_pick_role(current)

func _erase() -> void:
	joints.erase(current)
	_pick_role(current)

func _auto() -> void:
	joints = Rig.identify(skeleton)
	_pick_role(current)

func _reset() -> void:
	var error := Mapping.reset(asset_id)
	if error.is_empty(): _auto()
	else: ui.toast(error, true)

func _save() -> void:
	var error := Mapping.save(skeleton, asset_id, joints)
	if not error.is_empty():
		ui.toast(error, true)
		return
	_back()
	ui.toast("已保存骨骼匹配。重新选择主角或生成角色即可生效。")

func _back() -> void:
	ui.action.emit("open_avatar", {"id":asset_id})
