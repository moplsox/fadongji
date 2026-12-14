extends SceneTree
## Capture the orthographic guide layer and in-game location photographs.
## Start in a 16:10 window. Only --bake-guide replaces the packaged chart.
var camera: Camera3D
var game: Node

func _initialize() -> void:
	run.call_deferred()

func take(label: String, eye: Vector3, focus: Vector3, fov := 58.0) -> void:
	camera.global_position = eye
	camera.look_at(focus,Vector3.UP)
	camera.fov = fov
	await capture(label)

func capture(label: String) -> void:
	for f in 2: await RenderingServer.frame_post_draw
	var photo := root.get_texture().get_image()
	var path := OS.get_environment("TMPDIR")
	if path.is_empty(): path = OS.get_user_data_dir()
	if label=="chart" and "--bake-guide" in OS.get_cmdline_user_args():
		path = ProjectSettings.globalize_path("res://assets/screens")
	print("PHOTO ",path.path_join(label+".jpg")," ",photo.save_jpg(path.path_join(label+".jpg"),0.94))

func run() -> void:
	if DisplayServer.get_name()=="headless" or root.size.x*5 != root.size.y*8:
		printerr("Choose a 16:10 window such as --resolution 1440x900")
		quit(1)
		return
	RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("explore_park",{})
	if not game.gates:
		quit(1)
		return
	game.ui.hide()
	game.player.hide()
	game.gates.hide()
	camera=Camera3D.new()
	game.add_child(camera)
	camera.make_current()
	camera.far = 750.0
	root.msaa_3d = Viewport.MSAA_2X
	RenderingServer.render_loop_enabled = true
	var env: Environment = game.get_world_3d().environment
	env.fog_enabled = false
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 239.0
	camera.position = Vector3(6,150,48)
	camera.rotation = Vector3(-PI/2.0,0,0)
	await capture("chart")
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	env.fog_enabled = true
	await take("aerial",Vector3(-54,81,114),Vector3(4,0,16),64.0)
	await take("west",Vector3(-42,4,13),Vector3(-85,8,-3))
	await take("east",Vector3(88,2.1,36),Vector3(88,3.6,64))
	await take("park",Vector3(5.5,3.3,39.0),Vector3(-2.0,2.1,50.0),64)
	await take("stage",Vector3(6,2.3,107),Vector3(6,2.5,121))
	await take("pier",Vector3(15,2.2,-23.5),Vector3(1,1.8,-40))
	await take("futsal",Vector3(9,4,15),Vector3(-3,1,-7),54)
	await take("volleyball",Vector3(29,2,9),Vector3(24,1,-3),50)
	quit()

