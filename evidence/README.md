# 造物场 v0.5.0 验收记录

在 Linux 上使用 Godot 4.7.2 Compatibility。游戏入口测试运行主场景和实际物理模拟。随附的工作台、存档列表和飞行截图均在游戏的图形模式下渲染，工作台测试通过 Godot 文件选择器的选中文件信号和工作台按钮进入实际加载代码。macOS 尚待实机验证。

## 弧光行动、GLB 与自动绑骨

在工程根目录执行 `python3 tools/check_arc.py` 即可在临时副本中复现[自动验收](arc_suite.log)。下表中的链接指向游戏实际画面和运行记录。

| 验收 | 实测内容 |
|---|---|
| [地图布置](arc_custom_map.jpg) · [首次导入](arc_import.log) | 从主场景进入大厅，通过文件选择器选中测试场 GLB。手动设置 A 点，重复导入保留点位。尺寸过小的地图不能覆盖原选择。另检查只有碰撞网格的地图、带屋顶的室内图、三站点地图、出生空间和导航路径。 |
| [武器库](arc_library.jpg) · [校准](arc_custom_gun.jpg) · [实战训练](arc_custom_training.jpg) | ASUKA 样枪分别应用于 AR-27 和 Eclipse。旋转、全长、握持与枪口校准互不串用。移走临时输入文件后，检查第一人称开火、弹量、换弹、丢枪、捡枪，以及导入地图上的机器人移动。 |
| [第二进程](arc_reload.log) · [模型切换](arc_signal_library.jpg) · [取下弹匣](arc_signal_old.jpg) · [更换弹匣](arc_signal_reload.jpg) | 没有临时源文件时仍能再次进入测试场、恢复原装、重新选回旧模型并换装 Signal 27。检查独立弹匣、枪机、扳机、定位点和顶点色。截图来自 Linux 的 Mesa 软件渲染，驱动提示不支持切换垂直同步。图形重启记录含 26 项。随后在无窗口测试中补充了新弹匣复位检查，共 27 项。另用 Blender 4.3.2 后台导入样枪，核对了 9 个网格和 4 个定位点。 |
| [霓虹港](arc_neon.jpg) · [比赛测试](../tests/test_ops_match.gd) | 验证移动、静步、下蹲、跳跃、急停、射击、爆头、换弹、双倍率开镜、经济和阵亡。用受控局面复现安装中断、核心掉落、安装后进攻方团灭、半程拆除、同刻引爆、半场重置和加时。 |
| [机器人对战](../tests/test_ops_live.gd) | 霓虹港自定义单回合，玩家席位不动。9 名机器人自行购买、选路、交火和争夺目标，完成 8 次击杀，防守方 1 比 0 获胜。此项没有完整打完一场 13 分制比赛。 |
| [技能](../tests/test_ops_powers.gd) · [内置地图](../tests/test_ops_maps.gd) | 覆盖 8 名英雄的 32 项技能、烟雾、视线遮挡、传送碰撞复查、陷阱拆除和效果清理。验证三张内置地图的路线、出生区、闸门、玻璃、升降台和绳索。 |
| [自动绑骨](auto_rig.jpg) · [旧版动作迁移](walk_upgrade.log) | Tern 从无骨骼 GLB 到运行时蒙皮、关节修正、试演、主角、NPC、存读档与剧场。Gura 与 Pomni 的旧版默认快步可升级，改动过一个关键帧的自制动作保持原样。 |

本次也重新执行了沙盒主入口的 36 项首次运行检查和 6 项退出重启检查，包含斜坡、门洞、台阶、堆叠、抓取遇墙、焊接、铰链和移走原文件后的读档。模型转换、第一人称握持及机器人路径仍需结合具体 GLB 调整。以下为之前各版本的沙盒专项记录。

## 海港、球赛、主角与剧场

| 验收与实机画面 | 测试内容 |
|---|---|
| [海港全景](harbor_aerial.jpg) · [导览](harbor_guide.jpg) · [通行测试](park.json) | 从运行时地图选择器加载海港 GLB，验证出生、东门到商业街、货运通道、观景栈桥、道路、上看台、从公园走上舞台、球网、球门及掉落复位。 |
| [西港](harbor_west.jpg) · [东岸](harbor_east.jpg) · [中央公园](harbor_park.jpg) · [栈桥](harbor_pier.jpg) · [露天剧场](harbor_stage.jpg) | 同一个 Godot 场景中的五组取景，使用项目的 Compatibility 光照和材质。 |
| [参赛光点](park_beacon.jpg) · [步行入场](park_entry.json) | 从主菜单步行进足球光圈，左键开赛。退赛后穿过中线两侧入口走进排球光圈。两场中途都用 F6 实景拍摄再返回。读档后检查没有重复入口并按 E 再次进入排球场。 |
| [两场比赛的入口联调](sports.json) · [球场音效](match_audio.log) | 测试主菜单与暂停页、身体及视角、开局、传接球、暂停阻止误操作、重赛、终场、退出保留原沙盒。录取混音总线输出，检查两种球、反弹、哨声、欢呼、环境声及暂停恢复。 |
| [一对一排球](volleyball.jpg) · [场上判定](sport_volleyball.json) | 通过按键跑位、发球、接住 NPC 回击、轻吊、跳起扣球，验证触网未过、界外与换发，完成一局抢七。 |
| [五人制足球](futsal.jpg) · [全场数据](futsal.json) | 场上 10 人。验证玩家射门、传球和要球、抢断、接球、门将救球、门柱与横梁反弹、边线球、门球、角球和重开。单独跑完 180 秒 AI 对抗，记录触球、射门和传球。 |
| [第三人称](avatar_shoulder.jpg) · [环视](avatar_orbit.jpg) · [动作](avatar.json) · [相机](player_camera.json) | 从游戏入口切换 Gura 和 Pomni，行走、奔跑、起跳、蹲行、近战、双手持物与开火，保存和读回人物。另测镜头撞墙、回弹、蹲下通过低梁。 |
| [骨骼匹配](rig_mapping.jpg) · [异常命名](rig_mapping.json) | 改名人形骨架，手动重新匹配和保存，复核主角、NPC 与剧场使用同一份匹配结果。 |
| [对话](social_chat.jpg) · [临时排球练习](social_volleyball.jpg) · [结果](social.json) | 沙盒内近距离 J/K 分支对话、玩家接发球、NPC 互相搭话、打球及推动普通道具球。 |
| [剧场编辑器](theater_editor.jpg) · [剧本](theater.json) · [舞台](theater_stage.jpg) · [实录与切镜检测](stage_recording.log) | 三部预设的全部 25 段演出，改演员、台词、时长、动作、机位，自定义 GLB、保存、重开，手动切镜和退出。 |
| [取景验证](locations.json) · [试验场](locations-builtin.jpg) · [导入地图](locations-test_yard.jpg) · [海港](locations-harbor.jpg) · [排球赛](theater_court.jpg) · [足球赛](theater_pitch.jpg) | 实测 F6 调用、脚底与真实地面的关系、镜头切换和返回。被墙阻挡时拒绝穿墙布景，可改选内置舞台。|

在有窗口的机器上可通过以下命令复查。第一次运行前先用编辑器打开工程完成导入。写入测试存档的脚本请使用独立的测试工程或用户目录。重新生成海港模型后，可用最后一行更新 M 键导览的底图。

```sh
godot --path . --resolution 640x360 --fixed-fps 24 --script tests/test_stage_recording.gd
godot --path . --resolution 1152x720 --fixed-fps 120 --script tests/test_park_entry.gd -- --capture
godot --path . --resolution 1280x800 --script tests/capture_park.gd -- --bake-guide
```

## 沙盒基础与历次回归

| 记录 | 验证的交互 |
|---|---|
| [v0.3.1 巡逻实录](walk_cycle.gif) · [步态测量](motion_pack.json) · [旧版动作升级](walk_upgrade.log) | 在试验场连续采样 Gura 和 Pomni 的完整步态周期，记录角色坐标系里的手腕摆幅、手腕与肩的距离、哪侧膝盖领先。同时检查默认巡逻、从文件选择器导入的快步和旧动作缓存升级。 |
| [第一人称射击](gun.json) · [渲染与音频采样](gun_fx_render.json) | 原枪模通过工作台装备。实测单击、按住连发、遮挡、NPC 扣血、空仓和装填。对照画面验证枪口闪光、世界曳迹和接触点，混音器实际输出射击与装填声音。 |
| [地面汽车](kart.json) | 原卡丁车由工作台召唤；测试两种相机、加速、转弯、倒车、刹车、爬坡、阻墙、推动动态道具与上下车。 |
| [工作台子类型](library_subtypes.json) · [保存驾驶位与弹量](driving_loadout.json) · [重启读回](driving_loadout_restart.json) | 走文件选择器导入两份原件，驾驶时屏蔽开火；移走导入源后，独立进程恢复车辆驾驶位和弹量，下车后可继续开火。 |
| [十个地点新建](checkpoint_create.json) · [重启逐档读取](checkpoint_reload.json) | 对十个不同位置/视角输入同一个中文名，逐档读回并推进物理模拟。覆盖第 5 个槽，核对其余 9 个文件逐字不变及备份的原始坐标。 |
| [徒步保存](player_restore_write.json) · [徒步位置恢复](player_restore_read.json) | 带出生标记与无标记地图、连续切换地图、手动重生和骑乘读档。核对加载当帧和 24 个物理帧后的位置、朝向、俯仰。 |
| [存档界面](save_slots_ui.json) · [槽位读写](save_slots_result.log) | 从暂停页按钮新建 26 个独立存档，长列表可滚动，单独选档覆盖。另测同名、空名、中文长名、排序、备份和无效写入。 |
| [Gura 和 Pomni 的装备](loadout_ui.json) | 改选 Gura 时锁定徒手，改回 Pomni 后可以继续选用球棒。原有 Gura 持棒的存档会以徒手恢复。 |
| [模型接地与朝向](model_fit.json) | 实际 Gura 与 Latias 分别以盒形、凸包丢落。Gura 的可见脚底与地面相差不足 1 cm，Latias 静止后保持正向。另用倒置人形骨架验证自动转正，重新打开本地资源库后手动翻转仍生效。Smoller 的上传原件超过 32 MiB 传输上限，本次未能实测。 |
| [从工作台导入四个模型](role_entry.json) · [退出后重启](role_restart.json) | 在新建试验场中装备、召唤、生成两个 NPC，登上 Latias 起飞，并在空中保存。移走四个临时原始 GLB，完全退出。第二个进程从主菜单读档，恢复骑乘、速度、同一武器以及两名角色。另验证无效 NPC 模型不会替换正在游玩的世界。 |
| [飞行](flight.json) | 使用移动键和跳跃键登上真实 Latias。起飞、加速、压坡时的航向变化与速度滞后、下降着陆、离机、飞行读档和第一人称装备显隐均通过。 |
| [球棒](melee.json) | 实际 Naota 连续三次命中 Gura，生命值依次为 100、82、62、36。地图墙体遮挡生效，菜单不能挥击，驾驶时球棒隐藏，下机恢复。 |
| [NPC](npc_system.json) · [独立动作包](motion_pack.json) | 骨骼关节随动作转动，持棒模型跟随手骨。实测 Gura 用右拳攻击 NPC 和反击玩家，命中后 100 HP 降至 92。Pomni 仍可持棒。另验收生命耗尽重生、暂停、击败、恢复 NPC 生命与装备。两名角色均能使用随包的招手待机和快步走。 |
| [存档兼容](save_roles.log) | 旧版存档补齐新字段，缺失的引用逐个报出。非法生命值和重复骑乘记录不会覆盖有效存档。 |
| [初次运行](acceptance_initial.json) · [第二次启动](acceptance_restart.json) · [导入夹具](import_fixtures.log) | 原沙盒 36 项主入口断言和 6 项重启断言通过。覆盖上坡、楼梯、门洞、抓取遇墙、堆叠、撤销、铰链/焊接和失效输入。移走基础示例的原始 GLB 后恢复地图、12 个道具和两个可工作的连接。 |

跨版本读档另用了两个独立游戏进程。先在 v0.3.0 中用动作选择器给两名 NPC 换上旧快步并保存，再用 v0.3.1 打开同一存档。两个角色正在播放的动作和本地缓存都从 7 条轨道升级到 9 条。兼容测试还单独修改了旧动作的一个关键帧，确认再次生成角色后该自选动作的缓存逐字节相同。

**v0.3 游戏画面**　[射击命中](gun_hit.jpg) · [车内驾驶](kart_cockpit.jpg) · [第三人称驾驶](kart_chase.jpg)

**其他游戏画面**　[独立存档与覆写确认](save_slots_ui.jpg) · [Latias 穿越飞行试验场](latias_flight.jpg) · [徒步、NPC 与球棒](roles_on_foot.jpg) · [NPC 工作台](roles_library.jpg) · [导入的基础地图](imported_map.jpg) · [道具预览](prop_library.jpg)

在工程根目录运行 `sh tools/run_acceptance.sh` 可重现各项物理与导入测试。脚本建立独立工程副本和本地测试存档。Mac 上可在命令前设置 `GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot`。
