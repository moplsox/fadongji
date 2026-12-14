extends RefCounted
## The three plays and user-authored scripts use exactly the same cue format.

const DIRECTORY := "user://theater"
const ACTIONS := ["idle", "talk", "wave", "walk", "run", "jump", "crouch", "volley", "punch", "hit"]
const SHOTS := ["wide", "medium", "close", "side", "dolly", "orbit"]
var last_error := ""

static func _cue(actor: int, line: String, action: String, duration: float, camera: String, target: int = -1) -> Dictionary:
	return {"actor":actor, "line":line, "action":action, "duration":duration, "camera":camera, "target":actor if target < 0 else target}

static func presets() -> Array:
	return [
		{"id":"preset:delivery", "title":"您的外卖正在自由落体", "cast":[
			{"name":"顾客", "model":"sample:gura"}, {"name":"配送员", "model":"sample:pomni"}],
			"cues":[
				_cue(1, "您好！您的外卖已经到楼下了。", "wave", 2.8, "wide"),
				_cue(0, "我住一楼。你人呢？", "talk", 2.4, "medium"),
				_cue(1, "您打开窗，往上看。", "jump", 2.3, "side"),
				_cue(0, "你怎么挂在路灯上？", "hit", 2.4, "close"),
				_cue(1, "您备注写了“少油”。我就把车里的油抽了。", "talk", 4.0, "dolly"),
				_cue(0, "……那我的汤呢？", "crouch", 2.0, "wide"),
				_cue(1, "刚送到了。", "wave", 1.6, "medium"),
				_cue(1, "您现在穿的就是。", "talk", 2.8, "close", 0),
			]},
		{"id":"preset:referee", "title":"排球赛，球请假了", "cast":[
			{"name":"主攻手", "model":"sample:pomni"}, {"name":"裁判", "model":"sample:gura"},
			{"name":"替补", "model":"sample:pomni"}],
			"cues":[
				_cue(1, "决赛开始！双方准备。", "wave", 2.5, "wide"),
				_cue(0, "发球！", "volley", 1.4, "side"),
				_cue(2, "接！", "jump", 1.4, "medium"),
				_cue(1, "等一下。球呢？", "talk", 2.4, "dolly"),
				_cue(0, "它请了工伤假，说每天都挨打。", "talk", 3.4, "medium"),
				_cue(1, "那就换替补。", "wave", 1.9, "wide"),
				_cue(2, "教练，我替谁？", "walk", 2.3, "orbit"),
				_cue(1, "你先蹲下。", "talk", 1.8, "medium", 2),
				_cue(2, "……我也请假！", "crouch", 2.5, "wide"),
			]},
		{"id":"preset:rollback", "title":"老板，这次真是最后一次读档", "cast":[
			{"name":"实习生", "model":"sample:gura"}, {"name":"老板", "model":"sample:pomni"}],
			"cues":[
				_cue(0, "老板，我做出了时间机器！", "run", 2.5, "wide"),
				_cue(1, "好。明天开始，给你涨工资。", "talk", 2.9, "medium"),
				_cue(0, "太好了！我先试一下回到十秒之前。", "jump", 3.2, "orbit"),
				_cue(0, "老板，我做出了时间机器！", "run", 2.5, "wide"),
				_cue(1, "好。明天开始，给你涨工资。", "talk", 2.9, "medium"),
				_cue(0, "等等。我已经听过这句话了。", "hit", 2.6, "close"),
				_cue(1, "你终于发现了。", "talk", 2.0, "dolly"),
				_cue(1, "你发明它那天，离现在已经三年了。", "wave", 3.5, "wide"),
			]},
	]

static func _index_ok(value: Variant, size: int) -> bool:
	return (value is float or value is int) and value >= 0 and value < size and int(value) == value

static func validate(play: Dictionary) -> String:
	if play.get("location","stage") not in ["stage","map","park"]:
		return "请选择有效的拍摄场景。"
	var title = play.get("title")
	if not title is String or title.strip_edges().is_empty() or title.length() > 48:
		return "剧名需要 1 到 48 个字符。"
	var cast = play.get("cast")
	if not cast is Array or cast.is_empty() or cast.size() > 6:
		return "每部剧请安排 1 到 6 个角色。"
	for role in cast:
		if not role is Dictionary or not role.get("name") is String or role.name.strip_edges().is_empty() or role.name.length() > 24:
			return "每个角色需要 1 到 24 个字符的名字。"
		if not role.get("model") is String or role.model.is_empty() or role.model.length() > 96:
			return "请为「%s」分配模型。" % role.name
	var cues = play.get("cues")
	if not cues is Array or cues.is_empty() or cues.size() > 128:
		return "每部剧需要 1 到 128 段演出。"
	for index in cues.size():
		var cue = cues[index]
		if not cue is Dictionary or not _index_ok(cue.get("actor"), cast.size()) or not _index_ok(cue.get("target"), cast.size()):
			return "第 %d 段缺少演员或镜头目标。" % (index + 1)
		if cue.get("action") not in ACTIONS or cue.get("camera") not in SHOTS:
			return "第 %d 段的动作或镜头无效。" % (index + 1)
		var seconds = cue.get("duration")
		if not (seconds is float or seconds is int) or not is_finite(seconds) or seconds < 0.5 or seconds > 60:
			return "第 %d 段时长应在 0.5 到 60 秒之间。" % (index + 1)
		if not cue.get("line") is String or cue.line.length() > 240:
			return "第 %d 段台词最多 240 字。" % (index + 1)
	return ""

static func _is_id(id: String) -> bool:
	return id.begins_with("show_") and id.length() == 29 and id.substr(5).is_valid_hex_number(false)

static func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > 1048576: return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary or parsed.get("version") != 1 or not parsed.get("play") is Dictionary: return {}
	var play: Dictionary = parsed.play
	if not validate(play).is_empty(): return {}
	return play

func all_plays() -> Array:
	var scripts := presets()
	if not DirAccess.dir_exists_absolute(DIRECTORY): return scripts
	var files := DirAccess.get_files_at(DIRECTORY)
	for file in files:
		if file.get_extension() != "json" or not _is_id(file.get_basename()): continue
		var play := _read(DIRECTORY.path_join(file))
		if play.get("id") == file.get_basename(): scripts.append(play)
	return scripts

func save(play: Dictionary) -> bool:
	last_error = validate(play)
	if not last_error.is_empty(): return false
	if DirAccess.make_dir_recursive_absolute(DIRECTORY) != OK:
		last_error = "无法建立本机剧本目录。"
		return false
	var id := str(play.get("id", ""))
	if not _is_id(id):
		id = "show_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var saved := play.duplicate(true)
	saved.id = id
	var path := DIRECTORY.path_join(id + ".json")
	var pending := path + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file:
		last_error = "剧本文件无法写入。"
		return false
	file.store_string(JSON.stringify({"version":1, "play":saved}, "\t"))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	if not written or _read(pending).is_empty() or DirAccess.rename_absolute(pending, path) != OK:
		last_error = "剧本保存失败，原剧本已保留。"
		DirAccess.remove_absolute(pending)
		return false
	play.id = id
	return true
