extends Node3D
## Separated from sandbox bindings and saves. Button IDs are negative.
const PATH := "user://arc_profile.cfg"
const KEYS := {"forward":KEY_W,"back":KEY_S,"left":KEY_A,"right":KEY_D,"jump":KEY_SPACE,
	"walk":KEY_SHIFT,"duck":KEY_CTRL,"shoot":-1,"aim":-2,"reload":KEY_R,"primary":KEY_1,
	"pistol":KEY_2,"knife":KEY_3,"device":KEY_4,"c":KEY_C,"q":KEY_Q,"e":KEY_E,"x":KEY_X,
	"use":KEY_F,"drop":KEY_G,"shop":KEY_B,"board":KEY_TAB,"map":KEY_M,"pause":KEY_ESCAPE,
	"next":-5,"prev":-4,"inspect":KEY_Y,"skip":KEY_ENTER}
const labels := {"forward":"前进","back":"后退","left":"左移","right":"右移","jump":"跳跃",
	"walk":"静步","duck":"下蹲","shoot":"开火","aim":"开镜","reload":"换弹","primary":"主武器",
	"pistol":"副武器","knife":"匕首","device":"相位核心","c":"技能一","q":"技能二","e":"招牌技能",
	"x":"终极技能","use":"互动 / 拆除","drop":"丢弃","shop":"商店","board":"计分板","map":"战术地图",
	"pause":"暂停","next":"下一件","prev":"上一件","inspect":"检视","skip":"结束购买"}
const map_names := ["霓虹港","日耀基地","极地前线"]
const mode_names := {"ranked":"竞技模式","quick":"快速模式","training":"训练场","custom":"自定义比赛","deathmatch":"死亡竞赛"}
var mode := "ranked"
var difficulty := 1
var hero_id := 0
var map_id := 0
var bindings := KEYS.duplicate()
var skins := {}
var history := []
var sensitivity := .002
var volume := .72
var previous_db := 0.
var host
var shell
var ui
var notice := ""
var notice_left := 0.

func note(text:String) -> void:
	notice = text
	notice_left = 2.6

func defaults() -> void:
	bindings = KEYS.duplicate()
	sensitivity = .002
	volume = .72

func read_settings() -> void:
	previous_db = AudioServer.get_bus_volume_db(0)
	var cfg := ConfigFile.new()
	if cfg.load(PATH)==OK:
		for key in ["skins","history","bindings","sensitivity","volume","map_id","hero_id","mode","difficulty"]:
			var value = cfg.get_value("arc",key,get(key))
			if typeof(value) == typeof(get(key)): set(key,value)
		for action in KEYS:
			if action not in bindings: bindings[action] = KEYS[action]
		map_id = clampi(map_id,0,2)
		difficulty = clampi(difficulty,0,4)
		hero_id = clampi(hero_id,0,7)
		if not mode in mode_names: mode = "ranked"
		for i in skins.keys():
			if not host.assets.has_asset(skins[i]):
				note("外观文件缺失 · " + str(skins[i]))
				skins.erase(i)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.00001,volume)))

func save_settings() -> void:
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.00001,volume)))
	var cfg := ConfigFile.new()
	for key in ["skins","history","bindings","sensitivity","volume","map_id","hero_id","mode","difficulty"]:
		cfg.set_value("arc",key,get(key))
	if cfg.save(PATH+".pending")!=OK or DirAccess.rename_absolute(PATH+".pending",PATH)!=OK:
		note("设置未能写入，请检查可用磁盘空间")

func key_text(action:String) -> String:
	var code:int = bindings.get(action,0)
	if code < 0: return ["","鼠标左键","鼠标右键","鼠标中键","滚轮上","滚轮下","侧键 1","侧键 2"][mini(7,-code)]
	return OS.get_keycode_string(code)

func input_code(event:InputEvent) -> int:
	if event is InputEventKey:
		return event.physical_keycode if event.physical_keycode else event.keycode
	if event is InputEventMouseButton: return -event.button_index
	return 0

func rebind(action:String,event:InputEvent) -> bool:
	var code := input_code(event)
	if code == 0 or action not in KEYS: return false
	var previous = bindings.find_key(code)
	if previous!=null: bindings[previous] = bindings[action]
	bindings[action] = code
	return true

func import_hero(index:int,path:String) -> String:
	var id:String = host.assets.import_glb(path,"prop","",true)
	if id.is_empty(): return host.assets.last_error
	var test = preload("res://scripts/player_avatar.gd").new()
	add_child(test)
	test.setup(host)
	var ok:bool = test.set_model(id)
	var why:String = test.last_error
	test.free()
	if not ok: return why
	skins[index] = id
	save_settings()
	return ""

func clear_hero(index:int) -> void:
	skins.erase(index)
	save_settings()

func make_hero(index:int,ally:bool) -> Node3D:
	if index in skins:
		var avatar = preload("res://scripts/ops/skin.gd").new()
		avatar.host = host
		avatar.asset = skins[index]
		avatar.hero = index
		avatar.ally = ally
		return avatar
	var native = preload("res://scripts/ops/heroes.gd").new()
	native.setup(index,ally)
	return native
