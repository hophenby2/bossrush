# TH38：东方雪莲华原生对象接入初版

## 2026-12-07：到期 tick 的单发子发射器

`Basic.cs:1448`、`Basic_zi.cs:358` 在到期 tick 调用 Unity `Destroy`，但仍执行当次
`FixedUpdate` 的事件及发弹。此前运行时在 `t>=a2_8` 提前返回，使持续 1 tick 且首拍
不发弹的发射器完全不发弹。现保留到期 tick，到下一 tick 再回收，未改原表的延迟、
间隔、发数或运动参数。实际 `EXA/boss1/1` 中导弹在源 tick 570 出生，核弹发射器
`birth=571`、延迟 120 tick，第一批在 tick 691 生成两颗攻击核弹和一颗子发弹母体。

专项入口 `tools/th38-tests/check_emitter_end_tick.lua` 覆盖实际表和清场；同时复核
`check_motion.lua`、`check_blood_rain.lua`，保留首敌 400 tick、血雨首轮 215 tick 的时刻。
这些是 Lua 逻辑测试，不代替 Mac 原生采样验收。

## 2026-12-06：四面反色刀芯与双子星复活粒子

四面刀弹由宽的普通红色底刀与窄的反色刀芯叠放。此前后端漏读`a9_5`，
刀芯也按普通红色染色。发行包`fanse_dam`的`Custom/fanse_dam`像素程序输出
`(1 - texture.rgb, texture.a)`，不使用顶点色。现保留原Alpha烘焙独立反色图，
同层反色刀芯覆盖红底刀；关闭/替换材质沿`Bulletmove.caizhi`及最后一次事件的规则。
源弹图不变，生成器为`export_bullet_inverse.py`，主导出器也调用它；新图登记核心无损清单。

双子星复活没有每帧重复创建特效。原粒子绘制逐颗分配颜色表、渐变辅助表和顶点闭包，
并逐顶点重复三轴三角函数。现在使用标量颜色、旋转基向量和可复用顶点缓冲；
Android在原顺序中合并同纹理/材质的四边形，保留逐片颜色。旧血圈的整体染色接口不变。
粒子纹理在资源准备阶段加载，不在复活首次绘制中解码。未改发射率、数量上限、寿命、
轨迹、颜色/尺寸曲线及400tick复活规则。

Windows LuaJIT纯Lua基准中，七组实际特效共604颗粒子同时静态绘制，临时分配由
约470.7KB/帧降至0.04KB/帧，同轮CPU约0.46ms降至0.09ms；这不是Android实机FPS。
专项为`check_bullet_inverse.lua`、`check_bullet_inverse_pixels.py`、`check_particles.lua`、
`check_particle_batch.lua`、`check_linked_boss.lua`及`android/tests/check_quad_batch_colors.py`。
像素检查用独立目录运行Windows Sub，双子星模拟覆盖两路线的完整复活窗口；未用ADB。

## 2026-12-06：神说轮廓、激光头与双子星背景

「神说，让下界充满光」用弹型1的无判定母体绘制六边形。此前快／慢枪手和缓时结界
改变母体位移，但转向和子发射器仍按原时钟推进，闭合轨迹因而偏移。现在这类母体
保留原轨迹，弹速词条继续作用于实际弹体；未改原作速度、半径、条数或事件表。
同时修正坐标／旋转事件解析`-99999`前错误加入90度的问题，保留一次原作旋转口径换算。

塔尔塔罗斯的固定激光头来自`Basic_zi`单独创建的`dam_wuhua_laser_zhi`，此前后端漏绘。
现复用发行包实际`wh`精灵，保持原宽度、73度／tick旋转、发射口位置与母体绑定，
不把激光头拉到伸展尖端；固定激光收束到半宽后关闭。来源为只读
`D:/THasl/THasl_Data/Managed/Assembly-CSharp.dll`及同包资源，沿用`mist_sources.json`的精灵与程序集记录。

「死生有命双子星」的`sss/sss1`使用`ps_xianxingjiashen`，`jianbian0/01`使用`ps_jianqu`。
旧背景导出将这四个节点视作普通透明图。依据发行版DXBC与实际Blend，前者为
`dst - (1 - texture.rgb * color.rgb) * texture.a * color.a`，后者为
`dst - texture.rgb * color.rgb * texture.a * color.a`。补导器生成独立等价减色图，
保留原Alpha、切片尺寸、中心和淡入；原素材不变，运行时不需要GrabPass或额外后处理。
重导命令为`python tools/th38-tests/export_spell_materials.py --data D:/THasl/THasl_Data`，
来源与节点记录见`mod/GAME/th38/spell_material_sources.json`。

专项入口：`check_light_hexagons.lua`、`check_laser_heads.lua`、`check_spell_materials.lua`；
Windows实际混合像素入口为`check_spell_material_pixels.py --work-dir <独立目录>`。
本轮四张相关卡共12291宿主帧的完整时限Lua模拟通过，结束后状态与对象清空；
Sub减色／线性加深像素检查通过。没有使用ADB，未将Lua模拟或Windows检查记为安卓实测。

## 2026-12-05：长光束消弹缩放与安卓椭圆

「神说，让下界充满光」的`guang1/guang2.txt`使用普通弹拉成长光束，横纵缩放分别为
2.5/12.5和2.25/10。发行版`Basic`把`a6_7`赋给`Bulletmove.y`，消弹调用
`Ins_endbullet(xiaodan_daxiao*y)`；之前错误乘以纵轴`scaleY`，会把消弹扩大约4至5倍。
现在乘横轴`scaleX`，保留源参数与动画。来源程序集为本地只读
`D:/THasl/THasl_Data/Managed/Assembly-CSharp.dll`，对应`bullet_effects_sources.json`的程序集记录。

安卓批量投影内核此前无条件把判定设为Circle，长短轴不等时也只用圆形计算。
现按等轴/非等轴分别选择Circle/Ellipse；Lua C入口和FFI继续共用同一内核。
`android/tests/check_object_access.py`提取正式C++内核编译，并覆盖两种入口的判定类型、
属性与回收后复用；组件是本机存储夹具，不是安卓实机碰撞检查。此原生改动须重建引擎库。
`tools/check_bullet_cancel_presentation.lua`另跑实际两张五面卡，核对消弹宽度及光束/预警的词条分类。

## 2026-11-30：负体术半径触发安卓崩溃

截图的 `native_actor_collision.lua:22` / `enemy.lua:66` 写入 `b=-0.48`，来自 Boss 的
`a51_1=-1` 经 `*.48` 换算。相关源数据共九个阶段、十三个负体术身体，另有 `-10`。
受弹参数 `a51_2` 为正；错误发生在 `begin()` 切换体术尺寸时，而不是受弹或弹幕投影。

`NativeActorCollision.contact` 使用有符号体术半径与自机半径相加后的结果。
例如 `-.48+.48=0` 不碰撞，`-.48+.72=.24` 仍有很小的有效范围；不能取绝对值，也不能一律禁用体术。
适配层现只给这类负圆半径建立零半径的宿主粗筛形状，精确规则仍读取原始有符号值。
引擎圆形粗筛会把自机半径加进去，因此覆盖精确命中范围；受弹阶段仍恢复原 `a51_2`。
正常阶段重新绑定或 `followSize` 更新后清除粗筛缓存。源参数和导出器均未改动。

`check_signed_contact_radius.lua` 用真实九个阶段和拒绝负尺寸的属性桩，修改前重现同样的
`b=-0.48` 调用栈；修改后检查十四个 Boss 身体、126 个体术边界、受弹恢复和阶段重绑。
共用 `check_actor_collision.lua` 也通过。本轮没有使用 ADB、没有 Android 原生运行或打包。
记录见 `android/tests/verification-signed-contact-radius-2026-11-30.json`。

## 2026-11-28：一面道中第一非的中玉材质与层序

38001（`L/stage1/boss1/1`）的 `danmaku2.txt` 初始使用高光材质，在子弹出生后第60tick
将事件目标15赋为0。发行版 `Bulletmove.FixedUpdate` 的 case 15 直接从
`Sincos.gaoguang` 切到 `Sincos.morencaizhi`，没有透明度或尺寸渐变。
前者为 `Legacy Shaders/Particles/Additive (Soft)`，后者为 `Sprites/Default`。
已对照发行版DXBC和Blend设置：高光先预乘Alpha，再以One/OneMinusSrcColor混合；
普通材质为预乘Alpha后以One/OneMinusSrcAlpha混合。当前画面路径的两种混合公式相符。

发行版中玉切片与当前 `Resources/th38/bullet.png` 的对应RGBA完全一致，
2026.11.28.3的500MB包也将这张核心图无损编码为WebP。
本次未添加淡变，也未改变原作的第60tick切换、发弹、速度、透明度或大小。

已修正的实际差异是层序：`Basic`/`Basic_zi` 使用 `a4_14` 选择 `danmu1/2/3`，
其中中玉为−1（danmu1），蓝绿弹为0（danmu2）。此前后端忽略此字段，使中玉有机会盖住
应在前面的弹幕，切出黑边时遮挡关系也会改变。现在保留各弹的原始层，并保留同层激光的
sortingOrder=−10；该修正也经过安卓批量投影路径。

`luajit tools/th38-tests/check_midboss_material.lua` 覆盖本卡480tick的实际发射、
59/60tick的材质切换、原始透明度/大小、层序及对象池复用，并模拟安卓批量投影接口。
这是LuaJIT逻辑与绘制参数检查，未进行本次原作和安卓画面的逐帧对照。

## 2026-11-27：双Boss逐阶段出生位置

`export_visuals.py`分别导出主副体的`Boss_in.chushix/chushiy`和
`Bossmove.danmu_chushiweizhi`。`runtime.lua`从对应阶段起点创建角色；
`Basic.a51_4=1`时按原作120tick正弦速度移向弹幕表坐标，不能将目标坐标直接作为出生位置。
卡内阈值转阶段保留当前位置，不重复入场校准。

`luajit tools/th38-tests/check_boss_positions.lua`覆盖四面A/B共14阶段、28个出生位置、
8条校准轨迹及卡内转阶段。Mac原生符卡练习38032运行250帧，画面中两角色分别在各自位置绘制。

## 2026-11-27：洒向乐土的血雨的激光转弹

怒枪「洒向乐土的血雨」（38012，`L/stage2/boss2/2`）的`danmaku1.txt`生成寿命120tick的
`Laser_move_zhi`，并以相对深绑定方式挂载`danmaku2.txt`。子发射器在自身120tick触发额外发射，
生成四档速度的米弹。旧后端在该tick先按寿命删除激光，子发射器因宿主已死而没有发弹。

`moving_laser.lua`按发行包`THasl_Data/Managed/Assembly-CSharp.dll`中的`Laser_move_zhi.FixedUpdate`
和`Laser_zhi_delete`维护实际纵轴、生成长度和收束状态。寿命到期时按速度的四分之一缩短纵轴，
回退本tick的头部位移；达到原宽度对应的收束阈值才销毁本体及其绑定发射器。
出屏与自机消弹也缩短同一条实际纵轴，不再用`age × speed`重算，绘制使用原作半宽缩放。
原始发弹参数与120tick触发事件保持不变，本修正应用于同类移动激光。

```sh
luajit tools/th38-tests/check_blood_rain.lua
luajit tools/th38-tests/check_warning_angle.lua
STAGE_STRICT_NEW=1 luajit tools/th38-tests/check_full.lua /tmp/th38-blood-rain-full.json 38012
```

本卡1800tick定向检查覆盖301次转弹、289次自然收束、实际绘制参数、消弹及清场；
完整时限3690宿主帧模拟通过，相邻非符的固定激光预警方向检查通过。
以上为Lua检查，未进行本次安卓画面实测。

## 2026-11-20：三连城的固定激光

`EXA/boss2/12` 的城墙方块是 `a54_1=1` 的 `Laser_move_line`，其移动速度参数为 0。此前将它与移动激光合并，并按 `age × speed` 计算长度，导致原图和判定段均为零长。`fixed_laser.lua` 现在单独维护该子类型：原 prefab 的 0.1 初始横向缩放、每 tick 0.28 的头部推进与 0.07 的纵向伸展、预警倒计时、按原宽度的 1/100 增宽、判定开启和寿命结束后的收束。生成长度保留原作以四为单位取整和最后一步超出的行为，不依赖普通弹速度。

绘制使用现有原图及 Sprite 中心，体术沿用原作两端内缩 0.16 单位的线段距离和各样式半径；判定与五 tick 擦弹节拍在 120Hz 关卡更新中执行。自机消弹缩短实际纵轴并回退头部，之后按原逻辑补回长度；本型不套用普通弹的出屏回收。来源为 `Basic.cs`、`Basic_zi.cs`、`Laser_move_line.cs` 与 `Resources/xuelianhua/prefab/laser_line.prefab`。按用户要求，此次未运行验证。

实际level为36，卡号38001–38091。五作与幕华祭原有卡号、注册索引和顺序入口不移动；AEX依照项目约定移至STAGE_COUNT+1（37）。新雪莲华练习录像在快照前写入`__th38_version=1`，防止旧AEX的level36录像误放到新来源。

## 入口和覆盖

- 顺序模式：`雪莲华 · Lunatic`，通常六面，四面采用场景默认的Boss A路线。
- 顺序模式：`雪莲华 · Extra A`，完整道中与21段中Boss/Boss攻击。
- 符卡练习：91项，包含71段主流程攻击、12段道中、四面Boss B的7段攻击及六面Last Spell。
- 关卡练习：雪莲华，依次运行六面和Extra A。

四面B与Last Spell目前只列入练习，不在通常顺序流程中强行追加。尚未实现原作的自机配对分支、Last Spell解锁和追加条件。E/N/H数据没有混入Lunatic入口，也没有注册对应模式。重建工程的Extra B场景仍指向测试Boss且发行目录没有EXB弹幕树，因此没有将测试内容冒充原版Extra B。

## 来源和实现

来源根目录为`/Users/happyelements/asl`，原工程保持只读。发行数据以`THasl/xuelianhua/danmaku`为准，场景、预制体及C#行为以重建工程为参考，使用前分别核对。`mod/GAME/th38/sources.json`保存输入SHA-256；游戏运行不依赖这些绝对路径。

离线导出99组、1784份弹幕文本和8248条事件，生成Lua数值表。游戏内不读取外部txt，不运行Unity、C#或其反编译程序集。`bullet`、`enemy`、`laser`、`bent_laser`承载实体，Boss与练习使用项目的`boss.card`。事件条件、插值与绑定由Lua代码推进。

- 原作TimeManager步长为0.00833，按120tick/秒适配，每个60Hz LuaSTG帧推进两tick；关卡轴逐tick检查，保留奇数时刻。
- Unity坐标按中心(4.5,-4.8)、每单位48px投影；原100px/单位的弹图缩放为0.48。
- 条数、间隔、速度、HP、时限来自原值。保留原作1500发普通弹池上限，池满丢弃该发；敌机和激光不占此池。
- 普通绑定保留共享发射器，深绑定为每个宿主复制状态；宿主消失、切卡、重试和退出均回收对象与发射器。
- 两张最终攻击保留各自三个时间/血量阈值及清弹/重置时钟标记，没有拆成额外符卡。
- 弹图和自定义贴图使用全局资源池，练习重试不会引用已释放的关卡精灵。

## 当前适配差异

这是可运行、可检查的初版，尚不是原作逐帧等价复刻。

1. 自机、伤害、Bomb、资源与生命规则沿用本项目；HP未作DPS标定。道中使用从 Unity 导出的镜头视角、位移和滚转。场景网格、精灵、循环位移、远景相机及线性雾按实际场景接入，六面动态云和星点按发行版shader合成；水面仍为原纹理近似，未复现Unity反射/折射相机，Standard光照、部分粒子与转场仍有差异。符卡沿用分层背景，BGM 使用原版曲目与循环点。
2. 弹图使用原图，动画弹型暂用静态切片；敌机使用项目妖精行走图，主/副Boss使用原prefab、Sprite切片中心及Animator状态图，开符立绘和按符卡编号生成的背景也取自原prefab。副体伤害汇到本卡总HP，原版独立血条和死亡/复活联结尚未复现。
3. 点弹使用原生椭圆判定；敌机的体术/受弹半径、原作扫掠碰撞、各类激光的宽度、尾部离屏、出生/收束和擦弹是原生代理，仍须逐类与原版核对。
4. 通用数值事件、插值、自机狙、扇形/半径发射、绑定、深绑定、随机移动和常规变速已接入；特殊父子旋转组合、冻结/全局控制、原作自定义组件、HSV/反色着色器等尚未完整复现。原版纯蓄力、爆炸、震屏发射器不制造有判定的替代弹。
5. 使用项目随机源与Lua double，没有重建System.Random序列或float32舍入。数值表完整导出不等于每个Unity专用行为已经等价。

没有以密度评分为由增加底帘或改变原始发射参数。

## 复现检查

在游戏根目录运行，使用LuaJIT 5.1；导出器需要Python、PyYAML和Pillow：

```sh
python3 tools/th38-tests/export.py /Users/happyelements/asl
python3 tools/th38-tests/export_background.py /Users/happyelements/asl
luajit tools/th38-tests/check_background.lua
STAGE_STRICT_NEW=1 luajit tools/th38-tests/check_motion.lua
STAGE_STRICT_NEW=1 luajit tools/th38-tests/check_flow.lua
STAGE_STRICT_NEW=1 luajit tools/th38-tests/check_full.lua /tmp/th38-full.json
STAGE_STRICT_NEW=1 luajit tools/th38-tests/check_leaks.lua /tmp/th38-leaks.json
STAGE_STRICT_NEW=1 STAGE_SEED=11111 luajit tools/th38-tests/check_leaks.lua /tmp/th38-leaks-11111.json
luajit tools/check_fields.lua mod/GAME/th38.lua mod/GAME/th38/runtime.lua
luajit tools/check_sequence_mode.lua
luajit tools/check_slim.lua
python3 macos/build.py --update-assets
python3 tools/th38-tests/native.py --sequence thasl_lunatic --damage --frames 600 --out /tmp/asl-opening
python3 tools/th38-tests/native.py --sequence thasl_extra_a --frames 1000 --out /tmp/asl-extra
python3 tools/th38-tests/native.py --card 38004 --repeat --frames 700 --out /tmp/asl-retry
python3 tools/th38-tests/native.py --card 38066 --frames 9000 --out /tmp/asl-final
```

检查使用临时数据目录，不访问玩家User/replay。Lua模拟不能替代真实引擎的图像、输入、碰撞或Windows Sub引擎验证。真实引擎报告记录平台和当前源码哈希。

## 验证记录

2026-11-12：首只敌机在原作400tick出生，首个有效tick按280度移动2.4px；独立检查实际子弹坐标、变速、绑定出弹、私有变量及清场。七面关卡轴、71段主流程Boss顺序、两个最终攻击转阶段通过。完整时限、两种子长时扫描及Mac实机结果保存在本目录`verification-*.json`。

- 91项按原始HP运行完整时限，共279977帧，错误0、结束残留0；两张最终攻击各触发3次阈值。
- 两种子、五个代表阶段的3600/7200帧峰值一致，普通弹池始终不超过1500，结束归零。
- 练习22110项、顺序1770项、精简/录像边界603项断言通过；117份修改/新增Lua脚本通过LuaJIT语法检查，字段审计通过。
- Mac实机：L开场600帧并验证敌机通过真实自机弹碰撞100→70HP；Extra A开场1000帧；练习700帧重试两次状态哈希一致；双Boss1000帧、激光1200帧；六面最终攻击9000帧经过p2/p3/p4，约59FPS。另回归幕华祭开场600帧。

## 2026-11-19：霜寒亿万劫的时间流速

对照 `Enemy_chuliluo.cs`、`Timegame.cs`、`Basic.cs` 和空Sprite预制体 `enemy/emy42.prefab`，将敌机类型21恢复为隐藏的时间控制器。扫描全部99组弹幕，该类型只被 `L/stage6/boss1/9/slow0.txt` 使用；其原始事件以1440tick为周期，在180、780、1150tick触发，持续270、120、240tick，倍率0.33。

`THlib/native_time.lua` 在正常游戏、录像和练习的共用逻辑入口累积时间预算，同时减速自机移动、C#射击更新、敌弹、碰撞和符卡计时。持续时间结束后，按原C#单精度每tick加0.01恢复；切卡、清场、重试和切换场景复位。时间控制器不生成普通妖精，也没有敌机贴图和体术判定。渲染、音乐和暂停菜单继续运行。

`check_time.lua` 核对三次触发、持续时长、69tick恢复及时间预算。macOS真实引擎运行1100逻辑帧；减速窗口的100个渲染帧推进32个逻辑帧，自机位移32次，敌弹和自机射击时钟同步推进64tick，三轮均恢复正常。另在300逻辑帧、尚处减速时重试，两轮状态哈希一致；完整时限3690帧无运行错误、清场残留0。记录见 `verification-mechanics-2026-11-19.json`。

```sh
STAGE_STRICT_NEW=1 luajit tools/th38-tests/check_time.lua
python3 tools/native-player-tests/native_logic.py --levels 36 --card 38065 --variant mechanics --frames 1100 --out /tmp/asl-mechanics
python3 tools/th38-tests/native.py --card 38065 --repeat --frames 300 --out /tmp/asl-slow-retry
```

LuaSTG仍按60Hz宿主帧成对推进原作120Hz tick，存在一个宿主帧内的量化差异；上述检查不表示其他Unity专用组件或Windows Sub已完成等价验证。

## 联结「死生有命双子星」

38034、38041 按 `Boss4link`、`Bossmove.boss4_fuhuotime` 和 `Boss4xuetiao` 接入：两个身体各5500血，单体倒下后第400原作tick恢复4500血。等待复活时 `Basic` / `Basic_zi` 停止执行，已有子弹继续运动；Boss已开始的移动继续，下一次移动的等待停止。保留主Boss先复活、再判断双体击破的同tick顺序。

流程宿主不受击，强化模式的伤害换算分别作用于两个真实身体。练习显示原prefab的独立短条，挑战/混沌显示各自的宿主血圈、底条和位置箭头。倒下、连接粒子、蓄力和复活爆发从同一发行包导出，特效不消耗弹幕随机数。

`luajit tools/th38-tests/check_linked_boss.lua` 覆盖两路线的伤害隔离、400tick边界、运动、血条、特效和清场。Mac专项用 `BOSSRUSH_MAC_TEST=linked-boss` 与隔离的 `BOSSRUSH_MAC_DATA` 运行正式挑战入口，同时逐帧检查共用自机第1–8帧决死。安卓双击的跨命中输入与第9帧失败边界见 `tools/native-player-tests/check_deathbomb.lua`。

## 五面关底非符的太阳力场

38046、38048、38050、38052 使用的逻辑敌机类型20，经 `Basic` 选择的是 `emy41`，不是贴图表的第20项。`force_field.lua` 接入 `Enemy_lichang`：R/G通道控制世界大小，接触范围为半径6.4乘横向缩放并加自机判定；每原作tick扣500盾量。太阳关闭普通体术/受弹判定，不被雷和死亡消弹移除。各卡的数量、放大/缩小、移动仍由对应原始弹幕事件驱动。

`export_force_field.py` 从发行包导出阴影和两个光环，保留切片中心、40tick明暗周期、20tick错相、每tick旋转0.1度和最暗时随机转向。阴影使用发行版 `ps_jianqu` 的DXBC与实际混合设置：结果等价于 `dst - tex.rgb * tex.a * alpha`，用 `mul+rev` 实现，避免为每个太阳复制屏幕。重建工程该shader的混合设置与发行版不同，不能直接沿用。来源哈希见 `force_field_sources.json`。

挑战/混沌模式中，每tick改扣半个百分点雷条；耗尽时扣一颗库存雷并将下一条设置为99%，最后一颗雷也转换为可继续消耗的条，最低0雷0条。多个太阳重叠时分别扣量；强化开关不影响该规则。原作雪莲华机体的练习/顺序模式仍扣盾，盾耗尽后进入既有受击流程。

`STAGE_STRICT_NEW=1 luajit tools/th38-tests/check_force_field.lua` 覆盖四张非符、两模式、强化开关、九太阳叠加、雷条边界、原作扣盾、绘制几何与清场。Mac真实挑战专项入口为 `BOSSRUSH_MAC_TEST=th38-force-field`，使用隔离存档，检查四张卡的横/竖屏绘制和实际接触耗雷；该平台结果不代表安卓设备实测。


## 2026-12-06：远景相机、场景雾与六面天空

本次只读来源为 `D:/THasl/THasl_Data`，不是历史记录中已不存在的重建工程路径。`export_environment.py` 使用 UnityPy 读取发行包的20个保留场景及材质，生成 `scenes/environment.lua`、来源哈希 `environment_sources.json` 和两张天空输入图；运行包不依赖来源目录。

- 20个场景的 RenderSettings 均没有立方天空盒材质。天空由远景相机看到的精灵、网格和动态材质绘制；按相机 depth 顺序执行颜色清屏/仅深度清屏，保留前一相机的远景。
- 恢复场景的线性雾起止面、颜色和四面 St4BG 的300tick渐变。Unity雾使用相机前向深度；Sub原生网格命令可选第9项指定此口径，旧8项仍保留径向雾。Android通过兼容接口的第4参数选择前向雾，原有线性/指数/平方指数雾不变。
- Sprites/Default、动态天空不接受场景雾；Standard及相应粒子材质接受雾，加法材质向黑色衰减。每类绘制明确切换雾，避免状态串到下一个对象。透明层保留对不透明地形的深度测试，并关闭写入。
- 六面使用 Clouds/2D Dynamic Clouds 的发行版DXBC两遍公式：星点的两次60次幂、RGBA四噪声加权、Emptiness/Sharpness阈值和云色合成。发行材质实际覆盖为不透明队列2000，恢复其深度写入。五张原RGBA噪声合为带循环边界的单图集，保留Alpha并登记核心无损；不使用旧的四张半透明云图近似。
- st6_speed 按原120Hz时钟及 C# float 写回推进，Dsin沿用0.04度查表量化。保留7700–8850tick的云色/阈值转场，支持练习跳转和回退，不消耗对局随机数。

```sh
python tools/th38-tests/export_environment.py --data D:/THasl/THasl_Data --luajit /path/to/luajit
luajit tools/th38-tests/check_environment.lua
luajit tools/th38-tests/check_background.lua
python tools/th38-tests/check_environment_native.py --work-dir /outside/repo/new-directory
```

本次Windows Sub实测覆盖15个道中/转场时间点、动态天空着色公式抽样、前向雾与旧径向雾的兼容像素。Sub的保存接口固定输出JPEG，天空6点与独立CPU公式比较最大相差1级，检查容差3级包含JPEG编码误差。Lua桩覆盖七面23000tick及Boss/符卡切换；Android后处理移植通过Vulkan/SPIR-V编译，Android真机未测。以上不代表水面反射/折射或全部Unity专用材质已经等价。
