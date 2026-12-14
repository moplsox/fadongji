extends RefCounted
## A shared clock keeps conversations and a live rally paused with the sandbox.
const Court = preload("res://scripts/volley_court.gd")
const TOPICS := [
	["你觉得我今天的发型怎么样？", "很有层次", "有点危险", "风一吹就能起飞！", "没事，我买了头盔险。"],
	["刚才那个箱子是不是自己动了？", "我推的", "它在散步", "那就好，我差点跟它打招呼。", "那它比我还缺锻炼。"],
	["要是拍电影，你想演什么？", "主角", "路边的树", "行！片酬是两根薯条。", "别动，导演说你演得真像！"],
	["你知道排球为什么不来上班吗？", "请假了", "猜不到", "它说自己压力太大。", "天天被人拍，想休个假。"]
]
const BANTER := [
	["你今天走了多少步？", "三千。两千步在找路。"],
	["你说海边的风有多大？", "我刚追了帽子半小时。"],
	["下场戏轮到谁演箱子？", "先问问箱子的档期。"],
	["要不要再来两球？", "等我把鞋带系紧！"]
]

var service: Node3D
var game: Node
var speaker: CharacterBody3D
var topic := 0
var answered := false
var court: Node3D
var ambient_in := 2.8
var exchange := 0
var actor_index := 0
var next_turn := 0.0
var first: CharacterBody3D
var second: CharacterBody3D

func setup(system: Node3D) -> void:
	service = system
	game = system.game

func reset() -> void:
	_end_chat()
	_end_rally()
	_end_exchange()
	ambient_in = 2.8
	exchange = 0
	game.player.set_meta("volley_time", 0.0)

func _alive(actor: CharacterBody3D) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and actor.hp > 0

func _available(actor: CharacterBody3D) -> bool:
	return _alive(actor) and actor.reaction <= 0 and actor.swing <= 0 and not is_instance_valid(actor.aim_for)

func _nearby() -> CharacterBody3D:
	var player: CharacterBody3D = game.player
	var forward := -player.global_basis.z
	var best: CharacterBody3D
	var ranking := INF
	for actor in service.get_children():
		if not _available(actor): continue
		var offset: Vector3 = actor.global_position - player.global_position
		if absf(offset.y) > 1.5 or offset.length() > 5.0: continue
		offset.y = 0.0
		var angle := forward.dot(offset.normalized())
		if angle < 0.38 and offset.length() > 1.3: continue
		var score := offset.length() + (1.0 - angle) * 5.0
		if score < ranking and actor._line_clear(player):
			ranking = score
			best = actor
	return best

func _end_chat() -> void:
	if _alive(speaker): speaker.end_activity()
	speaker = null
	answered = false

func _end_rally() -> void:
	if is_instance_valid(court):
		court.finish()
		court.queue_free()
	court = null

func _end_exchange() -> void:
	if _alive(first): first.end_activity()
	if _alive(second): second.end_activity()
	first = null
	second = null
	next_turn = 0.0

func interrupt(actor: CharacterBody3D) -> void:
	if speaker == actor: _end_chat()
	if first == actor or second == actor: _end_exchange()
	if is_instance_valid(court) and court.includes(actor): _end_rally()

func hint() -> String:
	if game.placing or is_instance_valid(game.grabbed) or game.is_riding(): return ""
	if is_instance_valid(court) and court.player_match:
		return court.hint()
	if _alive(speaker):
		var line: String = speaker.speech.text + "\n"
		if answered: return line + "J 再聊聊    ·    E 告别    ·    B 打排球"
		return line + "J %s    ·    K %s    ·    E 告别" % [TOPICS[topic][1], TOPICS[topic][2]]
	if game.melee.equipped(): return ""
	if _nearby(): return "E 聊天    ·    B 打排球"
	return ""

func handle_input(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo: return false
	if game.ui.is_open() or game.is_riding() or game.placing or is_instance_valid(game.grabbed): return false
	var key: int = event.physical_keycode
	if key not in [KEY_E, KEY_B, KEY_J, KEY_K]: return false
	if is_instance_valid(court) and court.player_match:
		if key == KEY_B:
			game.ui.toast("回合结束 · 成功回球 %d 次" % court.returns)
			_end_rally()
		elif key == KEY_E:
			court.return_ball()
		return key in [KEY_E, KEY_B]
	if _alive(speaker):
		if key == KEY_E:
			_end_chat()
		elif key == KEY_B:
			_start_rally(speaker)
		elif answered:
			topic = (topic + 1) % TOPICS.size()
			_ask()
		else:
			answered = true
			var response: String = TOPICS[topic][3 if key == KEY_J else 4]
			speaker.perform("talk", game.player.global_position, 6.0, response)
		return true
	if key != KEY_E and key != KEY_B: return false
	var actor := _nearby()
	if not actor: return false
	interrupt(actor)
	if key == KEY_B:
		_start_rally(actor)
	else:
		speaker = actor
		topic = (topic + 1) % TOPICS.size()
		_ask()
	return true

func _ask() -> void:
	answered = false
	speaker.perform("talk", game.player.global_position, 15.0, TOPICS[topic][0])

func _start_rally(actor: CharacterBody3D, partner: CharacterBody3D = null) -> bool:
	var match_court := Court.new()
	game.map_root.add_child(match_court)
	if not match_court.prepare(game, actor, partner):
		match_court.queue_free()
		if not partner: game.ui.toast("请与伙伴相距 2 至 5 米，选一块平坦空地。", true)
		return false
	_end_chat()
	_end_rally()
	court = match_court
	court.start()
	return true

func tick(delta: float) -> void:
	var player: CharacterBody3D = game.player
	var volley_time: float = player.get_meta("volley_time", 0.0)
	if volley_time > 0: player.set_meta("volley_time", maxf(0, volley_time-delta))
	if _alive(speaker):
		if game.is_riding() or speaker.activity_time <= delta or speaker.global_position.distance_to(player.global_position) > 5.7 or not speaker._line_clear(player):
			_end_chat()
		else:
			speaker.face_toward = player.global_position
	if is_instance_valid(court):
		var outcome: String = court.advance(delta)
		if not outcome.is_empty():
			if court.player_match: game.ui.toast(outcome + " · 回球 %d 次" % court.returns)
			_end_rally()
			ambient_in = 3.0
	if next_turn > 0:
		next_turn -= delta
		if not _alive(first) or not _alive(second):
			_end_exchange()
		elif next_turn <= 0:
			second.perform("talk", first.global_position, 2.5, BANTER[exchange % BANTER.size()][1])
			first.perform("idle", second.global_position, 2.5)
			first = null
			second = null
	ambient_in -= delta
	if ambient_in <= 0 and service.get_child_count() > 0:
		ambient_in = 5.2
		_ambient()

func _ambient() -> void:
	# Rotate the starting actor so a large crowd shares the attention budget.
	var actors := service.get_children()
	for step in actors.size():
		actor_index = (actor_index + 1) % actors.size()
		var actor: CharacterBody3D = actors[actor_index]
		if not _available(actor) or actor.activity != "": continue
		for other in actors:
			if actor == other or not _available(other) or other.activity != "": continue
			if actor.global_position.distance_to(other.global_position) > 5.0 or not actor._line_clear(other): continue
			exchange += 1
			if exchange % 2 == 0 and not is_instance_valid(court) and not _alive(speaker):
				if _start_rally(actor, other): return
			first = actor
			second = other
			next_turn = 2.2
			actor.perform("talk", other.global_position, 2.4, BANTER[exchange % BANTER.size()][0])
			other.perform("idle", actor.global_position, 2.4)
			return
		if _inspect_nearby(actor): return

func _inspect_nearby(actor: CharacterBody3D) -> bool:
	var nearest: RigidBody3D
	var distance := 2.4
	for prop in game.props_root.get_children():
		if not prop is RigidBody3D or prop.is_queued_for_deletion(): continue
		var delta: Vector3 = prop.global_position - actor.global_position
		if delta.length() >= distance: continue
		var ray := PhysicsRayQueryParameters3D.create(actor.global_position+Vector3.UP, prop.global_position, 3)
		var hit := actor.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit and hit.collider != prop: continue
		distance = delta.length()
		nearest = prop
	if not nearest: return false
	var look := nearest.global_position
	if nearest == game.grabbed:
		actor.perform("wave", look, 2.6, "再往左一点！")
	elif nearest.get_meta("asset_id","") == "builtin:sphere" and not nearest.freeze and nearest.linear_velocity.length() < 0.3 and distance < 1.45:
		var push := look - actor.global_position
		push.y = 0
		nearest.apply_central_impulse(push.normalized() * nearest.mass * 1.65)
		actor.perform("volley", look, 1.5, "接住啦！")
	else:
		actor.perform("talk", look, 2.3, "这个能搭成小舞台吗？")
	return true
