# 无骨骼角色与动作

1. 在沙盒按 **Q → 主角 → 导入本地 GLB**，选择站姿人形。随附原创样本 [Tern 巡检员](../samples/models/tern_unrigged.glb) 特意只包含网格和材质。点击「使用此主角」即可在第三人称控制它。通过 NPC 页导入后也能直接生成角色。
2. 无骨骼模型进入「匹配骨骼」会打开自动绑骨面板。先核对脚朝下、脸朝镜头。方向不对时返回模型库，用朝向按钮纠正。若导入为主角时比例检查未通过，可先作为道具导入，校正朝向后再以主角身份导入同一文件。
3. 拖动肩、肘、腕和髋、膝、踝圆点。切换侧面可调深度。关节点重合时先从下拉框选中。关闭「同步另一侧」可分别微调左右肢体。点击「试演动作」检查走、跑、招手、挥拳、跳跃、持枪。点「返回调整关节」继续修正，或「重置为自动估计」从头校准。
4. 保存后重新选用主角、生成 NPC 或重开小剧场。当前校准与资源 ID、文件版本、朝向关联，写到本机 `user://auto_rigs/`，游戏不会改写源 GLB。动作与普通带骨架角色共用。已有骨骼的模型仍使用原骨架和手工关节匹配。

![自动绑骨编辑器，正视图可拖动关节](../evidence/auto_rig.jpg)

## 适用范围

- 推荐单个直立、对称、四肢分开的 A 或 T 站姿人形，米制、Y 向上、面朝 +Z。估算依据为轮廓、腿间空隙、臂展和人体比例。结果是运行时 `Skeleton3D`、15 个关节、每顶点最多四项权重和每个网格的逆绑定矩阵。实例之间共享只读蒙皮资源，各自控制姿势。普通道具、地图保留原始几何。
- 这套算法没有对手指、表情、头发、长裙、尾巴单独绑骨。手贴身体、肢体交叉、身体比例夸张或附件遮住轮廓时会有误判和拉伸，校准仍无法解决时请在 Blender 中单独修正权重。非人形、坐卧姿势、多角色合一、无效或残缺的原有骨架不在自动绑定范围。首次处理复杂网格时会花时间重建顶点数组。
- Tern 的可编辑源为 [Blender Python 脚本](../tools/generate_tern.py)。在项目根目录用 Blender 4.3.2 运行 `blender --background --factory-startup --threads 1 --python tools/generate_tern.py`。导出文件的稳定 ID 为 `author_prop_tern_unrigged`，原点位于双脚之间。样本没有内嵌骨架或动作。

## 入口验收

在 Linux 上针对隔离的用户目录运行以下脚本。它会操作文件选择器、删除用户目录里的临时源文件、检查绑定前后网格和单臂形变、试演并保存校准，最后验证角色切换、NPC、多实例、存读档与小剧场。建议使用干净的验收目录，脚本会写入测试存档。

```sh
XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script tests/test_auto_rig.gd
```

去掉 `--headless`、在末尾加 `-- --capture` 会在 `user://` 保存正面和侧面的实际渲染截图。

## 步态与旧动作

角色创建时按照骨盆高度、大小腿长度和站姿重建步幅。支撑脚向后移，摆动脚屈膝离地，骨盆侧移、肩髋反向扭转，手肘略落后于肩膀。NPC、主角和剧场按照实际移动距离调整步频。已有的自制动作会保留，内置快步缓存只在校验值匹配旧版时升级。缺少必要关节的角色沿用基础动作。足部轨迹在绑定时烘焙，没有逐步检测阶梯和斜坡，极端速度、陡坡和特殊体型仍可能滑步。

## 角色修复与独立导出

**v0.5.1** 在角色实例上处理蒙皮。普通道具、已有资源 ID 和源文件保持原样。更新后可直接从主角库重新选用旧模型。若曾保存错误的手动关节，请先在「匹配骨骼」中重置并保存。

- **Samantha** 的四套骨架分别控制身体、头发、头和手环。游戏检查网格名、骨骼链与静止位置，把各部分的蒙皮换算到主骨架的绑定空间。头发随头转，颈肩跟随胸部与锁骨，手环跟随腕骨和前臂。游戏没有新增独立的面部表演轨道。导出工具把原模型合为一套 405 骨骼的骨架，保留 20 张贴图、19 个面部表情和 4 个身体形态。该版本来自 Kanbara914 整理的《Until Dawn》2024 角色，原版权信息保留在 GLB 内。
- **Osaka** 的特定无骨架版本按文件内容识别。角色整体转至 +Z，头发绑定至头部，裙摆在双腿和骨盆间分配权重。已手动绕 Y 轴旋转 180° 的角色不会再翻转。独立版身高 1.70 米，含 15 个关节。原模型 [Osaka (Ayumu Kasuga)](https://sketchfab.com/3d-models/osaka-ayumu-kasuga-b7bfa61399f54a3eafedcf5fb7faf385) 由 [The Ultimate Time](https://sketchfab.com/Fox_Studios) 制作，许可为 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。
- 对其他分层模型，只有骨名、层级、静止姿势和变换等符合条件的副骨架才共享主骨架。手工编辑过结构、重新导出或不同版本的 GLB 可能无法自动匹配。衣物仍采用骨骼蒙皮，极端姿势可能局部穿插。

如需独立 GLB，可在项目根目录执行以下命令。需要 Python 3.10+、NumPy 和 Godot 4 的标准精度版本。将路径换成原文件和未被占用的输出路径。脚本只适用于上述版本，两份输出都可单独通过游戏文件选择器导入。原有存档继续使用旧资源 ID。

```sh
export GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot
python3 tools/repair_samantha.py ~/Downloads/Samantha.glb ~/Downloads/Samantha_fixed.glb
python3 tools/repair_osaka.py ~/Downloads/osaka_ayumu_kasuga.glb ~/Downloads/Osaka_fixed.glb
```

## v0.5.1 跑步验收

跑步周期按 80 段烘焙，后蹬接近腿长时逐渐减小脚的伸展，抬脚时先收后跟再向前摆腿。走跑过渡保持左右脚相位，并按每秒完整跨步周期数平滑变速。短腿角色的上限为每秒 2.32 个周期，极端身材在高速下仍可能滑步。程序化战术角色也采用同一套足部轨迹。

在 Linux 上用 Godot 4.7.2 和隔离用户目录从主场景运行下列可选回归。需要本地原件。无外部模型时，`python3 tools/check_arc.py` 仍会验证 Tern、双层骨架、走跑切换和原有战术模式。

```sh
export XDG_DATA_HOME="$(mktemp -d)"
godot --headless --path . --fixed-fps 120 --script tests/test_character_fit.gd -- /path/to/osaka_ayumu_kasuga.glb /path/to/Osaka_fixed.glb
godot --headless --path . --fixed-fps 120 --script tests/test_samantha.gd -- /path/to/Samantha.glb
godot --headless --path . --fixed-fps 120 --script tests/test_run_cycle.gd -- /path/to/Samantha.glb /path/to/osaka_ayumu_kasuga.glb
```

- 通过游戏文件选择器回调换装。Samantha 的四骨架版按先前的下载记录和转换脚本复现。它与独立修复版各采样 300 帧，覆盖跑、走、跳、蹲行和挥拳，43 对颈肩接缝顶点的最大间距均小于 0.001 毫米。测量仅代表这圈接缝。
- Osaka 的主角、手动转向、NPC 和独立版分别采样 72 帧，眼睛位于头部前方，85 个头发顶点保持相对位置。两份独立导出均用 Blender 4.3.2 重新导入核对。
- Tern、Gura、Pomni、Samantha、Osaka 和两份独立修复版通过 W、Shift、松开 Shift、停步测试。对单个跑步周期等分采样 120 次，Samantha 的头关节垂直起伏从 15.9 厘米降至 8.1 厘米。该采样频率不代表实时渲染帧率。
