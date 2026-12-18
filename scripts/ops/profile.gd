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
const GunSkin := preload("res://scripts/ops/gun_skin.gd")
const CUSTOM_START := 3
const PROFILE_KEYS := ["skins","history","bindings","sensitivity","volume","map_id","hero_id","mode","difficulty","custom_maps","gun_skins","gun_presets"]
var custom_maps := []
var gun_skins := {}
# Keep previously fitted models available after changing or restoring a slot.
var gun_presets := {}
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
		for key in PROFILE_KEYS:
			var value = cfg.get_value("arc",key,get(key))
			if typeof(value) == typeof(get(key)): set(key,value)
		for action in KEYS:
			if action not in bindings: bindings[action] = KEYS[action]
		map_id = clampi(map_id,0,map_count()-1)
		for id in gun_skins.keys():
			if not host.assets.has_asset(gun_skins[id].asset):
				note("缺少枪械外观 · " + str(gun_skins[id].asset))
				gun_skins.erase(id)
			else:
				_record_fit(id,gun_skins[id])
		difficulty = clampi(difficulty,0,4)
		hero_id = clampi(hero_id,0,7)
		if not mode in mode_names: mode = "ranked"
		for i in skins.keys():
			if not host.assets.has_asset(skins[i]):
				note("外观文件缺失 · " + str(skins[i]))
				skins.erase(i)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.00001,volume)))

func save_settings() -> bool:
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.00001,volume)))
	var cfg := ConfigFile.new()
	for key in PROFILE_KEYS:
		cfg.set_value("arc",key,get(key))
	if cfg.save(PATH+".pending")!=OK or DirAccess.rename_absolute(PATH+".pending",PATH)!=OK:
		note("设置未能写入，请检查可用磁盘空间")
		return false
	return true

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

func _record_fit(slot:int, settings:Dictionary) -> void:
	var asset:String = settings.asset
	if not gun_presets.has(asset): gun_presets[asset] = {}
	gun_presets[asset][slot] = settings.duplicate(true)

func set_gun_fit(slot:int, settings:Dictionary) -> bool:
	var active := gun_skins.duplicate(true)
	var presets := gun_presets.duplicate(true)
	if settings.is_empty():
		gun_skins.erase(slot)
	else:
		gun_skins[slot] = settings.duplicate(true)
		_record_fit(slot,settings)
	if save_settings(): return true
	gun_skins = active
	gun_presets = presets
	GunSkin.setup(host.assets,gun_skins)
	return false

func local_guns() -> Array:
	var available := []
	for asset in gun_presets:
		if host.assets.has_asset(asset): available.append(asset)
	return available

func map_count() -> int:
	return CUSTOM_START + custom_maps.size()

func map_title(index:int) -> String:
	if index < CUSTOM_START: return map_names[index]
	if index >= map_count(): return "本地地图"
	return custom_maps[index-CUSTOM_START].name

func map_code(index:int) -> String:
	return ["NEON HARBOR","SOLARIS","FROSTLINE"][index] if index<CUSTOM_START else "LOCAL    /    GLB"

func draft_file(path:String, kind:String) -> Dictionary:
	var store = preload("res://scripts/asset_store.gd").new()
	var role := "map" if kind=="map" else "prop"
	var id:String = store.import_glb(path,role,"",false,true)
	if id=="":
		ui.note(store.last_error)
		return {}
	return {"store":store,"asset":id,"name":store.get_entry(id).name,"path":path,"role":role}

func commit_file(data:Dictionary) -> bool:
	if not data.has("path"): return true
	var entry:Dictionary = data.store.get_entry(data.asset)
	if not FileAccess.file_exists(data.path) or FileAccess.get_sha256(data.path)!=entry.sha256:
		ui.note("文件已移动或修改，请重新选择")
		return false
	if host.assets.import_glb(data.path,data.role,data.asset)=="":
		ui.note(host.assets.last_error)
		return false
	return true

func remember_map(data:Dictionary,markers:Dictionary,sites:int) -> int:
	var next := {"asset":data.asset,"name":data.name,"markers":markers.duplicate(true),"sites":sites}
	var index := -1
	var previous := custom_maps.duplicate(true)
	var was := map_id
	for i in custom_maps.size():
		if custom_maps[i].asset==data.asset: index = i
	if index<0:
		index = custom_maps.size()
		custom_maps.append(next)
	else: custom_maps[index] = next
	map_id = index + CUSTOM_START
	if save_settings(): return map_id
	map_id = was
	custom_maps = previous
	return -1
