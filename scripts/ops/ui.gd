extends CanvasLayer
## Full-window overlay for ARC OPS. No input handlers on the game camera
## or gameplay scene. The host forwards events via handle().
const Lounge := preload("res://scripts/ops/ui_lobby.gd")
const Hud := preload("res://scripts/ops/ui_hud.gd")
const Store := preload("res://scripts/ops/ui_store.gd")
const Options := preload("res://scripts/ops/ui_options.gd")
const DIRECTORY := "res://samples/models/"
var g
var root: Control
var screen: Control
var wash: ColorRect
var background: ColorRect
var notice: Label
var dialog: FileDialog
var page := ""
var mode := 0
var arena := 0
var hero := 0
var level := 1
var custom := {"rounds":5,"cash":1800,"time":100,"buy":30,"defend":false}
var shop_item := 9
var draft := {}
var file_role := "hero"
var in_match := false
var _message := ""
var _remaining := 0.
var _fade: Tween

func setup(game) -> void:
	g = game
	layer = 70
	wash = ColorRect.new()
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wash)
	root = Control.new()
	root.name = "ArcOpsUI"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.size = Vector2(1440,900)
	root.theme = g.host.ui._root.theme
	add_child(root)
	background = ColorRect.new()
	background.size = root.size
	background.material = ShaderMaterial.new()
	background.material.shader = preload("res://assets/ops/ui/observatory.gdshader")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(background)
	notice = Label.new()
	notice.size = Vector2(790,44)
	notice.position = Vector2(325,696)
	notice.z_index = 9
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.clip_text = true
	notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	notice.add_theme_font_size_override("font_size",18)
	notice.add_theme_color_override("font_color",Color("ffdf99"))
	var toast := StyleBoxFlat.new()
	toast.bg_color = Color("081521ee")
	toast.border_color = Color("ffbd81")
	toast.border_width_left = 3
	notice.add_theme_stylebox_override("normal",toast)
	notice.hide()
	root.add_child(notice)
	dialog = FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.glb ; GLB 角色模型"])
	dialog.min_size = Vector2i(640,440)
	var folder := ProjectSettings.globalize_path(DIRECTORY)
	dialog.current_dir = folder if DirAccess.dir_exists_absolute(folder) else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	dialog.file_selected.connect(_apply_file)
	root.add_child(dialog)
	_resize()
	get_viewport().size_changed.connect(_resize)
	hero = game.hero_id
	arena = game.map_id
	level = game.difficulty
	mode = maxi(0,Lounge.MODES.find(game.mode))
	show_panel("lobby")

func _resize() -> void:
	var size := get_viewport().get_visible_rect().size
	var factor := minf(size.x/root.size.x,size.y/root.size.y)
	root.scale = Vector2.ONE * factor
	root.position = (size-root.size*factor)*.5

func _process(dt: float) -> void:
	_remaining = maxf(_remaining-dt,0.)
	var caption: String = _message if _remaining>0. else g.notice
	notice.visible = caption!="" and page!="over" and not (page=="" and (g.tactical or g.board))
	if notice.visible:
		if notice.text!=caption:
			var font := notice.get_theme_font("font")
			var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
			notice.size.x = clampf(width+66.,270.,1030.)
			notice.position.x = 720.-notice.size.x*.5
			notice.text = caption
		notice.position.y = 846 if page=="shop" else (680 if page=="" else 826)

func show_panel(next: String) -> void:
	in_match = next!="lobby"
	show_page(next)

func show_page(next: String) -> void:
	if is_instance_valid(screen):
		root.remove_child(screen)
		screen.queue_free()
	if _fade and _fade.is_valid(): _fade.kill()
	page = next
	_remaining = 0.
	wash.color = Color(0,0,0,0) if page=="" else (Color("06101dce") if in_match else Color("06101d"))
	background.visible = not in_match
	background.material.set_shader_parameter("focus",1. if page in ["lobby","heroes"] else .0)
	match page:
		"lobby","heroes","history": screen = Lounge.new()
		"armory","shop": screen = Store.new()
		"mapfit","gunfit": screen = preload("res://scripts/ops/ui_fitting.gd").new()
		"settings","pause","exit": screen = Options.new()
		_: screen = Hud.new()
	screen.name = "Arc" + (page.capitalize() if page!="" else "Hud")
	root.add_child(screen)
	screen.setup(self)
	if page!="":
		screen.modulate.a = .16
		screen.position.x = 12.
		_fade = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_fade.tween_property(screen,"modulate:a",1.0,.16)
		_fade.tween_property(screen,"position:x",0.,.2)

func handle(event: InputEvent) -> bool:
	if dialog.visible: return false
	if not is_instance_valid(screen): return false
	if screen.has_method("consume") and screen.consume(event): return true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		if page=="settings" and in_match:
			show_page("pause")
			return true
		if not in_match:
			if page in ["mapfit","gunfit"]: screen.cancel()
			elif page=="lobby": g.leave()
			else: show_page("lobby")
			return true
	return false

func start() -> void:
	_remaining = 0
	g.start(Lounge.MODES[mode],arena,hero,level,custom.duplicate() if mode==4 else {})

func note(text: String) -> void:
	_message = text
	_remaining = 3.2

func choose_skin() -> void:
	file_role = "hero"
	dialog.filters = PackedStringArray(["*.glb ; GLB 角色模型"])
	dialog.title = "替换 %s 的外观  /  保留技能与命中判定" % Lounge.Heroes.info(hero).name
	dialog.popup_centered_clamped(Vector2i(920,570))

func choose_file(role:String) -> void:
	file_role = role
	dialog.title = "导入战术地图" if role=="map" else "为 "+g.guns[shop_item].name+" 选择外观"
	dialog.filters = PackedStringArray(["*.glb ; 自包含 GLB"])
	dialog.popup_centered_clamped(Vector2i(920,570))

func edit_map() -> void:
	if arena<3:
		choose_file("map")
		return
	draft = g.custom_maps[arena-3].duplicate(true)
	draft.store = g.host.assets
	show_page("mapfit")

func edit_gun() -> void:
	if not g.gun_skins.has(shop_item):
		choose_file("gun")
		return
	open_local_gun(g.gun_skins[shop_item].asset)

func open_local_gun(asset:String) -> void:
	if not g.host.assets.has_asset(asset):
		note("找不到枪模，请重新导入   /   " + asset)
		return
	var data := {"asset":asset,"store":g.host.assets,"name":g.host.assets.get_entry(asset).get("name","未命名")}
	_fit_asset(data,"gun")

func _fit_asset(data:Dictionary,role:String) -> void:
	if role=="map":
		for entry in g.custom_maps:
			if entry.asset==data.asset:
				data.markers = entry.markers.duplicate(true)
				break
	else:
		var presets:Dictionary = g.gun_presets.get(data.asset,{})
		if presets.has(shop_item): data.config = presets[shop_item].duplicate(true)
	draft = data
	show_page(role+"fit")

func _apply_file(path:String) -> void:
	if file_role=="hero":
		_apply_skin(path)
		return
	var data:Dictionary = g.draft_file(path,file_role)
	if data.is_empty(): return
	_fit_asset(data,file_role)

func _apply_skin(path: String) -> void:
	var message: String = g.import_hero(hero,path)
	if message:
		note(message)
		return
	show_page(page)
	note("已使用 " + path.get_file() + " · 第一人称手套和技能保持原样")

func reset_skin() -> void:
	g.clear_hero(hero)
	show_page(page)
	note("已恢复原始外观")
