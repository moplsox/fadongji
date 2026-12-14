extends Control
## Score bug, live ball locator and tactical map with a marked landing point.
const BLUE := Color("73d8ff")
const ORANGE := Color("ff9951")
const PAPER := Color("f3f7f3")
const GOLD := Color("ffdc63")
const INK := Color(0.025,0.069,0.10,0.90)
const LINE := Color(0.77,0.91,0.96,0.56)
var world: Node3D
var compact := false

func _text(at: Vector2, message: String, width: float, font_size := 18, ink := PAPER) -> void:
	draw_string(get_theme_default_font(),at,message,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,ink)

func _draw() -> void:
	if not is_instance_valid(world): return
	var r: Node = world.rules
	var mid := size.x * 0.5
	var time: int = ceili(r.seconds_left) if world.futsal else 0
	var clock := "%02d:%02d" % [time/60,time%60] if world.futsal else "抢七"
	var x := 28.0
	var board_mid := x + 183.0
	draw_rect(Rect2(x,22,366,52),INK)
	draw_rect(Rect2(x,22,6,52),BLUE)
	draw_rect(Rect2(x+360,22,6,52),ORANGE)
	draw_rect(Rect2(board_mid-49,22,98,52),Color("1a3344"))
	_text(Vector2(x+10,55),"蓝队",68,18,BLUE)
	_text(Vector2(x+76,59),str(r.score.x),51,30)
	_text(Vector2(board_mid-49,55),clock,98,20,GOLD if time<30 and world.futsal else PAPER)
	_text(Vector2(x+239,59),str(r.score.y),51,30)
	_text(Vector2(x+288,55),"橙队",68,18,ORANGE)
	var note: String = r.notice if r.notice else r.phase
	if world.futsal and r.charging:
		draw_rect(Rect2(board_mid-96,86,192,10),INK)
		draw_rect(Rect2(board_mid-94,88,188*r.charge,6),GOLD if r.charge > 0.7 else BLUE)
	elif note:
		var width := maxf(132, get_theme_default_font().get_string_size(note,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+34)
		draw_rect(Rect2(board_mid-width/2,74,width,34),Color(0.03,0.09,0.11,0.81))
		_text(Vector2(board_mid-width/2,97),note,width,17)
	_locate_ball()
	if compact: return
	_radar(Vector2(size.x-108,149))
	var basic := "WASD 移动    Shift 跑    C 按住跟球    V 视角    Tab 精简    Esc 暂停"
	var tip := "左键 / E 发球或接球     右键 轻吊     空格起跳 ＋ 左键 扣球"
	if world.futsal:
		tip = "左键蓄力，松开射门     右键 / E 传球     鼠标控制方向" if r.possession == 0 else "E 向队友要球     F 近身抢断     跑向自由球自动接球"
	draw_rect(Rect2(mid-316,size.y-92,632,74),INK)
	draw_rect(Rect2(mid-316,size.y-92,4,74),BLUE)
	_text(Vector2(mid-316,size.y-62),tip,632,19)
	_text(Vector2(mid-316,size.y-34),basic,632,15,Color("b0c7d3"))

func _locate_ball() -> void:
	var camera:Camera3D = world.player.camera
	var ball: Vector3 = world.cast.ball.global_position
	if not camera.is_position_behind(ball):
		var pt := camera.unproject_position(ball) * size / Vector2(camera.get_viewport().size)
		if Rect2(Vector2(14,115),size-Vector2(28,145)).has_point(pt):
			if camera.global_position.distance_to(ball)>10:
				var at := pt-Vector2(0,18)
				draw_colored_polygon(PackedVector2Array([at+Vector2(-5,-5),at+Vector2(5,-5),at+Vector2(0,2)]),GOLD)
			return
	var local := camera.to_local(ball)
	var v := Vector2(local.x, -local.y if local.z < 0 else maxf(0.25,local.z)).normalized()
	var radius := minf((size.x*0.5-42)/maxf(absf(v.x),0.01),(size.y*0.5-144)/maxf(absf(v.y),0.01))
	var center := size*0.5+radius*v
	var side := v.orthogonal()
	draw_circle(center,17,INK)
	draw_colored_polygon(PackedVector2Array([center+v*10,center-v*7+side*8,center-v*7-side*8]),GOLD)

func _radar(center: Vector2) -> void:
	var scale_m := 5.0 if world.futsal else 10.0
	var area := Vector2(100 if world.futsal else 90,180)
	var origin := center-area*0.5
	draw_rect(Rect2(origin-Vector2(15,15),area+Vector2(30,30)),Color(0.025,0.069,0.10,0.72))
	draw_rect(Rect2(origin,area),LINE,false,1.5)
	draw_line(center-Vector2(area.x*0.5,0),center+Vector2(area.x*0.5,0),LINE,1.5)
	if world.futsal:
		draw_arc(center,15,0,TAU,48,LINE,1.2,true)
		draw_line(center-Vector2(8,90),center+Vector2(8,-90),ORANGE,4)
		draw_line(center-Vector2(8,-90),center+Vector2(8,90),BLUE,4)
	var offset := Vector2.ZERO if world.futsal else Vector2(24,0)
	if not world.futsal and world.rules.last_touch == 1 and world.rules._impact.visible:
		var target: Vector3 = world.rules.landing
		var aim := center + (Vector2(target.x,target.z)-offset)*scale_m
		draw_circle(aim,12,Color(1,0.82,0.26,0.24))
		draw_circle(aim,10,Color("64ffad") if world.rules.can_strike() else GOLD,false,2.4,true)
	var runners: Array = world.cast.runners
	for i in runners.size():
		var p: Vector3 = runners[i].global_position
		var at := center + (Vector2(p.x,p.z)-offset)*scale_m
		if i == 0:
			var front := Vector2.UP.rotated(-world.player.rotation.y)
			draw_line(at,at+front*14,PAPER,2,true)
			draw_circle(at,8,PAPER,false,2,true)
		draw_circle(at,4.5,BLUE if i < (5 if world.futsal else 1) else ORANGE,true,-1,true)
	var ball: Vector3 = world.cast.ball.global_position
	var point := center + (Vector2(ball.x,ball.z)-offset)*scale_m
	draw_circle(point,5,INK)
	draw_circle(point,3.7,GOLD,true,-1,true)

