extends Node3D
## A separate world keeps every live sandbox body and the original player intact.
const ARENA := "res://assets/maps/harbor_sports.glb"
var sandbox: Node3D
var ui: CanvasLayer
var map_root: Node3D
var playing := true
var theater = preload("res://scripts/theater.gd").new()
var assets: RefCounted
var player: CharacterBody3D
var avatar: Node3D
var melee := {"_visual":null}
var cast: Node3D
var rules: Node3D
var audio: Node
var map_id := ""
var error := ""
var futsal := false
var _previous_velocity := Vector3.ZERO
var _previous_hits := 0
var _last_score := Vector2i.ZERO
var _chase := false

func library_entries() -> Array:
	return sandbox.library_entries()

func is_riding() -> bool:
	return false

func bundled_character(filename: String) -> String:
	return sandbox.bundled_character(filename)

func setup(game: Node3D, kind: String, selected_model: String) -> bool:
	sandbox = game
	ui = game.ui
	assets = game.assets
	futsal = kind == "futsal"
	map_id = "match_harbor_sports_v1"
	if not assets.has_asset(map_id) or assets.get_entry(map_id).get("sha256") != FileAccess.get_sha256(ARENA):
		map_id = assets.import_glb(ARENA, "map", map_id)
	if map_id.is_empty():
		error = assets.last_error
		return false
	var field: Node3D = assets.make_map(map_id)
	if not field:
		error = assets.last_error
		return false
	map_root = field
	add_child(field)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	add_child(sun)
	preload("res://scripts/harbor_field.gd").dress(self, field)
	player = preload("res://scripts/sport_player.gd").new()
	player.futsal = futsal
	add_child(player)
	avatar = preload("res://scripts/player_avatar.gd").new()
	player.add_child(avatar)
	avatar.setup(self)
	var id := selected_model
	if id.is_empty(): id = bundled_character("gawr_gura.glb")
	if not avatar.set_model(id):
		error = avatar.last_error
		return false
	cast = load("res://scripts/sport_cast.gd").new()
	add_child(cast)
	cast.add_to_group("theater_extras")
	add_child(theater)
	theater.setup(self)
	# Keep editor drafts when moving between a sandbox and either court.
	if sandbox.theater.has_meta("editor_drafts"):
		theater.set_meta("editor_drafts",sandbox.theater.get_meta("editor_drafts"))
	if not cast.setup(self,kind):
		error = cast.last_error
		return false
	rules = load("res://scripts/futsal.gd" if futsal else "res://scripts/sport_volleyball.gd").new()
	add_child(rules)
	rules.add_to_group("theater_extras")
	audio = load("res://scripts/match_audio.gd").new()
	add_child(audio)
	audio.setup(kind)
	if futsal:
		rules.kicked.connect(func(_index:int, power:float): audio.kick(clampf(power / 16.0,0.32,1.0)))
	kickoff()
	return true

func kickoff() -> void:
	player.velocity = Vector3.ZERO
	rules.setup(self,cast.runners,cast.ball)
	player.pitch = -0.23 if futsal else -0.085
	player.camera.rotation = Vector3(player.pitch,0,0)
	player.set_third_person(true)
	player.active = true
	_chase = false
	_previous_hits = 0
	_last_score = Vector2i.ZERO
	_previous_velocity = Vector3.ZERO
	audio.set_paused(false)
	audio.whistle()

func set_stopped(value: bool) -> void:
	player.active = not value
	audio.set_paused(value and not rules.finished)
	if value:
		_chase = false
		if rules.has_method("cancel_input"): rules.cancel_input()

func input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		player.look(event.relative)
		return
	if event is InputEventKey and not event.echo:
		if event.physical_keycode == KEY_V and event.pressed:
			player.set_third_person(not player.third_person)
			avatar.visible = player.third_person and not player.camera_obstructed()
			return
		if event.physical_keycode == KEY_C:
			_chase = event.pressed
			return
	rules.handle_input(event)

func tick(delta: float) -> void:
	rules.tick(delta)
	cast.tick(delta)
	avatar.visible = player.third_person and not player.camera_obstructed()
	if _chase: player.track_ball(cast.ball.global_position,delta)
	if not futsal:
		if rules.hits > _previous_hits: audio.kick(0.8)
		_previous_hits = rules.hits
	if _previous_velocity.y < -1.6 and rules.velocity.y >= 0.0 and cast.ball.position.y < 0.27:
		audio.bounce()
	_previous_velocity = rules.velocity
	if rules.score != _last_score:
		_last_score = rules.score
		audio.cheer()

