extends Control
## A north-up orientation map, scaled from the same metre grid as the GLB.
const PLACES := {
	"五人制足球":Vector3(0,0,1.25), "一对一排球":Vector3(24,0,1.60),
	"观景栈桥":Vector3(6,0,-48), "西港货运区":Vector3(-65,0,30),
	"滨海商业街":Vector3(88,0,0), "中央公园":Vector3(6,0,37),
	"露天剧场":Vector3(6,0,121),
}
const WHITE := Color("e4f6f4")
const HIGHLIGHT := Color("ffd58a")
const ROAD := Color("192e3a")
var game: Node
var _photo: ImageTexture
var _targets := {}
var _s := 1.0
var _origin: Vector2

static func open(host: Node) -> void:
	var ui: Node = host.ui
	ui._clear_page("park_guide")
	var shell: VBoxContainer = ui._shell("海港导览", "HARBOR PARK     /     上北下南      ·      点击目的地，在视野右上角查看方向和直线距离")
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation",24)
	shell.add_child(row)
	var chart := new()
	chart.name = "HarborDirectory"
	chart.game = host
	chart.clip_contents = true
	chart._photo = ImageTexture.create_from_image(Image.load_from_file("res://assets/screens/chart.jpg"))
	chart.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(chart)
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size.x = 340
	sidebar.add_theme_constant_override("separation",10)
	row.add_child(sidebar)
	sidebar.add_child(ui._label("选择目的地",22))
	for place in PLACES:
		var distance: int = roundi(host.player.global_position.distance_to(PLACES[place]))
		var button: Button = ui._local_button("%02d    %s      %d m" % [PLACES.keys().find(place)+1,place,distance],func():
			host.gates.destination = place
			ui.show_game())
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 48
		if host.gates.destination == place: button.add_theme_color_override("font_color",HIGHLIGHT)
		sidebar.add_child(button)
	sidebar.add_child(ui._local_button("清除导航",func():
		host.gates.destination = ""
		ui.show_game()))
	sidebar.add_child(ui._label("球场中线有发光的参赛点。\n走进光圈，单击左键或按 E 开赛。",16,ui.ACCENT))
	shell.add_child(ui._label("M 或 Esc 收起导览     ·     F6 打开小剧场     ·     沙盒内按 V 切换视角",15,ui.MUTED))

func _pt(x:float,z:float) -> Vector2:
	return _origin+Vector2(x,z)*_s

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse: return
	mouse_default_cursor_shape = CURSOR_ARROW
	for place in _targets:
		if not _targets[place].has_point(event.position): continue
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			accept_event()
			game.gates.destination = place
			game.ui.show_game()
		return

func _draw() -> void:
	if not is_instance_valid(game): return
	_s = minf(size.x/309, size.y/239)
	_origin = size*0.5-Vector2(6,48)*_s
	# The orthographic camera in capture_park.gd covers 239 metres vertically.
	var extent := Vector2(1.6,1.0)*239.0*_s
	draw_rect(Rect2(Vector2.ZERO,size),ROAD)
	draw_texture_rect(_photo,Rect2((size-extent)*0.5,extent),false,Color(0.83,0.87,0.9))
	var font := get_theme_default_font()
	draw_rect(Rect2(13,12,96,34),ROAD)
	draw_string(font,Vector2(24,36),"北 ↑     N",HORIZONTAL_ALIGNMENT_LEFT,-1,17,WHITE)
	_targets.clear()
	for n in PLACES.size():
		var place: String = PLACES.keys()[n]
		var pos: Vector3 = PLACES[place]
		var v := _pt(pos.x,pos.z)
		var c := HIGHLIGHT if game.gates.destination == place else WHITE
		var w := font.get_string_size(place,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+15
		var left := n == 0
		var x := v.x - w - 12 if left else v.x + 12
		var caption := Rect2(x,v.y-15,w,30)
		draw_rect(caption,ROAD)
		draw_string(font,caption.position+Vector2(0,21),place,HORIZONTAL_ALIGNMENT_CENTER,w,16,c)
		draw_circle(v,17,ROAD,true,-1,true)
		draw_circle(v,14,c,true,-1,true)
		draw_string(font,v+Vector2(-14,6),str(n+1),HORIZONTAL_ALIGNMENT_CENTER,28,17,ROAD)
		_targets[place] = caption.merge(Rect2(v-Vector2.ONE*16,Vector2.ONE*32))
	var player: Node3D = game.player
	var at := _pt(player.global_position.x,player.global_position.z)
	var front := Vector2.UP.rotated(-player.rotation.y)
	draw_circle(at,9,ROAD)
	draw_circle(at,6,HIGHLIGHT)
	draw_line(at,at+front*18,HIGHLIGHT,3,true)
	draw_rect(Rect2(13,size.y-45,124,34),ROAD)
	draw_string(font,Vector2(22,size.y-21),"●  你的位置",HORIZONTAL_ALIGNMENT_LEFT,-1,16,HIGHLIGHT)

