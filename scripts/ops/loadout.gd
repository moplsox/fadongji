extends "res://scripts/ops/profile.gd"
const T = preload("res://scripts/ops/tuning.gd")
const Models = preload("res://scripts/ops/arms_catalog.gd")
var guns := preload("res://scripts/ops/catalog.gd").all()
var phase := "lobby"
var actors := []
var me
var viewer
var arena
var camera: Camera3D
var bots
var arms
var powers
var rng := RandomNumberGenerator.new()
var initial := 800
var attacking := 0
var carrier
var planted := false
var bomb := Vector3.ZERO
var device: Node3D
var drop_list := []

func practice() -> bool:
	return mode in ["training","deathmatch"]

func trading(a) -> bool:
	return a.alive and (phase=="buy" or (practice() and phase=="live"))

func _issue(a,idx:int,item:int,clip:int,extra:int) -> void:
	a.inventory[idx] = item
	a.magazines[idx] = clip
	a.pockets[idx] = extra
	a.select(idx if item>=0 else (1 if a.inventory[1]>=0 else 2),true)

func _give(a,item:int,payer) -> bool:
	if not trading(a) or not trading(payer) or not item in range(18) or a.slot==4: return false
	var idx := 1 if item < 5 else 0
	var old:int = a.inventory[idx]
	if old==item: return false
	var refund:int = a.refunds.get(old,0)
	var price:int = 0 if practice() else guns[item].price
	if payer.cash + (refund if payer==a else 0) < price: return false
	if a.refunds.has(old): sell(a,old)
	if payer==a and not practice():
		a.refunds[item] = price
		a.prior[item] = [a.inventory[idx],a.magazines[idx],a.pockets[idx]]
	payer.cash -= price
	_issue(a,idx,item,guns[item].mag,guns[item].reserve)
	return true

func buy(a,item:int) -> bool:
	if not trading(a): return false
	if item < 18: return _give(a,item,a)
	if item in [21,22]:
		var target := (item-20)*25
		var price:int = 0 if practice() else T.ARMOR[item-21]
		if a.armor>=target or a.cash+a.refunds.get(21,0)<price: return false
		if a.refunds.has(21): sell(a,21)
		a.prior[item] = a.armor
		a.armor = float(target)
		a.refunds[item] = price
		a.cash -= price
		return true
	if item in [23,24]:
		var k := item-23
		var data:Dictionary = powers.info(a.hero,k)
		var price:int = 0 if practice() else data.price
		if a.charges[k]>=data.max or a.cash<price: return false
		a.cash -= price
		a.charges[k] += 1
		a.refunds[item] = a.refunds.get(item,0) + price
		return true
	return false

func sell(a,item:int) -> bool:
	if not trading(a) or not a.refunds.has(item) or practice(): return false
	var refund:int = a.refunds[item]
	if item < 18:
		var idx := 1 if item<5 else 0
		if a.inventory[idx]!=item: return false
		var before:Array = a.prior[item]
		_issue(a,idx,before[0],before[1],before[2])
	elif item < 23: a.armor = a.prior[item]
	else:
		var one:int = powers.info(a.hero,item-23).price
		a.charges[item-23] -= 1
		if refund>one:
			a.refunds[item] -= one
			a.cash += one
			return true
	a.refunds.erase(item)
	a.prior.erase(item)
	a.cash = mini(T.LIMIT,a.cash+refund)
	return true

func request_gun(item:int) -> bool:
	for a in actors:
		if a.team==me.team and a!=me and _give(me,item,a):
			note(a.title+" 已为你购买 "+guns[item].name)
			return true
	note("没有可支付这次请求的队友，或已有此装备")
	return false

func gift(actor,item:int) -> bool:
	if actor!=me and actor.team==me.team and _give(actor,item,me):
		note("已为 "+actor.title+" 购买 "+guns[item].name)
		return true
	note("赠送失败，请检查余额和队友装备")
	return false

func _ground(p:Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.35,p-Vector3.UP*9.,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.get("position",p)

func drop_point(a,dist:float) -> Vector3:
	var base:Vector3 = a.global_position
	var pos:Vector3 = base-a.global_basis.z*dist
	var q := PhysicsRayQueryParameters3D.create(a.eye(),pos+Vector3.UP*.36,1)
	return _ground(pos if get_world_3d().direct_space_state.intersect_ray(q).is_empty() else base)

func _device_at(pos:Vector3) -> void:
	bomb = pos
	device.visible = true
	device.global_position = bomb + Vector3.UP*.24

func _carry(a) -> void:
	carrier = a
	device.visible = false
	a.inventory[3] = 19

func _drop(a,idx:int,dist:float) -> void:
	var id:int = a.inventory[idx]
	if id<0 or idx not in [0,1,3]: return
	var pos := drop_point(a,dist)
	if idx==3:
		carrier = null
		_device_at(pos)
	else:
		var visual = Models.build(id,true)
		arena.add_child(visual)
		visual.global_position = pos + Vector3.UP*.11
		visual.rotation = Vector3(0.,a.rotation.y,PI*.5)
		if visual.has_meta("skin"):
			var bounds:AABB = visual.get_meta("bounds")
			visual.global_position = pos-visual.basis*bounds.get_center()+Vector3.UP*(bounds.size.x*.5+.025)
		drop_list.append({"id":id,"pos":pos,"ammo":a.magazines[idx],"reserve":a.pockets[idx],"model":visual})
		a.refunds.erase(id)
	a.inventory[idx] = -1
	if a.slot==idx and a.alive:
		a.select(0 if a.inventory[0]>=0 else (1 if a.inventory[1]>=0 else 2),true)

func throw_gun(a) -> void:
	if a.alive and a.interaction=="" and phase in ["buy","live","planted"]: _drop(a,a.slot,1.25)

func can_take(a,p:Vector3) -> bool:
	if a.global_position.distance_to(p)>2.: return false
	var q := PhysicsRayQueryParameters3D.create(a.eye(),p+Vector3.UP*.24,1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func nearby(a) -> Dictionary:
	var closest := {}
	var dist := 2.01
	for obj in drop_list:
		var d:float = a.global_position.distance_to(obj.pos)
		if d<dist and can_take(a,obj.pos):
			closest = obj
			dist = d
	return closest

func pickup(a) -> bool:
	if not a.alive or a.interaction!="" or a.slot==4: return false
	if not practice() and not planted and carrier==null and a.team==attacking and can_take(a,bomb):
		_carry(a)
		if a==me: note("已拾取相位核心")
		return true
	var item := nearby(a)
	if item.is_empty(): return false
	var idx := 0 if item.id>=5 else 1
	if a.inventory[idx]>=0: _drop(a,idx,.64)
	_issue(a,idx,item.id,item.ammo,item.reserve)
	drop_list.erase(item)
	item.model.queue_free()
	return true
