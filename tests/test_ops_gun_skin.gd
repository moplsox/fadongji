extends SceneTree
const GunSkin = preload("res://scripts/ops/gun_skin.gd")
const Arms = preload("res://scripts/ops/arms.gd")
const Heroes = preload("res://scripts/ops/heroes.gd")
const CustomHero = preload("res://scripts/ops/skin.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var assets = preload("res://scripts/asset_store.gd").new()
	assets.configure()
	var id := assets.import_glb("res://samples/models/ak47_asuka__blood_strike.glb","prop")
	assert(not id.is_empty())
	var skins := {9:GunSkin.defaults(9,id)}
	GunSkin.setup(assets,skins)
	var gun := Arms.build(9)
	var bounds:AABB = gun.get_meta("bounds")
	assert(is_equal_approx(bounds.size.z,.91))
	assert(gun.get_meta("muzzle").z<-.6 and gun.get_meta("muzzle").y>0)
	var hero := Heroes.new()
	root.add_child(hero)
	hero.setup(0,true)
	hero.pose(.016,null)
	var held := hero.equipped_skin(9)
	assert(held and held!=gun and held.get_meta("skin")==id)
	var config:Dictionary = skins[9].duplicate()
	config.offset.x = .02
	config.muzzle.x = .03
	var preview := GunSkin.preview(9,config)
	assert(is_equal_approx(preview.get_meta("muzzle").x-gun.get_meta("muzzle").x,.05))
	preview.free()
	config.turns.y = 1
	config.length = .77
	preview = GunSkin.preview(9,config)
	assert(is_equal_approx(preview.get_meta("bounds").size.x,.77))
	preview.free()
	var sample := Node3D.new()
	var model := Node3D.new()
	sample.add_child(model)
	model.position.z = -.17
	for key in ["Magazine","Trigger","Bolt"]:
		var part := MeshInstance3D.new()
		part.name = key
		part.mesh = BoxMesh.new()
		model.add_child(part)
	GunSkin._mechanism(sample,model,9,Vector3.FORWARD)
	for key in ["Magazine","Trigger","Bolt"]:
		var pivot:Node3D = sample.get_node(key)
		assert(pivot.get_child_count()==1)
		assert((pivot.transform*pivot.get_child(0).transform).origin.is_equal_approx(model.position))
	sample.free()
	var arms := Arms.new()
	root.add_child(arms)
	arms.setup(self)
	arms._hands(0)
	arms._weapon(9)
	var actor := {"gun":{"reload":2.},"reloading":1.8,"ammo":5}
	arms._mechanism(actor,Transform3D.IDENTITY)
	assert(arms.old_mag.visible and not arms.gun.get_node("Magazine").visible)
	skins.clear()
	var restored := Arms.build(9)
	assert(not restored.has_meta("skin"))
	restored.free()
	skins[9] = GunSkin.defaults(9,"missing")
	restored = Arms.build(9)
	assert(not restored.has_meta("skin"))
	restored.free()
	GunSkin.clear()
	hero.free()
	arms.free()
	gun.free()
	print("OPS_GUN_SKIN OK")
	quit()
