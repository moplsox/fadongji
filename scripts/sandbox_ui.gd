extends CanvasLayer
class_name SandboxUI

signal action(name: String, payload: Dictionary)

const INK := Color("101d28")
const PANEL := Color("172b38")
const BORDER := Color("345362")
const PAPER := Color("e4eee9")
const MUTED := Color("96b0b8")
const ACCENT := Color("8ce5c6")
const ORANGE := Color("f2ad6f")

var scale_value: float = 1.0
var collision_mode: String = "convex"
var grid_enabled: bool = true
var angle_enabled: bool = true
var current_tool: String = "grab"

const ROLE_NAMES := {"prop":"道具", "vehicle":"载具", "weapon":"武器", "npc":"NPC", "avatar":"主角"}
const IMPORT_ROLES := ["map","prop","vehicle","weapon","npc","gun","car","avatar"]
const SUBTYPE_NAMES := {"vehicle":"飞行", "car":"地面汽车", "weapon":"近战", "gun":"枪械"}
const EXAMPLES := {
	"avatar": [],
	"prop": [["smoller_gura_-_gawr_gura_holomyth.glb", "Smoller Gura"], ["gawr_gura.glb", "Gawr Gura"]],
	"vehicle": [["latias.glb", "Latias"]],
	"weapon": [["naotas_bat_from_flcl_pbr.glb", "Naota 棒球棍"]],
	"gun": [["ak47_asuka__blood_strike.glb", "AK47 Asuka"]],
	"car": [["candy_kart__sugar_rush_free_to_download.glb", "Candy Kart"]],
	"npc": [["gawr_gura.glb", "Gawr Gura"], ["pomni-no-labels.glb", "Pomni"]]
}
var _library_role := "prop"
var _tab_subtype := {"vehicle":"vehicle", "weapon":"weapon"}
var _remembered_models := {}
var _npc_weapon_id := ""
var _npc_weapon_picker: OptionButton
var _npc_motion_picker: OptionButton
var _unarmed_only := false
var _import_row: HBoxContainer
var _motion_slot := ""
var _motion_target := ""
var _pose_controls: HBoxContainer
var _motion_button: Button
var _built := false
var _mode := "main"
var _root: Control
var _page: Control
var _hud: Control
const RETICLE_RECTS := [Rect2(-7,-1,5,2), Rect2(2,-1,5,2), Rect2(-1,-7,2,5), Rect2(-1,2,2,5)]
const RETICLE_AXES := [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]
var _reticle_lines: Array[ColorRect] = []
var _context: Label
var _social_line: Label
var _status: Label
var _tool_label: Label
var _tool_keys: Label
var _readout: Label
var _toast_label: Label
var _toast_panel: PanelContainer
var _toast_time := 0.0
var _entries: Array = []
var _search: LineEdit
var _library_list: VBoxContainer
var _selected_id := ""
var _selected_name: Label
var _place_button: Button
var _dialog: FileDialog
var _model_directory := ""
var _motion_directory := ""
var _import_kind: OptionButton
var _preview_viewport: SubViewport
var _preview_pivot: Node3D
var _preview_camera: Camera3D
var _preview_model: Node3D
var _preview_angle := 0.0
var _preview_base_scale := Vector3.ONE
var _preview_center := Vector3.ZERO
var _save_name: LineEdit
var _save_list: ItemList
var _save_load_button: Button
var _save_replace_button: Button
var _replace_notice: HBoxContainer
var _replace_label: Label
var _pending_overwrite := ""

func _ready() -> void:
	setup()

func setup() -> void:
	if _built:
		return
	_built = true
	layer = 20
	_root = Control.new()
	_root.name = "SandboxInterface"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var theme := Theme.new()
	theme.default_font_size = 17
	if ResourceLoader.exists("res://assets/fonts/NotoSansCJK-Regular.ttc"):
		theme.default_font = load("res://assets/fonts/NotoSansCJK-Regular.ttc")
	theme.set_color("font_color", "Label", PAPER)
	theme.set_color("font_color", "Button", PAPER)
	theme.set_color("font_hover_color", "Button", ACCENT)
	theme.set_color("font_pressed_color", "Button", INK)
	theme.set_color("font_color", "LineEdit", PAPER)
	theme.set_color("font_placeholder_color", "LineEdit", MUTED)
	theme.set_stylebox("normal", "Button", _box(Color("243e4c"), BORDER, 8))
	theme.set_stylebox("hover", "Button", _box(Color("305362"), ACCENT, 8))
	theme.set_stylebox("pressed", "Button", _box(ACCENT, ACCENT, 8))
	theme.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), ACCENT, 8))
	theme.set_stylebox("normal", "LineEdit", _box(INK, BORDER, 6))
	theme.set_stylebox("focus", "LineEdit", _box(INK, ACCENT, 6))
	_root.theme = theme
	_hud = _make_hud()
	_page = Control.new()
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_page)
	_toast_panel = PanelContainer.new()
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -360
	_toast_panel.offset_right = 360
	_toast_panel.offset_top = 88
	_toast_panel.add_theme_stylebox_override("panel", _box(PANEL, ACCENT, 8))
	_toast_label = _label("", 16)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_panel.add_child(_toast_label)
	_root.add_child(_toast_panel)
	_toast_panel.hide()
	_dialog = FileDialog.new()
	_dialog.title = "导入自包含 .glb"
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.filters = PackedStringArray(["*.glb ; 自包含 glTF 二进制 (.glb)"])
	_dialog.use_native_dialog = false
	_dialog.min_size = Vector2i(780, 500)
	var bundled_assets := ProjectSettings.globalize_path("res://assets/")
	_model_directory = bundled_assets if DirAccess.dir_exists_absolute(bundled_assets) else OS.get_executable_path().get_base_dir()
	var motions := ProjectSettings.globalize_path("res://samples/motions/")
	_motion_directory = motions if DirAccess.dir_exists_absolute(motions) else _model_directory
	_dialog.current_dir = _model_directory
	_dialog.file_selected.connect(_file_selected)
	_root.add_child(_dialog)
	_import_row = HBoxContainer.new()
	_import_row.add_theme_constant_override("separation", 12)
	_import_row.add_child(_label("导入用途", 16, MUTED))
	_import_kind = OptionButton.new()
	_import_kind.add_item("作为地图 · 静态碰撞")
	_import_kind.add_item("作为道具 · 可搬动 / 可复制")
	_import_kind.add_item("载具 · 飞行")
	_import_kind.add_item("武器 · 近战")
	_import_kind.add_item("作为 NPC · 移动与互动")
	_import_kind.add_item("武器 · 枪械")
	_import_kind.add_item("载具 · 地面汽车")
	_import_kind.add_item("作为主角 · 支持无骨骼人形")
	_import_row.add_child(_import_kind)
	_dialog.get_vbox().add_child(_import_row)

func _box(fill: Color, border: Color, radius: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style

func _label(text: String, size: int = 17, color: Color = PAPER) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _button(text: String, event: String, payload: Dictionary = {}) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 43
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(func(): action.emit(event, payload))
	return button

func _local_button(title: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 40
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	return button

func _clear_page(mode: String) -> void:
	setup()
	_mode = mode
	if mode != "game": _toast_panel.hide()
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	_preview_viewport = null
	_preview_pivot = null
	_preview_model = null
	_hud.visible = mode == "game"
	_page.visible = mode != "game"
	if mode == "game":
		return
	var veil := ColorRect.new()
	veil.color = Color(0.025, 0.055, 0.078, 0.88 if mode != "main" else 0.82)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.add_child(veil)

func _shell(title: String, subtitle: String, back_event: String = "resume") -> VBoxContainer:
	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margins.add_theme_constant_override(edge, 36)
	_page.add_child(margins)
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 18)
	margins.add_child(shell)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	shell.add_child(header)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)
	title_box.add_child(_label(title, 32))
	title_box.add_child(_label(subtitle, 14, MUTED))
	if not back_event.is_empty():
		header.add_child(_button("返回  /  Esc", back_event))
	return shell

func show_main() -> void:
	_clear_page("main")
	var shell := _shell("造物场", "FIELDWORKS    /    单人物理沙盒", "")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 48)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 430
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_theme_constant_override("separation", 12)
	row.add_child(left)
	left.add_child(_label("从一个念头，\n搭起一个世界。", 36))
	left.add_child(_label("自由放置、搬运与连接。\n把 Blender 作品带进正在运行的沙盒。", 17, MUTED))
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 14
	left.add_child(spacer)
	var start := _button("＋   新建沙盒", "new_builtin")
	start.add_theme_color_override("font_color", ACCENT)
	left.add_child(start)
	left.add_child(_button("自由探索    /    海港大地图", "explore_park"))
	var sport := _button("海港运动公园   /   排球与五人制足球", "sports")
	sport.add_theme_color_override("font_color", ACCENT)
	left.add_child(sport)
	var arc := _button("弧光行动   /   5v5 战术竞技","arc_ops")
	arc.add_theme_color_override("font_color",Color("ff9186"))
	left.add_child(arc)
	left.add_child(_button("↗   导入本地地图  .glb", "import_map"))
	left.add_child(_button("▤   读取存档", "open_saves"))
	var theater_button := _button("小剧场   /   选剧本与拍摄", "theater")
	theater_button.add_theme_color_override("font_color", ORANGE)
	left.add_child(theater_button)
	left.add_child(_button("退出", "quit"))
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override("separation", 12)
	row.add_child(right)
	var feature: Dictionary = preload("res://scripts/theater_plays.gd").presets()[0]
	right.add_child(_label("今日放映    /    双人喜剧     ·     20 秒", 16, ORANGE))
	var poster := TextureRect.new()
	poster.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	poster.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	poster.custom_minimum_size.y = 418
	poster.texture = ImageTexture.create_from_image(Image.load_from_file("res://assets/screens/delivery.jpg"))
	right.add_child(poster)
	var caption := HBoxContainer.new()
	caption.add_theme_constant_override("separation", 18)
	var title := _label(feature.title, 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_child(title)
	var play := _button("   直接开演   ", "theater_play", {"script": feature})
	play.add_theme_color_override("font_color", ACCENT)
	caption.add_child(play)
	right.add_child(caption)
	right.add_child(_label("顾客住在一楼，配送员却让她开窗往上看。", 16, PAPER))
	shell.add_child(_label("WASD 移动     鼠标观察     V 视角     Q 工作台与换角     F6 小剧场     Esc 菜单", 14, MUTED))

func show_pause() -> void:
	_clear_page("pause")
	var shell := _shell("暂停 · 继续创造", "鼠标已释放。关闭面板后恢复操作。")
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	shell.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 380
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(_button("继续沙盒", "resume"))
	left.add_child(_button("打开工作台", "library"))
	left.add_child(_button("更换主角", "open_avatar"))
	left.add_child(_button("海港运动公园   /   排球与五人制足球", "sports"))
	left.add_child(_button("小剧场    /    F6", "theater"))
	left.add_child(_button("导入 .glb 地图", "import_map"))
	left.add_child(_button("导入 .glb 道具", "import_prop"))
	left.add_child(_button("回到出生点", "respawn"))
	left.add_child(_button("返回主菜单", "main_menu"))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(PANEL, BORDER))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	panel.add_child(right)
	right.add_child(_label("保存当前实验", 23))
	right.add_child(_label("每次另存都会保留一个独立进度。", 15, MUTED))
	_save_name = LineEdit.new()
	_save_name.placeholder_text = "存档名称（可留空）"
	_save_name.custom_minimum_size.y = 44
	right.add_child(_save_name)
	var save_button := Button.new()
	save_button.text = "另存为新档"
	save_button.custom_minimum_size.y = 44
	save_button.pressed.connect(func(): action.emit("save_new", {"name": _save_name.text.strip_edges()}))
	right.add_child(save_button)
	right.add_child(_button("管理已有存档", "open_saves"))
	right.add_child(_label("提示：导入文件会复制到本地资源库，\n原始文件移走后仍可读档。", 15, MUTED))

func show_sports(game: Node) -> void:
	_clear_page("sports")
	var shell := _shell("海港运动公园", "HARBOR PARK     /     选择比赛，亲自上场", "back_pause")
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation",16)
	shell.add_child(bar)
	bar.add_child(_label("上场角色",18,ACCENT))
	var actor := OptionButton.new()
	actor.custom_minimum_size = Vector2(286,46)
	bar.add_child(actor)
	var selected: String = game.avatar.asset_id
	var options := {"sample:gura":"Gura", "sample:pomni":"Pomni"}
	for row in game.library_entries():
		if row.id == selected or row.get("rigged",false) or row.get("role") == "npc":
			if row.get("kind") != "prop": continue
			options[row.id] = row.name
	for id in options:
		actor.add_item(options[id])
		actor.set_item_metadata(actor.item_count-1,id)
		if id == selected: actor.select(actor.item_count-1)
	var note := _label("在沙盒的 Q → 主角中导入更多人形模型。",16,MUTED)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(note)
	if not game.playing or game.gates:
		bar.add_child(_button("步行探索海港  →", "explore_park"))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",24)
	shell.add_child(row)
	for sport in ["volleyball","futsal"]:
		var volleyball: bool = sport == "volleyball"
		var frame := PanelContainer.new()
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		frame.add_theme_stylebox_override("panel",_box(INK,BORDER,12))
		row.add_child(frame)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation",14)
		frame.add_child(stack)
		var photo := TextureRect.new()
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var path := "res://assets/screens/%s.jpg" % sport
		if FileAccess.file_exists(path):
			photo.texture = ImageTexture.create_from_image(Image.load_from_file(path))
		stack.add_child(photo)
		stack.add_child(_label("01     /     单打     ·     先得 7 分" if volleyball else "02     /     两队各 5 人     ·     3 分钟",16,ACCENT if volleyball else ORANGE))
		stack.add_child(_label("一对一排球" if volleyball else "五人制足球",30))
		var guide := "左键或 E 发球、回球，右键轻吊，跳起后左键扣球。\n蓝圈指示瞄准位置，跑向黄圈，变绿时击球。" if volleyball else "和四名队友攻向橙队球门。按住左键蓄力，松开射门。\n右键传球，E 要球或传球，F 近身抢断。"
		stack.add_child(_label(guide,17,PAPER))
		var button := _local_button("上场打排球" if volleyball else "上场踢足球",func():
			action.emit("play_sport",{"kind":sport,"actor":actor.get_selected_metadata()}))
		button.custom_minimum_size.y = 50
		button.add_theme_color_override("font_color",ACCENT if volleyball else ORANGE)
		stack.add_child(button)
	shell.add_child(_label("WASD 移动     Shift 跑     空格 跳     V 视角     按住 C 跟球     Tab 精简界面     Esc 暂停或退出比赛",15,MUTED))

func show_theater(theater: Node) -> void:
	_clear_page("theater")
	_toast_panel.hide()
	var editor = preload("res://scripts/theater_ui.gd").new()
	_page.add_child(editor)
	editor.setup(self, theater)

func show_library(entries: Array, role: String = "", preferred_id: String = "") -> void:
	_entries = entries
	if EXAMPLES.has(role) and role != _library_role:
		_remembered_models[_library_role] = _selected_id
		_library_role = role
		_selected_id = _remembered_models.get(role, "")
	var tab_key := _parent_tab(_library_role)
	if _tab_subtype.has(tab_key):
		_tab_subtype[tab_key] = _library_role
	if not preferred_id.is_empty():
		_selected_id = preferred_id
	_clear_page("library")
	var subtitles := {
		"prop":"选择模型并调整放置比例。",
		"vehicle":"召唤后跳上载具背部。登乘后按空格起飞。",
		"weapon":"选择模型装备到手中，在场景中按左键挥击。",
		"gun":"装备模型后按左键开火，按 R 装填。",
		"car":"召唤汽车后靠近车身，按 E 上车。",
		"npc":"生成后，靠近角色按 E 交谈，按 B 邀请打排球。",
		"avatar":"站姿人形 GLB 可自动生成骨架。点「匹配骨骼」校准，V 切换视角。"
	}
	var shell := _shell("工作台", subtitles[_library_role])
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	shell.add_child(tabs)
	for key: String in ROLE_NAMES:
		var destination: String = _tab_subtype.get(key, key)
		var tab := _button("主角", "open_avatar") if key == "avatar" else _local_button(ROLE_NAMES[key], show_library.bind(entries, destination))
		tab.toggle_mode = true
		tab.button_pressed = key == tab_key
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(tab)
	var theater_tab := _button("小剧场", "theater")
	theater_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theater_tab.add_theme_color_override("font_color", ORANGE)
	tabs.add_child(theater_tab)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	shell.add_child(columns)
	var left_panel := PanelContainer.new()
	left_panel.custom_minimum_size.x = 320
	left_panel.add_theme_stylebox_override("panel", _box(PANEL, BORDER))
	columns.add_child(left_panel)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left_panel.add_child(left)
	left.add_child(_label("模型库", 22))
	if _tab_subtype.has(tab_key):
		var modes := HBoxContainer.new()
		var subtypes := ["weapon", "gun"] if tab_key == "weapon" else ["vehicle", "car"]
		for subtype: String in subtypes:
			var choice := _local_button(SUBTYPE_NAMES[subtype], show_library.bind(entries, subtype))
			choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choice.toggle_mode = true
			choice.button_pressed = subtype == _library_role
			modes.add_child(choice)
		left.add_child(modes)
	_search = LineEdit.new()
	_search.placeholder_text = "搜索名称或资源 ID"
	_search.custom_minimum_size.y = 42
	_search.text_changed.connect(func(_text): _rebuild_library())
	left.add_child(_search)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_library_list = VBoxContainer.new()
	_library_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_library_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_library_list)
	_add_examples(left)
	left.add_child(_local_button("导入本地 GLB…", show_import.bind(_library_role)))
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _box(PANEL, BORDER))
	columns.add_child(right_panel)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right_panel.add_child(right)
	_selected_name = _label("选择模型", 23)
	right.add_child(_selected_name)
	_make_preview(right)
	_pose_controls = null
	_motion_button = null
	_add_pose_controls(right)
	if _library_role == "prop":
		_add_build_options(right)
	if _library_role == "npc":
		_add_npc_options(right)
	var actions := HBoxContainer.new()
	right.add_child(actions)
	var titles := {"avatar":"使用此主角 · 第三人称", "prop":"开始放置", "vehicle":"召唤载具", "weapon":"装备武器", "npc":"生成 NPC", "gun":"装备枪械", "car":"召唤汽车"}
	_place_button = _local_button(titles[_library_role], _use_selected)
	_place_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_button.add_theme_color_override("font_color", ACCENT)
	actions.add_child(_place_button)
	if _library_role == "avatar":
		actions.add_child(_local_button("匹配骨骼", func(): action.emit("rig_mapping", {"id":_selected_id})))
	if _library_role == "npc":
		actions.add_child(_local_button("设为主角", func(): action.emit("choose_avatar", {"id": _selected_id})))
	if tab_key == "weapon":
		actions.add_child(_button("收起武器", "unequip_weapon"))
	if _library_role == "prop":
		_add_tool_buttons(shell)
	_ensure_library_selection()
	select_asset(_selected_id)

func _parent_tab(role: String) -> String:
	match role:
		"gun": return "weapon"
		"car": return "vehicle"
	return role

func _add_build_options(right: VBoxContainer) -> void:
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation", 16)
	right.add_child(options)
	options.add_child(_label("比例", 15, MUTED))
	var scale_spin := SpinBox.new()
	scale_spin.min_value = 0.01
	scale_spin.max_value = 100.0
	scale_spin.step = 0.01
	scale_spin.value = scale_value
	scale_spin.custom_minimum_size.x = 100
	scale_spin.value_changed.connect(func(value):
		scale_value = value
		if is_instance_valid(_preview_model):
			_preview_model.scale = _preview_base_scale * scale_value
			_preview_model.position = -_preview_center * scale_value
	)
	options.add_child(scale_spin)
	options.add_child(_label("碰撞", 15, MUTED))
	var collision := OptionButton.new()
	collision.add_item("凸包")
	collision.add_item("盒形")
	collision.selected = 1 if collision_mode == "box" else 0
	collision.item_selected.connect(func(index): collision_mode = "box" if index == 1 else "convex")
	options.add_child(collision)
	var snaps := HBoxContainer.new()
	snaps.add_theme_constant_override("separation", 18)
	right.add_child(snaps)
	var grid := CheckBox.new()
	grid.text = "网格吸附 · 0.25 m"
	grid.button_pressed = grid_enabled
	grid.toggled.connect(func(value): grid_enabled = value)
	snaps.add_child(grid)
	var angle := CheckBox.new()
	angle.text = "角度吸附 · 15°"
	angle.button_pressed = angle_enabled
	angle.toggled.connect(func(value): angle_enabled = value)
	snaps.add_child(angle)

func _add_tool_buttons(shell: VBoxContainer) -> void:
	var tool_row := HBoxContainer.new()
	tool_row.add_theme_constant_override("separation", 10)
	shell.add_child(tool_row)
	tool_row.add_child(_label("工具", 15, MUTED))
	for tool in [["grab", "01  抓取"], ["weld", "02  焊接"], ["hinge", "03  铰链"]]:
		var tool_button := _button(tool[1], "tool", {"tool": tool[0]})
		tool_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tool_row.add_child(tool_button)
	shell.add_child(_label("放置：左键确认 · 滚轮旋转 · Esc 结束  /  吸附在此面板设置     |     铰链轴：X / Y / T（世界 Z）", 13, MUTED))

func _add_pose_controls(parent: Container) -> void:
	_pose_controls = HBoxContainer.new()
	_pose_controls.add_child(_label("模型朝向", 15, MUTED))
	for axis in ["x", "y", "z", "reset"]:
		var title: String = "复位" if axis == "reset" else (str(axis).to_upper() + " +90°")
		var button := _local_button(title, _orient.bind(axis))
		button.tooltip_text = "校正导入模型的默认朝向，用于后续生成实例。"
		_pose_controls.add_child(button)
	parent.add_child(_pose_controls)

func _orient(axis: String) -> void:
	if not _selected_id.is_empty():
		action.emit("orient_asset", {"id":_selected_id, "axis":axis})

func _add_examples(parent: VBoxContainer) -> void:
	var menu := MenuButton.new()
	menu.text = "导入随附模型 ▾"
	menu.custom_minimum_size.y = 40
	var available: Array[String] = []
	for example: Array in EXAMPLES[_library_role]:
		var path := "res://samples/models/" + str(example[0])
		if FileAccess.file_exists(path):
			menu.get_popup().add_item(example[1], available.size())
			available.append(path)
	if available.is_empty():
		menu.free()
		return
	menu.get_popup().id_pressed.connect(func(index: int):
		action.emit("import_file", {"path":ProjectSettings.globalize_path(available[index]), "kind":_library_role})
	)
	parent.add_child(menu)

func _add_npc_options(parent: VBoxContainer) -> void:
	var weapons := HBoxContainer.new()
	parent.add_child(weapons)
	weapons.add_child(_label("手持近战装备", 15, MUTED))
	var choices := OptionButton.new()
	_npc_weapon_picker = choices
	choices.custom_minimum_size.x = 180
	choices.fit_to_longest_item = false
	choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choices.add_item("徒手")
	choices.set_item_metadata(0, "")
	var selected := 0
	for entry: Dictionary in _entries_for_role("weapon"):
		if entry.get("role", "") in ["gun","car"]: continue
		var id := str(entry.get("id", ""))
		choices.add_item(str(entry.get("name", id)))
		var index := choices.item_count - 1
		choices.set_item_metadata(index, id)
		if id == _npc_weapon_id:
			selected = index
	choices.select(selected)
	_npc_weapon_id = str(choices.get_item_metadata(selected))
	choices.item_selected.connect(func(i: int): _npc_weapon_id = str(choices.get_item_metadata(i)))
	weapons.add_child(choices)
	var clips := HBoxContainer.new()
	parent.add_child(clips)
	clips.add_child(_label("骨骼动作", 15, MUTED))
	var slot := OptionButton.new()
	_npc_motion_picker = slot
	for item in [["待机","idle"],["行走","walk"],["挥击","attack"],["受击","hit"]]:
		slot.add_item(item[0])
		slot.set_item_metadata(slot.item_count - 1, item[1])
	clips.add_child(slot)
	_motion_button = _local_button("导入动作 GLB…", func():
		_show_motion_import(str(slot.get_item_metadata(slot.selected)))
	)
	clips.add_child(_motion_button)

func _show_motion_import(slot: String) -> void:
	if _selected_id.is_empty():
		return
	_motion_slot = slot
	_motion_target = _selected_id
	_import_row.hide()
	_dialog.current_dir = _motion_directory
	_dialog.title = "为当前 NPC 模型导入骨骼动作"
	_dialog.popup_centered_ratio(0.78)

func _use_selected() -> void:
	if _selected_id.is_empty():
		return
	var payload := {"id": _selected_id}
	if _library_role == "npc":
		payload["weapon_id"] = "" if _unarmed_only else _npc_weapon_id
	var events := {"avatar":"choose_avatar","prop":"place_asset","vehicle":"summon_vehicle","weapon":"equip_weapon","npc":"spawn_npc","gun":"equip_gun","car":"summon_car"}
	action.emit(events[_library_role], payload)

func _entries_for_role(role: String) -> Array:
	var recommended := []
	var all := []
	for entry: Dictionary in _entries:
		if entry.get("kind", "prop") == "map":
			continue
		if role != "prop" and str(entry.get("id","")).begins_with("builtin:"):
			continue
		if role == "avatar" and entry.get("role", "") != "npc" and not entry.get("rigged", false):
			continue
		if entry.get("role", "") == role or (role == "avatar" and entry.get("role", "") == "npc"):
			recommended.append(entry)
		else:
			all.append(entry)
	recommended.append_array(all)
	return recommended

func _ensure_library_selection() -> void:
	var first_id := ""
	for entry in _entries_for_role(_library_role):
		var id := str(entry.get("id", ""))
		if first_id.is_empty():
			first_id = id
		if id == _selected_id:
			return
	_selected_id = first_id

func select_asset(id: String, notify: bool = true) -> void:
	_selected_id = id
	_unarmed_only = false
	if is_instance_valid(_selected_name):
		_selected_name.text = "请选择或导入模型" if id.is_empty() else id
		for entry in _entries:
			if str(entry.get("id", "")) == id:
				_selected_name.text = str(entry.get("name", id))
				_unarmed_only = bool(entry.get("unarmed_only", false))
				break
	if is_instance_valid(_place_button):
		_place_button.disabled = id.is_empty()
	if _mode == "library":
		if _library_role == "npc" and is_instance_valid(_npc_weapon_picker):
			_npc_weapon_picker.disabled = _unarmed_only
			for i in _npc_motion_picker.item_count:
				if _npc_motion_picker.get_item_metadata(i) == "attack":
					_npc_motion_picker.set_item_disabled(i, _unarmed_only)
					_npc_motion_picker.set_item_text(i, "挥拳（固定）" if _unarmed_only else "挥击")
					if _unarmed_only and _npc_motion_picker.selected == i:
						_npc_motion_picker.select(0)
					break
			_npc_weapon_picker.set_item_text(0, "徒手（固定）" if _unarmed_only else "徒手")
			_npc_weapon_picker.select(0)
			if not _unarmed_only:
				for i in _npc_weapon_picker.item_count:
					if _npc_weapon_picker.get_item_metadata(i) == _npc_weapon_id:
						_npc_weapon_picker.select(i)
						break
		_pose_controls.visible = not id.begins_with("builtin:") and not id.is_empty()
		if is_instance_valid(_motion_button):
			_motion_button.disabled = id.is_empty()
		_rebuild_library()
	if notify and not id.is_empty():
		action.emit("select_asset", {"id": id})

func update_library(entries: Array) -> void:
	_entries = entries
	if _mode == "library" and is_instance_valid(_library_list):
		_ensure_library_selection()
		select_asset(_selected_id)

func _rebuild_library() -> void:
	if not is_instance_valid(_library_list):
		return
	for child in _library_list.get_children():
		_library_list.remove_child(child)
		child.queue_free()
	var search := _search.text.to_lower() if is_instance_valid(_search) else ""
	var count := 0
	for entry in _entries_for_role(_library_role):
		var id := str(entry.get("id", ""))
		var title := str(entry.get("name", id))
		if not search.is_empty() and not search in (title + id).to_lower():
			continue
		count += 1
		var button := Button.new()
		button.text = ("●  " if _selected_id == id else "◇  ") + title
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 48
		button.tooltip_text = title + "\n" + id
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(func(): select_asset(id))
		_library_list.add_child(button)
	if count == 0:
		_library_list.add_child(_label("没有匹配的模型。\n可导入自包含 GLB。", 15, MUTED))

func _make_preview(parent: Control) -> void:
	var container := SubViewportContainer.new()
	container.custom_minimum_size = Vector2(360, 170)
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(container)
	_preview_viewport = SubViewport.new()
	_preview_viewport.size = Vector2i(520, 250)
	_preview_viewport.own_world_3d = true
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(_preview_viewport)
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("10232d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b8d9e5")
	env.ambient_light_energy = 0.7
	environment.environment = env
	_preview_viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -30, 0)
	light.light_energy = 1.6
	_preview_viewport.add_child(light)
	_preview_camera = Camera3D.new()
	_preview_camera.position = Vector3(3.3, 2.5, 4.5)
	_preview_viewport.add_child(_preview_camera)
	_preview_camera.look_at(Vector3.ZERO)
	_preview_camera.current = true
	_preview_pivot = Node3D.new()
	_preview_viewport.add_child(_preview_pivot)

func set_preview(node: Node3D) -> void:
	if not is_instance_valid(_preview_pivot):
		if is_instance_valid(node):
			node.queue_free()
		return
	for child in _preview_pivot.get_children():
		_preview_pivot.remove_child(child)
		child.queue_free()
	if not is_instance_valid(node):
		return
	var asset_id := str(node.get_meta("asset_id", ""))
	if not asset_id.is_empty() and asset_id != _selected_id:
		select_asset(asset_id, false)
	_preview_pivot.add_child(node)
	_preview_model = node
	_preview_base_scale = node.scale
	var bounds: AABB
	if node.has_meta("preview_bounds"):
		bounds = node.get_meta("preview_bounds")
	else:
		bounds = _visual_bounds(node, node)
	if bounds.size.length() > 0.001:
		_preview_center = bounds.get_center()
		node.position = -_preview_center
		var radius: float = maxf(bounds.size.length() * 0.5, 0.2)
		if _library_role in ["avatar", "npc"]:
			_preview_camera.position = Vector3(0.16, 0.08, 1.0).normalized() * maxf(bounds.size.y, bounds.size.x * 0.7) * 1.13
			_preview_camera.near = maxf(0.001, bounds.size.y * 0.01)
			_preview_camera.fov = 53
		else:
			_preview_camera.position = Vector3(1.3, 0.8, 1.7).normalized() * radius * 3.4
		_preview_camera.look_at(Vector3.ZERO)
	var scale_factor := scale_value if _library_role == "prop" else 1.0
	node.scale = _preview_base_scale * scale_factor
	node.position = -_preview_center * scale_factor

func _visual_bounds(node: Node3D, origin: Node3D) -> AABB:
	var result := AABB()
	var found := false
	if node is MeshInstance3D and node.is_visible_in_tree() and node.mesh != null:
		result = origin.global_transform.affine_inverse() * node.global_transform * node.mesh.get_aabb()
		found = true
	for child in node.get_children():
		if child is Node3D:
			var child_box := _visual_bounds(child, origin)
			if child_box.size.length() > 0.0001:
				result = result.merge(child_box) if found else child_box
				found = true
	return result

func show_saves(entries: Array, can_overwrite: bool = false, selected_path: String = "") -> void:
	_clear_page("saves")
	_pending_overwrite = ""
	_save_replace_button = null
	_replace_notice = null
	var subtitle := "%d 个本地存档" % entries.size()
	var shell := _shell("场景存档", subtitle, "back_pause")
	if entries.is_empty():
		shell.add_child(_label("还没有存档。进入沙盒后按 Esc，选择「另存为新档」。", 18, MUTED))
		return
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _box(PANEL, BORDER))
	shell.add_child(panel)
	_save_list = ItemList.new()
	_save_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_save_list.allow_reselect = true
	_save_list.same_column_width = true
	_save_list.add_theme_constant_override("v_separation", 10)
	_save_list.add_theme_constant_override("icon_margin", 12)
	_save_list.add_theme_stylebox_override("panel", _box(INK, BORDER, 6))
	_save_list.add_theme_stylebox_override("selected", _box(Color("365d68"), ACCENT, 4))
	_save_list.add_theme_stylebox_override("selected_focus", _box(Color("365d68"), ACCENT, 4))
	panel.add_child(_save_list)
	var initial_index := -1
	for entry: Dictionary in entries:
		var title := str(entry.get("name", "未命名"))
		var path := str(entry.get("path", ""))
		var timestamp := int(entry.get("modified", 0))
		var display_time := _format_save_time(timestamp)
		var index := _save_list.add_item(title + "       " + display_time)
		_save_list.set_item_metadata(index, {"name": title, "path": path})
		_save_list.set_item_tooltip(index, title + "\n" + display_time)
		if not selected_path.is_empty() and selected_path == path:
			initial_index = index
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	shell.add_child(actions)
	_save_load_button = _local_button("读取选中存档", _load_selected)
	_save_load_button.disabled = true
	actions.add_child(_save_load_button)
	if can_overwrite:
		_save_replace_button = _local_button("覆盖选中存档…", _ask_overwrite)
		_save_replace_button.disabled = true
		actions.add_child(_save_replace_button)
		_replace_notice = HBoxContainer.new()
		_replace_notice.add_theme_constant_override("separation", 12)
		_replace_notice.visible = false
		shell.add_child(_replace_notice)
		_replace_label = _label("", 17, ORANGE)
		_replace_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_replace_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_replace_notice.add_child(_replace_label)
		_replace_notice.add_child(_local_button("取消", _cancel_overwrite))
		_replace_notice.add_child(_local_button("确认覆盖", _confirm_overwrite))
	_save_list.item_selected.connect(_save_selected)
	_save_list.item_activated.connect(func(index: int):
		_save_list.select(index)
		_load_selected()
	)
	if initial_index >= 0:
		_save_list.select(initial_index)
		_save_selected(initial_index)
		_save_list.ensure_current_is_visible.call_deferred()

func _format_save_time(timestamp: int) -> String:
	if timestamp <= 0:
		return ""
	var offset := int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_datetime_string_from_unix_time(timestamp + offset * 60, true)

func _save_selected(_index: int) -> void:
	_cancel_overwrite()
	_save_load_button.disabled = false
	if is_instance_valid(_save_replace_button):
		_save_replace_button.disabled = false

func _selected_save() -> Dictionary:
	if not is_instance_valid(_save_list):
		return {}
	var indices := _save_list.get_selected_items()
	return {} if indices.is_empty() else _save_list.get_item_metadata(indices[0])

func _load_selected() -> void:
	var entry := _selected_save()
	if not entry.is_empty():
		action.emit("load", {"path":entry.path})

func _ask_overwrite() -> void:
	var entry := _selected_save()
	if entry.is_empty():
		return
	_toast_time = 0.0
	_toast_panel.hide()
	_pending_overwrite = entry.path
	_replace_label.text = "用当前场景替换「%s」？" % entry.name
	_replace_notice.show()

func _cancel_overwrite() -> void:
	_pending_overwrite = ""
	if is_instance_valid(_replace_notice):
		_replace_notice.hide()

func _confirm_overwrite() -> void:
	var target := _pending_overwrite
	_cancel_overwrite()
	if not target.is_empty() and target == _selected_save().get("path", ""):
		action.emit("save_overwrite", {"path":target})

func show_game() -> void:
	_clear_page("game")

func is_open() -> bool:
	return _mode != "game" or (is_instance_valid(_dialog) and _dialog.visible)

func show_import(kind: String) -> void:
	setup()
	_motion_slot = ""
	_motion_target = ""
	_import_row.visible = _mode != "theater"
	_dialog.current_dir = _model_directory
	_import_kind.select(maxi(IMPORT_ROLES.find(kind),0))
	_dialog.title = "导入模型 GLB"
	_dialog.popup_centered_ratio(0.78)

func _file_selected(path: String) -> void:
	if not _motion_slot.is_empty():
		_motion_directory = path.get_base_dir()
		action.emit("import_motion_file", {"id":_motion_target, "slot":_motion_slot, "path":path})
		_motion_slot = ""
		_motion_target = ""
	else:
		_model_directory = path.get_base_dir()
		action.emit("import_file", {"path":path, "kind":IMPORT_ROLES[_import_kind.selected]})

func _make_hud() -> Control:
	var hud := Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(hud)
	var badge := PanelContainer.new()
	badge.position = Vector2(24, 22)
	badge.add_theme_stylebox_override("panel", _box(Color(0.04, 0.10, 0.14, 0.78), Color(0.3, 0.5, 0.55, 0.5), 6))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(badge)
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	badge.add_child(top)
	top.add_child(_label("造物场   /   SANDBOX 01", 16, ACCENT))
	_status = _label("试验场已就绪", 13, MUTED)
	top.add_child(_status)
	var center := Control.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(center)
	for rect: Rect2 in RETICLE_RECTS:
		var line := ColorRect.new()
		_reticle_lines.append(line)
		line.position = rect.position
		line.size = rect.size
		line.color = Color(0.86, 1.0, 0.95, 0.86)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		center.add_child(line)
	_context = _label("", 15)
	_context.position = Vector2(-280, 30)
	_context.custom_minimum_size = Vector2(560, 30)
	_context.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_context.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_context.add_theme_constant_override("shadow_offset_x", 1)
	_context.add_theme_constant_override("shadow_offset_y", 2)
	center.add_child(_context)
	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -82
	bottom.offset_bottom = -20
	bottom.offset_left = 24
	bottom.offset_right = -24
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_stylebox_override("panel", _box(Color(0.04, 0.10, 0.14, 0.84), Color(0.3, 0.5, 0.55, 0.45), 6))
	hud.add_child(bottom)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	bottom.add_child(row)
	_tool_label = _label("01 / 抓取工具", 17, ACCENT)
	row.add_child(_tool_label)
	_tool_keys = _label("左键 抓取 / 放置   ·   滚轮 调距   ·   R＋鼠标 旋转   ·   F 冻结\nQ 建造   ·   C 复制   ·   Delete 删除   ·   Ctrl/Cmd＋Z 撤销   ·   Esc 菜单", 13, MUTED)
	_tool_keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_tool_keys)
	_social_line = _label("", 19, PAPER)
	_social_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_social_line.hide()
	row.add_child(_social_line)
	_readout = _label("", 21, PAPER)
	_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_readout)
	_readout.hide()
	return hud

func set_reticle_spread(slope: float, fov_degrees: float) -> void:
	var pixels := roundf(slope * _hud.size.y * 0.5 / tan(deg_to_rad(fov_degrees * 0.5)))
	for i in _reticle_lines.size():
		_reticle_lines[i].position = RETICLE_RECTS[i].position + RETICLE_AXES[i] * pixels

func set_hud(tool: String, hint: String, status: String = "", readout: String = "", third_person := false) -> void:
	setup()
	_tool_label.text = tool
	_readout.visible = not readout.is_empty()
	_readout.text = readout
	_context.text = hint
	var social := "SOCIAL" in tool
	_social_line.visible = social
	_tool_keys.visible = not social
	_context.visible = not social and tool != "环视"
	for line in _reticle_lines: line.visible = tool != "环视"
	if social:
		# Keep the actor's face, the net and the ball free of text.
		_social_line.text = hint.get_slice("\n", 0)
		_readout.text = hint.get_slice("\n", 1) if "\n" in hint else ""
		_readout.visible = not _readout.text.is_empty()
	elif tool == "球场入口":
		_tool_keys.text = "单击左键或按 E 上场     ·     退出比赛后回到这里     ·     M 海港地图     ·     F6 小剧场"
	elif tool == "环视":
		_tool_keys.text = hint
	elif "枪械" in tool or "GUN" in tool:
		_tool_keys.text = "左键 点射 / 按住连发   ·   R 装填   ·   1 收起   ·   Q 工作台   ·   Esc 菜单"
	elif "汽车" in tool or "CAR" in tool:
		_tool_keys.text = "W / S 油门 / 倒车   ·   A / D 转向   ·   空格 刹车   ·   V 切换视角   ·   E 上下车   ·   Esc 菜单"
	elif "飞行" in tool or "载具" in tool:
		_tool_keys.text = "空格 起飞   ·   鼠标 转向 / 俯仰   ·   W / S 油门   ·   A / D 滚转   ·   E 离开   ·   Esc 菜单"
	elif "武器" in tool:
		_tool_keys.text = "左键 挥击   ·   连续点击 衔接动作   ·   Q 工作台 / 切换装备   ·   Esc 菜单"
	elif "放置" in hint:
		_tool_keys.text = "左键 放置   ·   滚轮 旋转   ·   Esc 结束放置   ·   网格 / 角度吸附在 Q 面板设置\nQ 建造   ·   C 复制   ·   Delete 删除   ·   Ctrl/Cmd＋Z 撤销"
	elif "铰链" in tool:
		current_tool = "hinge"
		_tool_keys.text = "左键 依次选择两个道具的连接点   ·   X / Y / T 选择世界 X / Y / Z 转轴\n1 抓取   ·   2 焊接   ·   3 铰链   ·   Q 建造   ·   Ctrl/Cmd＋Z 撤销   ·   Esc 菜单"
	elif "焊接" in tool:
		current_tool = "weld"
		_tool_keys.text = "左键 依次选择两个道具的连接点   ·   已连接道具可一起搬运\n1 抓取   ·   2 焊接   ·   3 铰链   ·   Q 建造   ·   Ctrl/Cmd＋Z 撤销   ·   Esc 菜单"
	else:
		current_tool = "grab"
		_tool_keys.text = "按住左键 抓取   ·   滚轮 调距   ·   R＋鼠标 旋转   ·   F 冻结 / 解冻%s\n1/2/3 工具   ·   Q 工作台   ·   V 视角   ·   Ctrl 蹲行   ·   F6 小剧场   ·   Esc 菜单" % ("   ·   右键 挥拳   ·   按住 Alt 环视" if third_person else "")
	if not status.is_empty():
		_status.text = status

func toast(message: String, error: bool = false) -> void:
	setup()
	_toast_label.text = message
	_toast_label.add_theme_color_override("font_color", ORANGE if error else PAPER)
	_toast_panel.add_theme_stylebox_override("panel", _box(PANEL, ORANGE if error else ACCENT, 8))
	_toast_time = 7.0 if error else 4.0
	_toast_panel.show()


func _input(event: InputEvent) -> void:
	# Handle Esc before focused LineEdit / SpinBox controls consume it.
	# FileDialog keeps its own Esc handling so cancellation preserves the page.
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode != KEY_ESCAPE:
		return
	if not visible or _mode in ["game", "main"] or (is_instance_valid(_dialog) and _dialog.visible):
		return
	get_viewport().set_input_as_handled()
	if _mode == "rig_mapping":
		action.emit("open_avatar", {"id":_selected_id})
		return
	action.emit("back_pause" if _mode in ["saves","sports"] else "resume", {})

func _process(delta: float) -> void:
	if _toast_time > 0:
		_toast_time -= delta
		if _toast_time <= 0 and is_instance_valid(_toast_panel):
			_toast_panel.hide()
	if _mode == "library" and is_instance_valid(_preview_pivot):
		_preview_angle += delta * 0.3
		_preview_pivot.rotation.y = _preview_angle
