extends SceneTree
## Exercises older snapshots, mixed vehicle fleets and saved arcade equipment.
const SaveService = preload("res://scripts/save_service.gd")
var saves := SaveService.new()
var checks: Dictionary = {}
var slot := "modules_" + Crypto.new().generate_random_bytes(6).hex_encode()
var path := "user://saves/" + slot + ".json"

func _initialize() -> void:
	var scene := {"version":2, "map_id":"yard", "props":[], "connections":[],
		"player":{"position":[2, 0, 7], "yaw":0.2, "pitch":-0.1}}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://saves"))
	for version in [1, 2]:
		scene.version = version
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(scene))
		file.close()
		var older := saves.read_save(path, has_asset)
		check("v%d_defaults" % version, older.get("cars") == [] and older.get("weapon_kind") == "melee" and older.get("gun_state") == {})

	var car := {"asset_id":"my_car", "position":[3.0, 0.1, 4.0], "velocity":[1, 0, 2], "speed":-2.2,
		"yaw":0.45, "ridden":true, "first_person":true}
	var aircraft := {"asset_id":"my_aircraft", "position":[0,1,4], "velocity":[0,0,0], "speed":0, "yaw":1.1,
		"pitch":0, "bank":0, "throttle":0, "airborne":false, "ridden":false}
	scene.merge({"cars":[car], "vehicles":[aircraft], "equipped_weapon":"my_glb", "weapon_kind":"gun", "gun_state":{"ammo":0,"reserve":90}})
	check("save_cockpit_and_empty_magazine", saves.write_save(slot, scene))
	var restored := saves.read_save(path, has_asset)
	if not restored.is_empty():
		check("custom_gun_state", restored.weapon_kind == "gun" and restored.equipped_weapon == "my_glb" and restored.gun_state.ammo == 0 and restored.gun_state.reserve == 90)
		check("reverse_speed_and_seat", is_equal_approx(restored.cars[0].speed, -2.2) and restored.cars[0].first_person and restored.cars[0].ridden and not restored.vehicles[0].ridden)
	else:
		check("reload_custom_models", false)
	var missing := saves.read_save(path, func(id: String) -> bool: return id == "yard" or id == "my_aircraft")
	check("missing_model_ids", missing.is_empty() and saves.last_error.contains("my_car") and saves.last_error.contains("my_glb"))

	car.first_person = false
	scene.gun_state = {"ammo":18, "reserve":0}
	check("save_chase_view", saves.write_save(slot, scene))
	restored = saves.read_save(path, has_asset)
	check("reload_chase_view", not restored.is_empty() and not restored.cars[0].first_person and restored.gun_state.ammo == 18 and restored.gun_state.reserve == 0)
	scene.gun_state = {}
	check("default_ammo_supported", saves.write_save(slot, scene))
	var prior := FileAccess.get_file_as_string(path)
	for value in [{"ammo":19,"reserve":5},{"ammo":1,"reserve":91},{"ammo":-1,"reserve":5},{"ammo":1,"reserve":-1},
			{"ammo":0.3,"reserve":0},{"ammo":2,"reserve":null},{"ammo":"2","reserve":3},{"ammo":1}, []]:
		scene.gun_state = value
		check("reject_ammo_" + JSON.stringify(value), not saves.write_save(slot, scene))
	scene.gun_state = {}
	scene.weapon_kind = "invalid"
	check("unknown_weapon_kind", not saves.write_save(slot,scene))
	scene.weapon_kind = "gun"
	scene.equipped_weapon = ""
	check("gun_requires_asset", not saves.write_save(slot,scene))
	scene.weapon_kind = "melee"
	scene.gun_state = {"ammo":4,"reserve":5}
	check("melee_has_no_ammo", not saves.write_save(slot,scene))
	scene.gun_state = {}
	aircraft.ridden = true
	check("single_driver_across_kinds", not saves.write_save(slot,scene))
	aircraft.ridden = false
	car.first_person = "first"
	check("camera_mode_type", not saves.write_save(slot,scene))
	car.first_person = true
	car.ridden = false
	for index in range(8):
		scene.cars.append(car.duplicate())
	check("combined_vehicle_limit", not saves.write_save(slot,scene))
	check("invalid_writes_preserve_previous", FileAccess.get_file_as_string(path) == prior)
	var report := {"checks":checks, "passed":not checks.values().has(false)}
	var output := FileAccess.open("res://evidence/save_modules.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(report, "  "))
	output.close()
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("SAVE_MODULES_RESULT ", JSON.stringify(report))
	quit(0 if report.passed else 1)

func has_asset(id: String) -> bool:
	return id in ["yard", "my_aircraft", "my_car", "my_glb"]

func check(key: String, ok: bool) -> void:
	checks[key] = ok
	if not ok: push_error(key + " " + saves.last_error)
