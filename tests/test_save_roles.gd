extends SceneTree
## Run in an isolated user-data directory. Exercises v1 migration and interrupted-build safety.

const Saves = preload("res://scripts/save_service.gd")

var service := Saves.new()
var failures: Array[String] = []

func _initialize() -> void:
	var base := {"version":1, "map_id":"yard", "player":{"position":[0,0,0], "yaw":0, "pitch":0}, "props":[], "connections":[]}
	var old_path := "user://v1-save-regression.json"
	var file := FileAccess.open(old_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(base))
	file.close()
	var old := service.read_save(old_path, _exists)
	_check(not old.is_empty() and old.vehicles == [] and old.npcs == [] and old.equipped_weapon == "" and old.player.health == 100, "旧存档添加空载具、NPC 与装备")
	var data := base.duplicate(true)
	data["vehicles"] = [{"asset_id":"flyer","position":[1,6,0],"yaw":0,"pitch":0.2,"bank":-0.1,"velocity":[0,0,-18],"speed":18,"throttle":0.6,"airborne":true,"ridden":true}]
	data["npcs"] = [{"asset_id":"walker","instance_id":"actor_1","weapon_id":"bat","position":[2,1,4],"yaw":1,"hp":65}]
	data["equipped_weapon"] = "bat"
	data.player.health = 70
	var slot := "v2-save-regression"
	var path := "user://saves/" + slot + ".json"
	_check(service.write_save(slot,data), "写入新版本：" + service.last_error)
	var restored := service.read_save(path, _exists)
	_check(restored.get("version") == 2 and restored.get("equipped_weapon") == "bat" and restored.player.health == 70, "v2 装备恢复")
	if not restored.is_empty():
		_check(restored.npcs[0].hp == 65 and restored.vehicles[0].ridden and is_equal_approx(restored.vehicles[0].throttle, 0.6), "受损 NPC 与驾驶状态恢复")
	var missing := service.read_save(path, func(id: String): return id == "yard")
	_check(missing.is_empty() and service.last_error.contains("bat") and service.last_error.contains("flyer") and service.last_error.contains("walker"), "列出全部缺失的角色资源")
	var prior := FileAccess.get_file_as_string(path)
	data.vehicles.append(data.vehicles[0].duplicate())
	_check(not service.write_save(slot, data) and FileAccess.get_file_as_string(path) == prior, "重复骑乘不得覆盖有效存档")
	data.vehicles.pop_back()
	data.npcs[0].hp = -1
	_check(not service.write_save(slot,data), "拒绝无效生命值")
	data.npcs[0].hp = 65
	data.player.health = 101
	_check(not service.write_save(slot,data), "拒绝越界玩家生命值")
	for failure in failures:
		push_error(failure)
	print("SAVE_ROLES_RESULT ", JSON.stringify({"passed":failures.is_empty(),"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _exists(id: String) -> bool:
	return id in ["yard","bat","flyer","walker"]

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
