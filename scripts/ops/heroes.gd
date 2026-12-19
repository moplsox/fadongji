extends Node3D
## Relay Unit 08 / articulated field suits. All dimensions share the player
## capsule's foot origin. The same model renders in a lobby viewport and in play.
const Gait := preload("res://scripts/gait.gd")
const MeshKit = preload("res://scripts/ops/hero_mesh.gd")
const ROSTER := [
	["VELA","突击","b9ff4c","废轨上长大的磁浮竞速手。为营救困在断桥上的乘客，她第一次让矢量背包脱离轨道。"],
	["ASH","突击","ff6c3e","海底焊接队的前领班。高压焊炬曾帮他封住破裂的穹顶，如今也能切开封锁线。"],
	["NEXUS","控场","aa90ff","港口调度员，在无人仓库里发现了一条改变货物运距的捷径。没人知道他如何穿墙而过。"],
	["MIST","控场","72dfd3","悬浮液工程师。她把净化海水的微粒编成了能随手势聚拢和散开的防线。"],
	["ECHO","侦察","fdc555","给废弃隧道录制声景的音乐人。脚下铁轨传来的一丝颤动，也能在他的谱上留下记号。"],
	["ORBIT","侦察","72beff","极地科考队领航员。云层抹去了视野，他用自制无人机给队友标出了返航的路。"],
	["IRIS","防守","f791d5","晶格医学研究员。她曾在断电六小时的手术室里靠一块紫晶护住病人的心脏。"],
	["LOCK","防守","e3a26d","退役船坞技师。大潮卷走码头之后，他用打捞上来的机械零件造了一支巡逻队。"]
]
const GRAPHITE := Color(0.084,0.115,0.16,0.66)
const FABRIC := Color(0.15,0.19,0.26,1.0)
const RUBBER := Color(0.055,0.069,0.098,1.0)
const ALLOY := Color(0.43,0.48,0.57,0.26)
const GLASS := Color(0.035,0.082,0.145,0.095)
const MILK := Color(0.86,0.90,0.91,0.43)
const WARM := Color(0.99,0.75,0.24,0.40)
static var _cache := {}
var _id: int
var _ally: bool
var _dye: Color
var _light: Color
var _suit: Color
var _team: Color
var _band: Color
var _ceramic: Color
var _build: float
var _body: MeshInstance3D
var _belt: MeshInstance3D
var _head: MeshInstance3D
var _limbs := []
var _gun := Node3D.new()
var _weapon := -1
var _time := 0.0
var _stride := 0.0
var _speed := 0.0
var _duck := 0.0
var _jump := 0.0
var _dir := Vector3.FORWARD
var _recoil := 0.0

static func info(index:int) -> Dictionary:
	var row = ROSTER[clampi(index,0,7)]
	return {"name":row[0],"role":row[1],"color":Color(row[2]),"bio":row[3]}

func setup(index:int, ally:bool) -> void:
	_id = clampi(index,0,7)
	_ally = ally
	_dye = Color(info(index).color,0.37)
	_light = Color(_dye.lightened(0.23),0.0)
	_team = Color("18e6c4") if ally else Color("ff4259")
	_band = Color(_team,0.0)
	_suit = Color("1a5261") if ally else Color("802739")
	_ceramic = Color([Color("e7efd3"),Color("b94026"),Color("665284"),Color("bddee0"),Color("dda740"),Color("c4d6e4"),Color("f5e9fb"),Color("8c684e")][_id],0.46)
	_build = [0.94,1.07,1.0,0.95,1.02,1.02,0.93,1.1][_id]
	_time = _id*0.89
	_body = _part("Vest")
	_belt = _part("Belt")
	_head = _part("Visor")
	for side in [-1,1]:
		var parts := {}
		for part in ["thigh","calf","boot","upper","lower","glove"]:
			parts[part] = _part(part,side)
		_limbs.append(parts)
	add_child(_gun)
	_gun.name = "Grip"
	pose(0.0,null)

func _part(label: String, side := 0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label + ("" if side == 0 else ("L" if side < 0 else "R"))
	add_child(node)
	var key := "%d/%d/%s/%d"%[_id,int(_ally),label,side]
	if not _cache.has(key):
		var m = MeshKit.new()
		match label:
			"Vest": _vest(m)
			"Visor": _helmet(m)
			"Belt": _waist(m)
			_: _limb(m,label,float(side))
		_cache[key] = m.finish()
	node.mesh = _cache[key]
	return node

func _helmet(m) -> void:
	var visor := GLASS
	var shell := _ceramic
	m.loft([[-0.14,0.057,0.074,-0.018],[-0.085,0.094,0.105,-0.006],[0.046,0.112,0.125],[0.13,0.082,0.095]],GRAPHITE,12,0.82)
	m.loft([[-0.059,0.098,0.090,-0.040],[-0.009,0.115,0.104,-0.040],[0.049,0.111,0.096,-0.036]],visor,12,0.56)
	m.loft([[-0.035,0.105,0.072,0.06],[0.032,0.123,0.095,0.035],[0.085,0.112,0.121,0.004],[0.131,0.087,0.093,0.007],[0.151,0.041,0.040,0.014]],shell,12,0.78)
	m.loft([[-0.116,0.054,0.052,-0.063],[-0.09,0.081,0.060,-0.063],[-0.045,0.058,0.044,-0.085]],_suit,8,0.7)
	for s in [-1.0,1.0]:
		m.pipe(Vector3(0.098*s,0,0.013),Vector3(0.129*s,0,0.013),0.050,GRAPHITE)
		m.pipe(Vector3(0.129*s,0,0.013),Vector3(0.134*s,0,0.013),0.037,shell)
		m.pipe(Vector3(0.134*s,0,0.013),Vector3(0.136*s,0,0.013),0.018,_band)
		m.plate(Vector3(0.087*s,-0.067,-0.054),Vector3(0.030,0.100,0.041),shell,Vector3(0.68,-s*0.28,-s*0.23),0.42)
	for row in 3:
		m.plate(Vector3(0,-0.067-row*0.011,-0.127),Vector3(0.060-row*0.006,0.005,0.005),RUBBER)
	m.plate(Vector3(0,0.002,0.131),Vector3(0.118,0.029,0.011),GRAPHITE)
	m.plate(Vector3(0,0.002,0.138),Vector3(0.104,0.010,0.005),_band)
	match _id:
		0:
			for s in [-1.0,1.0]:
				m.plate(Vector3(0.047*s,-0.002,-0.139),Vector3(0.108,0.015,0.008),_light,Vector3(0,-0.22*s,0.39*s))
				m.plate(Vector3(0.116*s,0.058,0.066),Vector3(0.022,0.051,0.19),_dye,Vector3(-0.56,0.13*s,0.0),0.70)
				m.plate(Vector3(0.12*s,0.030,0.076),Vector3(0.020,0.017,0.153),GRAPHITE,Vector3(-0.56,0.13*s,0))
			m.plate(Vector3(0,0.078,-0.102),Vector3(0.032,0.035,0.091),_suit,Vector3(0.39,0,0),0.64)
		1:
			m.loft([[0.036,0.154,0.181,0.006],[0.050,0.15,0.17,0.011],[0.073,0.118,0.122]],shell,12,0.76)
			m.plate(Vector3(0,-0.004,-0.14),Vector3(0.190,0.056,0.026),Color("c75420"),Vector3.ZERO,0.9)
			m.plate(Vector3(0,0.006,-0.154),Vector3(0.153,0.011,0.004),Color(WARM,0))
			for s in [-1.0,1.0]:
				m.pipe(Vector3(0.06*s,-0.064,-0.08),Vector3(0.081*s,-0.08,-0.136),0.041,GRAPHITE)
				m.pipe(Vector3(0.081*s,-0.08,-0.136),Vector3(0.089*s,-0.084,-0.15),0.034,ALLOY)
				m.pipe(Vector3(0.089*s,-0.084,-0.15),Vector3(0.091*s,-0.086,-0.153),0.023,RUBBER)
		2:
			m.loft([[-0.168,0.187,0.116,0.083],[-0.044,0.155,0.103,0.062],[0.088,0.15,0.13,0.027],[0.166,0.106,0.120],[0.183,0.051,0.076]],_suit,10,0.68)
			m.plate(Vector3(0,0.097,-0.103),Vector3(0.25,0.071,0.139),shell,Vector3(-0.17,0,0),0.71)
			for s in [-1.0,1.0]:
				m.plate(Vector3(0.115*s,-0.020,-0.075),Vector3(0.046,0.243,0.096),shell,Vector3(-0.14,0,-0.16*s),0.64)
				m.plate(Vector3(0.024*s,-0.008,-0.147),Vector3(0.092,0.009,0.006),_light,Vector3(0,0,1.02*s))
			m.plate(Vector3(0,0.031,-0.147),Vector3(0.101,0.008,0.006),_light)
		3:
			for i in 3:
				m.plate(Vector3(0,0.024-0.024*i,-0.143),Vector3(0.16-0.023*i,0.007,0.005),_light)
			for s in [-1.0,1.0]:
				m.plate(Vector3(0.082*s,0.089,0.033),Vector3(0.031,0.072,0.220),_dye,Vector3(-0.39,s*0.15,0),0.67)
				m.pipe(Vector3(0.111*s,0.0,0.017),Vector3(0.085*s,-0.153,0.113),0.02,shell,0.041)
		4:
			for s in [-1.0,1.0]:
				m.pipe(Vector3(0.11*s,0,0),Vector3(0.155*s,0,0),0.067,GRAPHITE)
				m.pipe(Vector3(0.155*s,0,0),Vector3(0.16*s,0,0),0.057,shell)
				m.pipe(Vector3(0.16*s,0,0),Vector3(0.164*s,0,0),0.040,GLASS)
				m.pipe(Vector3(0.164*s,0,0),Vector3(0.167*s,0,0),0.024,_light)
				m.plate(Vector3(0.051*s,0,-0.14),Vector3(0.091,0.05,0.026),WARM,Vector3(0.0,-0.21*s,0.14*s),0.72)
				m.plate(Vector3(0.054*s,0.01,-0.154),Vector3(0.061,0.007,0.009),_light,Vector3(0.0,-0.21*s,0.14*s))
			m.pipe(Vector3(0.13,0.026,0),Vector3(0.142,0.144,0.04),0.007,GRAPHITE)
			m.pipe(Vector3(-0.135,-0.02,0),Vector3(-0.05,-0.08,-0.149),0.006,ALLOY)
		5:
			m.plate(Vector3(0.013,0.014,-0.140),Vector3(0.181,0.013,0.010),_light)
			m.pipe(Vector3(0.053,0.014,-0.09),Vector3(0.053,0.014,-0.150),0.060,shell,0.054,12)
			m.pipe(Vector3(0.053,0.014,-0.15),Vector3(0.053,0.014,-0.160),0.046,GRAPHITE,0.046,12)
			m.pipe(Vector3(0.053,0.014,-0.16),Vector3(0.053,0.014,-0.163),0.033,_light,0.029,12)
			m.pipe(Vector3(-0.116,0.004,0),Vector3(-0.125,0.21,0.056),0.007,GRAPHITE,0.004)
			m.plate(Vector3(-0.124,0.19,0.052),Vector3(0.021,0.05,0.014),_dye,Vector3(0.2,0,0))
		6:
			for s in [-1.0,1.0]:
				m.pipe(Vector3(0.07*s,0.015,0),Vector3(0.147*s,0.17,0.058),0.065,shell,0.004,5)
				m.pipe(Vector3(0.08*s,0.015,0.055),Vector3(0.167*s,0.108,0.10),0.055,_dye,0.006,5)
			m.plate(Vector3(0,0,-0.145),Vector3(0.146,0.016,0.006),_light)
			m.plate(Vector3(0,0,-0.145),Vector3(0.016,0.112,0.006),_light)
			m.pipe(Vector3(0.0,0.13,-0.074),Vector3(0.0,0.048,-0.131),0.03,_dye,0.008,4)
		7:
			m.plate(Vector3(0,0.076,-0.005),Vector3(0.260,0.117,0.296),shell,Vector3.ZERO,0.49)
			m.plate(Vector3(0,0.082,-0.15),Vector3(0.091,0.041,0.015),GRAPHITE)
			for s in [-1.0,1.0]:
				m.plate(Vector3(0.055*s,-0.006,-0.144),Vector3(0.079,0.014,0.010),Color(WARM,0))
				m.plate(Vector3(0.125*s,-0.018,0.011),Vector3(0.047,0.135,0.128),GRAPHITE,Vector3.ZERO,0.63)
				for h in [-0.04,0.02]:
					m.pipe(Vector3(0.148*s,h,0),Vector3(0.16*s,h,0),0.019,ALLOY,-1.0,6)

func _vest(m) -> void:
	m.loft([[-0.24,0.165,0.112],[-0.09,0.134,0.103],[0.08,0.181,0.127],[0.24,0.233,0.123],[0.282,0.14,0.093]],FABRIC,12,0.83)
	m.loft([[-0.048,0.163,0.118],[0.124,0.201,0.153,-0.006],[0.210,0.226,0.147],[0.257,0.162,0.118]],_suit,10,0.63)
	m.loft([[0.242,0.082,0.078],[0.388,0.066,0.067,-0.033]],RUBBER)
	m.loft([[0.238,0.146,0.136],[0.287,0.135,0.113],[0.312,0.119,0.1]],_ceramic if _id!=2 else _suit,10,0.85)
	# Raised chest plate and collar, fluorescent IFF tab, ammunition harness.
	m.plate(Vector3(0,0.134,-0.144),Vector3(0.223,0.156,0.061),_ceramic,Vector3(-0.055,0,0),0.5)
	m.plate(Vector3(0,0.165,-0.176),Vector3(0.183,0.022,0.007),_band)
	m.plate(Vector3(0,0.102,-0.178),Vector3(0.112,0.057,0.008),GRAPHITE)
	m.badge(Vector3(0,0.102,-0.185),0.048,_light)
	for s in [-1.0,1.0]:
		m.plate(Vector3(0.141*s,0.167,-0.123),Vector3(0.053,0.222,0.044),GRAPHITE,Vector3(0.21,0.27*-s,-0.27*s),0.45)
		m.plate(Vector3(0.141*s,0.156,-0.152),Vector3(0.044,0.04,0.012),ALLOY,Vector3(0.21,-0.27*s,-0.27*s),0.45)
		m.plate(Vector3(0.141*s,0.165,-0.163),Vector3(0.037,0.012,0.011),_band)
		for h in range(2):
			m.plate(Vector3(s*(0.04+h*0.076),0.003,-0.129+h*0.009),Vector3(0.071,0.111,0.061),GRAPHITE,Vector3(-0.12,-0.13*s,0),0.44)
			m.plate(Vector3(s*(0.04+h*0.076),0.025,-0.159+h*0.009),Vector3(0.065,0.041,0.019),FABRIC,Vector3(-0.12,-0.13*s,0))
	# Personal equipment reads from behind, when another squad member leads.
	m.plate(Vector3(0,0.124,0.145),Vector3(0.289,0.294,0.121),GRAPHITE,Vector3.ZERO,0.37)
	m.plate(Vector3(0,0.124,0.205),Vector3(0.255,0.189,0.031),_suit,Vector3.ZERO,0.8)
	m.plate(Vector3(0,0.228,0.213),Vector3(0.228,0.036,0.018),_band)
	m.badge(Vector3(0,0.119,0.225),0.091,_band)
	for s in [-1.0,1.0]:
		match _id:
			0:
				m.pipe(Vector3(0.132*s,0.008,0.17),Vector3(0.153*s,0.282,0.19),0.055,_ceramic,0.049)
				m.pipe(Vector3(0.132*s,0.004,0.17),Vector3(0.132*s,-0.032,0.17),0.046,_light,0.036)
			1,3:
				m.pipe(Vector3(0.131*s,0.02,0.168),Vector3(0.131*s,0.245,0.168),0.062,_ceramic)
				m.pipe(Vector3(0.131*s,0.175,0.168),Vector3(0.131*s,0.204,0.168),0.063,_band)
				m.pipe(Vector3(0.131*s,0.245,0.168),Vector3(0.131*s,0.273,0.168),0.05,ALLOY,0.026)
			2:
				m.plate(Vector3(0.137*s,0.028,0.162),Vector3(0.078,0.39,0.04),_ceramic,Vector3(-0.20,0,0.13*s),0.32)
			4,5:
				m.pipe(Vector3(0.105*s,0.207,0.155),Vector3(0.115*s,0.40+0.08*s,0.17),0.009,GRAPHITE,0.005)
				m.pipe(Vector3(0.112*s,0.329,0.163),Vector3(0.112*s,0.35,0.163),0.009,_band)
			6: m.pipe(Vector3(0.113*s,0.076,0.164),Vector3(0.187*s,0.37,0.202),0.068,_ceramic,0.008,5)
			7: m.plate(Vector3(0.133*s,0.12,0.196),Vector3(0.076,0.219,0.096),_ceramic,Vector3.ZERO,0.6)

func _waist(m) -> void:
	m.loft([[-0.087,0.158,0.107],[-0.027,0.184,0.122],[0.108,0.160,0.11]],GRAPHITE)
	m.loft([[0.055,0.193,0.131],[0.123,0.178,0.125]],RUBBER)
	m.plate(Vector3(0,0.088,-0.126),Vector3(0.121,0.057,0.026),ALLOY,Vector3.ZERO,0.57)
	m.plate(Vector3(0,0.088,-0.141),Vector3(0.061,0.029,0.007),GRAPHITE)
	for side in [-1.0,1.0]:
		m.plate(Vector3(0.17*side,0.043,0.02),Vector3(0.071,0.143,0.129),_suit,Vector3(0,0,side*0.10),0.33)
		m.plate(Vector3(0.20*side,0.082,0.02),Vector3(0.027,0.058,0.136),_ceramic,Vector3(0,0,side*0.10),0.46)
		m.plate(Vector3(0.219*side,0.082,0.02),Vector3(0.004,0.013,0.088),_band)

func _limb(m, part: String, s:float) -> void:
	match part:
		"thigh":
			m.loft([[-0.43,0.061,0.065],[-0.326,0.082,0.083],[-0.123,0.096,0.112],[-0.01,0.098,0.103],[0.03,0.071,0.065]],FABRIC,10,0.78)
			m.loft([[-0.228,0.096,0.105],[-0.185,0.098,0.115]],RUBBER)
			m.plate(Vector3(0.083*s,-0.189,0.004),Vector3(0.044,0.157,0.124),_suit,Vector3(0.10,0,-0.13*s),0.42)
			m.plate(Vector3(0.105*s,-0.189,0.004),Vector3(0.016,0.031,0.109),_band)
		"calf":
			m.loft([[-0.415,0.05,0.054],[-0.180,0.074,0.089,0.017],[-0.11,0.080,0.091,0.012],[0.035,0.066,0.07]],GRAPHITE)
			m.plate(Vector3(0,-0.017,-0.065),Vector3(0.149,0.147,0.089),_ceramic,Vector3(0.14,0,0),0.62)
			m.plate(Vector3(0,-0.023,-0.108),Vector3(0.087,0.018,0.009),_suit)
			m.plate(Vector3(0,-0.19,-0.067),Vector3(0.097,0.174,0.041),_suit,Vector3(-0.10,0,0),0.53)
			m.loft([[-0.309,0.074,0.078],[-0.280,0.076,0.080]],_dye)
		"boot":
			m.loft([[-0.093,0.077,0.153,-0.059],[-0.062,0.082,0.158,-0.059]],RUBBER,10,0.53)
			m.loft([[-0.067,0.078,0.153,-0.059],[-0.017,0.075,0.142,-0.052],[0.051,0.068,0.084],[0.108,0.073,0.078]],GRAPHITE,10,0.72)
			m.plate(Vector3(0,-0.034,-0.164),Vector3(0.138,0.05,0.078),_suit,Vector3(0.17,0,0),0.65)
			m.plate(Vector3(0,0.059,0.073),Vector3(0.081,0.018,0.012),_band)
		"upper":
			m.loft([[-0.328,0.048,0.05],[-0.139,0.074,0.079],[-0.008,0.089,0.094],[0.042,0.069,0.067]],FABRIC)
			var w := 0.092*_build
			m.loft([[-0.086,w,0.108,0.0,0.018*s],[-0.012,w+0.006,0.115,0,0.014*s],[0.055,w-0.018,0.086],[0.074,w-0.052,0.052]],_ceramic,10,0.71)
			m.loft([[-0.153,0.082,0.092],[-0.086,0.091,0.102]],_suit)
			m.loft([[-0.139,0.087,0.096],[-0.111,0.092,0.102]],_band)
			if _id in [1,7]:
				m.plate(Vector3(0.094*s,-0.054,0),Vector3(0.065,0.153,0.167),GRAPHITE,Vector3(0,0,0.22*s),0.44)
			if _id in [0,6]:
				m.pipe(Vector3(0.091*s,-0.05,0),Vector3(0.102*s,0.097,0.063),0.043,_dye,0.005,5)
		"lower":
			m.loft([[-0.298,0.045,0.051],[-0.162,0.063,0.064],[-0.080,0.073,0.078],[0.037,0.048,0.053]],GRAPHITE)
			m.loft([[-0.224,0.059,0.063],[-0.083,0.078,0.079]],_suit,8,0.65)
			m.loft([[-0.243,0.056,0.058],[-0.224,0.062,0.062]],_band)
			m.plate(Vector3(0.059*s,-0.159,0),Vector3(0.029,0.119,0.079),_ceramic,Vector3(0,0,-0.14*s),0.46)
		"glove":
			m.plate(Vector3(s*0.018,0,0),Vector3(0.072,0.106,0.097),RUBBER,Vector3.ZERO,0.54)
			m.plate(Vector3(s*0.050,0,0),Vector3(0.023,0.081,0.074),_ceramic,Vector3.ZERO,0.54)
			for i in 4:
				m.plate(Vector3(0,0.033-i*0.021,-0.038),Vector3(0.081,0.019,0.043),FABRIC,Vector3.ZERO,0.31)

func _equip(id:int) -> void:
	if id == _weapon: return
	_weapon = id
	for child in _gun.get_children(): child.free()
	if id >= 0 and ResourceLoader.exists("res://scripts/ops/arms_catalog.gd"):
		var arms = load("res://scripts/ops/arms_catalog.gd")
		_gun.add_child(arms.build(id, true))

func equipped_skin(id:int) -> Node3D:
	if _weapon!=id or not _gun.get_child_count(): return null
	var model := _gun.get_child(0)
	return model if model.has_meta("skin") else null

## Pole-vector two-link IK uses animated feet and grip targets. The segments
## only extend if a target falls beyond the measured reach of the two links.
func _link(node:Node3D, a:Vector3, b:Vector3, length:float, front:Vector3) -> void:
	var y := a-b
	var x := front.cross(y).normalized()
	var z := x.cross(y).normalized()
	node.transform = Transform3D(Basis(x,y/length,z),a)

func _bend(a:Vector3,b:Vector3,pole:Vector3,l:float,r:float) -> Vector3:
	var dir := a.direction_to(b)
	var dist := maxf(0.001,a.distance_to(b))
	var along := (l*l-r*r+dist*dist)/(2.0*dist)
	var height := sqrt(maxf(0.00015,l*l-along*along))
	return a+dir*along+pole.slide(dir).normalized()*height

func pose(dt:float, actor) -> void:
	_time += dt
	var vel := Vector3.ZERO
	var dead := false
	var crouch := false
	var air := false
	var pitch := -0.43
	var fall := 0.0
	var operate := false
	var reload_t := 0.0
	var skill := 0.0
	var weapon := 9
	if actor != null:
		vel = actor.global_basis.inverse()*actor.velocity
		vel.y = 0
		dead = not actor.alive
		crouch = actor.crouched or actor.interaction!=""
		operate = actor.interaction!=""
		air = not actor.grounded
		pitch = actor.pitch
		if dead:
			fall = smoothstep(0.0,0.62,actor.dead_time)
			vel = Vector3(0,0,0)
		weapon = actor.gun.id
		if actor.reloading>0.0:
			reload_t = sin(PI*clampf(actor.reloading / maxf(0.1,actor.gun.reload),0.0,1.0))
		if actor.casting>0.0: skill = smoothstep(0.0,0.18,actor.casting)
		_recoil = clampf(actor.firing*actor.gun.rate,0,1)
	_equip(weapon)
	_gun.visible = not dead
	var blend := 1.0-exp(-dt*13.0)
	_speed = lerpf(_speed,vel.length(),blend)
	if vel.length()>0.1:
		_dir = _dir.lerp(vel.normalized(),blend)
	_duck = lerpf(_duck, float(crouch),blend)
	_jump = lerpf(_jump, float(air and not dead),blend)
	var run := smoothstep(0.1,2.7,_speed)
	var sprint := smoothstep(2.6,4.5,_speed)*(1.0-_duck)
	var stride_length := lerpf(1.78,Gait.RUN_STRIDE,sprint)
	_stride = fposmod(_stride + dt*minf(_speed/(.80*stride_length),Gait.MAX_CADENCE),1.0)
	var cycle := _stride*TAU
	var sway := sin(cycle)*run
	var breath := 0.008*sin(_time*2.7)
	var dip := lerpf(.026+.022*cos(cycle*2.0-.6),.051+.038*cos(cycle*2.0-1.35),sprint)
	var hip := Vector3(0.021*sway,0.899-0.368*_duck-dip*run,0.082*_duck)
	hip.y = lerpf(hip.y,0.144,fall)
	_belt.position = hip
	_belt.rotation = Vector3(fall*1.12,sway*0.18,0.04*sway)
	_body.rotation = Vector3(-0.076-0.28*_duck-0.1*run+pitch*0.24,-0.31-0.095*sway,0.024*sway).lerp(Vector3(1.53,0,0.14),fall)
	_body.position = hip+_body.basis*Vector3(0,0.27+breath,0)
	_body.scale = Vector3(_build,1,1)
	_head.position = _body.position+_body.basis*Vector3(0,0.446,-0.02)
	_head.rotation = Vector3(clampf(pitch*0.63,-0.67,0.68) if actor != null else 0.02*sin(_time*1.65),0.07*sin(_time*1.29) if actor == null else 0.0,0).lerp(Vector3(1.44,0,-0.24),fall)
	var angle := clampf(pitch+0.088*_recoil+0.49*reload_t-0.06*run,-1.3,1.20)
	if operate: angle = -0.88
	var aim := Basis.from_euler(Vector3(angle,-reload_t*0.58,-0.52*reload_t))
	var grip := _body.position+Vector3(0.095,0.206+breath,0)+aim*Vector3(0,-0.018,-0.33+0.038*_recoil)
	_gun.transform = Transform3D(aim,grip)
	var custom := equipped_skin(weapon)
	for i in 2:
		var s := i*2-1
		var p = _limbs[i]
		var foot_phase := fposmod(_stride+0.5*i,1.0)
		var path := Gait.foot_path(foot_phase,1.78,false).lerp(Gait.foot_path(foot_phase,Gait.RUN_STRIDE,true),sprint)
		var foot := Vector3(0.16*s,0.095,0.12*s*(1.0-0.75*run))+_dir*path.z*.80*run
		foot.y += .80*run*path.y+_jump*(0.17+0.071*s)
		foot.z += _jump*0.18*s
		foot = foot.lerp(Vector3(0.17*s,0.105,-0.75),fall)
		var start := hip+_belt.basis*Vector3(0.097*s,0,0)
		foot = foot.lerp(Gait.soft_reach(start,foot,.834),run*(1.0-fall))
		var knee := _bend(start,foot,Vector3(s*0.22,fall,-1.0),0.424,0.410)
		_link(p.thigh,start,knee,0.424,Vector3.FORWARD)
		_link(p.calf,knee,foot,0.410,Vector3.FORWARD)
		p.boot.position = foot
		p.boot.rotation = Vector3(-path.x*run*(1.0-fall)+1.19*fall,-0.105*s,0)
		var shoulder := _body.position+_body.basis*Vector3(0.214*s,0.228,0)
		var target := grip
		if i==0:
			if custom and weapon>=5: target += aim*Vector3(custom.get_meta("support"))
			else: target += aim*(Vector3(-0.041,0.007,-0.041) if weapon<5 else Vector3(-0.015,0.028,-0.278))
			target = target.lerp(hip+Vector3(-0.19,0.06,-0.16),reload_t)
			target = target.lerp(_body.position+Vector3(-0.21,0.23,-0.522),skill)
			if weapon == 18: target = _body.position+Vector3(-0.28,0.062,-0.28)
		target = target.lerp(hip+Vector3(s*0.44,-0.023,0.25),fall)
		var elbow := _bend(shoulder,target,Vector3(s*0.53,-1,0.19),0.314,0.304)
		_link(p.upper,shoulder,elbow,0.314,Vector3.FORWARD)
		_link(p.lower,elbow,target,0.304,Vector3.UP)
		p.glove.transform = Transform3D(aim,target)
