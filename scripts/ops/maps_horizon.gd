extends RefCounted
## Static silhouettes outside the playable boundary do not need shadow passes.
## Keep large forms legible from the street, detailed ones near the railings.
const Kit = preload("res://scripts/ops/maps_mesh.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const NIGHT := Color("152841")
const GLINT := Color("7affff")
const SHELL := Color("ffe4d0")
const BEACON := Color("ff4933")
const AMBER := Color("ffb037")
var rng := RandomNumberGenerator.new()
var mesh := Kit.new()

func fit(parent: Node,finish: Material,level: int) -> void:
	rng.seed = 6011
	match level:
		0: _port()
		1: _array()
		2: _floe()
	mesh.install(parent,finish,"Horizon").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _port() -> void:
	# Skyline in two depth planes with open shipping channels at the west.
	for i in 52:
		var angle := TAU*i/52.
		var v := -Z.rotated(Y,angle)
		var far_tower := i%2 == 1
		if v.x < -.66 and far_tower: continue
		var p := v*(152. if far_tower else 94.)
		var w := rng.randf_range(8.,18.)
		var h := rng.randf_range(20.,61.)*(1.4 if far_tower else .86)
		if v.x<-.62: h *= .57
		var ink := Color("254261").lerp(Color("536790"),rng.randf())
		var trim := [Color("ff8569"),GLINT,Color("9699ff")][i%3] as Color
		mesh.facing(p,-v)
		mesh.box(Y*(h*.5-2.),Vector3(w,h+4.,w*.82),ink,8)
		mesh.box(Y*(h+.07),Vector3(w+.42,.34,w*.82+.31),NIGHT)
		if i%3 == 0:
			mesh.box(Y*(h+1.5),Vector3(w*.72,3.,w*.56),ink,8)
			mesh.beam(Y*h,Y*(h+9.5),.38,NIGHT)
			mesh.beam(Y*(h+9.5),Y*(h+10.),.41,BEACON,4)
		for sign in [-1.,1.]:
			var edge := Vector3(sign*(w*.5-.27),h,w*.41+.1)
			mesh.beam(edge-Y*h*.56,edge,.41,NIGHT)
			mesh.beam(edge-Y*h*.36+Z*.24,edge+Z*.24,.16,trim,4)
		mesh.box(Y*(h-.95),Vector3(w+.16,.27,w*.82+.18),trim,4)
		mesh.reset()
	# Ship-to-shore gantries and fully suspended spreaders.
	for loc: Vector3 in [Vector3(-47,0,23),Vector3(-46,0,-20),Vector3(48,0,-11),Vector3(28,0,51)]:
		mesh.facing(loc,X if loc.x<0 else -X)
		for s in [-1.,1.]:
			var joint := Vector3(-3.*s,16.,0.)
			mesh.beam(Vector3(-6.*s,-1,0),joint,1.25,BEACON)
			mesh.beam(joint,joint+Y*8.,.67,BEACON)
			mesh.beam(joint+Y*8.,Vector3(-19.*s,16.,0),.12,NIGHT)
			mesh.beam(joint+Y*8.,Vector3(-15.*s,16.,0),.11,NIGHT)
			mesh.beam(joint+Y*8.,Vector3(11.*s,16.,0),.11,NIGHT)
			mesh.beam(joint+Y*8.,joint+Y*8.32,.3,BEACON,4)
			mesh.beam(Vector3(10+s,16,0),Vector3(10+s,9,0),.08,NIGHT)
		mesh.box(Y*16.,Vector3(40,1.14,1.56),BEACON)
		mesh.box(Y*15.35,Vector3(39,.18,1.6),NIGHT)
		mesh.box(Vector3(-7.,17.35,0.),Vector3(5.,1.87,2.1),SHELL)
		mesh.box(Vector3(1.8,15.,0.),Vector3(2.42,2.76,2.2),NIGHT,8)
		mesh.box(Vector3(10,8.7,0),Vector3(3.7,.6,1.5),AMBER)
		mesh.box(Vector3(10,7.25,0),Vector3(5.9,2.37,1.75),Color("278d87"))
		mesh.reset()
	# Elevated tram viaduct passes behind the northern buildings.
	for i in 9:
		var p := Vector3((i-4)*16,0,-46.)
		mesh.box(p+Y*4,Vector3(1.42,11.,1.42),NIGHT)
		mesh.box(p+Y*9,Vector3(16,1.25,3.64),NIGHT)
		mesh.face(p+Vector3(0,9,1.84),X*8,Y*.1,GLINT,4)
		if i in [3,4,5]:
			mesh.box(p+Y*11.,Vector3(15.7,2.8,3.),SHELL)
			mesh.face(p+Vector3(0,11.26,1.51),X*7.85,Y*.67,NIGHT,3)
			mesh.face(p+Vector3(0,10.18,1.51),X*7.85,Y*.24,BEACON)
	for i in 13:
		var p := Vector3(-37 if i%2==0 else 37,0,i*6-36)
		_palm(p,rng.randf_range(5.,9.))

func _palm(p: Vector3,h: float) -> void:
	var root := p-Y*1.3
	var crown := p+Y*h+X*rng.randf_range(-1.,1.)
	var mid := root.lerp(crown,.46)-X*.42
	mesh.round_pipe(root,mid,.29,Color("765338"),6,2,.66)
	mesh.round_pipe(mid,crown,.2,Color("876b4e"),6,2,.65)
	for i in 13:
		var d := X.rotated(Y,i*2.3999)
		var height := rng.randf_range(.7,2.4)
		var length := rng.randf_range(1.8,3.8)
		var prev := crown
		for j in 4:
			var t := (j+1)*.25
			var end := crown+d*length*t+Y*(height*2.6*t-3.94*t*t)
			var w := d.cross(Y)*(.16 if j==3 else .46)
			var dark := Color("1a635a").lerp(Color("859747"),rng.randf()*.47)
			mesh.quad(prev,end,end-w,prev-w-Y*.18,dark)
			mesh.quad(prev+w-Y*.18,end+w,end,prev,dark.lightened(.12))
			prev=end

func _array() -> void:
	for i in 30:
		var p := -Z.rotated(Y,TAU*i/30.)*rng.randf_range(75,103)
		var width := rng.randf_range(12.,24.)
		var h := rng.randf_range(13.,37.)
		var base := p-Y*6
		for j in 4:
			var top: Vector3 = base+Y*h*[.52,.31,.045,.125][j]
			var tint := Color("b9613b").lerp(Color("ffbd77"),rng.randf_range(.14,.75))
			mesh.round_pipe(base,top,width,tint,7,2,.82)
			base=top
			width*=.91
	# Solar concentrator pylons, truss collars and white-hot collectors.
	for i in 5:
		var p := -Z.rotated(Y,i*TAU*.2+.51)*63.
		mesh.round_pipe(p-Y*4,p+Y*26,4.2,SHELL,9,2,.36)
		mesh.round_pipe(p+Y*26,p+Y*35,1.62,NIGHT,9)
		mesh.round_pipe(p+Y*27,p+Y*34,1.69,Color("ffdfa1"),9,4)
		for y in [25.,26.,35.,36.]:
			mesh.round_pipe(p+Y*y,p+Y*(y+.32),2.35,NIGHT,9)
	for j in 40:
		var p := -Z.rotated(Y,j*TAU/40.)*56.
		var h := rng.randf_range(4.,8.)
		mesh.beam(p-Y*3,p+Y*h,.46,NIGHT)
		mesh.facing(p+Y*h,-p.normalized())
		mesh.box(Vector3.ZERO,Vector3(6.,4.,.27),Color("3e80a2"),3,Basis(X,.72))
		mesh.reset()
	for j in 9:
		_palm(Vector3((j%2*2-1)*39,0,j*9-36),rng.randf_range(4.,6.8))

func _floe() -> void:
	# Faceted ice cliffs built from irregular contour lines.
	for ring in 2:
		var previous := []
		var radius := 62. if ring==0 else 121.
		for i in 97:
			var d := -Z.rotated(Y,TAU*i/96.)
			var h := radius*(rng.randf_range(.04,.21) if ring==0 else rng.randf_range(.12,.54))
			var edge := [d*radius*.91-Y*5,d*radius+Y*(h*.51),d*radius*1.09+Y*(h*.85),d*radius*1.17+Y*h]
			if i>0:
				for j in 3:
					var ice := Color("698aab").lerp(Color("eefaff"),j*.35+rng.randf()*.21)
					mesh.quad(edge[j],edge[j+1],previous[j+1],previous[j],ice)
			previous = edge
	for i in 7:
		var p := -Z.rotated(Y,i*TAU/7.+.39)*58.
		var hub := p+Y*rng.randf_range(16.,27.)
		mesh.round_pipe(p-Y*4.,hub,.94,SHELL,9,2,.44)
		mesh.round_pipe(hub-Z*.55,hub+Z*1.44,.88,NIGHT,8)
		for j in 3:
			var dir := Y.rotated(Z,i*2.1+j*TAU/3.)
			var core := hub+Z*1.44
			mesh.round_pipe(core,core+dir*10.,.48,SHELL,5,2,.25)
			mesh.beam(core+dir*9.6,core+dir*10.81,.23,BEACON)
	for i in 30:
		var p := Vector3((i%2*2-1)*rng.randf_range(36.,46.),0,i*2.7-40)
		var h := rng.randf_range(3.7,10.)
		mesh.beam(p-Y*2,p+Y*h,.21,NIGHT)
		for j in 4:
			var base := p+Y*h*(.15+j*.19)
			mesh.round_pipe(base,base+Y*h*.34,h*(.24-j*.048),Color("235565"),6,2,.035)
			mesh.round_pipe(base+Y*.34,base+Y*h*.34,h*(.215-j*.044),Color("cedfec"),6,2,.03)
