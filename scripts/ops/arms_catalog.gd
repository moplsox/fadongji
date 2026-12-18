extends "res://scripts/ops/arms_mesh.gd"
## Gunmetal atelier. Origins coincide with the shooting palm.
## Length from palm to muzzle, receiver width, finish, secondary, safety stripe,
## upper receiver style, stock style, magazine family, optic family.
const DESIGN := [
	[171,36,"667389","d9e0e6","63f4e5",0,0,0,0], # P9
	[305,32,"373c53","a6b8d2","bf81ff",1,0,0,0], # Whisper
	[246,44,"78574a","e0cda8","ff9c3b",2,0,0,0], # Judge
	[206,41,"294769","9acabf","ff674e",3,0,0,0], # Twinburst
	[128,49,"745642","de7c47","ffdd7a",4,0,0,0], # Pocket
	[329,54,"246164","bed9d1","6ff9ba",1,1,1,1], # Vector S
	[387,49,"414c74","b6cade","ff7284",3,2,2,1], # Tempest
	[534,58,"894435","dac7a3","ffa948",4,0,2,0], # Breaker
	[457,69,"494363","c6b4ec","66fdff",2,3,3,2], # Cyclone
	[522,54,"273449","d6593c","ffcd71",0,0,2,1], # AR-27
	[589,52,"21606a","d3e4e1","4ff5e3",1,2,1,2], # Eclipse
	[558,57,"625e46","dad2b7","ffbe52",2,3,2,3], # Sentinel
	[438,52,"633755","e9a8a8","e2ff5c",3,1,2,1], # Raptor
	[665,49,"246084","9dcbe2","ffe77c",1,1,1,3], # Falcon
	[754,63,"554434","f0b647","8dffed",4,0,4,4], # Titan
	[682,52,"544976","e7e1fa","fc8999",3,3,2,3], # Horizon
	[559,70,"365848","bac18f","ffcc65",2,0,3,1], # Hammer
	[628,77,"304469","d58b37","84e6f7",4,2,5,2], # Leviathan
	[260,32,"1e445c","cfecfa","5bffee",0,0,0,0],
	[215,77,"204452","e37a49","79ffea",0,0,0,0],
	[447,60,"20587c","c5e6ff","62fff0",3,1,4,2]
]
const GRAPHITE := Color("202637")
const EDGE := Color("4b596d")
const BLACK := Color("0c1320")
const METAL := Color("92a1b7")
const BRASS := Color("fac37e")
const DARK := Color("171e2d")
const SIDE := Basis(Vector3.UP,PI/2)
const TOP := Basis(Vector3.RIGHT,PI/2)
static var cache := {}
var id:int
var body:Color
var trim:Color
var light:Color
var w:float
var length:float
var pistol:bool
var style:int
var stock:int
var mag:int
var sight:int
var bore := 75.0
var support := Vector3(0, 43, -290)
var reticle := Vector3.ZERO
var muzzle := Vector3.ZERO

static func build(weapon_id:int, low_detail := false) -> Node3D:
	var custom := preload("res://scripts/ops/gun_skin.gd").build(weapon_id)
	if custom: return custom
	var index := clampi(weapon_id,0,DESIGN.size()-1)
	var key := index*2+int(low_detail)
	if not cache.has(key):
		var tool = load("res://scripts/ops/arms_catalog.gd").new()
		cache[key] = tool.design(index,low_detail)
	var data:Dictionary = cache[key]
	var result := spawn(data.parts,"Armament%02d"%index)
	result.set_meta("support", data.support)
	result.set_meta("reticle", data.reticle)
	result.set_meta("muzzle", data.muzzle)
	return result

func design(index:int, low_detail:bool) -> Dictionary:
	id = index
	compact = low_detail
	var spec:Array = DESIGN[id]
	length = spec[0]
	w = spec[1]
	body = Color(spec[2])
	trim = Color(spec[3])
	light = Color(spec[4])
	accent = light
	style = spec[5]
	stock = spec[6]
	mag = spec[7]
	sight = spec[8]
	pistol = id<5
	if pistol:
		bore = 65
		support = Vector3(-12,4,-36)
	muzzle = Vector3(0,bore,-length)
	begin("Frame")
	match id:
		18: _blade()
		19: _device()
		_:
			_grip()
			if pistol: _handgun()
			else: _long_gun()
			_magazine()
			if not compact: _cartridge()
			_bolt()
			_sights()
			_muzzle()
			begin("Trigger",Vector3(0,40,-41))
			segment(Vector3(0,38,-41),Vector3(0,24,-35),8,8,light)
			segment(Vector3(0,24,-35),Vector3(0,17,-40),7,7,light)
	finish()
	return {"parts":parts, "support":support*0.001,"reticle":reticle*0.001,"muzzle":muzzle*0.001}

func _pin(p: Vector3, dia := 7.0, color := METAL) -> void:
	if compact: return
	barrel(p,dia+2.0,2.0,BLACK,SIDE)
	barrel(p,dia,3.0,color,SIDE,8)
	barrel(p,dia*0.5,3.5,GRAPHITE,SIDE,6)

func _grip() -> void:
	var rake := Basis(Vector3.RIGHT, -0.24)
	block(Vector3(0,-3,0),Vector3(37,123,52),GRAPHITE,10,rake)
	block(Vector3(0,-11,5),Vector3(39,86,43),BLACK,7,rake)
	if not compact:
		for i in 9:
			block(Vector3(0,19-i*8,-i*-2-3),Vector3(40,4,41),EDGE,1,rake)
	block(Vector3(0,-57,13),Vector3(42,12,55),body,4,rake)
	block(Vector3(0,41,-20),Vector3(36,22,97),DARK,6)
	segment(Vector3(0,12,-25),Vector3(0,12,-59),14,7,GRAPHITE,0)
	segment(Vector3(0,11,-58),Vector3(0,42,-72),14,8,GRAPHITE,0)

func _handgun() -> void:
	var frame := length-25.0
	if id == 1: frame = 140
	var bulk := frame+42
	var z := (42-frame)*0.5
	block(Vector3(0,48,z),Vector3(w,25,bulk),body,7)
	if id == 2:
		barrel(Vector3(0,57,-32),74,67,GRAPHITE)
		for i in 6:
			var angle := TAU*i/6
			barrel(Vector3(cos(angle)*32,sin(angle)*32+57,-32),13,45,body)
		block(Vector3(0,66,-135),Vector3(34,52,161),trim,8)
		barrel(Vector3(0,37,-137),15,90,DARK)
	if id == 4:
		for sign_x in [-1,1]:
			barrel(Vector3(17*sign_x,65,-64),35,107,trim)
			barrel(Vector3(17*sign_x,65,-119),28,6,DARK)
	if id == 3:
		block(Vector3(0,39,-124),Vector3(39,21,65),trim,3)
		barrel(Vector3(0,39,-155),15,17,BLACK)
	barrel(Vector3(0,bore,-frame+4),22,45,BLACK)
	block(Vector3(0,40,31),Vector3(32,23,39),GRAPHITE,6)
	for i in [-1,1]:
		_pin(Vector3(i*w/2,47,-17))
		block(Vector3(i*w/2,45,-45),Vector3(6,6,22),light,1.5)
	begin("Slide",Vector3(0,bore,28))
	if id == 2:
		block(Vector3(0,79,18),Vector3(30,28,74),trim,6)
	else:
		loft(Vector3(0,bore+4,0),[[-frame, w-7,25,6],[12-frame,w+2,34,7],[31,w+2,34,7],[44,w-1,23,4]],trim)
		block(Vector3(0,bore+5,z),Vector3(w+3,16,bulk-20),body,4)
		for s in [-1,1]:
			for i in 5:
				block(Vector3((w/2+2)*s,70,24-i*6),Vector3(2.5,20,3),BLACK,0.7,Basis(Vector3.RIGHT,-0.29))
			for i in 3:
				block(Vector3((w/2+2)*s,71,16+i*12-frame),Vector3(2.5,10,7),DARK,1,Basis(Vector3.RIGHT,0.4))
	block(Vector3(0,bore+18,-51),Vector3(26,8,55),DARK,2)
	if not compact:
		for i in 5:
			block(Vector3(0,bore+22,-69+i*9),Vector3(20,1,4),EDGE,1)
		block(Vector3(0,bore+3,44),Vector3(w-9,18,4),GRAPHITE,3)
		barrel(Vector3(0,bore+3,47),11,4,EDGE)
		barrel(Vector3(0,bore+3,49),7,2,BLACK, Basis.IDENTITY,6)
		for s in [-1,1]:
			block(Vector3(s*(w*.5-9),bore+4,46),Vector3(2.5,9,2),light,.7)

func _stock() -> void:
	var end := [243,201,221,266][stock] as int
	var y := 55
	match stock:
		0:
			loft(Vector3(0,y,0),[[52,w-8,45,10],[142,w-4,48,9],[end-28,w,117,12,-33],[end,w,129,15,-36]],body)
			block(Vector3(0,79,134),Vector3(w+2,19,134),GRAPHITE,6)
			block(Vector3(0,47,end-44),Vector3(w+2,19,58),trim,5)
		1:
			for side in [-1,1]:
				barrel(Vector3(side*15,72,126),12,146,EDGE)
			segment(Vector3(0,50,46),Vector3(0,-4,end),27,17,body,0)
			block(Vector3(0,76,167),Vector3(44,18,64),trim,6)
		2:
			block(Vector3(0,56,119),Vector3(31,37,170),GRAPHITE,8)
			loft(Vector3(0,64,0),[[123,39,41,8],[159,50,69,11,-12],[end,50,95,10,-24]],trim)
			block(Vector3(0,84,148),Vector3(47,15,92),body,4)
		3:
			loft(Vector3(0,50,0),[[37,w,83,10],[146,w,94,12],[end,w-7,59,9,15]],body)
			block(Vector3(0,96,158),Vector3(w,19,163),trim,5)
			segment(Vector3(0,7,128),Vector3(0,-17,end),42,25,GRAPHITE,0)
	block(Vector3(0,19,end+5),Vector3(47,127 if stock==0 else 104,20),DARK,7)
	block(Vector3(0,21,end+15),Vector3(41,95,8),EDGE,4)

func _long_gun() -> void:
	_stock()
	var front := 188.0 if style!=3 else 155.0
	var guard := length-78.0
	if sight>=3: guard = length-185.0
	if id == 10: guard = length-175
	if id in [5,6]: support.z = -218
	if id == 7: support.z = -335
	if id in [8,16,17]: support.z = -336
	loft(Vector3.ZERO,[[-front,w-4,79,10,60],[25-front,w+1,97,13,55],[21,w+1,96,14,56],[59,w-4,69,12,63]],body)
	block(Vector3(0,44,-61),Vector3(w+2,15,209),GRAPHITE,4)
	block(Vector3(0,101,-61),Vector3(w-16,12,236),EDGE,3)
	# shoulder plates bridge the breech and hand guard
	for sign_x in [-1,1]:
		var sx:float = sign_x*w*0.5
		var plate := Vector3(sx,67,-52)
		block(plate,Vector3(6,41,162),body.lightened(0.093),2)
		block(Vector3(sx,85,-71),Vector3(8,7,187),trim,2)
		block(Vector3(sx,50,4),Vector3(8,8,50),BLACK,1.8)
		block(Vector3(sx,51,-9),Vector3(9,3,12),light,1)
		_pin(Vector3(sx+4*sign_x,53,-114),6)
		_pin(Vector3(sx+4*sign_x,79,15),6)
		if compact: continue
		for j in 3:
			block(Vector3(sx+sign_x*3,67,-126+10*j),Vector3(2,29,5),light if j==0 else DARK,0.8,Basis(Vector3.RIGHT,0.55))
		_mark(Vector3(sx+sign_x*3,68,-66),sign_x)
	if not compact:
		for i in 3:
			block(Vector3(0,108,13+i*14),Vector3(w-21,6,8),DARK,1)
		for i in 6:
			block(Vector3(0,108,-117-i*7),Vector3(w-25,5,4),GRAPHITE,1)
	var center := -(front+guard)*0.5
	var guard_length := guard-front
	barrel(Vector3(0,bore,-length*0.5),26,length-20,BLACK)
	var skin := trim if style in [1,3] else body
	var g := w if style!=3 else w-4
	loft(Vector3(0,69,0),[[-guard,g-9,50,12], [24-guard,g,67,12],[-front+25,g,79,13]],skin)
	block(Vector3(0,42,center),Vector3(g+2,18,guard_length-7),DARK,6)
	var rack := front-32
	var end := guard-16
	var rails := 7 if compact else int((end-rack)/14)
	if rails>0:
		block(Vector3(0,103,-(end+rack)/2),Vector3(28,9,end-rack),GRAPHITE,2)
		if not compact:
			for j in rails:
				block(Vector3(0,109,-rack-j*14),Vector3(31,6,8),EDGE,2)
	for sign_x in [-1,1]:
		for j in int((guard_length-21)/27):
			block(Vector3(sign_x*g*0.49,77,-front-20-j*27),Vector3(4,12,18),BLACK,1.9,Basis(Vector3.RIGHT,-0.23))
		block(Vector3(sign_x*g*0.48,59,center),Vector3(4,6,guard_length-26),light if id==20 else GRAPHITE,1)
	if id in [7,8]:
		barrel(Vector3(0,39,center-8),31,guard_length+65,BLACK)
		if id==7: begin("Pump",Vector3(0,39,center))
		block(Vector3(0,39,center),Vector3(w,47,131),GRAPHITE,7)
		for j in 8: block(Vector3(0,40,center+48-13*j),Vector3(w+4,51,7),body,2)
		if id==7: begin("Bridge")
	if id in [14,16,17]:
		for sign_x in [-1,1]:
			var begin_leg := Vector3(sign_x*16,44,-guard+21)
			var end_leg := Vector3(sign_x*26,18,-guard+205)
			segment(begin_leg,end_leg,15,15,BLACK)
			block(end_leg,Vector3(20,12,34),GRAPHITE,3)
			_pin(Vector3(sign_x*22,47,-guard+23))
	if id == 20:
		for s in [-1,1]:
			for j in 9:
				block(Vector3(s*35,67,-229-j*15),Vector3(16,47,7),trim,3,Basis(Vector3.RIGHT,0.28))
	block(Vector3(0,91,-guard+10),Vector3(w-7,18,43),body,4)
	block(Vector3(0,78,-guard+7),Vector3(w-2,28,9),trim,4)
	begin("Slide",Vector3(0,72,23))
	block(Vector3(0,67,59),Vector3(w-10,39,15),DARK,7)
	block(Vector3(0,68,66),Vector3(w-19,24,5),EDGE,4)
	block(Vector3(0,68,69),Vector3(w-30,8,3),BLACK,1)
	block(Vector3(0,68,71),Vector3(14,3,2),light,0.8)

func _mark(center: Vector3, side: int) -> void:
	# Machined two-digit arsenal number and witness mark.
	var numbers := [0x3f,0x06,0x5b,0x4f,0x66,0x6d,0x7d,0x07,0x7f,0x6f]
	for j in 2:
		var digit:int = int((id+1)/10.0) if j==0 else (id+1)%10
		var code:int = numbers[digit]
		for i in 7:
			if code & (1<<i):
				var hz := i==0 or i==3 or i==6
				var z := 0.0 if hz else 4.0 if i in [1,2] else -4.0
				var y:float = [8,4,-4,-8,-4,4,0][i]
				var p := center+Vector3(0,y,(z+12*j)*-side)
				block(p, Vector3(1.25,1.7,8.5) if hz else Vector3(1.25,7.5,1.7),trim.lightened(0.17),0.35)

func _magazine() -> void:
	if pistol:
		begin("Magazine",Vector3(0,-57,15))
		var rot := Basis(Vector3.RIGHT,-0.24)
		block(Vector3(0,-10,2),Vector3(28,119,39),EDGE,4,rot)
		block(Vector3(0,-70,16),Vector3(41,14,54),BLACK,3,rot)
		block(Vector3(0,-73,16),Vector3(43,4,53),trim,2,rot)
		return
	var z := -122.0 if stock!=3 else 111.0
	block(Vector3(0,11,z),Vector3(w,36,82),GRAPHITE,6)
	begin("Magazine",Vector3(0,-41,z))
	if mag == 3:
		barrel(Vector3(0,-51,z),127,79,GRAPHITE,SIDE,16)
		barrel(Vector3(0,-51,z),107,87,body,SIDE,16)
		barrel(Vector3(0,-51,z),43,92,BLACK,SIDE)
		barrel(Vector3(0,-51,z),24,95,trim,SIDE)
		for i in 10:
			var a := TAU*i/10
			barrel(Vector3(0,-51+40*sin(a),z+40*cos(a)),9,89,DARK,SIDE,6)
		block(Vector3(0,8,z),Vector3(37,52,52),GRAPHITE,4)
	elif mag == 5:
		block(Vector3(0,-43,z),Vector3(112,123,105),body,12)
		block(Vector3(0,-97,z),Vector3(118,15,111),BLACK,5)
		for j in 5: barrel(Vector3(-50,10,z+j*14-24),11,55,BRASS,SIDE)
	else:
		var xsize:float = [36,32,42,0,53][mag]
		var zsize:float = [45,45,68,0,81][mag]
		var shift := -29.0 if mag==2 else 10.0 if mag==1 else 0.0
		var height:float = [91,146,139,0,77][mag]
		var axis := Basis(Vector3.RIGHT,-PI/2)
		loft(Vector3(0,0,z),[[-height,xsize,zsize,6,-shift],[-height*0.47,xsize,zsize,6,-shift*0.3],[24,xsize-5,zsize-4,6]],GRAPHITE,axis)
		block(Vector3(0,-height,z+shift),Vector3(xsize+5,13,zsize+6),body,5,Basis(Vector3.RIGHT,shift/100))
		for s in [-1,1]:
			for j in 3:
				var z1 := z+(j-1)*zsize*0.25
				var x1:float = s*xsize*0.5
				var a := Vector3(x1,-14,z1)
				var b := Vector3(x1,-height*0.47,z1+shift*0.3)
				var c := Vector3(x1,12-height,z1+shift)
				var color := light if j==0 and id==20 else EDGE
				segment(a,b,3,6,color,0)
				segment(b,c,3,6,color,0)

func _cartridge() -> void:
	var z := -122.0 if stock!=3 else 111.0
	var center := Vector3(0,26,z)
	if pistol: center = Vector3(0,48,-12)
	var base := pivot
	begin("Round",base)
	var size := 18. if id in [4,7,8] else (11. if pistol else 13.)
	var depth := 26. if pistol else 38.
	barrel(center,size,depth,BRASS)
	barrel(center+Vector3(0,0,-depth*.5),size*.86,7,Color("c28254"))
	barrel(center+Vector3(0,0,depth*.5),size*1.07,3,Color("ffeca8"))

func _bolt() -> void:
	begin("Ejection",Vector3(w/2,68,-59))
	block(Vector3(w/2+3,68,-59),Vector3(5,25,67),BLACK,1)
	block(Vector3(w/2+3,53,-59),Vector3(7,4,70),EDGE,1)
	begin("Bolt",Vector3(0,68,-36))
	block(Vector3(w/2+5,69,-59),Vector3(3,20,60),METAL,1)
	if pistol: return
	var side := 1 if sight>=3 else -1
	var p := Vector3(side*(w/2+11),66,-11)
	barrel(p,13,34,EDGE,SIDE)
	if sight>=3:
		segment(p, p+Vector3(33,-28,9),13,13,METAL)
		barrel(p+Vector3(33,-28,9),24,29,BLACK)
	else:
		block(p+Vector3(-13,0,2),Vector3(12,15,34),BLACK,3)
		block(p+Vector3(-19,0,2),Vector3(3,8,18),light,1)

func _ring(p: Vector3, d: float, wall:float, length_z:float, tint:Color) -> void:
	var r := d-2*wall
	var q := length_z/2
	loft(p,[[-q,d,d],[q,d,d],[q,r,r],[-q,r,r],[-q,d,d]],tint,Basis.IDENTITY,20,false)

func _sights() -> void:
	begin("Optic")
	if sight == 0:
		var y := 89 if pistol else 116
		for s in [-1,1]:
			block(Vector3(s*10,y,22),Vector3(9,15,20),DARK,2)
			block(Vector3(s*10,y+2,32),Vector3(4,4,1.8),light,0.8)
		var ze := -length+42 if id!=1 else -127.0
		block(Vector3(0,y-5,ze),Vector3(8,29,20),BLACK,1)
		barrel(Vector3(0,y+4,ze+10),5,3,light)
		reticle = Vector3(0,y+6,22)
		return
	var y:float = [0,142,146,159,163][sight]
	var z := [-1,-47,-55,-48,-38][sight] as int
	reticle = Vector3(0,y,z)
	block(Vector3(0,112,z),Vector3(43,11,96),DARK,3)
	block(Vector3(0,118,z),Vector3(53,8,74),body,3)
	for s in [-1,1]:
		_pin(Vector3(s*27,118,z),6)
	match sight:
		1:
			for s in [-1,1]:
				segment(Vector3(s*22,121,z),Vector3(s*18,157,z),7,21,GRAPHITE,0)
				segment(Vector3(s*18,157,z),Vector3(s*12,164,z),7,21,GRAPHITE,0)
				block(Vector3(s*20,128,z+11),Vector3(4,6,2),light,0.8)
			block(Vector3(0,164,z),Vector3(27,6,21),GRAPHITE,2)
			block(Vector3(0,160,z),Vector3(24,2,20),METAL,1)
		2:
			_ring(reticle,57,7,58,GRAPHITE)
			for s in [-1,1]:
				_ring(reticle+Vector3(0,0,s*27),61,8,8,body)
			_ring(reticle+Vector3(0,0,31),52,1.5,2,light)
			barrel(reticle+Vector3(28,0,0),18,16,DARK,SIDE)
		_:
			var d := 66.0 if sight==4 else 57.0
			_ring(reticle,d,10,216,GRAPHITE)
			for s in [-1,1]:
				block(Vector3(0,125,z+s*33),Vector3(30,19,16),DARK,4)
				var ring := reticle+Vector3(0,0,s*94)
				_ring(ring,d+16,15,63,DARK)
				_ring(ring,d+18,14,8,trim)
				for i in 4:
					_ring(ring+Vector3(0,0,s*(12+5*i)),d+19,12,3,EDGE)
			_ring(reticle+Vector3(0,0,125),d-6,2,4,body.lightened(0.3))
			for i in [-1,1]:
				_ring(reticle+Vector3(0,0,i*34),d+7,6,16,body)
			barrel(reticle+Vector3(0,d/2+4,0),35,23,DARK,TOP)
			barrel(reticle+Vector3(0,d/2+12,0),39,8,trim,TOP)
			barrel(reticle+Vector3(-d/2,0,0),32,25,DARK,SIDE)
			barrel(reticle+Vector3(-d/2-13,0,0),36,9,EDGE,SIDE)

func _muzzle() -> void:
	begin("Muzzle",muzzle)
	if id in [1,10]:
		var d := 38.0 if pistol else 45.0
		barrel(muzzle+Vector3(0,0,79),d,157,DARK)
		for j in 11:
			barrel(muzzle+Vector3(0,0,10+12*j),d+1.5,4,body)
		barrel(muzzle+Vector3(0,0,145),d+3,9,trim)
	elif id==14:
		block(muzzle+Vector3(0,0,45),Vector3(65,47,90),GRAPHITE,8)
		for j in 4:
			block(muzzle+Vector3(0,0,14+18*j),Vector3(66,28,11),BLACK,3)
	elif id==20:
		for s in [-1,1]:
			block(muzzle+Vector3(17*s,0,32),Vector3(12,38,64),trim,5)
			block(muzzle+Vector3(24*s,0,30),Vector3(3,18,51),light,1.5)
	elif pistol:
		barrel(muzzle+Vector3(0,0,14),22,26,DARK)
	else:
		barrel(muzzle+Vector3(0,0,28),35,55,GRAPHITE)
		for i in 3:
			barrel(muzzle+Vector3(0,0,9+i*10),36,6,BLACK)
		barrel(muzzle+Vector3(0,0,56),36,9,body)
	barrel(muzzle,19,2,BLACK)

func _blade() -> void:
	# Held point-forward with a stepped spine and a milled fuller.
	barrel(Vector3(0,4,9),31,134,GRAPHITE)
	for i in 11: barrel(Vector3(0,4,-44+i*11),33,5,body)
	block(Vector3(0,7,-58),Vector3(23,71,12),EDGE,5)
	block(Vector3(0,7,-63),Vector3(21,66,6),light,2)
	loft(Vector3(0,11,0),[[-260,1,2,0.4,-18],[-183,8,45,2],[-88,9,48,2],[-64,11,37,3]],trim)
	loft(Vector3(0,16,0),[[-238,4,3,1,-14],[-172,10,31,2],[-82,12,32,3],[-66,11,26,3]],body)
	block(Vector3(0,17,-133),Vector3(14,3,83),light,1)
	for j in 4: block(Vector3(0,31,-99-j*13),Vector3(11,6,6),BLACK,2)
	muzzle = Vector3(0,-7,-260)
	support = Vector3(-250,20,-120)

func _device() -> void:
	# Retractable tri-core beacon.
	block(Vector3(0,7,0),Vector3(38,89,42),DARK,7)
	block(Vector3(-80,48,-68),Vector3(212,91,187),body,18)
	block(Vector3(-80,53,-68),Vector3(186,86,191),GRAPHITE,13)
	for s in [-1,1]:
		block(Vector3(-80+94*s,51,-63),Vector3(25,106,152),trim,8)
		for j in 6:
			block(Vector3(-80+94*s,104,-94+13*j),Vector3(24,4,6),DARK,1)
	for j in 3:
		var p := Vector3(-80+48*(j-1),85,-66)
		begin("Cell%d"%j,p)
		barrel(p,46,147,BLACK)
		barrel(p,33,151,light)
		barrel(p,25,153,body)
		for k in 7:
			block(p+Vector3(0,24,-48+15*k),Vector3(26,7,7),light,1.5)
	begin("Meter")
	block(Vector3(-80,47,27),Vector3(151,38,9),BLACK,4)
	for j in 9:
		block(Vector3(-80+14*(j-4),47,32),Vector3(9,15,3),EDGE,1.3)
	for j in 9:
		begin("Meter%d"%j)
		block(Vector3(-80+14*(j-4),47,33),Vector3(9,15,3),light,1.3)
	support = Vector3(-168,16,-42)
	muzzle = Vector3(-80,107,-180)
