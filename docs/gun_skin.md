# 弧光行动 · 自制枪械外观

为指定武器选择 GLB。可用项目里的 `samples/models/ak47_asuka__blood_strike.glb` 试装步枪。模型会复制到本地资源库。外观按武器型号共享，适用于第一人称、队友、对手、掉落物及武器预览。换装不会改变射速、弹量、弹道和命中判定。

## 在游戏里切换

1. 打开 **弧光行动 → 武器库**，单击型号锁定选择，再按右下角的「导入枪械 GLB」。在 Blender 里导出 glTF 2.0 的二进制 GLB，将贴图打包。导入后先在独立的 3D 预览里检查模型。
2. 拖动预览旋转检查。用 X、Y、Z 按钮以 90° 为单位纠正朝向。青色点表示右手，黄色点表示左手，红色点表示枪口。全长可调 5 至 200 厘米。点下方的「步长」在 0.5 和 5 厘米间切换。长枪页面点「切换到左手」可以把托枪位置和枪口分开调。
3. 按「应用到」保存。进入训练场，按 B 免费装备，右键开镜，按 Y 检视。要再调整或还原，回到武器库选同一型号，点击「校准 / 还原」。按 Esc 取消预览。
4. 已应用的模型保存在「本地枪模」中。点击目标型号，用列表箭头切换模型，点「试装到」预览，再点应用。不同型号独立保存每个模型的校准值。恢复原装后，本地列表仍保留此前的配置。

![校准枪身和握点](../evidence/arc_custom_gun.jpg)

## 校准

尽量只导出武器本身，并应用物体变换。系统沿最长轴估算枪管方向。先旋转到枪口朝前、弹匣朝下，再调整整枪长度。移动模型让握把对齐右手，最后调整枪口火光位置。游戏内握点为原点，右方为 +X，上方为 +Y，前方为 −Z。枪口微调叠加在整枪位移上。

如能编辑源模型，可添加以下命名的空节点，以覆盖相应的自动估算值。

| 节点 | 放置位置 |
| --- | --- |
| GripPoint | 右手掌心 |
| MuzzlePoint 或 TipPoint | 枪管出口 |
| SupportPoint | 长枪左手托持位置 |
| SightPoint | 瞄准时的视线中心 |

## 活动部件

第一人称可驱动独立的刚性节点或节点组。使用 `Magazine`、`Trigger`、`Bolt`、`Slide`、`Ejection`、`Pump`、`Optic`、`Muzzle` 分别表示弹匣、扳机、枪机、套筒、抛壳盖、泵动护木、瞄具和枪口装置。建议将同一部件放在同一个命名组下，保持各组相互独立。泵动护木只在原武器有对应动作时生效。

整块网格、骨骼模型和未命名部件随整枪运动。不会自动拆分几何体或播放文件自带的动画。示例 AK 的部件使用数字编号，默认仅有整枪动作。资源缺失时会回退到原版模型。

## 带独立部件的制作样本

[Signal 27](../samples/models/signal_27.glb) 是基于项目原创 AR-27 结构制作的浅色涂装。它把 9 个网格和 4 个定位点一起写入自包含 GLB。可在 Blender 中用 glTF 2.0 导入，查看层级、节点朝向、握持点和顶点色。按游戏默认朝向，右手握点位于原点，枪口朝 −Z，枪身上方朝 +Y。独立的弹匣和弹匣内的弹药以 `Magazine`、`Magazine_Round` 命名，两个网格会跟随同一段换弹动作。

从项目根目录用 Godot 4.7.2 运行 `godot --headless --path . --script tools/export_signal.gd` 即可重建。导出脚本复用 [枪械几何](../scripts/ops/arms_catalog.gd)，将实时着色器用到的颜色转为 glTF 顶点色及金属度、粗糙度材质。作者 ID 是 `signal_27_v1`，应用后本机 ID 为 `author_prop_signal_27_v1`。保持原点和尺寸时可沿用作者 ID 更新涂装，改变几何尺寸时请在脚本中为新变体更改文件名和 ID。


[查看两套已保存的外观](../evidence/arc_signal_library.jpg) · [取下旧弹匣](../evidence/arc_signal_old.jpg) · [换入新弹匣](../evidence/arc_signal_reload.jpg)

使用 Blender 4.3.2 从项目根目录检查导出文件，命令如下。

```sh
blender --background --factory-startup --threads 1 --python-exit-code 1 --python-expr 'import bpy, os; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=os.path.abspath("samples/models/signal_27.glb")); objects=bpy.context.scene.objects; assert len([o for o in objects if o.type=="MESH"])==9 and all(objects.get(n) for n in ["GripPoint","MuzzlePoint","SupportPoint","SightPoint"])'
```
