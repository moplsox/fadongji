extends SceneTree
## First/third-person movement through the actual game and physics loop.
const Builtin = preload("res://scripts/builtin.gd")
var checks := {}
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func ticks(count: int) -> void:
	for step in count: await physics_frame

func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func record(label: String, ok: bool, detail: Variant = "") -> void:
	print("PLAYER_CAMERA ", label, " ", ok, " ", detail)
	checks[label] = {"passed": ok, "detail": str(detail)}
	if not ok: failures += 1

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	game.ui.action.emit("new_builtin", {})
	await ticks(50)
	var actor: CharacterBody3D = game.player
	var camera: Camera3D = actor.camera
	var collision := actor.get_child(0) as CollisionShape3D
	var standing_foot: float = collision.position.y - collision.shape.height * 0.5
	record("first_person_starts_at_eyes", not actor.third_person and camera.current and is_equal_approx(camera.position.y, 1.62))
	actor.global_position = Vector3(-9, 0.08, 7)
	await ticks(18)
	actor.set_third_person(true)
	await ticks(4)
	record("shoulder_camera_keeps_aim", camera.current and actor.camera_back_distance() > 3 and camera.position.x > 0.50
		and camera.global_basis.z.is_equal_approx(actor.global_basis.z), camera.position)
	var wall := Builtin.box(game.map_root, actor.position + Vector3(0, 1.6, 1.2), Vector3(4, 4, 0.2), Color.GRAY)
	await ticks(2)
	var close_z := camera.position.z
	record("wall_retracts_camera", close_z > 0.7 and close_z < 1.02, close_z)
	wall.position.z -= 0.65
	await ticks(3)
	record("tight_wall_hides_body", actor.camera_obstructed() and camera.position.z < 0.44, camera.position)
	wall.queue_free()
	await ticks(4)
	record("camera_returns_gradually", camera.position.z > 0.4 and camera.position.z < 2.5, camera.position)
	await ticks(60)
	record("camera_returns_fully", actor.camera_back_distance() > 3.0, camera.position)
	actor.look(Vector2(0, -570))
	await ticks(3)
	record("upward_gaze_stays_above_floor", camera.global_position.y > 0.12 and camera.global_basis.z.y < -0.85, camera.global_position)
	actor.look(Vector2(0, 570))
	await ticks(50)
	var feet := actor.global_position
	key(KEY_CTRL, true)
	await ticks(30)
	var foot: float = collision.position.y - collision.shape.height * 0.5
	record("crouch_lowers_eyes_and_capsule", actor.crouching and camera.position.y < 1.12 and collision.shape.height < 1.3
		and absf(standing_foot-foot) < 0.001 and absf(feet.y-actor.position.y) < 0.03, camera.position)
	var low_beam := Builtin.box(game.map_root, feet + Vector3(0, 1.42, 0), Vector3(2, 0.18, 1.5), Color.ORANGE)
	await ticks(2)
	key(KEY_CTRL, false)
	await ticks(20)
	record("ceiling_prevents_standing", actor.crouching and not actor.set_crouching(false) and actor.is_on_floor())
	key(KEY_W, true)
	await ticks(32)
	record("move_beneath_beam", actor.crouching and actor.position.z < feet.z - 0.35 and actor.velocity.length() < 2.5, actor.velocity)
	await ticks(60)
	key(KEY_W, false)
	await ticks(28)
	record("stand_after_leaving_beam", not actor.crouching and collision.shape.height > 1.7 and actor.is_on_floor(), actor.position)
	low_beam.queue_free()
	key(KEY_SPACE, true)
	await ticks(2)
	key(KEY_SPACE, false)
	await ticks(32)
	record("jump_in_chase_view", actor.position.y > 0.8 and not actor.is_on_floor() and camera.current, actor.position.y)
	await ticks(80)
	record("landing", actor.is_on_floor() and absf(actor.position.y - feet.y) < 0.05, actor.position.y)
	actor.set_third_person(false)
	record("return_to_first_person", actor.camera_back_distance() == 0 and camera.position.is_equal_approx(Vector3(0, 1.62, 0)) and camera.fov == 78.0)
	var output := FileAccess.open("res://evidence/player_camera.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "checks": checks, "failures": failures}, "\t"))
	quit(int(failures > 0))
