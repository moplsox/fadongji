extends RefCounted
## Street furniture and atmospheric detail. All facade functions work in the
## local basis of the architectural kit. +Z points out towards the street.
const Kit = preload("res://scripts/ops/maps_mesh.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const NIGHT := Color("13263b")
const SKY := Color("7ff9fe")
const WARM := Color("ffbd71")
const SALT := Color("fff4d6")
const FLAME := Color("ff5126")
const OXIDE := Color("733a29")
const ZINC := Color("738594")
const JADE := Color("328876")
var bloom := Kit.new()
var a
var rng := RandomNumberGenerator.new()

func _init(kit) -> void:
	a = kit
	rng.seed = 4911

func light(p: Vector3,half_w: float,half_h: float,tint: Color) -> void:
	bloom.frame = a.frame
	bloom.face(p,X*half_w,Y*half_h,tint)
	var k := bloom.finishes.size()-4
	bloom.finishes[k] = Vector2(-1,-1)
	bloom.finishes[k+1] = Vector2(1,-1)
	bloom.finishes[k+2] = Vector2(1,1)
	bloom.finishes[k+3] = Vector2(-1,1)

func finish(parent: Node) -> void:
	var effect := ShaderMaterial.new()
	effect.shader = preload("res://assets/ops/maps/halo.gdshader")
	bloom.install(parent,effect,"LightGlare").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func planter(p: Vector3,w: float) -> void:
	a.box(p,Vector3(w,.24,.34),OXIDE)
	a.box(p+Y*.13,Vector3(w+.08,.067,.39),ZINC)
	for j in int(w*5):
		var tip := p+Vector3(w*.5-.14-j*.2,.16,.09)
		for n in 4:
			var v := Vector3(rng.randf_range(-.28,.28),rng.randf_range(.22,.44),rng.randf_range(-.19,.16))
			if n==0: v = Vector3(.06,-.34,.15)
			var color := JADE.lerp(Color("d4d844"),rng.randf_range(.02,.61))
			var mid := tip+v*.58+Vector3(.02,.15,.09)
			a.quad(tip,mid+X*.087,tip+v,mid-X*.087,color)

func koi_bar(w: float) -> void:
	# Inset lattice doors, hand rails and a service hatch behind fabric curtains.
	var span := minf(3.8,w*.32)
	a.face(Vector3(0,1.22,.154),X*span,Y*1.22,NIGHT)
	for i in 4:
		var x := (i-1.5)*span*.488
		var half := span*.226
		var mid := Vector3(x,1.3,.165)
		a.face(mid,X*half,Y*1.22,OXIDE)
		a.face(mid+Y*.19+Z*.017,X*(half-.083),Y*.86,Color("d38450"),9)
		for j in 6:
			a.face(mid+Vector3(0,j*.268-.5,.026),X*(half-.07),Y*.019,NIGHT)
		for j in 5:
			a.face(mid+Vector3((j-2)*.28,.19,.028),X*.022,Y*.88,NIGHT)
		a.box(mid-Y*.91+Z*.047,Vector3(half*2,.083,.09),NIGHT)
		for j in 2:
			var cloth := mid+Vector3(half*(j-.5),.81,.11)
			a.face(cloth,X*(half*.5-.012),Y*.31,Color("193a56"))
			a.face(cloth-Y*.26+Z*.008,X*(half*.5-.012),Y*.017,SALT)
			a.text(cloth+Z*.013,"TIDELINE"[i*2+j],.27,SALT,6)
		light(mid+Y*.51+Z*.16,1.5,1.63,Color(WARM,.20))
	for sign in [-1.,1.]:
		var p := Vector3(.21*sign,1.18,.25)
		a.beam(p-Y*.28,p+Y*.28,.044,SALT)
		var base := Vector3(2.65*sign,.24,.24)
		a.box(base,Vector3(2.22,.47,.31),NIGHT)
		a.box(base+Y*.25,Vector3(2.36,.071,.42),WARM)
		planter(base+Y*.41,1.86)
		light(Vector3(sign*(w*.5-.93),1.65,.21),1.31,1.59,Color(SKY if sign>0 else WARM,.32))
	for j in 9:
		var p := Vector3((j-4)*.75,2.79,.74)
		for y in [-.27,.16]:
			a.box(p+Y*y,Vector3(.26,.042,.36),NIGHT)
		for k in 4:
			a.face(p+Vector3(0,.085*k-.19,.177),X*.135,Y*.012,Color("bc291f"))
		light(p+Z*.21,.74,1.04,Color(FLAME,.91))

func service(w: float,h: float,kind: String,level: int,primary: bool,tint: Color) -> void:
	if w<3.6: return
	light(Vector3(0,3.11,.31),w*.74,.55,Color(tint,.41 if level==0 else .16))
	if primary and level==0:
		koi_bar(w)
		return
	var side := w*.5-.63
	if kind=="lab":
		for s in [-1.,1.]:
			var p := Vector3(.14*s,1.19,.144)
			a.box(p,Vector3(.055,.49,.066),NIGHT)
			a.face(p+Z*.041,X*.017,Y*.19,SALT)
			a.face(Vector3(s*.58,.32,.128),X*.35,Y*.089,NIGHT)
			for j in 4:
				a.face(Vector3(s*.58,.27+j*.03,.134),X*.34,Y*.005,ZINC)
		if w>=6.4:
			var pad := Vector3(-1.42,1.34,.12)
			a.box(pad,Vector3(.24,.44,.083),NIGHT)
			a.face(pad+Y*.08+Z*.05,X*.091,Y*.062,SKY,4)
			a.face(pad-Y*.09+Z*.05,X*.075,Y*.017,FLAME,4)
			if level!=2: planter(Vector3(w*.5-1.45,.94,.21),1.74)
	elif kind=="depot":
		a.text(Vector3(0,1.57,.105),"FREIGHT",.24,SALT,6)
		if w>7.:
			var panel := Vector3(-side+.49,1.45,.11)
			a.box(panel,Vector3(.63,1.12,.13),ZINC)
			a.face(panel+Z*.072,X*.26,Y*.46,NIGHT)
			for j in 6:
				a.face(panel+Vector3(0,j*.074,.082),X*.22,Y*.015,ZINC)
			a.text(panel+Vector3(0,-.22,.084),"HV",.16,WARM)
			a.beam(panel,panel-Y*1.44,.062,NIGHT)
	else:
		for s in [-1.,1.]:
			var p := Vector3(s*(side-.45),1.53,.12)
			a.face(p,X*.28,Y*.48,Color("dad2b9"))
			a.face(p+Z*.007+Y*.26,X*.25,Y*.18,OXIDE)
			a.text(p+Z*.013+Y*.24,"04",.16,WARM,6)
			for j in 5:
				a.face(p+Vector3(0,-.08*j,.009),X*.205,Y*.012,NIGHT)
		if w>5.8 and h>5. and level==0:
			for j in 2:
				a.beam(Vector3(side-.28,3.6+1.58*j,0),Vector3(side-.28,3.6+1.58*j,.67),.08,NIGHT)
			a.box(Vector3(side-.28,4.41,.58),Vector3(.88,2.36,.24),Color("581d38"))
			for j in 4:
				a.text(Vector3(side-.28,5.18-.53*j,.71),"YUZU"[j],.39,Color("ff8399"))
			light(Vector3(side-.28,4.4,.75),1.16,2.63,Color("f02f7699"))
	if h>=6. and w>=6.:
		var start := Vector3(-side,3.44,.19)
		for j in 2:
			a.beam(start+X*j*.105,start+Vector3(.105*j,h-3.26,.0),.056,NIGHT)
		if w>7.2 and level!=2: planter(Vector3(side-1.16,h-.12,.21),2.23)

func utilities(level: int) -> void:
	# Anchor wires to real rooftops so no support pole sits in a lane.
	var plan: Array = preload("res://scripts/ops/maps_plans.gd").BLOCKS[level]
	var pairs: Array = [[[0,1],[1,2],[3,4],[7,8],[7,10],[10,11]],
		[[0,1],[1,2],[3,5],[7,8],[8,12],[12,11]],
		[[0,1],[1,2],[4,5],[6,8],[6,12],[12,11]]][level]
	for pair in pairs:
		var ends := []
		for k in pair:
			var b: Array = plan[k]
			var p := Vector3((b[0]+b[2])*.5,b[4]+1.92,(b[1]+b[3])*.5+1.55)
			a.beam(p-Y*2.,p+Y*.56,.135,ZINC)
			a.box(p+Y*.2,Vector3(.38,.44,.47),NIGHT)
			a.box(p+Y*.45,Vector3(.39,.071,.48),WARM,4)
			ends.append(p)
		for n in 3:
			a.cable(ends[0]-Y*.18*n,ends[1]-Z*.28*n,2.5-.29*n,.056,NIGHT)
	for sign in [-1,1]:
		a.facing(Vector3(0,.018,29.*sign),Z*sign)
		for i in [-1.,1.]:
			var base: Vector3 = X*(i*4.18)
			a.face(base,X*1.77,-Z*.046,SALT,6)
			a.face(base+Z*.31,X*1.77,-Z*.046,SALT,6)
			for j in 12:
				var point := base+X*(j*.29-1.71)
				a.stroke(point,point+Vector3(.15,0,.29),.135,WARM,6,Y)
		a.text(Vector3.ZERO,["PIER 07","SECTOR 21","STATION 3"][level],.34,SALT,6,true)
		a.reset()
	# Pipes, junction bands and deck lights along the service trench.
	for x in [30.27,33.77]:
		for n in 2:
			var mid := Vector3(x,.45+n*.34,0)
			a.round_pipe(mid-Z*11,mid+Z*11,.115,FLAME if n==0 else ZINC,8)
			for j in 9:
				var p := mid+Z*(j-4)*2.53
				a.round_pipe(p-Z*.045,p+Z*.045,.143,NIGHT,8)
		for z in [-6.,-3.,3.,6.]:
			a.box(Vector3(x,-.61,z),Vector3(.13,.12,1.56),SKY,4)
