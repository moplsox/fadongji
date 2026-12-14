extends SceneTree
## Load through the same file picker used for external Blender maps. Move the
## player's physical capsule from independent route starts; never teleport past
## an obstacle within the route itself.
var game: Node
var checks := {}
var routes := {}

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool) -> void:
	checks[label] = ok
	print("PARK ",label," ",ok)

func press(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func travel(label: String, x: float, z: float, code: Key, metres: float, sprint := true) -> Vector3:
	var p: CharacterBody3D = game.player
	p.global_position = Vector3(x,0.09,z)
	p.rotation.y = 0
	p.velocity = Vector3.ZERO
	for i in 20: await physics_frame
	if sprint: press(KEY_SHIFT,true)
	press(code,true)
	for i in roundi(metres * 120.0 / (8.0 if sprint else 4.8)): await physics_frame
	press(code,false)
	if sprint: press(KEY_SHIFT,false)
	for i in 40: await physics_frame
	var at := p.global_position
	routes[label] = {"from":[x,z],"to":[at.x,at.y,at.z],"on_floor":p.is_on_floor()}
	print("WALK ",label," ",at," floor ",p.is_on_floor())
	return at

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.show_import("map")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path("res://assets/maps/harbor_sports.glb"))
	for k in 40: await physics_frame
	check("spawn",game.current_map_id == "author_map_harbor_sports_v1" and game.player.is_on_floor() and game.player.position.distance_to(Vector3(0,0,9))<0.04)
	var at := await travel("sports entrances to market",0,1.1,KEY_D,88)
	check("both gates and market",at.x>86)
	at = await travel("seating",-10,0,KEY_A,11.45,false)
	check("stadium stairs",at.y>2.8)
	at = await travel("goal",0,-14,KEY_W,7)
	check("goal backstop",at.z< -18.2 and at.z> -19.5)
	at = await travel("volleyball",24,4,KEY_W,8)
	check("net",at.z>0 and at.z<0.5)
	at = await travel("north exit",15.1,0,KEY_W,23.5)
	check("quay",at.z< -22.2)
	at = await travel("south exit",15.1,0,KEY_S,25)
	check("street",at.z>24)
	at = await travel("pier",6,-23.3,KEY_W,40)
	check("pier guard rail",at.z< -57 and at.z> -58)
	at = await travel("gardens to stage",6,23,KEY_S,98)
	check("park and amphitheatre steps",at.z>119 and at.y>0.63)
	at = await travel("freight lane",-26,0,KEY_A,92)
	check("working quay",at.x< -116)
	at = await travel("restaurant alley",88,135,KEY_W,151)
	check("commercial street",at.z< -14)
	at = await travel("boulevard",-26,1,KEY_S,148)
	check("west connecting road",at.z>147)
	at = await travel("arterial",-114,30,KEY_D,235)
	check("east-west boulevard",at.x>119)
	game.player.global_position = Vector3(0,-46,0)
	for i in 40: await physics_frame
	check("fall recovery",game.player.position.distance_to(Vector3(0,0,9))<0.04)
	var file := FileAccess.open("res://evidence/park.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"routes":routes},"\t"))
	file.close()
	quit(int(false in checks.values()))
