extends SceneTree
var game: Node
var ui: CanvasLayer
var checks := {}
var events: Array = []
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	ui = game.ui
	game.start_builtin()
	var bat: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/naotas_bat_from_flcl_pbr.glb"), "weapon")
	var pomni: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/pomni-no-labels.glb"), "npc")
	var gura: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/gawr_gura.glb"), "npc")
	ui.action.connect(func(event:String, payload:Dictionary): events.append([event,payload]))
	ui.show_library(game.library_entries(),"npc",pomni)
	var picker: OptionButton = ui._npc_weapon_picker
	for i in picker.item_count:
		if picker.get_item_metadata(i)==bat:
			picker.select(i)
			picker.item_selected.emit(i)
	checks["pomni_can_choose_bat"] = not picker.disabled and ui._npc_weapon_id == bat
	ui.select_asset(gura)
	checks["gura_locked_to_fists"] = picker.disabled and picker.selected==0 and ui._npc_motion_picker.is_item_disabled(2)
	ui._place_button.pressed.emit()
	var payload: Dictionary = events.back()[1]
	checks["gura_spawn_sends_no_weapon"] = payload.get("id")==gura and payload.get("weapon_id")==""
	ui.show_library(game.library_entries(),"npc",pomni)
	checks["pomni_equipment_choice_retained"] = not ui._npc_weapon_picker.disabled and ui._npc_weapon_picker.get_selected_metadata()==bat and not ui._npc_motion_picker.is_item_disabled(2)
	var out:=FileAccess.open("res://evidence/loadout_ui.json",FileAccess.WRITE)
	out.store_string(JSON.stringify(checks,"  "))
	out.close()
	print(JSON.stringify(checks))
	quit(1 if false in checks.values() else 0)
