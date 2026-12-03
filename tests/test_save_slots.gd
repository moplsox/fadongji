extends SceneTree
## Run with isolated XDG_DATA_HOME. Regression for repeated new saves and explicit overwrite.
const Saves = preload("res://scripts/save_service.gd")
var service := Saves.new()
var failures: Array[String] = []
var checks := 0
var owned_paths: Array[String] = []

func _initialize() -> void:
	var data := {"version":2,"map_id":"yard","player":{"position":[0,0,0],"yaw":0,"pitch":0},"props":[],"connections":[]}
	var prefix := "槽位验收_" + Crypto.new().generate_random_bytes(6).hex_encode()
	var first: Dictionary = {}
	for index in 24:
		data.player.position[0] = index
		var entry: Dictionary = service.create_save(prefix, data)
		_check(not entry.is_empty(), "create_%d: %s" % [index, service.last_error])
		if entry.is_empty(): continue
		owned_paths.append(entry.path)
		if index == 0: first = entry
	_check(owned_paths.size() == 24 and _unique(owned_paths), "24 same-frame Chinese-name saves have distinct paths")
	var listed_paths: Array[String] = []
	for entry in service.list_saves(): listed_paths.append(entry.path)
	for path in owned_paths:
		_check(listed_paths.has(path), "all snapshots listed: " + path.get_file())
	if not first.is_empty():
		var original := FileAccess.get_file_as_string(first.path)
		var loaded := service.read_save(first.path, _exists)
		_check(not loaded.is_empty() and loaded.player.position[0] == 0, "creating same name preserves first content")
		data.player.position[0] = 123
		_check(service.overwrite_save(first.path,data), "explicit overwrite: " + service.last_error)
		_check(FileAccess.get_file_as_string(first.path + ".bak") == original, "explicit overwrite preserves previous snapshot as backup")
		_check(service.read_save(first.path,_exists).player.position[0] == 123, "explicit overwrite replaces selected snapshot")
		var invalid := data.duplicate(true)
		invalid.player.position = [INF,0,0]
		var before := FileAccess.get_file_as_string(first.path)
		_check(not service.overwrite_save(first.path,invalid) and FileAccess.get_file_as_string(first.path) == before, "invalid overwrite leaves snapshot unchanged")
	var blank: Dictionary = service.create_save("",data)
	_check(not blank.is_empty() and blank.name.begins_with("沙盒"), "blank name creates a default-named snapshot")
	if not blank.is_empty(): owned_paths.append(blank.path)
	var dirty: Dictionary = service.create_save(prefix + "/测试:地图.JSON",data)
	_check(not dirty.is_empty() and dirty.name.contains("_测试_地图"), "sanitized Chinese name and uppercase extension")
	if not dirty.is_empty(): owned_paths.append(dirty.path)
	var long_a: Dictionary = service.create_save(prefix + "长".repeat(80) + "甲",data)
	var long_b: Dictionary = service.create_save(prefix + "长".repeat(80) + "乙",data)
	_check(not long_a.is_empty() and not long_b.is_empty() and long_a.path != long_b.path, "truncated names allocate distinct files")
	if not long_a.is_empty(): owned_paths.append(long_a.path)
	if not long_b.is_empty(): owned_paths.append(long_b.path)
	var reserved_slot := prefix + "_旧备份"
	var orphan_backup := "user://saves/" + reserved_slot + ".json.bak"
	var file := FileAccess.open(orphan_backup,FileAccess.WRITE)
	file.store_string("previous interrupted-write backup")
	file.close()
	owned_paths.append(orphan_backup)
	var after_backup: Dictionary = service.create_save(reserved_slot,data)
	_check(not after_backup.is_empty() and after_backup.name != reserved_slot and FileAccess.get_file_as_string(orphan_backup) == "previous interrupted-write backup", "orphaned backup reserves its original slot")
	if not after_backup.is_empty(): owned_paths.append(after_backup.path)
	_check(not service.overwrite_save("user://outside-saves.json",data), "overwrite rejects paths outside save directory")
	_check(not service.overwrite_save("user://saves/../outside-saves.json",data), "overwrite rejects traversal")
	_check(not service.overwrite_save("user://saves/not-a-real-save.json",data), "overwrite requires selected file to exist")
	var legacy_slot := prefix + "_兼容"
	_check(service.write_save(legacy_slot,data), "legacy exact-slot write")
	var legacy_path := "user://saves/" + legacy_slot + ".json"
	owned_paths.append(legacy_path)
	data.player.position[0] = 456
	_check(service.write_save(legacy_slot,data) and service.read_save(legacy_path,_exists).player.position[0] == 456, "legacy exact-slot overwrite remains compatible")
	# A retired weapon referenced by an unarmed-only character must not block a load.
	data.npcs = [{"asset_id":"gura","instance_id":"gura_1","weapon_id":"retired_bat","position":[1,0,0],"yaw":0,"hp":100}]
	var compatibility: Dictionary = service.create_save(prefix + "_NPC",data)
	if not compatibility.is_empty():
		owned_paths.append(compatibility.path)
		_check(service.read_save(compatibility.path,_exists).is_empty(), "missing retired weapon fails without compatibility policy")
		var migrated := service.read_save(compatibility.path,_exists,func(id: String) -> bool: return id == "gura")
		_check(not migrated.is_empty() and migrated.npcs[0].weapon_id == "", "unarmed-only callback clears retired NPC weapon before resource validation")
	else:
		_check(false,"write compatibility fixture: " + service.last_error)
	_check(service.list_saves() == service.list_saves(), "same-second list order is stable")
	for path in owned_paths:
		for suffix in ["", ".bak"]:
			if FileAccess.file_exists(path + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	for failure in failures: push_error(failure)
	print("SAVE_SLOTS_RESULT ",JSON.stringify({"passed":failures.is_empty(),"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _exists(id: String) -> bool:
	return id in ["yard","gura"]

func _unique(paths: Array[String]) -> bool:
	var seen := {}
	for path in paths:
		if seen.has(path): return false
		seen[path] = true
	return true

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)
