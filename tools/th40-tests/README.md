# 夏夜祭原生移植

夏夜祭在当前目录使用 TH40，level 38，练习卡 ID 保持不变。

## 内容与入口

- 练习：关卡练习、符卡练习增加“夏夜祭原作”。
- 顺序模式：`thsss_lunatic` 六面、`thsss_extra` Extra，均为包含 FSC 的全阶段路线。
- 90 个阶段：51 个符卡位置、27 个非符、12 个道中片段。机体分支实际引用 81 个符卡类。
- 四条攻击路线 A/B/C/D 对应原作灵梦、魔理沙、早苗、恋，均使用原作行走图和独立射击配置。
- 纳入全部 937 个原 MBG 的离线编译结果；当前阶段入口按项目 th31–th35 的范围选择 Lunatic/Extra。
- 1159 个原图切片、43 个音效、15 首音乐；音乐循环点取原 GameState/Story 的 PCM 样本参数。

游戏运行时只加载 Lua 常量和已编译的 Lua 回调，不读取 MBG，不运行 CrazyStorm、C# 或中文事件解释器。
点弹、敌机、直线/射线、曲线分别使用原生 `bullet`、`enemy`、`laser`、`bent_laser` 派生对象；
发射器、遮罩、特效使用原生 `object`。手动运动对象的引擎 `vx/vy` 保持零。

## 来源与时钟

来源是本地 THSSS.exe 反编译出的 `Boss_*`、`SpellCard_SSS*`、`GameState_SSS*`、
`CS_Data`、`BaseEmitter_CS`、`EventGroup`、`Execution` 等，以及原作 CS/Image/Sound/BGM。
`mod/GAME/th40/source_manifest.json` 记录原 exe 与 937 个文件的 SHA-256；
`phase_manifest.json` 记录阶段与源类、难度分支、HP、防御、时间和攻击文件的对应关系。

阶段顺序取 Boss 的 Life/Ctrl 调用链。连续道中保持原 TimeMain，Boss 在场只阻止新的道中根发射器；
B 段等待中 Boss 退场后，从实际 TimeMain 续接。第一面偏移为 `+60`，其余为 `-60`。
四、六面只有贯穿全道中的 A 控制器。四面目录中的 B 文件未被原 GameState 调用，因此不加入流程。
每面按原代码重建 `MyRandom(0)`，道中和 Boss 共用该状态。

## 已知差异

1. Direct3D 场景使用原始几何与时间轴；蓄力粒子仍由兼容层绘制；直线与曲线激光使用 LuaSTG 原生碰撞。
   射线椭圆判定、反射激光的网格拼接等尚未逐帧核对，不能声明判定完全一致。
2. 四机体接入残机、Bomb、火力、星屑与红蓝绿附魔。Bomb 范围和伤害以 LuaSTG 实现近似，部分掉落仍待逐项核对。
   顺序模式固定包含全部 FSC，该变化已标在入口和卡头。
3. 对话、结局与原 FSC 入场过程由 BossRush 转场代理，原舞台和攻击时钟不计这些对话。
4. 部分含绑定及多组事件的样本在较长时间后出现随机流差异。属性的单精度舍入和特效随机消耗
   尚未完整还原。`verification/reference-samples.json` 仅证明所列窗口与种子的采样结果。
5. 编译出的低难度文件供来源追踪和后续扩展，目前没有 Easy/Normal/Hard 整关入口。

## 验证

现有检查涵盖：90 个阶段注册、Lua 5.1 语法、严格实例字段、对象回收、四条攻击路线、
道中快杀/慢杀交接，以及练习/顺序/音乐注册回归。验证记录保存在 `verification/`。

```sh
STAGE_STRICT_NEW=1 luajit tools/check_stage.lua mod/GAME/th40.lua 120
luajit tools/th40-tests/sequence.lua
luajit tools/th40-tests/laser.lua
luajit tools/th40-tests/runtime.lua 3600
TH38_TEST_IDS=68006,68053,68075,68085,68089,68090,68091 luajit tools/th40-tests/runtime.lua 7200
luajit tools/check_sequence_mode.lua
luajit tools/check_original_practice.lua
luajit tools/check_sequence_media.lua
luajit tools/check_fields.lua mod/GAME/th40.lua mod/GAME/th40/native.lua
```

`runtime.lua` 的 A 路线运行指定时长，其他三路线每段运行 600 帧。退出后检查所有派生对象均已回收。
3600 帧检查覆盖 360 个阶段/路线组合；7200 帧压力检查覆盖 7 个重点阶段。
另用三个种子对四个点弹阶段进行 600 帧威胁采样，结果只记录、不调原作参数。
该采样不包含激光，也没有原作出膛狙分类回调，不能直接视为原作难度评分。

`luajit tools/th40-tests/boss_motion.lua`运行「琴引山之神弓」实际阶段与弹幕的完整2400帧，
比较正常、0.8倍、1.2倍弹速下的Boss轨迹。弹速词条不作用于没有`mode`的Boss流程宿主，
避免减速令`MoveUpDown`漏掉交替换向而持续漂出场地；普通敌弹仍应用对应倍率。

```sh
STAGE_SEED=11111 THREAT_CARDS=3,6,26,50 luajit tools/th40-tests/threat.lua mod/GAME/th40.lua 600
```

Mac 原生检查使用临时存档目录，不读取真实玩家数据。加速检查关闭音效，并在战斗阶段 300 帧后
强制击破，只证明阶段衔接；正常速率声画另测。加速播放高频音效曾触发 OpenAL 音源重启崩溃，
这也是加速测试静音的原因。

```sh
BOSSRUSH_MAC_TEST_CARD=68003 BOSSRUSH_MAC_TEST_FRAMES=420 python3 macos/verify.py --smoke --mode battle
BOSSRUSH_MAC_TEST_SPEED=120 BOSSRUSH_MAC_TEST_KILL=300 BOSSRUSH_MAC_TEST_END=1 python3 macos/verify.py --smoke --mode th38-sequence
BOSSRUSH_MAC_TEST_SEQUENCE=thsss_extra BOSSRUSH_MAC_TEST_ROUTE=D BOSSRUSH_MAC_TEST_SPEED=120 BOSSRUSH_MAC_TEST_KILL=300 BOSSRUSH_MAC_TEST_END=1 python3 macos/verify.py --smoke --mode th38-sequence
```

## 重新导出与打包

三个导出脚本只读取原作目录。`export_thsss.py`、`export_phases.py` 的 `--source` 指向反编译的
`Shooting` 目录；`export_audio.py` 的 `--source` 指向其上级完整反编译目录。
参数和回调均由工具生成，修改兼容逻辑时应改导出器后重跑。

Mac 可用 `package_mac.py --base-app <已有.app> --engine <已有LuaSTG-x缓存>` 复用原生程序，
在本 worktree 重新打包。它调用项目正式资源管线，重写 WAV 的标准数据块；直接把源码 WAV
覆盖进 app 会导致截图中出现过的 `se_focus.wav` 解码失败。

普通子弹也保留MBG第93列的自定义纹理；该列覆盖默认Type的外观，不改变其判定。Type事件按原setter重设默认纹理，动画弹仍在Ctrl后更新帧图。「流星神话」的`sixing_1/2/3`和`MC-G/B/R`由此恢复，保留原图大小、旋转中心、宽高事件和分组绘制顺序。只更新这类参数时可给`export_thsss.py`追加`--patterns-only`，避免重写素材。

出生弹雾由`mist.lua`按原`ParticleBeginBullet`实现：读取原弹型颜色表，固定2倍大小、出生位置不跟弹移动，8帧渐隐；与弹体判定分开。每个run只有两个分混合模式的渲染对象，粒子本身保存在短寿命列表中；清场释放，不消耗CrazyStorm发弹随机流。

`CS_Data`只向`BaseBullet_Touhou`写入Reflect和Layer，Enemy/Effect不能继承这些普通弹字段。
火舞「夏夜流火」（68036）的`EnemyYYY4`因此不反弹。本体按`BaseStage.Show`使用普通混合，
两层绑定光圈按`EnemyPlane_TouhouYYY.Ctrl`在首次更新时创建：内圈角度90、每帧旋转−5，
外圈1.5倍、每帧旋转−10并加色混合。光圈不继承本体的染色，击破或出屏时随本体移除。
绑定保留原`SetBinding`立即更新一次、随后同帧EffectList再更新一次的顺序。

```sh
luajit tools/th40-tests/fiery_flow.lua
luajit tools/check_portrait_spare_lives.lua
```

前者运行本卡实际阶段1200帧，检查反弹类型、绘制参数、光圈绑定与回收；后者直接调用竖屏HUD
和挑战帧回调，检查残机初始9、归零后继续、再次死亡结算。这些Lua检查不等同于安卓画面实测。

## 柳下妖蝉的绑定使魔

「妖符·柳下妖蝉」（68021，`SpellCard_SSS03_04`）的使魔携带子发射器。
原作`BaseEmitter_CS`只在Bullet分支给父弹设置`UnRemoveable`；Enemy分支将使魔加入
`EnemyPlaneList`，仍由`BaseEnemyPlane.HitCheckAll`处理自机弹并扣血。
桥接层绑定子发射器时须保留使魔的`GROUP.ENEMY`，不可套用父弹的`GROUP.INDES`。
`luajit tools/th40-tests/yanagi_familiars.lua`运行本卡与「八百里的烈焰」四路线的真实MBG，
检查使魔受弹分组、出生保护结束后的判定、击破后的子发射器回收，以及父弹不可消弹规则。
Lua检查的死亡由直接置零HP触发，实际自机弹扣血另用隔离目录中的Sub原生碰撞验证。

## Boss与符卡画面

`export_visuals.py`从原构造函数离线导出81个符卡类的背景、立绘及中心点；
`visual.lua`按原BackgroundMove2/Rotate/SC参数绘制，不再将符卡图拉伸铺满并套用统一滚动。
Boss沿用BaseBossTouhou的左右镜像、转向帧、施法帧和8帧间隔；OnAction从原Shoot条件导出。
道中由`scene_state.lua`逐项移植EnvironmentSSS01–06/Ex，保留原相机、雾、对象生成、旋转中心及转场。`export_scene.py`导出27个模型/背景素材，其中阶梯344个、祭坛156个原始三角形，不做模型简化。

## 激光绘制修正（2026-11-28）

本次对照本地 ver1.01 补丁中的 `THSSS.exe`，SHA-256 为
`a418cdf9cc20f78ca7907615fd631b2ffd59a7a97b40ae6af40eea62eaeaa580`。
依据 `BaseStraightLaser_CS.Type`、`BaseRadialLaser_CS.Type` 的颜色表
`1,3,5,7,9,13,14,15` 选择纹理；曲线也按同表取图集区域。
`BaseEmitter_CS` 的发射分支对直线、射线分别写入 −π/2、π/2，故二者贴图长轴首尾方向相反，
运动与判定方向保持原值。修正在运行时桥接层，不重写原 MBG 参数。

`Bullet_StraightLaser.Ctrl/Show` 的 LaserHead 光点随弹头绘制：保留原纹理选择、0.4 倍大小、
每 tick 的 150–254 随机透明度和旋转；透明度在逻辑更新中取样，渲染不消耗随机数。

`luajit tools/th40-tests/laser.lua` 覆盖八色直线/射线绘制参数、曲线 UV、透明度与生效帧、
回收，以及「白夜永昼之光」实际 Lunatic MBG 的 450 帧光点路径。
这些是 LuaJIT 桩件和绘制参数检查，没有进行安卓实机画面验证。


### FSC 的最终减伤

`BaseStage.Ctrl()` 顺序为 `SpellList.Ctrl()` → `Boss.Ctrl()` → `HitCheckAllinOne()`。
`SpellCard_SSS04_FSC.Shoot()` 虽写入 ArmonArray[7]=0.95，但 `Boss_Kage02.Ctrl1()` 随后每帧覆盖为0.4。
导出器现在单独提取 `boss_armor`，运行时优先采用最终赋值并保留原作Armon setter的0～1钳位；8张FSC均核查同类覆盖。
「境界 三原色」保留原HP10000和既有输出中位数换算，有效伤害由错误的5%恢复为60%，消除12倍的额外耐久。
专项入口为 `luajit tools/th40-tests/armor.lua`；不通过减少原HP绕过减伤错误。
