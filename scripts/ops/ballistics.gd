extends RefCounted
const T := preload("res://scripts/ops/tuning.gd")
const Catalog := preload("res://scripts/ops/catalog.gd")

static func fire(game, actor) -> void:
	var gun:Dictionary = actor.gun
	var dir:Vector3 = actor.forward()
	var right:Vector3 = actor.global_basis.x
	dir = dir.rotated(right,deg_to_rad(actor.recoil.y)).rotated(Vector3.UP,-deg_to_rad(actor.recoil.x))
	var up := right.cross(dir)
	for i in gun.pellets:
		var theta:float = game.rng.randf_range(0,TAU)
		var radius:float = tan(deg_to_rad(actor.error))*sqrt(game.rng.randf())
		var direction := (dir + (right*cos(theta) + up*sin(theta))*radius).normalized()
		var result := trace(game,actor,actor.eye(),direction)
		game.arms.fire(actor,result.end,result.surface,result.normal,actor==game.viewer,i>0)
	if gun.id == 18: game.arms.event(actor,"melee")
	game.sound(actor.global_position,actor,5. if gun.id == 18 else (19. if gun.id in [1,10] else 49.))

# Compute exit depth in the box's local coordinates. Transform the unit-length
# ray too, so parameters stay in world metres for rotated and scaled surfaces.
static func depth(hit:Dictionary,dir:Vector3) -> float:
	var body = hit.collider
	if body.has_meta("thickness"):
		return float(body.get_meta("thickness")) / maxf(.07,absf(dir.dot(hit.normal)))
	var owner_id:int = body.shape_find_owner(hit.shape)
	var cs = body.shape_owner_get_owner(owner_id)
	if not cs is CollisionShape3D or not cs.shape is BoxShape3D: return 100.
	var origin:Vector3 = cs.to_local(hit.position)
	var heading:Vector3 = cs.global_basis.inverse() * dir
	var extent:Vector3 = cs.shape.size*.5
	var t := 100.
	for i in 3:
		if absf(heading[i]) < .00001: continue
		t = minf(t,(signf(heading[i])*extent[i]-origin[i])/heading[i])
	return maxf(.005,t)

static func trace(game, actor, start:Vector3, dir:Vector3) -> Dictionary:
	var gun:Dictionary = actor.gun
	var reach := 2.12 if gun.id==18 else 155.
	var end := start+dir*reach
	var space = actor.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(start,end,5)
	q.collide_with_areas = true
	var skip:Array[RID] = []
	for part in actor.zones: skip.append(part.get_rid())
	var energy:float = gun.pen
	var result := {"end":end, "surface":"air","normal":-dir,"hits":[]}
	for iteration in 9:
		q.exclude = skip
		var h:Dictionary = space.intersect_ray(q)
		if h.is_empty(): break
		var body = h.collider
		var surface:String = body.get_meta("surface","concrete")
		var zone:String = body.get_meta("zone","")
		if iteration==0:
			result.end = h.position
			result.normal = h.normal
			result.surface = "flesh" if zone!="" else surface
		var amount := Catalog.damage_at(gun,zone,start.distance_to(h.position))
		if iteration>0: amount *= clampf(energy/gun.pen,.10,.94)
		if zone!="":
			var target = body.get_parent()
			for part in target.zones: skip.append(part.get_rid())
			if target.alive and target.team != actor.team:
				game.hurt(target,actor,amount,zone,gun.name,iteration>0)
				result.hits.append({"id":target.id,"zone":zone,"damage":amount})
			energy -= .46
		else:
			skip.append(body.get_rid())
			if body.has_meta("hp"):
				var hp:float = body.get_meta("hp")-amount
				body.set_meta("hp",hp)
				if hp<=0.:
					body.collision_layer = 0
					body.queue_free()
			energy -= float(T.RESIST.get(surface,9.0))*depth(h,dir)
		if energy<=0: break
		q.from = h.position + dir*.001
	return result
