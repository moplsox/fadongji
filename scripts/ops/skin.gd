extends Node3D
## Imported suits share the sandbox retargeter, but never alter competitive hit volumes.
var host
var asset:String
var hero:int
var ally:bool
var avatar
var backup
var weapon
var weapon_id := -1

func _ready() -> void:
	avatar = preload("res://scripts/player_avatar.gd").new()
	add_child(avatar)
	avatar.setup(host)
	if not avatar.set_model(asset):
		avatar.queue_free()
		backup = preload("res://scripts/ops/heroes.gd").new()
		add_child(backup)
		backup.setup(hero,ally)
	else:
		avatar.scale = Vector3.ONE*(1.8/1.7)

func pose(dt:float, actor) -> void:
	if backup:
		backup.pose(dt,actor)
		return
	if not avatar: return
	if not actor:
		avatar.rig.play_state("idle")
		avatar.rig.player.advance(dt)
		return
	rotation.x = 1.52*smoothstep(0.,.56,actor.dead_time) if not actor.alive else 0.
	avatar.pose_combat(dt,Vector2(actor.velocity.x,actor.velocity.z).length(),actor.crouched,not actor.grounded,actor.firing>0)
	if weapon_id != actor.gun.id:
		weapon_id = actor.gun.id
		if weapon: weapon.queue_free()
		weapon = preload("res://scripts/ops/arms_catalog.gd").build(weapon_id,true)
		avatar.rig.add_child(weapon)
	var grip:Vector3 = (avatar._joint("arm_r")+avatar._joint("arm_l"))*.5+Vector3(-.12,-.16,.22)
	var dir := Vector3(.2,sin(actor.pitch),cos(actor.pitch)).normalized()
	avatar._reach("r",grip)
	avatar._reach("l",grip+dir*.21-Vector3.UP*.055)
	weapon.transform = Transform3D(Basis.looking_at(dir),grip)
