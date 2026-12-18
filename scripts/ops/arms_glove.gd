extends "res://scripts/ops/arms_mesh.gd"
## Shared glove shapes in grip-local axes. Wrist positions feed sleeve IK.
const DYE = ["b9ff4c","ff6c3e","aa90ff","72dfd3","fdc555","72beff","f791d5","e3a26d"]
const BLACK := Color("101726")
const FABRIC := Color("28344c")
const PATCH := Color("425675")
const SOLE := Color("151e30")
const PEARL := Color("bbc8de")
static var cache := {}
var tint: Color

static func make(hero:int, hand:String) -> Node3D:
	var key := str(hero)+hand
	if not cache.has(key):
		var kit = load("res://scripts/ops/arms_glove.gd").new()
		kit.tint = Color(DYE[clampi(hero,0,7)])
		kit.generate(hand,hero)
		kit.finish()
		cache[key] = kit.parts
	return spawn(cache[key],hand)

func generate(mode:String, hero:int) -> void:
	fabric = true
	accent = tint
	begin("Palm")
	match mode:
		"Grip": _grip(1)
		"Hold": _grip(-1)
		"Cradle": _support()
		"Cast": _gesture()
		"Sleeve": _sleeve(hero)

func _finger(parts_list: Array, radius: float) -> void:
	for i in parts_list.size()-1:
		var a:Vector3 = parts_list[i]
		var b:Vector3 = parts_list[i+1]
		var dir := (b-a).normalized()
		var width := radius-1.0*i
		segment(a-dir*4,b+dir*4,width,width+2,FABRIC if i==0 else SOLE,8,0.94)
		segment(a-dir*4,b-dir*2,width+1,width+3,PATCH if i==0 else FABRIC,8)
		segment(b-dir*5,b-dir*2,width+1.5,width+3,BLACK,8)
		if i==0:
			segment(a-dir*3,a+dir*1,width+1.8,width+4,tint.darkened(0.2),8)
		if i==parts_list.size()-2:
			segment(b-dir*1,b+dir*7,width-1,width+1,BLACK,8,0.55)

func _grip(side:int) -> void:
	var s := float(side)
	loft(Vector3(0,-12,0),[[-32,28,58,10,2,30*s],[-14,42,80,14,0,35*s],[21,47,82,15,-2,34*s],[50,58,74,21,-6,22*s],[72,53,53,20,-13,20*s]],FABRIC)
	var turn := Basis(Vector3.RIGHT,-0.32)
	block(Vector3(s*53,-14,6),Vector3(15,62,62),SOLE,6,turn)
	block(Vector3(s*59,-14,6),Vector3(9,54,46),PATCH,4,turn)
	block(Vector3(s*64,-13,7),Vector3(4,31,37),BLACK,1,turn)
	block(Vector3(s*66,-12,8),Vector3(3,5,24),tint,0.8,turn)
	_finger([Vector3(9*s,0,42),Vector3(-19*s,13,35),Vector3(-28*s,18,2),Vector3(-25*s,17,-20)],25)
	for i in 4:
		var y := 18-21*i
		var x := 39*s
		if i==0 and side>0:
			begin("Index", Vector3(x,y,-13))
			_finger([Vector3(x,y,-13),Vector3(22,y+8,-41),Vector3(2,y+6,-50),Vector3(-13,y+4,-44)],20)
		else:
			if i==1 and side>0: begin("Fingers")
			_finger([Vector3(x,y,-11+i*5),Vector3(24*s,y,-34+i*5),Vector3(-6*s,y,-35+i*5),Vector3(-19*s,y,-23+i*5)],21-i*0.7)

func _support() -> void:
	# C-clamp fore-end. The thumb follows the left rail.
	loft(Vector3(0,-30,0),[[-48,49,32,10,0,0],[-25,77,42,17,1,-4],[29,92,46,16,2,-12],[63,72,57,19,-3,-42]],FABRIC)
	block(Vector3(-44,-8,19),Vector3(33,59,71),SOLE,11)
	block(Vector3(-59,-4,18),Vector3(13,39,56),PATCH,6)
	block(Vector3(-65,-3,8),Vector3(5,22,19),BLACK,2)
	block(Vector3(-67,-1,7),Vector3(4,16,6),tint,1)
	block(Vector3(-67,-1,20),Vector3(4,16,6),tint,1)
	_finger([Vector3(-43,-14,45),Vector3(-48,16,27),Vector3(-45,29,-7),Vector3(-38,31,-35)],26)
	for i in 4:
		var z := -37+22*i
		_finger([Vector3(8,-35,z),Vector3(36,-20,z),Vector3(42,5,z),Vector3(39,21-i*3,z)],20.0-0.3*i)

func _gesture() -> void:
	loft(Vector3.ZERO,[[-38,88,33,12],[13,98,43,16],[55,69,46,18]],FABRIC)
	for i in 4:
		var x := 33-i*22
		var h := [70,79,75,56][i] as int
		_finger([Vector3(x,0,-24),Vector3(x*1.35,9,-58),Vector3(x*1.55,22,-52-h*0.44),Vector3(x*1.63,41,-34-h)],21-i*0.65)
	_finger([Vector3(25,1,32),Vector3(52,10,7),Vector3(71,26,-5),Vector3(74,45,-16)],24)
	for j in 3:
		block(Vector3(0,21,j*10-6),Vector3(64-j*7,5,6),SOLE,1.6,Basis(Vector3.UP,.08))
	for i in 4:
		block(Vector3(33-i*22,-12,-24),Vector3(17,18,24),PATCH,5)
	block(Vector3(0,-18,5),Vector3(65,20,56),BLACK,8)
	block(Vector3(0,-26,8),Vector3(43,13,38),PATCH,6)
	barrel(Vector3(0,-32,7),20,9,tint,Basis(Vector3.RIGHT,PI/2))

func _sleeve(hero:int) -> void:
	# Wrist to elbow is 300 mm along +Z. Forearm tapers remain continuous
	# through every grip change. Cuff, inlay and pulse counter are hero-coded.
	loft(Vector3.ZERO,[[-33,60,57],[12,72,70],[105,96,104],[210,120,123],[325,125,123]],FABRIC,Basis.IDENTITY,12)
	for j in 3:
		barrel(Vector3(0,0,j*9),75+j*3,7,BLACK)
	barrel(Vector3(0,0,31),94,19,SOLE)
	barrel(Vector3(0,0,29),95,7,tint)
	barrel(Vector3(0,0,43),92,8,PATCH)
	loft(Vector3.ZERO,[[50,85,83,14],[62,97,97,21],[139,114,106,21],[151,99,102,22]],BLACK)
	loft(Vector3.ZERO,[[59,93,94,17],[70,104,101,20],[127,115,108,22],[141,108,103,20]],PATCH.lerp(tint,0.25))
	block(Vector3(0,52,96),Vector3(70,13,71),SOLE,5)
	block(Vector3(0,57,96),Vector3(57,10,57),BLACK,4)
	var shape := 4 + hero%4
	barrel(Vector3(0,62,96),36,3,tint,Basis(Vector3.UP,PI*0.25)*Basis(Vector3.RIGHT,PI/2),shape*2)
	barrel(Vector3(0,64,96),26,3,SOLE,Basis(Vector3.RIGHT,PI/2),shape*2)
	block(Vector3(0,65,96),Vector3(6,4,15),tint,1)
	for edge in [-1,1]:
		for j in 4:
			block(Vector3(edge*26,62,81+j*9),Vector3(2,2,4),PEARL,.6)
			block(Vector3(edge*32,57,81+j*9),Vector3(3,2,5),BLACK,.6)
	for s in [-1,1]:
		block(Vector3(s*54,1,98),Vector3(9,47,57),SOLE,4)
		for i in 3:
			block(Vector3(s*58,3,82+i*16),Vector3(6,28,6),tint if i<2 else PEARL,1,Basis(Vector3.RIGHT,0.4))
	for n in 4:
		barrel(Vector3(0,0,165+n*23),114+n*4,14,SOLE)
