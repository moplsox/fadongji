extends "res://scripts/player.gd"
## Use the same physical controller in matches. The elevated boom keeps the
## ball and the near touchline in frame, even when the athlete is sprinting.
var futsal := false

func _ready() -> void:
	super._ready()
	camera.get_node("GrabViewModel").hide()

func _update_camera(delta: float, snap := false) -> void:
	if not third_person:
		super._update_camera(delta, snap)
		return
	# Sweep from chest height so the boom also clears the net and fence.
	var anchor := global_position + Vector3.UP * 1.18
	var offset := Vector3(0.93, 1.03, 4.3) if futsal else Vector3(0.66, 0.43, 3.65)
	if crouching: offset.y -= 0.28
	var boom := camera.global_basis * offset
	var limit := SHOULDER_OFFSET.length() * _clear_camera_fraction(anchor, boom)
	_boom_distance = limit if snap or limit < _boom_distance else lerpf(_boom_distance, limit, 1.0-exp(-delta*13.0))
	camera.global_position = anchor + boom * (_boom_distance / SHOULDER_OFFSET.length())

func look(relative: Vector2) -> void:
	rotate_y(-relative.x * sensitivity)
	pitch = clampf(pitch - relative.y * sensitivity, -1.05, 0.78)
	camera.rotation.x = pitch
	if third_person: _update_camera(0.0)

func track_ball(point: Vector3, delta: float) -> void:
	var relative := point - global_position - Vector3.UP * 1.4
	var horizontal := Vector2(relative.x,relative.z).length()
	if horizontal < 0.85: return
	var weight := 1.0 - exp(-delta * 13.0)
	rotation.y = lerp_angle(rotation.y, atan2(-relative.x,-relative.z), weight)
	var elevation := atan2(relative.y, horizontal)
	pitch = lerpf(pitch, clampf(elevation, -0.34, 0.46), weight)
	camera.rotation.x = pitch
	_update_camera(delta)

