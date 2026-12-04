extends SceneTree

var game: Node
var effects: Node
var capture_bus: AudioEffectCapture
var checks := {}
var peaks := {}
var render_samples := {}
var rendered := false

func _initialize() -> void:
	run.call_deferred()

func record(label: String, ok: bool) -> void:
	checks[label] = ok
	print("GUN_FX ", label, " ", ok)

func ticks(count: int) -> void:
	for i in count: await physics_frame

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin", {})
	await ticks(8)
	var source := ProjectSettings.globalize_path("res://samples/models/ak47_asuka__blood_strike.glb")
	game.ui.show_import("gun")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(source)
	game.ui._place_button.pressed.emit()
	if game.melee.kind != "gun" or not game.melee.equipped():
		record("equip_uploaded_gun", false)
		finish()
		return
	record("equip_uploaded_gun", true)
	await ticks(5)
	effects = game.melee.gun.effects
	var muzzle: Marker3D = game.melee.gun.muzzle
	var cam: Camera3D = game.player.camera
	var origin: Vector3 = cam.to_global(game.melee._hand.transform*muzzle.position)
	var endpoint: Vector3 = cam.global_position - cam.global_basis.z*7
	var initial_ammo: int = game.melee.gun.ammo
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	game._unhandled_input(click)
	await ticks(2)
	click.pressed = false
	game._unhandled_input(click)
	record("shot_from_game_input", game.melee.gun.ammo == initial_ammo - 1)
	record("flash_on_viewmodel_muzzle", is_instance_valid(effects._flash) and effects._flash.get_parent() == muzzle)
	record("trace_in_level_world", effects._world_fx.get_child_count() >= 1 and effects._world_fx.get_world_3d() == cam.get_world_3d() and muzzle.get_world_3d() != cam.get_world_3d())
	await ticks(36)
	record("shot_effects_expire", not is_instance_valid(effects._flash) and effects._world_fx.get_child_count() == 0)
	# Render each pass against the same frozen camera and held pose; changed
	# pixels in the scene verify both worlds actually contribute to the image.
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		rendered = true
		paused = true
		await RenderingServer.frame_post_draw
		var clean := root.get_texture().get_image()
		effects.fire(origin,endpoint,Vector3.BACK,true,false)
		effects._world_fx.hide()
		await RenderingServer.frame_post_draw
		var flare_only := root.get_texture().get_image()
		effects._world_fx.show()
		await RenderingServer.frame_post_draw
		var full := root.get_texture().get_image()
		render_samples.muzzle_pixels = changed_pixels(clean,flare_only)
		render_samples.world_pixels = changed_pixels(flare_only,full)
		record("rendered_view_flash", render_samples.muzzle_pixels > 10)
		record("rendered_world_trace_and_contact", render_samples.world_pixels > 3)
		full.save_jpg("res://evidence/gun_feedback.jpg",0.92)
		paused = false
	_install_capture()
	await verify_audio("shot", func(): effects.fire(origin,endpoint,Vector3.BACK,false,false))
	await verify_audio("empty", effects.empty_click)
	await verify_audio("reload_open", effects.reload_started)
	await verify_audio("reload_close", effects.reload_finished)
	effects.clear_all()
	effects.fire(origin,endpoint,Vector3.ZERO,true,true)
	record("actor_impact_sparks_and_marker", effects._world_fx.get_child_count() == 2 and effects._marker.visible)
	game.ui.action.emit("new_builtin",{})
	record("change_world_cleans_audio_and_effects", effects._world_fx.get_child_count() == 0 and not is_instance_valid(effects._flash) and not effects._confirm_voice.playing and not effects._marker.visible)
	finish()

func _install_capture() -> void:
	AudioServer.add_bus()
	var index := AudioServer.bus_count-1
	AudioServer.set_bus_name(index,"FXCheck")
	capture_bus = AudioEffectCapture.new()
	capture_bus.buffer_length = 0.75
	AudioServer.add_bus_effect(index,capture_bus)
	for node in effects.get_children():
		if node is AudioStreamPlayer: node.bus = "FXCheck"

func verify_audio(cue: String, play: Callable) -> void:
	effects.clear_all()
	await wait_audio_ms(55)
	capture_bus.clear_buffer()
	play.call()
	await wait_audio_ms(125)
	var count := capture_bus.get_frames_available()
	var peak := 0.0
	if count:
		var frames := capture_bus.get_buffer(count)
		for frame in frames:
			peak = maxf(peak,maxf(absf(frame.x),absf(frame.y)))
	peaks[cue] = {"frames": count, "peak": peak}
	record("audio_mixed_"+cue, count > 500 and peak > 0.01)

func wait_audio_ms(ms: int) -> void:
	var until := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < until:
		OS.delay_msec(3)
		await process_frame

func changed_pixels(a: Image, b: Image) -> int:
	var count := 0
	for y in range(int(a.get_height()*0.25),int(a.get_height()*0.90)):
		for x in range(int(a.get_width()*0.22),int(a.get_width()*0.95)):
			var first := a.get_pixel(x,y)
			var second := b.get_pixel(x,y)
			if maxf(absf(first.r-second.r),maxf(absf(first.g-second.g),absf(first.b-second.b))) > 0.10:
				count += 1
	return count

func finish() -> void:
	var report := {"checks":checks,"mixer":peaks,"render":render_samples,"engine":Engine.get_version_info().string}
	var filename := "gun_fx_render.json" if rendered else "gun_fx.json"
	var output := FileAccess.open("res://evidence/"+filename,FileAccess.WRITE)
	if output: output.store_string(JSON.stringify(report,"  "))
	quit(1 if false in checks.values() else 0)
