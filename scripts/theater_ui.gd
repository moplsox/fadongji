extends MarginContainer
## The director's desk lives under SandboxUI. Drafts stay with the theater
## when the player closes the desk, imports a model, or previews a performance.

const ACTIONS := {
	"talk":"说话", "wave":"招手", "idle":"站立", "walk":"走近", "run":"跑近",
	"jump":"跳跃", "crouch":"蹲下", "volley":"垫球", "punch":"挥拳", "hit":"受击"
}
const SHOTS := {"wide":"全景", "medium":"半身", "close":"特写", "side":"侧拍", "dolly":"推进", "orbit":"环绕"}
const CAST_COLORS := [Color("8ce5c6"), Color("ffbc85"), Color("aad1ff"), Color("efacca"), Color("ead792"), Color("beb4fe")]
var ui: CanvasLayer
var theater: Node
var draft: Dictionary
var cue_index := 0
var _state: Dictionary
var _models := {}
var _library: VBoxContainer
var _location: OptionButton
var _timeline: VBoxContainer
var _inspector: VBoxContainer
var _title: LineEdit
var _status: Label
var _summary: Label
var _save_button: Button
var _copy_button: Button
var _revert_button: Button
var _cue_actions := {}
var _actor: OptionButton
var _target: OptionButton
var _cards := []
var _books := {}

func setup(host: CanvasLayer, stage: Node) -> void:
	ui = host
	theater = stage
	name = "TheaterEditor"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]:
		add_theme_constant_override("margin_" + edge, 30 if edge in ["left","right"] else 24)
	_state = theater.get_meta("editor_drafts", {"selected":"", "items":{}})
	theater.set_meta("editor_drafts", _state)
	for item in theater.get_scripts():
		if not _state.items.has(item.id):
			_state.items[item.id] = {"draft":item.duplicate(true), "original":item, "dirty":false, "index":0}
	for model in theater.available_models():
		_models[model.id] = model.name
	var layout := _column(self, 15)
	_header(layout)
	var body := _row(layout, 16)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	var books := _panel(body)
	books.get_parent().custom_minimum_size.x = 286
	books.add_child(ui._label("剧本库", 21))
	_library = _scroller(books)
	books.add_child(_button("＋  新建剧本", _new_script))
	books.add_child(HSeparator.new())
	books.add_child(ui._label("取景",18,ui.ACCENT))
	_location = OptionButton.new()
	_location.name = "Location"
	_location.custom_minimum_size.y = 41
	for site in [["stage","内置舞台"],["map","当前地图"],["park","公园露天剧场"]]:
		_location.add_item(site[1])
		_location.set_item_metadata(_location.item_count-1,site[0])
	_location.set_item_disabled(1, not stage.game.playing)
	_location.set_item_disabled(2, not stage.Location.has_park(stage.game))
	_location.item_selected.connect(func(i):
		draft.location = _location.get_item_metadata(i)
		_changed()
	)
	books.add_child(_location)
	var hint: Label = ui._label("面向空地，在身前安排演员。" if stage.game.playing else "进入沙盒可选实景拍摄。",15,ui.MUTED)
	books.add_child(hint)
	books.add_child(_button("录像目录", _open_movies))
	var middle := _panel(body, 1.15)
	var heading := _row(middle)
	heading.add_child(ui._label("分镜", 21))
	_summary = ui._label("", 15, ui.MUTED)
	_summary.size_flags_horizontal = SIZE_EXPAND_FILL
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.add_child(_summary)
	_timeline = _scroller(middle)
	var tools := _row(middle, 6)
	for item in [["insert","＋  加一段"], ["duplicate","复制"], ["up","上移"], ["down","下移"], ["delete","删除"]]:
		var button := _button(item[1], _edit_cues.bind(item[0]))
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		tools.add_child(button)
		_cue_actions[item[0]] = button
	_inspector = _panel(body, 1.0)
	var hints := ui._label("演出时    空格 暂停或继续      ← / → 切段      1–6 演员机位      0 全景      C 跟随分镜      H 切换字幕与界面      F9 录像      Esc 回到剧本", 15, ui.MUTED) as Label
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(hints)
	if _state.items.is_empty(): _new_script()
	else: _open(_state.selected if _state.items.has(_state.selected) else _state.items.keys()[0])

func _header(parent: Container) -> void:
	var header := _row(parent, 12)
	header.add_child(ui._label("小剧场", 32))
	_title = LineEdit.new()
	_title.placeholder_text = "剧本名称"
	_title.max_length = 48
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.text_changed.connect(_rename)
	header.add_child(_title)
	_status = ui._label("", 15, ui.MUTED)
	header.add_child(_status)
	_revert_button = _button("撤销修改", _revert)
	header.add_child(_revert_button)
	_copy_button = _button("另存副本", _save.bind(true))
	header.add_child(_copy_button)
	_save_button = _button("保存剧本", _save.bind(false))
	header.add_child(_save_button)
	var record := _button("录制演出", _play.bind(true))
	record.add_theme_color_override("font_color", ui.ORANGE)
	record.tooltip_text = "从第一段开始录像，生成带字幕的静音视频。"
	header.add_child(record)
	var play := _button("开始演出", _play)
	play.name = "Play"
	play.add_theme_font_size_override("font_size", 18)
	play.add_theme_stylebox_override("normal", ui._box(ui.ACCENT, ui.ACCENT))
	play.add_theme_color_override("font_color", ui.INK)
	header.add_child(play)
	header.add_child(_button("返回  /  Esc", func(): ui.action.emit("resume", {})))

func _row(parent: Control, gap := 10) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	parent.add_child(row)
	return row

func _column(parent: Control, gap := 8) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(column)
	return column

func _panel(parent: Control, ratio := 0.0) -> VBoxContainer:
	var panel := PanelContainer.new()
	if ratio > 0:
		panel.size_flags_horizontal = SIZE_EXPAND_FILL
		panel.size_flags_stretch_ratio = ratio
	panel.add_theme_stylebox_override("panel", ui._box(ui.PANEL, ui.BORDER, 12))
	parent.add_child(panel)
	return _column(panel, 12)

func _scroller(parent: Container) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	return _column(scroll)

func _button(title: String, callback: Callable) -> Button:
	var button := ui._local_button(title, callback) as Button
	button.add_theme_font_size_override("font_size", 16)
	return button

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

# Cards use real buttons for keyboard navigation. Both lines can ellipsize
# independently, so long GLB names and dialogue never widen the desk.
func _card(parent: Control, callback: Callable) -> Dictionary:
	var button := Button.new()
	button.custom_minimum_size.y = 77
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(callback)
	parent.add_child(button)
	var box := _column(button, 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 15
	box.offset_right = -13
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var main := ui._label("", 17) as Label
	var info := ui._label("", 14, ui.MUTED) as Label
	for label in [main, info]:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
		box.add_child(label)
	return {"button":button, "main":main, "info":info}

func _highlight(card: Dictionary, selected: bool) -> void:
	var fill := Color("244c51") if selected else Color("122531")
	var style := ui._box(fill, ui.ACCENT if selected else ui.BORDER, 7) as StyleBoxFlat
	if selected: style.border_width_left = 4
	card.button.add_theme_stylebox_override("normal", style)

func _reveal(list: VBoxContainer, button: Button) -> void:
	if is_instance_valid(button) and list.is_ancestor_of(button):
		list.get_parent().ensure_control_visible(button)

func _open(key: String) -> void:
	_state.selected = key
	draft = _state.items[key].draft
	cue_index = _state.items[key].index
	_title.text = draft.title
	for i in _location.item_count:
		if _location.get_item_metadata(i) == draft.get("location","stage"): _location.select(i)
	_clear(_library)
	_books.clear()
	for presets in [true, false]:
		var heading := true
		for id: String in _state.items:
			if id.begins_with("preset:") != presets: continue
			if heading:
				_library.add_child(ui._label("随附短剧" if presets else "我的剧本", 14, ui.MUTED))
				heading = false
			var book := _card(_library, _open.bind(id))
			_books[id] = book
			_highlight(book, id == key)
			_refresh_book(id)
	_reveal.call_deferred(_library, _books[key].button)
	_build_timeline()
	_update_header()

func _time(seconds: float) -> String:
	var ticks := roundi(seconds * 10)
	return "%02d:%04.1f" % [floori(ticks / 600.0), (ticks % 600) / 10.0]

func _refresh_book(key: String) -> void:
	var book: Dictionary = _books[key]
	var item: Dictionary = _state.items[key]
	var total := 0.0
	for cue in item.draft.cues: total += cue.duration
	book.main.text = ("•  " if item.dirty else "") + str(item.draft.title)
	book.info.text = "%d 人    %d 段    %s" % [item.draft.cast.size(), item.draft.cues.size(), _time(total)]
	book.button.tooltip_text = item.draft.title

func _update_header() -> void:
	var dirty: bool = _state.items[_state.selected].dirty
	var preset := str(draft.id).begins_with("preset:")
	_save_button.text = "保存为副本" if preset else "保存剧本"
	_status.text = "未保存" if dirty else ("随附短剧" if preset else "已保存")
	_status.add_theme_color_override("font_color", ui.ORANGE if dirty else ui.MUTED)
	_copy_button.visible = not preset and not str(draft.id).is_empty()
	_revert_button.visible = dirty
	_revert_button.text = "放弃草稿" if str(draft.id).is_empty() else "撤销修改"

func _rename(value: String) -> void:
	draft.title = value
	_changed()

func _changed() -> void:
	_state.items[_state.selected].dirty = true
	_refresh_book(_state.selected)
	_update_header()

func _revert() -> void:
	var key: String = _state.selected
	var item: Dictionary = _state.items[key]
	if item.has("original"):
		item.draft = item.original.duplicate(true)
		item.index = 0
		item.dirty = false
		_open(key)
	else:
		_state.items.erase(key)
		if _state.items.is_empty(): _new_script()
		else: _open(_state.items.keys()[0])

func _empty_cue(actor: int) -> Dictionary:
	return {"actor":actor, "line":"", "action":"talk", "duration":3.0, "camera":"medium", "target":actor}

func _new_script() -> void:
	var key := "draft:" + str(Time.get_ticks_usec())
	var actors := [{"name":"Gura","model":"sample:gura"}, {"name":"Pomni","model":"sample:pomni"}]
	var item := {"id":"", "title":"新剧本", "cast":actors, "cues":[_empty_cue(0)]}
	_state.items[key] = {"draft":item, "dirty":true, "index":0}
	_open(key)
	_title.grab_focus()
	_title.select_all()

func _save(as_copy: bool) -> void:
	var data := draft.duplicate(true)
	if as_copy:
		data.id = ""
		data.title = str(data.title).left(43) + " · 副本"
	if not theater.save_script(data):
		ui.toast(theater.last_error, true)
		return
	var item: Dictionary = _state.items[_state.selected]
	if not item.has("original"):
		_state.items.erase(_state.selected)
	elif str(draft.id).begins_with("preset:"):
		item.draft = item.original.duplicate(true)
		item.index = 0
		item.dirty = false
	_state.items[data.id] = {"draft":data, "original":data.duplicate(true), "dirty":false, "index":cue_index}
	_open(data.id)
	ui.toast("已保存《%s》" % data.title)

func _play(record_now := false) -> void:
	ui.action.emit("theater_play", {"script":draft.duplicate(true), "record":record_now})

func _open_movies() -> void:
	var path := ProjectSettings.globalize_path("user://movies/")
	if DirAccess.make_dir_recursive_absolute(path) != OK or OS.shell_open(path) != OK:
		ui.toast("无法打开录像目录。文件位置为 " + path, true)

func _build_timeline() -> void:
	_clear(_timeline)
	_cards.clear()
	for index in draft.cues.size():
		_cards.append(_card(_timeline, _choose_cue.bind(index)))
	_refresh_timing()
	_choose_cue(cue_index)

func _refresh_timing() -> void:
	var elapsed := 0.0
	for index in draft.cues.size():
		var cue: Dictionary = draft.cues[index]
		var card: Dictionary = _cards[index]
		var actor: String = draft.cast[int(cue.actor)].name
		card.main.text = actor + "    " + str(cue.line).replace("\n", "  ")
		card.main.add_theme_color_override("font_color", CAST_COLORS[int(cue.actor)])
		card.info.text = "%s     %.1f 秒     %s   ·   %s" % [_time(elapsed), cue.duration, ACTIONS[cue.action], SHOTS[cue.camera]]
		card.button.tooltip_text = actor + "\n" + str(cue.line)
		elapsed += cue.duration
	_summary.text = "共 %d 段    %s" % [draft.cues.size(), _time(elapsed)]

func _choose_cue(index: int) -> void:
	cue_index = index
	_state.items[_state.selected].index = index
	for j in _cards.size(): _highlight(_cards[j], j == index)
	_reveal.call_deferred(_timeline, _cards[index].button)
	_cue_actions.up.disabled = index == 0
	_cue_actions.down.disabled = index == _cards.size() - 1
	_cue_actions.delete.disabled = _cards.size() <= 1
	_cue_actions.insert.disabled = _cards.size() >= 128
	_cue_actions.duplicate.disabled = _cards.size() >= 128
	_build_inspector()

func _edit_cues(command: String) -> void:
	var cues: Array = draft.cues
	match command:
		"insert", "duplicate":
			var source: Dictionary = cues[cue_index]
			var added := source.duplicate(true) if command == "duplicate" else _empty_cue((int(source.actor)+1) % draft.cast.size())
			cue_index += 1
			cues.insert(cue_index, added)
		"up", "down":
			var moved = cues.pop_at(cue_index)
			cue_index += 1 if command == "down" else -1
			cues.insert(cue_index, moved)
		"delete":
			cues.remove_at(cue_index)
			cue_index = mini(cue_index, cues.size() - 1)
	_changed()
	_build_timeline()

func _picker(parent: Control, data: Dictionary, field: String, options: Dictionary) -> OptionButton:
	var picker := OptionButton.new()
	picker.fit_to_longest_item = false
	picker.size_flags_horizontal = SIZE_EXPAND_FILL
	picker.clip_text = true
	picker.custom_minimum_size.y = 41
	for key in options:
		picker.add_item(options[key])
		picker.set_item_metadata(picker.item_count-1, key)
		if data[field] == key: picker.select(picker.item_count-1)
	picker.item_selected.connect(func(index):
		var old = data[field]
		data[field] = picker.get_item_metadata(index)
		if field == "actor" and data.target == old:
			data.target = data.actor
			_target.select(index)
		if field == "camera": _target.disabled = data.camera == "wide"
		_changed()
		_refresh_timing()
	)
	parent.add_child(picker)
	return picker

func _build_inspector() -> void:
	_clear(_inspector)
	var cue: Dictionary = draft.cues[cue_index]
	var title := _row(_inspector)
	var heading := ui._label("第 %d 段" % (cue_index + 1), 21) as Label
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_child(heading)
	title.add_child(ui._label("时长", 15, ui.MUTED))
	var duration := SpinBox.new()
	duration.min_value = 0.5
	duration.max_value = 60.0
	duration.step = 0.1
	duration.value = cue.duration
	duration.suffix = "秒"
	duration.custom_minimum_size.x = 135
	duration.value_changed.connect(func(seconds):
		cue.duration = seconds
		_changed()
		_refresh_timing()
	)
	title.add_child(duration)
	var roles := {}
	for index in draft.cast.size(): roles[index] = draft.cast[index].name
	var performance := _row(_inspector)
	performance.add_child(ui._label("演员", 16, ui.MUTED))
	_actor = _picker(performance, cue, "actor", roles)
	performance.add_child(ui._label("动作", 16, ui.MUTED))
	_picker(performance, cue, "action", ACTIONS)
	var caption := _row(_inspector)
	var label := ui._label("台词", 16, ui.MUTED) as Label
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	caption.add_child(label)
	var count := ui._label("%d / 240" % str(cue.line).length(), 14, ui.MUTED) as Label
	caption.add_child(count)
	var dialogue := TextEdit.new()
	dialogue.name = "Dialogue"
	dialogue.placeholder_text = "输入台词，留空可只演动作"
	dialogue.text = cue.line
	dialogue.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	dialogue.custom_minimum_size.y = 128
	dialogue.add_theme_stylebox_override("normal", ui._box(ui.INK, ui.BORDER))
	dialogue.add_theme_stylebox_override("focus", ui._box(Color.TRANSPARENT, ui.ACCENT))
	dialogue.text_changed.connect(func():
		cue.line = dialogue.text
		count.text = "%d / 240" % dialogue.text.length()
		count.add_theme_color_override("font_color", ui.ORANGE if dialogue.text.length() > 240 else ui.MUTED)
		_changed()
		_refresh_timing()
	)
	_inspector.add_child(dialogue)
	var cameras := _row(_inspector)
	cameras.add_child(ui._label("镜头", 16, ui.MUTED))
	_picker(cameras, cue, "camera", SHOTS)
	cameras.add_child(ui._label("对准", 16, ui.MUTED))
	_target = _picker(cameras, cue, "target", roles)
	_target.disabled = cue.camera == "wide"
	_inspector.add_child(HSeparator.new())
	var casting := _row(_inspector)
	var cast_title := ui._label("演员表", 20) as Label
	cast_title.size_flags_horizontal = SIZE_EXPAND_FILL
	casting.add_child(cast_title)
	casting.add_child(_button("导入模型", ui.show_import.bind("npc")))
	var add := _button("＋  演员", _add_actor)
	add.disabled = draft.cast.size() >= 6
	casting.add_child(add)
	var list := _scroller(_inspector)
	for index in draft.cast.size():
		_cast_row(list, index)

func _cast_row(parent: Container, index: int) -> void:
	var actor: Dictionary = draft.cast[index]
	var row := _row(parent, 6)
	var name_field := LineEdit.new()
	name_field.size_flags_horizontal = SIZE_EXPAND_FILL
	name_field.max_length = 24
	name_field.text = actor.name
	name_field.placeholder_text = "角色名称"
	name_field.add_theme_color_override("font_color", CAST_COLORS[index])
	name_field.text_changed.connect(func(value):
		actor.name = value
		_actor.set_item_text(index, value)
		_target.set_item_text(index, value)
		_changed()
		_refresh_timing()
	)
	row.add_child(name_field)
	var models := _models.duplicate()
	if not models.has(actor.model): models[actor.model] = "缺少模型，请重选"
	_picker(row, actor, "model", models)
	var remove := _button("移除", _remove_actor.bind(index))
	remove.disabled = draft.cast.size() <= 1
	remove.tooltip_text = "移除后，涉及此演员的台词与镜头会转给下一位演员。"
	row.add_child(remove)

func _add_actor() -> void:
	var n: int = draft.cast.size()
	draft.cast.append({"name":"演员 %d" % (n+1), "model":"sample:gura" if n%2 == 0 else "sample:pomni"})
	_changed()
	_build_inspector()
	var scroll := _inspector.get_child(-1) as ScrollContainer
	scroll.set_deferred("scroll_vertical", 10000)

func _remove_actor(index: int) -> void:
	draft.cast.remove_at(index)
	for cue in draft.cues:
		for key in ["actor", "target"]:
			if cue[key] > index: cue[key] -= 1
			elif cue[key] == index: cue[key] = index % draft.cast.size()
	_changed()
	_build_timeline()
