extends Node3D
## Visual beacons have no physics bodies. Proximity is evaluated only while
## walking in the actual park, never in playbacks or in the match viewport.
const COURTS := {"futsal": Vector3(0,0,1.25), "volleyball":Vector3(24,0,1.60)}
const TITLES := {"futsal":"五人制足球","volleyball":"一对一排球"}
const PALETTE := {"futsal":Color("ffba42"), "volleyball":Color("4bf6ff")}
const RADIUS := 1.82
const GLOW := """
shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never;
uniform vec3 tint : source_color;
void fragment(){
	float d = length(UV*2.0-1.0);
	float rim = 1.0 - smoothstep(0.0, 0.030, abs(d-0.901));
	float halo = pow(max(0.0, 1.0-d),2.0);
	float sweep = smoothstep(0.96,1.0,cos(atan(UV.y-0.5,UV.x-0.5)*3.0 + TIME*1.8));
	float band = step(0.79,d) * (1.0-step(0.84,d)) * sweep;
	ALBEDO = tint * (0.65 + halo * 0.7 + band) + vec3(0.16)*rim;
	ALPHA = min(1.0, 0.92*rim + band + halo + 0.42*pow(max(0.0,1.0-abs(d-0.9)*4.0),2.0));
}
"""
var game: Node
var gates := {}
var age := 0.0
var destination := ""
var _hint: Label

func setup(host: Node) -> void:
	game = host
	name = "HarborGates"
	add_to_group("harbor_gates")
	for kind in COURTS: _build(kind)
	_hint = game.ui._label("M   海港地图",16,Color.WHITE)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_hint.offset_top = 24
	_hint.offset_left = -360
	_hint.offset_right = -28
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_constant_override("outline_size",6)
	_hint.add_theme_color_override("font_outline_color",Color(0.02,0.08,0.10,0.82))
	game.ui._hud.add_child(_hint)

func _exit_tree() -> void:
	if is_instance_valid(_hint): _hint.queue_free()

func _build(kind: String) -> void:
	var marker := Node3D.new()
	add_child(marker)
	marker.global_position = COURTS[kind]
	var color: Color = PALETTE[kind]
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = GLOW
	mat.set_shader_parameter("tint",color)
	var ring := MeshInstance3D.new()
	var disk := PlaneMesh.new()
	disk.size = Vector2.ONE * RADIUS * 2.18
	ring.mesh = disk
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.036
	marker.add_child(ring)
	var focus := Node3D.new()
	marker.add_child(focus)
	var ball = preload("res://scripts/sport_ball.gd").new()
	focus.add_child(ball)
	ball.setup(kind=="volleyball")
	ball._shadow.hide()
	ball.scale = Vector3.ONE*2.45
	var halo := Sprite3D.new()
	var tex := GradientTexture2D.new()
	tex.gradient = Gradient.new()
	tex.gradient.colors = PackedColorArray([color,Color(color,0)])
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5,0.5)
	tex.fill_to = Vector2(1,0.5)
	halo.texture = tex
	halo.pixel_size = 0.026
	halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	halo.shaded = false
	halo.modulate = Color(1,1,1,0.76)
	focus.add_child(halo)
	var label := Label3D.new()
	label.font = game.ui._root.theme.default_font
	label.text = TITLES[kind]
	label.modulate = color
	label.outline_modulate = Color("0e2931")
	label.outline_size = 10
	label.font_size = 48
	label.pixel_size = 0.0052
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 0.53
	focus.add_child(label)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 2.8
	light.light_energy = 2.15
	light.position.y = 0.42
	marker.add_child(light)
	gates[kind] = {"marker":marker,"focus":focus,"ball":ball,"ring":ring,"label":label}

func nearby() -> String:
	if not visible or not game.playing or game.is_riding() or game.ui.is_open(): return ""
	if game.placing or game.player.orbiting or is_instance_valid(game.grabbed): return ""
	for kind in COURTS:
		var d:Vector3 = game.player.global_position - COURTS[kind]
		if absf(d.y)<1.22 and d.x*d.x + d.z*d.z <= RADIUS*RADIUS: return kind
	return ""

func _process(delta: float) -> void:
	if not visible or not is_instance_valid(game): return
	age += delta
	var player: Node3D = game.player
	for kind in gates:
		var gate: Dictionary = gates[kind]
		var dist: float = gate.marker.global_position.distance_to(player.global_position)
		gate.marker.visible = dist < 82.0
		if dist > 82.0: continue
		gate.focus.position.y = 1.2 + 0.095*sin(age*2.35)
		gate.focus.visible = dist > 2.0
		gate.ball.rotation.y = age * 0.7
		gate.ring.scale = Vector3.ONE*(1.0+0.018*sin(age*3.4))
		gate.label.pixel_size = clampf(dist*0.00052,0.0048,0.016)
	_hint.text = "M   海港地图"
	if destination.is_empty(): return
	var offset:Vector3 = preload("res://scripts/park_guide.gd").PLACES[destination] - player.global_position
	offset.y = 0
	if offset.length() < 1.8:
		game.ui.toast("已到达 · " + destination)
		destination = ""
		return
	var local := player.global_basis.inverse() * offset
	var arrows := ["↑","↗","→","↘","↓","↙","←","↖"]
	var arrow: String = arrows[posmod(roundi(atan2(local.x,-local.z)/(PI*0.25)),8)]
	_hint.text = "%s  %s  %d m     M 地图" % [arrow,destination,ceili(offset.length())]

