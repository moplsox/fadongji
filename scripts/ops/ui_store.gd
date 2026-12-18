extends "res://scripts/ops/ui_canvas.gd"
## One weapon register serves both the gallery and the live economy.
const T := preload("res://scripts/ops/tuning.gd")
const Catalog := preload("res://scripts/ops/catalog.gd")
const Models := preload("res://scripts/ops/arms_catalog.gd")
const GROUPS := [[0,1,2,3,4,18],[5,6,7,8,16,17],[9,10,11,12,21,22],[13,14,15,23,24]]
const TITLE := ["手枪","冲锋枪 / 霰弹枪 / 机枪","步枪","狙击枪"]
var live := false
var stage: TextureRect
var _current := -1
var _cards := {}
var _recipients := []
var _intent := -1
var _pinned := false
var _free := false
var _local := []
var _cursor := 0

func setup(owner_ui) -> void:
	super(owner_ui)
	live = ui.page=="shop"
	_free = live and g.practice()
	if live and ui.shop_item>=18: ui.shop_item = 1
	if not live and ui.shop_item>18: ui.shop_item = 9
	stage = Stage.new()
	add_child(stage)
	stage.setup(Rect2(964,208,396,186),false)
	if not live: _local = g.local_guns()
	_focus(ui.shop_item)
	hit(Rect2(1209,47,173,54),"关闭商店" if live else "返回大厅",_close)
	for col in 4:
		for row in GROUPS[col].size():
			var id: int = GROUPS[col][row]
			if not live and id>18 or live and id==18: continue
			var box := Rect2(56+219*col,174+89*row,209,82)
			_cards[id] = box
			var b := hit(box,_title(id),_choose.bind(id),_hover_card.bind(id))
			b.mouse_exited.connect(_cancel_hover.bind(id))
			if live: b.gui_input.connect(_card_input.bind(id))
	if not live:
		hit(Rect2(963,760,210,60),"导入枪械 GLB",ui.choose_file.bind("gun"))
		hit(Rect2(1182,760,179,60),"校准枪械",ui.edit_gun)
		if _local.size()>1:
			hit(Rect2(56,752,59,62),"上一个枪模",_cycle.bind(-1))
			hit(Rect2(603,752,59,62),"下一个枪模",_cycle.bind(1))
		if _local:
			hit(Rect2(678,752,245,62),"试装本地枪模",_try_local)
		return
	if g.phase=="buy": hit(Rect2(1008,47,182,54),"提前开局",g.skip_buy)
	hit(Rect2(963,670,398 if _free else 194,60),"购买装备",_order)
	if not _free: hit(Rect2(1167,670,194,60),"出售装备",_resell)
	hit(Rect2(963,743,398,51),"请求队友购买",_request)
	for a in g.actors:
		if a.team==g.me.team and a!=g.me:
			hit(Rect2(56+219*_recipients.size(),759,209,80),"赠送给 "+a.title,_gift.bind(a))
			_recipients.append(a)

func _cycle(direction:int) -> void:
	_pinned = true
	_intent = -1
	_cursor = posmod(_cursor+direction,_local.size())

func _try_local() -> void:
	ui.open_local_gun(_local[_cursor])

func _close() -> void:
	if live: g.open_panel("")
	else: ui.show_page("lobby")

func _title(id: int) -> String:
	if id<=18: return g.guns[id].name
	if id<23: return "轻型护甲" if id==21 else "重型护甲"
	return g.powers.info(g.me.hero,id-23).name

func _price(id: int) -> int:
	if _free: return 0
	if id<=18: return g.guns[id].price
	if id<23: return T.ARMOR[id-21]
	return g.powers.info(g.me.hero,id-23).price

func _owned(id: int) -> bool:
	if id<18: return id in g.me.inventory
	if id<23: return g.me.armor >= (id-20)*25
	return g.me.charges[id-23] >= g.powers.info(g.me.hero,id-23).max

func _balance(id: int) -> int:
	# Replacing a till purchase returns the old item first, including
	# this round's light vest when upgrading to heavy armor.
	if _free or _owned(id): return g.me.cash
	var old := -1
	if id<18: old = g.me.inventory[1 if id<5 else 0]
	elif id==22: old = 21
	return mini(T.LIMIT,g.me.cash+g.me.refunds.get(old,0))-_price(id)

func _focus(id: int) -> void:
	if id==_current: return
	ui.shop_item = id
	_current = id
	if not live and g.gun_skins.has(id):
		var chosen := _local.find(g.gun_skins[id].asset)
		if chosen>=0: _cursor = chosen
	stage.visible = id<=18
	if id<=18: stage.set_subject(Models.build(id))

func _hover_card(id: int) -> void:
	# Debounce long sweeps so they don't allocate an entire row of models.
	if _pinned: return
	_intent = id
	await get_tree().create_timer(.11 if live else .042).timeout
	if is_inside_tree() and _intent==id: _focus(id)

func _cancel_hover(id: int) -> void:
	if _intent==id: _intent = -1

func _choose(id: int) -> void:
	_pinned = not live
	_intent = -1
	_focus(id)
	if live: _order()

func _card_input(event: InputEvent,id: int) -> void:
	if not event is InputEventMouseButton or not event.pressed: return
	if event.button_index not in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]: return
	_intent = -1
	_pinned = event.button_index==MOUSE_BUTTON_MIDDLE and not (_pinned and _current==id)
	_focus(id)
	if event.button_index==MOUSE_BUTTON_RIGHT and not _free: _resell()

func _order() -> void:
	var title := _title(_current)
	if g.buy(g.me,_current): ui.note(("已装备" if _free else "已购买") + "    /    " + title)
	else: ui.note("无法购买    /    请核对资金、已持有装备与技能次数")

func _resell() -> void:
	if g.sell(g.me,_current): ui.note("已退回    /    " + _title(_current))
	else: ui.note("仅可退回本回合购买且尚未使用的装备")

func _request() -> void:
	if _current>=18: ui.note("仅可为枪械请求支援")
	elif g.request_gun(_current): ui.note("收到队友赠送的 " + _title(_current))
	else: ui.note("目前没有队友可以代购这把武器")

func _gift(a) -> void:
	if _current>=18: ui.note("只能赠送枪械")
	elif g.gift(a,_current): ui.note("已将 %s 赠送给 %s" % [_title(_current),a.title])
	else: ui.note("无法赠送    /    检查资金或目标装备")

func _draw() -> void:
	if not _cards: return
	if live: rect(0,0,1440,900,Color(INK,.75))
	mark(56,54,1.2,SEA)
	label(118,86,"购买装备" if live else "武器库",32,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	badge(1209,47,173,54,"关闭  /  "+g.key_text("shop") if live else "返回大厅",SALT,CARD,17)
	if live:
		label(303,73,"可用资金",14,DIM)
		label(303,101,"¤ %d" % g.me.cash,22,SEA,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
		var remainder := _balance(_current)
		if _free:
			label(461,87,"本模式免费补给",18,SEA)
		else:
			label(461,73,"购买后",14,DIM)
			label(461,101,"¤ %d" % remainder,22,SEA if remainder>=0 else FIRE,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
		if g.phase=="buy":
			if g.target>1:
				label(608,73,"下回合预计最低",14,DIM)
				label(608,101,"¤ %d" % _floor_cash(remainder),22,SEA,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
			right(820,88,156,"剩余  %02d s" % ceili(g.clock),18,GOLD)
			badge(1008,47,182,54,"提前开局",INK,SEA,17)
	else:
		label(282,82,"18 款枪械     /     战术匕首",19,SEA)
	line(56,122,1382,122,LINE)
	for col in 4:
		label(56+219*col,158,TITLE[col],16,DIM)
	for id in _cards: _draw_card(id,_cards[id])
	plate(942,133,440,710,Color(NIGHT,.96),24.)
	if _current<=18: _specs()
	else: _utility()
	if live:
		# Skill charges are returned one at a time.
		var refund := mini(g.me.refunds.get(_current,0),_price(_current))
		var caption := "免费装备" if _free else "购买   ¤ %d" % _price(_current)
		if _owned(_current): caption = "已持有" if _current<23 else "次数已满"
		if _current==21 and g.me.armor>25: caption = "已配备重甲"
		badge(963,670,398 if _free else 194,60,caption,INK,SEA if _balance(_current)>=0 and not _owned(_current) else DIM,18)
		if not _free: badge(1167,670,194,60,"出售   ¤ %d" % refund,SALT,CARD if refund else FADE,17)
		badge(963,743,398,51,"请求队友购买    /    "+_title(_current) if _current<18 else "仅枪械可请求或赠送",SALT if _current<18 else DIM,CARD,16)
		label(56,738,"赠送枪械    /    选择接收队友",16,SEA)
		right(338,738,583,("已锁定    /    " if _pinned else "当前选择    /    ")+_title(_current),16,GOLD if _pinned else DIM)
		for i in _recipients.size():
			var a = _recipients[i]
			var x := 56+i*219
			plate(x,759,209,80,Color(CARD,.82))
			portrait(x+12,772,54,a.hero,SEA)
			label(x+78,792,a.title,16,SALT,126)
			label(x+78,817,"¤ %d" % a.cash,15,DIM)
		if not ui.notice.visible:
			var hint := "单击装备" if _free else "单击购买，右键退货"
			label(56,876,hint+"。中键锁定或解锁选择，点击队友头像赠送所选枪械。",15,DIM)
	else:
		label(56,736,"本地枪模    /    %d"%_local.size(),16,SEA)
		if _local:
			var asset:String = _local[_cursor]
			var title:String = g.host.assets.entries[asset].name
			plate(56,752,606,62,CARD)
			if _local.size()>1:
				chevron(85,783,-1,SALT)
				chevron(633,783,1,SALT)
			label(119,790,title,18,SALT,407)
			right(522,789,77,"%d / %d"%[_cursor+1,_local.size()],16,DIM)
			badge(678,752,245,62,"试装到 "+_title(_current),SEA,FADE,17)
		else:
			label(56,790,"导入并应用外观后，可在这里重新选用已保存的枪模。",18,SALT)
		label(56,854,"点击武器锁定型号，拖动预览可旋转。更换外观保留原武器性能。",16,DIM)

func _floor_cash(after: int) -> int:
	if g.round_no+1==g.target: return g.initial
	if g.overtime or g.round_no==2*g.target-2: return 5000
	var no_spend: int = g.me.cash if after<0 else after
	var reward: int = T.WIN if g.scores[1]==g.target-1 else T.LOSS[clampi(g.me.streak,0,2)]
	return mini(T.LIMIT,no_spend+reward)

func _draw_card(id: int,r: Rect2) -> void:
	var x := r.position.x
	var y := r.position.y
	var selected := id==_current
	var owned := false
	var funds := true
	if live:
		owned = _owned(id)
		funds = _balance(id)>=0
	var c := SEA if selected or owned else (SALT if funds else DIM)
	plate(x,y,209,82,Color(FADE,.98) if selected else Color(CARD,.76))
	if selected: rect(x,y,4,82,SEA)
	if id<=18:
		gun(x+15,y+29,86,id,c)
		right(x+104,y+33,90,g.guns[id].category,14,DIM)
	elif id<23:
		shield(x+34,y+29,17 if id==21 else 20,c)
		label(x+65,y+34,"25 点" if id==21 else "50 点",16,c)
	else:
		skill(x+36,y+30,42,g.me.hero,id-23,c)
		label(x+65,y+34,"剩余 %d 次" % g.me.charges[id-23],15,c)
	label(x+14,y+70,_title(id),16,c,130,HORIZONTAL_ALIGNMENT_LEFT,selected)
	var tag := "免费" if _price(id)==0 else str(_price(id))
	if owned: tag = "已满" if id>=23 else "持有"
	if id==21 and g.me.armor>25: tag = "已升级"
	if not live and g.gun_skins.has(id): tag = "自选"
	if _pinned and selected: tag = "锁定"
	right(x+131,y+70,63,tag,16,GOLD if owned or (_pinned and selected) else c)

func _specs() -> void:
	var w: Dictionary = g.guns[_current]
	label(965,180,w.name,30,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	right(1169,178,183,w.category+"    /    "+("免费" if _free else "¤ %d" % w.price),16,SEA)
	rect(963,207,397,187,Color(INK,.65))
	for i in 17: line(980+22*i,213,980+22*i,388,Color(LINE,.20))
	for i in 8: line(966,219+23*i,1356,219+23*i,Color(LINE,.20))
	label(965,425,w.note,17,SALT,287)
	right(1252,425,106,"装备 %.2f s"%w.equip,15,DIM)
	var units := "伤害" if w.pellets==1 else "%d 弹片" % w.pellets
	var columns := [units,"0–%d m" % w.falloff[0],"%d–%d m" % [w.falloff[0],w.falloff[2]],"%d m+" % w.falloff[2]]
	for i in 4: center(956+i*100,464,100,columns[i],15,DIM)
	for row in 3:
		var zone: String = ["头部","胸部","腿部"][row]
		var y := 492+row*27
		center(956,y,100,zone,16,SALT)
		for i in 3:
			var dmg := Catalog.damage_at(w,zone,[0,w.falloff[0],w.falloff[2]][i])
			center(1056+i*100,y,100,str(roundi(dmg)),17,GOLD if dmg>=150. else SEA,true)
	line(965,561,1359,561,LINE)
	var names := ["射速 / 秒","穿透","弹匣","换弹 / 秒","移速 m/s","开镜倍率"]
	var vals := ["%.2f"%w.rate,"%.2f"%w.pen,"%d / %d"%[w.mag,w.reserve],"%.2f"%w.reload,"%.2f"%w.speed,"%.2f"%w.zoom]
	for i in (3 if live else 6):
		var y := 588+75*(i/3)
		center(951+(i%3)*136,y,136,names[i],15,DIM)
		center(951+(i%3)*136,y+30,136,vals[i],20,SALT,true)
	if not live:
		label(965,735,"首发误差     %.2f°     /     精度恢复    %.2f s" % [w.spread,w.recover],16,SEA)
		badge(963,760,210,60,"＋ 导入枪械 GLB",INK,SEA,18)
		badge(1182,760,179,60,"校准 / 还原" if g.gun_skins.has(_current) else "选择外观",SALT,CARD,17)

func _utility() -> void:
	label(965,180,_title(_current),28,SALT,-1,HORIZONTAL_ALIGNMENT_LEFT,true)
	if _current<23:
		shield(1160,325,73,SEA)
		center(962,470,395,"护甲补至 %d 点" % [25,50][_current-21],21,SALT,true)
		center(962,524,395,"护甲吸收部分伤害，耗尽后由生命值承担。",16,DIM)
	else:
		var info: Dictionary = g.powers.info(g.me.hero,_current-23)
		skill(1160,325,157,g.me.hero,_current-23,OP[g.me.hero])
		paragraph(980,470,354,info.desc,19,SALT)
		label(980,576,"使用次数    %d / %d" % [g.me.charges[_current-23],info.max],18,SEA)
		label(980,613,"冷却 %.1f s    /    持续 %.1f s" % [info.cooldown,info.duration],16,DIM)
