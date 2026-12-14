class_name SandboxSaves
extends RefCounted
## Versioned, local JSON snapshots. Validation runs before touching a previous save.

const SAVE_VERSION := 2
const MAX_VEHICLES := 8
const MAX_NPCS := 32
const SAVE_DIRECTORY := "user://saves"
const MAX_SAVE_BYTES := 16 * 1024 * 1024
const MAX_PROPS := 3000
const MAX_CONNECTIONS := 6000
var last_error: String = ""

func list_saves() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var directory := DirAccess.open(SAVE_DIRECTORY)
	if directory == null:
		return result
	for filename in directory.get_files():
		if filename.ends_with(".json"):
			var path := SAVE_DIRECTORY.path_join(filename)
			result.append(_entry(path))
	# Filesystem timestamps have second resolution on some systems. A stable
	# filename tie-break keeps a burst of new saves from shuffling each refresh.
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.modified) != int(b.modified):
			return int(a.modified) > int(b.modified)
		var comparison := str(a.name).naturalnocasecmp_to(str(b.name))
		return comparison > 0 if comparison != 0 else str(a.path) < str(b.path))
	return result

## User-facing "save as new": blank names become 沙盒; existing snapshots and
## their backup/temp files reserve the name. Repeated clicks always add a slot.
func create_save(slot: String, data: Dictionary) -> Dictionary:
	last_error = ""
	var base := _safe_name(slot)
	if base.is_empty():
		base = "沙盒"
	var occupied: Dictionary = {}
	var directory := DirAccess.open(SAVE_DIRECTORY)
	if directory != null:
		for filename in directory.get_files():
			occupied[filename.to_lower()] = true
		for filename in directory.get_directories():
			occupied[filename.to_lower()] = true
	var number := 1
	var safe_slot := base
	while _slot_taken(safe_slot, occupied):
		number += 1
		var suffix := " (%d)" % number
		safe_slot = base.left(64 - suffix.length()).strip_edges() + suffix
	var target := SAVE_DIRECTORY.path_join(safe_slot + ".json")
	if not _write_snapshot(target, data, false):
		return {}
	return _entry(target)

## Explicit overwrite from the save list. Accept only an existing snapshot in
## this game's save directory; callers cannot turn a selected path into a write
## elsewhere. The prior successful snapshot remains beside it as .json.bak.
func overwrite_save(path: String, data: Dictionary) -> bool:
	last_error = ""
	var absolute := ProjectSettings.globalize_path(path).simplify_path()
	var save_root := ProjectSettings.globalize_path(SAVE_DIRECTORY).simplify_path()
	if absolute.get_base_dir() != save_root or not absolute.get_file().ends_with(".json"):
		return _fail("只能覆盖本游戏存档目录中的 .json 存档。")
	var target := SAVE_DIRECTORY.path_join(absolute.get_file())
	if not FileAccess.file_exists(target):
		return _fail("选中的存档已不存在，请刷新列表或另存为新档。")
	return _write_snapshot(target, data, true, true)

## Legacy/programmatic exact-slot API. In-game new saves use create_save;
## write_save deliberately keeps its historical explicit-name overwrite behavior.
func write_save(slot: String, data: Dictionary) -> bool:
	last_error = ""
	var safe_slot := _safe_name(slot)
	if safe_slot.is_empty():
		return _fail("请输入存档名称。")
	return _write_snapshot(SAVE_DIRECTORY.path_join(safe_slot + ".json"), data, true)

func _write_snapshot(target: String, data: Dictionary, allow_overwrite: bool, require_previous := false) -> bool:
	var snapshot := data.duplicate(true)
	snapshot["version"] = SAVE_VERSION
	_add_role_defaults(snapshot)
	if not _validate(snapshot):
		return false
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIRECTORY))
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		return _fail("无法创建本机存档目录（错误 %s）。" % directory_error)
	var temporary := target + ".tmp-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var backup := target + ".bak"
	var encoded := JSON.stringify(snapshot, "\t", true, true)
	if encoded.to_utf8_buffer().size() > MAX_SAVE_BYTES:
		return _fail("存档超过 16 MB，请减少道具数量。")
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return _fail("无法写入存档临时文件（错误 %s）。" % FileAccess.get_open_error())
	file.store_string(encoded)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		_remove(temporary)
		return _fail("存档写入失败；原存档仍然保留（错误 %s）。" % write_error)
	# Read back the completed temporary file before replacing the previous version.
	var verify := FileAccess.open(temporary, FileAccess.READ)
	if verify == null:
		_remove(temporary)
		return _fail("无法复核临时存档，原存档仍然保留。")
	var written := verify.get_as_text()
	verify.close()
	if written != encoded:
		_remove(temporary)
		return _fail("临时存档复核失败，原存档仍然保留。")
	var had_previous := FileAccess.file_exists(target)
	if (had_previous and not allow_overwrite) or (require_previous and not had_previous):
		_remove(temporary)
		return _fail("存档列表已变化，请刷新后重试；未覆盖任何存档。")
	if had_previous:
		if FileAccess.file_exists(backup) and _remove(backup) != OK:
			_remove(temporary)
			return _fail("无法更新存档备份，原存档仍然保留。")
		var backup_error := _rename(target, backup)
		if backup_error != OK:
			_remove(temporary)
			return _fail("无法备份原存档（错误 %s）。" % backup_error)
	var replace_error := _rename(temporary, target)
	if replace_error != OK:
		var restore_error := OK
		if had_previous:
			restore_error = _rename(backup, target)
		_remove(temporary)
		last_error = "无法完成存档替换（错误 %s）。" % replace_error
		if restore_error != OK:
			last_error += " 上一版仍保存在 %s，请保留此备份。" % backup
		return false
	return true

func _entry(path: String) -> Dictionary:
	return {"name": path.get_file().get_basename(), "path": path, "modified": FileAccess.get_modified_time(path)}

func _slot_taken(slot: String, occupied: Dictionary) -> bool:
	var filename := (slot + ".json").to_lower()
	return occupied.has(filename) or occupied.has(filename + ".bak") or occupied.has(filename + ".tmp")

func read_save(path: String, asset_exists: Callable, unarmed_only: Callable = Callable()) -> Dictionary:
	last_error = ""
	if not FileAccess.file_exists(path):
		last_error = "找不到存档：%s" % path.get_file()
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "无法读取存档（错误 %s）。" % FileAccess.get_open_error()
		return {}
	if file.get_length() > MAX_SAVE_BYTES:
		file.close()
		last_error = "存档超过允许的 16 MB，未加载。"
		return {}
	var text := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(text) != OK:
		last_error = "存档格式损坏：第 %s 行，%s" % [parser.get_error_line(), parser.get_error_message()]
		return {}
	if not parser.data is Dictionary:
		last_error = "存档内容不是有效的场景数据。"
		return {}
	var data: Dictionary = parser.data
	if not _number(data.get("version")) or float(data.version) not in [1.0, 2.0]:
		last_error = "不支持的存档版本（支持版本 1 和 2）。"
		return {}
	_add_role_defaults(data)
	if not _validate(data):
		return {}
	# Compatibility policy is supplied by the NPC subsystem. A character that
	# cannot wield weapons must not require a stale weapon asset to load.
	if unarmed_only.is_valid():
		for npc: Dictionary in data.npcs:
			if unarmed_only.call(npc.asset_id):
				npc.weapon_id = ""
	if not asset_exists.is_valid():
		last_error = "资源检查服务不可用，未加载存档。"
		return {}
	var resources := {}
	resources[data.map_id] = "地图"
	for prop: Dictionary in data.props:
		resources[prop.asset_id] = "道具"
	for vehicle: Dictionary in data.vehicles:
		resources[vehicle.asset_id] = "载具"
	for car: Dictionary in data.cars:
		resources[car.asset_id] = "汽车"
	for npc: Dictionary in data.npcs:
		resources[npc.asset_id] = "NPC"
		if not npc.weapon_id.is_empty():
			resources[npc.weapon_id] = "NPC 武器"
	if not data.equipped_weapon.is_empty():
		resources[data.equipped_weapon] = "玩家武器"
	if not data.player.avatar_id.is_empty():
		resources[data.player.avatar_id] = "主角"
	var missing: Array[String] = []
	for resource_id: String in resources:
		if not asset_exists.call(resource_id):
			missing.append("%s %s" % [resources[resource_id], resource_id])
	if not missing.is_empty():
		last_error = "存档缺少以下本机资源：\n" + "\n".join(missing) + "\n请恢复 user://assets 中的资源副本。"
		return {}
	return data

func _validate(data: Dictionary) -> bool:
	if not _validate_vehicles(data.vehicles, data.cars) or not _validate_npcs(data.npcs) or not _validate_equipment(data):
		return false
	if not _id(data.get("map_id")):
		return _fail("存档缺少有效的地图资源 ID。")
	if not data.get("props") is Array or not data.get("connections") is Array:
		return _fail("存档缺少道具或连接列表。")
	if data.props.size() > MAX_PROPS or data.connections.size() > MAX_CONNECTIONS:
		return _fail("存档道具或连接数量超过首版限制。")
	var instances: Dictionary = {}
	for index in data.props.size():
		var item: Variant = data.props[index]
		if not item is Dictionary:
			return _fail("第 %s 个道具记录损坏。" % (index + 1))
		if not _id(item.get("instance_id")) or not _id(item.get("asset_id")):
			return _fail("第 %s 个道具缺少有效的实例或资源 ID。" % (index + 1))
		if instances.has(item.instance_id):
			return _fail("道具实例 ID 重复：%s" % item.instance_id)
		instances[item.instance_id] = true
		if not _vector(item.get("position")) or not _vector(item.get("rotation")):
			return _fail("道具 %s 的位置或旋转无效。" % item.instance_id)
		if not _number(item.get("scale")) or float(item.scale) <= 0.0 or float(item.scale) > 100.0:
			return _fail("道具 %s 的比例无效。" % item.instance_id)
		if not item.get("frozen") is bool:
			return _fail("道具 %s 缺少冻结状态。" % item.instance_id)
		if not item.get("collision_mode") in ["convex", "box"]:
			return _fail("道具 %s 的碰撞类型无效。" % item.instance_id)
	var connection_ids: Dictionary = {}
	for index in data.connections.size():
		var item: Variant = data.connections[index]
		if not item is Dictionary:
			return _fail("第 %s 个连接记录损坏。" % (index + 1))
		if not _id(item.get("id")) or connection_ids.has(item.id):
			return _fail("第 %s 个连接 ID 缺失或重复。" % (index + 1))
		connection_ids[item.id] = true
		if not item.get("type") in ["weld", "hinge"]:
			return _fail("连接 %s 的类型无效。" % item.id)
		if not _id(item.get("a")) or not _id(item.get("b")) or item.a == item.b:
			return _fail("连接 %s 的两个端点无效。" % item.id)
		if not instances.has(item.a) or not instances.has(item.b):
			return _fail("连接 %s 引用了不存在的道具。" % item.id)
		if not _vector(item.get("position")) or not _axis(item.get("axis")):
			return _fail("连接 %s 的锚点或转轴无效。" % item.id)
		if item.has("local_anchor") and not _vector(item.local_anchor):
			return _fail("连接 %s 的本地锚点无效。" % item.id)
		if item.has("local_axis") and not _axis(item.local_axis):
			return _fail("连接 %s 的本地转轴无效。" % item.id)
		if item.has("local_anchor_b") and not _vector(item.local_anchor_b):
			return _fail("连接 %s 的第二个本地锚点无效。" % item.id)
		if item.has("local_axis_b") and not _axis(item.local_axis_b):
			return _fail("连接 %s 的第二个本地转轴无效。" % item.id)
	var player: Variant = data.get("player")
	if not player is Dictionary or not _vector(player.get("position")):
		return _fail("存档缺少有效的玩家位置。")
	if not _optional_id(player.avatar_id) or not player.third_person is bool or not player.crouching is bool:
		return _fail("存档中的主角模型或视角无效。")
	if player.third_person and player.avatar_id.is_empty():
		return _fail("第三人称存档缺少主角模型。")
	if not _number(player.get("health")) or player.health < 0 or player.health > 100:
		return _fail("玩家生命值须在 0 到 100 之间。")
	if not _number(player.get("yaw")) or not _number(player.get("pitch")):
		return _fail("存档的玩家视角无效。")
	return true

# Version 1 snapshots predate controllable vehicles, weapons and characters.
func _add_role_defaults(data: Dictionary) -> void:
	data.merge({"vehicles": [], "cars": [], "npcs": [], "equipped_weapon": "", "weapon_kind": "melee", "gun_state": {}})
	if data.get("player") is Dictionary:
		data.player.merge({"health": 100, "avatar_id": "", "third_person": false, "crouching": false})

func _optional_id(value: Variant) -> bool:
	return value is String and (value.is_empty() or _id(value))

func _validate_equipment(data: Dictionary) -> bool:
	if not _optional_id(data.equipped_weapon) or data.weapon_kind not in ["melee", "gun"]:
		return _fail("玩家装备的武器 ID 或类型无效。")
	if not data.gun_state is Dictionary:
		return _fail("玩家的弹药记录损坏。")
	if data.weapon_kind == "melee":
		return data.gun_state.is_empty() or _fail("近战装备中含有无效的弹药记录。")
	if data.equipped_weapon.is_empty():
		return _fail("枪械记录缺少装备的模型 ID。")
	if data.gun_state.is_empty():
		return true
	if not _valid_count(data.gun_state.get("ammo"), 18) or not _valid_count(data.gun_state.get("reserve"), 90):
		return _fail("游戏弹药数量无效：弹匣为 0–18，备用为 0–90，均须填写整数。")
	return true

func _valid_count(value: Variant, limit: int) -> bool:
	return _number(value) and value >= 0 and value <= limit and floor(value) == value

func _validate_npcs(records: Variant) -> bool:
	if not records is Array or records.size() > MAX_NPCS:
		return _fail("NPC 存档列表无效，最多支持 %d 个。" % MAX_NPCS)
	var ids := {}
	for record: Variant in records:
		if not record is Dictionary or not _id(record.get("instance_id")) or not _id(record.get("asset_id")):
			return _fail("NPC 记录缺少有效的实例 ID 或模型 ID。")
		if ids.has(record.instance_id):
			return _fail("NPC 实例 ID 重复：%s" % record.instance_id)
		ids[record.instance_id] = true
		if not _optional_id(record.get("weapon_id")):
			return _fail("NPC %s 的武器 ID 无效。" % record.instance_id)
		if not _vector(record.get("position")) or not _number(record.get("yaw")):
			return _fail("NPC %s 的位置或朝向无效。" % record.instance_id)
		if not _number(record.get("hp")) or record.hp < 1 or record.hp > 100 or floor(record.hp) != record.hp:
			return _fail("NPC %s 的生命值无效。" % record.instance_id)
	return true

func _validate_vehicles(aircraft: Variant, cars: Variant) -> bool:
	if not aircraft is Array or not cars is Array or aircraft.size() + cars.size() > MAX_VEHICLES:
		return _fail("载具列表无效，飞行载具和汽车合计最多支持 %d 辆。" % MAX_VEHICLES)
	var riders := 0
	for record: Variant in aircraft + cars:
		if not record is Dictionary or not _id(record.get("asset_id")):
			return _fail("载具记录缺少有效的模型 ID。")
		if not _vector(record.get("position")) or not _vector(record.get("velocity")):
			return _fail("载具 %s 的位置或速度无效。" % record.asset_id)
		if not _number(record.get("yaw")) or not _number(record.get("speed")) or not record.get("ridden") is bool:
			return _fail("载具 %s 的朝向、速度或骑乘状态无效。" % record.asset_id)
		if record.ridden:
			riders += 1
	if riders > 1:
		return _fail("存档包含多个正在驾驶的载具。")
	for record: Dictionary in cars:
		if not record.get("first_person") is bool:
			return _fail("汽车 %s 的驾驶视角无效。" % record.asset_id)
	for record: Dictionary in aircraft:
		for field in ["pitch", "bank", "throttle"]:
			if not _number(record.get(field)):
				return _fail("载具 %s 的 %s 数值无效。" % [record.asset_id, field])
		if record.speed < 0 or record.throttle < 0 or record.throttle > 1:
			return _fail("载具 %s 的速度或油门超出范围。" % record.asset_id)
		if not record.get("airborne") is bool:
			return _fail("载具 %s 缺少飞行状态。" % record.asset_id)
	return true

func _safe_name(value: String) -> String:
	var result := value.strip_edges()
	if result.get_extension().to_lower() == "json":
		result = result.left(-5)
	for character in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		result = result.replace(character, "_")
	var clean := ""
	for index in result.length():
		var code := result.unicode_at(index)
		clean += "_" if code < 32 or code == 127 else result[index]
	result = clean.left(64).strip_edges()
	while result.begins_with("."):
		result = result.substr(1)
	while result.ends_with("."):
		result = result.left(-1)
	return result.strip_edges()

func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func _id(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length() <= 256

func _vector(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for component: Variant in value:
		if not _number(component) or absf(float(component)) > 1000000.0:
			return false
	return true

func _axis(value: Variant) -> bool:
	return _vector(value) and Vector3(float(value[0]), float(value[1]), float(value[2])).length_squared() > 0.000001

func _fail(message: String) -> bool:
	last_error = message
	return false

func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))

func _remove(path: String) -> Error:
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
