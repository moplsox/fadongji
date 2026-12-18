extends Node3D
## Ballistics and audio stay authoritative in the host. All geometry below
## is cosmetic. Collision mask 1 lets spent shells bounce without blocking rays.
const COLORS := {"wood":"d89c62","metal":"ffb648","steel":"ffc461","glass":"78ecff",
	"plaster":"f1e5d0","concrete":"b8b6ad","flesh":"ff6357"}
var rng := RandomNumberGenerator.new()
var holes := []
var cases := []
var cube := BoxMesh.new()
var mist := QuadMesh.new()
var falloff := GradientTexture2D.new()
var bounce := PhysicsMaterial.new()
var shard := SphereMesh.new()
var casing := CylinderMesh.new()
var case_shape := BoxShape3D.new()
var graphics := {}

func _ready() -> void:
	cube.size = Vector3.ONE
	mist.size = Vector2.ONE
	falloff.gradient = Gradient.new()
	falloff.gradient.offsets = PackedFloat32Array([0.,.28,.61,1.])
	falloff.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.72),Color(1,1,1,.22),Color(1,1,1,0)])
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(.5,.5)
	falloff.fill_to = Vector2(.5,0.)
	falloff.width = 64
	falloff.height = 64
	bounce.bounce = .41
	bounce.friction = .67
	shard.radial_segments = 8
	shard.rings = 3
	casing.height = .034
	casing.top_radius = .006
	casing.bottom_radius = .007
	casing.radial_segments = 8
	case_shape.size = Vector3(.014,.034,.014)

func _piece(parent:Node, mesh:Mesh, color:String) -> MeshInstance3D:
	var key := color+" fog" if mesh==mist else color
	if not graphics.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(color)
		if mat.albedo_color.a < 1:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if mesh==mist:
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mat.billboard_keep_scale = true
			mat.albedo_texture = falloff
		graphics[key] = mat
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	obj.material_override = graphics[key]
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(obj)
	return obj

func flash(parent:Node3D, p:Vector3, aim:Vector3, id:int, fp:bool) -> void:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = p
	root.basis = _axis(aim)
	root.rotate_object_local(Vector3.FORWARD, rng.randf()*TAU)
	var small := id in [1,10]
	var radius := .018 if small else .072
	var tint := "79eeff" if id==20 else "ffac41"
	var glow := _piece(root,mist,tint+"8d")
	glow.scale = Vector3.ONE*radius*5.
	var light := OmniLight3D.new()
	root.add_child(light)
	light.light_color = Color(tint)
	light.omni_range = 1.9
	light.light_energy = 0.44 if small else 3.5
	var core := _piece(root, shard,"fffcc8")
	core.scale = Vector3(1.,1.,2.)*radius
	for j in 6:
		var ray := _piece(root,shard,tint)
		ray.basis = Basis(Vector3.FORWARD,TAU*j/6.)*Basis(Vector3.RIGHT,rng.randf_range(.59,.85))
		ray.position = -ray.basis.z*radius*1.1
		ray.scale = Vector3(.21,.23,rng.randf_range(1.7,2.5))*radius
	var t := root.create_tween()
	t.tween_interval(.019)
	t.tween_property(root,"scale",Vector3.ONE*0.01,.041)
	t.parallel().tween_property(light,"light_energy",0.,.041)
	t.tween_callback(root.queue_free)
	if not fp or id==20: return
	for i in 3:
		var puff := _piece(parent,mist,"c7d9ee48")
		puff.position = p+aim*(.014*i)
		puff.scale = Vector3.ONE*.024
		var smoke := puff.create_tween()
		smoke.set_parallel()
		smoke.tween_property(puff,"position",p+aim*(.09+.05*i)+Vector3(.03*i,.085,0),.22)
		smoke.tween_property(puff,"scale",Vector3.ONE*.134,.17)
		smoke.chain().tween_property(puff,"scale",Vector3.ONE*.002,.17)
		smoke.chain().tween_callback(puff.queue_free)

func _axis(v:Vector3) -> Basis:
	return Basis.looking_at(v,Vector3.RIGHT if absf(v.normalized().y)>.99 else Vector3.UP)

func illuminate(origin:Vector3, id:int) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color("79eeff" if id==20 else "ffb15b")
	light.omni_range = 2.55
	light.light_energy = .32 if id in [1,10] else 2.2
	add_child(light)
	light.global_position = origin
	var t := light.create_tween()
	t.tween_property(light,"light_energy",0.,.074)
	t.tween_callback(light.queue_free)

func eject(origin:Vector3, right:Vector3, id:=9) -> void:
	if cases.size() >= 18: cases.pop_front().queue_free()
	var shell := RigidBody3D.new()
	shell.name = "SpentCase"
	shell.mass = .01
	shell.physics_material_override = bounce
	shell.collision_layer = 0
	shell.collision_mask = 1
	shell.continuous_cd = true
	var shape := CollisionShape3D.new()
	shape.shape = case_shape
	shell.add_child(shape)
	var shell_case := _piece(shell,casing,"ae3426" if id in [4,7,8] else "e3ac59")
	var base := _piece(shell,casing,"ffd087")
	base.scale = Vector3(1.13,.095,1.13)
	base.position.y = -.016
	if id in [4,7,8]: shell_case.scale = Vector3(1.25,1.,1.25)
	var endcap := _piece(shell,casing,"654120")
	endcap.scale.y = .06
	endcap.position.y = .016
	add_child(shell)
	shell.global_position = origin
	shell.linear_velocity = right * rng.randf_range(1.6,3.2)+Vector3.UP*rng.randf_range(1.5,2.4)
	shell.angular_velocity = Vector3(-21,12,6)
	cases.append(shell)

func trace(origin:Vector3, hit:Vector3, id:int, extra:bool) -> void:
	var travel := hit-origin
	if travel.length_squared()<.002 or id==18: return
	var beam := _piece(self,cube,"a7fbffab" if id==20 else "ffdb939a")
	var thick := .004 if extra else .009
	beam.position = (origin+hit)*.5
	beam.basis = _axis(travel)
	beam.scale = Vector3(thick,thick,travel.length())
	var t := beam.create_tween()
	t.tween_interval(.017)
	t.tween_property(beam,"scale",Vector3(thick*.1,thick*.1,travel.length()*.03),.048)
	t.parallel().tween_property(beam,"position",hit-travel*.015,.048)
	t.tween_callback(beam.queue_free)

func impact(p:Vector3, normal:Vector3, surface:String, extra:bool) -> void:
	if surface=="air": return
	var n := normal if normal.length_squared()>.01 else Vector3.UP
	if surface not in ["flesh","glass"]:
		if holes.size()>=72: holes.pop_front().queue_free()
		var edge:String = {"wood":"885736","metal":"989eb0","steel":"888896","plaster":"786551"}.get(surface,"4c4547")
		var spot := _piece(self,shard,edge)
		spot.name = "Scorch"
		spot.position = p+n*.004
		spot.basis = _axis(n)
		spot.rotate_object_local(Vector3.FORWARD,rng.randf()*TAU)
		spot.scale = Vector3(.083,.035,.004) if surface=="wood" else Vector3(.065,.054,.004)
		var inset := _piece(spot,shard,"100f19")
		inset.position.z = -.48
		inset.scale = Vector3(.63,.72,1)
		holes.append(spot)
	var metal := surface in ["steel","metal"]
	if not extra and not metal:
		var dust := _piece(self,mist,COLORS.get(surface,"d0bca7")+"a4")
		dust.position = p+n*.05
		dust.scale = Vector3.ONE*.24
		var haze := dust.create_tween()
		haze.tween_property(dust,"position",p+n*.28+Vector3.UP*.16,.31)
		haze.parallel().tween_property(dust,"scale",Vector3.ONE*.001,.31)
		haze.tween_callback(dust.queue_free)
	for j in (2 if extra else 6):
		var v := Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()
		var dir := (v+n*(.13-v.dot(n)+rng.randf()*.6)).normalized()
		var chip := _piece(self,cube,"fffad1" if metal and j%2==0 else COLORS.get(surface,"d0bca7"))
		chip.position = p
		chip.basis = _axis(dir)
		chip.scale = Vector3(.009,.008,.12) if metal else Vector3(.022,.012,.04)
		var t := chip.create_tween()
		t.tween_property(chip,"position",p+dir*rng.randf_range(.12,.49),.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(chip,"scale",Vector3.ONE*.001,.16)
		t.tween_callback(chip.queue_free)

func clear() -> void:
	for obj in get_children(): obj.queue_free()
	holes.clear()
	cases.clear()
