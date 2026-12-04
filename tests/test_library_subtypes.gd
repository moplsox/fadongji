extends SceneTree
## Exercises four tabs, remembered choices and file picker dispatch using the real UI.
const UI = preload("res://scripts/sandbox_ui.gd")
const Store = preload("res://scripts/asset_store.gd")
var ui := UI.new()
var assets := Store.new()
var entries: Array = []
var events: Array = []
var checks := {}
var models := {}

func _initialize() -> void:
	_run.call_deferred()

func _record_action(name: String, payload: Dictionary) -> void:
	events.append([name, payload.duplicate(true)])
	if name == "select_asset":
		var model := assets.make_visual(payload.id)
		if model:
			model.set_meta("asset_id",payload.id)
			model.set_meta("preview_bounds",assets.get_bounds(model))
			ui.set_preview(model)

func _press(label: String) -> bool:
	for button in ui._page.find_children("*","Button",true,false):
		if button.text == label:
			button.pressed.emit()
			return true
	return false

func _example_path() -> String:
	for button in ui._page.find_children("*","MenuButton",true,false):
		if button.text == "导入随附模型 ▾":
			button.get_popup().id_pressed.emit(0)
			return events.back()[1].path
	return ""

func _run() -> void:
	root.add_child(ui)
	assets.configure()
	ui.action.connect(_record_action)
	for role in ["weapon","gun","vehicle","car"]:
		var file := str(UI.EXAMPLES[role][0][0])
		var path := ProjectSettings.globalize_path("res://samples/models/" + file)
		var id := assets.import_glb(path, "prop")
		if id.is_empty():
			push_error(assets.last_error)
			quit(1)
			return
		var entry := assets.get_entry(id)
		entry.role = role
		entries.append(entry)
		models[role] = id
	ui.show_library(entries, "weapon")
	checks.melee_role = ui._selected_id == models.weapon and _press("装备武器") and events.back()[0] == "equip_weapon"
	checks.weapon_to_gun = _press("枪械") and ui._selected_id == models.gun
	checks.gun_equip = _press("装备枪械") and events.back() == ["equip_gun", {"id":models.gun}]
	checks.gun_example = _example_path().ends_with("ak47_asuka__blood_strike.glb") and events.back()[1].kind == "gun"
	checks.switch_tab_then_fly = _press("载具") and ui._selected_id == models.vehicle and _press("召唤载具") and events.back()[0] == "summon_vehicle"
	checks.vehicle_to_car = _press("地面汽车") and ui._selected_id == models.car
	checks.car_summon = _press("召唤汽车") and events.back() == ["summon_car", {"id":models.car}]
	checks.car_example = _example_path().ends_with("candy_kart__sugar_rush_free_to_download.glb") and events.back()[1].kind == "car"
	checks.custom_car_picker = _press("导入本地 GLB…") and ui.IMPORT_ROLES[ui._import_kind.selected] == "car"
	ui._dialog.hide()
	ui._dialog.file_selected.emit("/tmp/custom-car.glb")
	checks.custom_car_dispatch = events.back() == ["import_file", {"path":"/tmp/custom-car.glb", "kind":"car"}]
	checks.gun_tab_remembered = _press("武器") and ui._library_role == "gun" and ui._selected_id == models.gun
	_press("导入本地 GLB…")
	ui._dialog.hide()
	ui._dialog.file_selected.emit("/tmp/custom-gun.glb")
	checks.custom_gun_dispatch = events.back() == ["import_file", {"path":"/tmp/custom-gun.glb", "kind":"gun"}]
	checks.car_tab_remembered = _press("载具") and ui._library_role == "car" and ui._selected_id == models.car
	ui.set_hud("汽车 / CAR","", "")
	checks.car_hud = "V 切换视角" in ui._tool_keys.text and "E 上下车" in ui._tool_keys.text
	ui.set_hud("枪械 / GUN","", "")
	checks.gun_hud = "R 装填" in ui._tool_keys.text
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		for role in ["gun","car"]:
			ui.show_library(entries, role)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("res://evidence/%s_workbench.jpg" % role, 0.9)
	var output := FileAccess.open("res://evidence/library_subtypes.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(checks, "  "))
	output.close()
	print(JSON.stringify(checks))
	quit(1 if false in checks.values() else 0)
