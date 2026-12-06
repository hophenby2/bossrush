# 六作原作自机校准

## 2026-11-21：天月祝鸣集中发弹性能（Windows）

完整符卡练习与孤立弹幕运行时的耗时不同：自机桥接原先每帧为全部敌弹重建代理、元表和闭包；即使灯笼关闭也会扫描弹幕。原作 `SpecialSystem.Update` 直接读取已有 `CSManager`。现复用代理和列表，在原 CLOSED 分支不读取弹幕且没有保护消弹时跳过扫描；其余状态保持 Update 前取视图的时机。退役对象、切卡和重新绑定均释放缓存。

原生诊断还检出了 LuaJIT 默认 1000 条轨迹缓存反复耗尽：持续射击的 3600 逻辑帧中清空 20 次、编译约 21000 条轨迹；扩大缓存的同条件诊断清空 0 次、编译 3737 条。Windows 启动入口预留 8192 条轨迹和 16 MiB 机器码缓存。C# 兼容层用共享 float 槽完成相同单精度舍入、共用矩形元表，并用标准泛型迭代器替代 foreach 的捕获闭包，避免解释执行分配与不支持的 FNEW/UCLO 录制路径。未修改生成的自机脚本或发弹参数。

Windows 引擎仍以 `windows/engine.lock.json` 的官方 master 提交为基础。独立补丁合并普通弹绘制所需的属性读取，保留共用图片颜色缓存及官方数值转换；公共弹型动画提前建立切片。主线程不再固定 CPU 0，无垂直同步时在画面提交处按需等待队列。限帧仍按上一帧实际起点计算，追帧保持禁用。两种绘制路径的 96 组颜色、混合、旋转、镜像、缩放和贴图中心专项截图逐像素一致。

最终 Windows 960×720、原作灵梦、持续射击的 6000 帧练习夹具，排除前 299 帧和最后未绘制帧，平均帧率 59.47、最低 56.23，低于 55 的采样为 0；仍有短帧波动，不能称为完全锁定 60。夹具固定站位、保护玩家并恢复 Boss 血量，以覆盖后半段发弹，不改变正式游戏。前后弹数、灯笼状态、能量、得分和射击状态逐帧一致，画面提交忙失败计数为 0。此项是移植版前后对照及原作源码核对，未运行原作可执行文件，也不代表 Mac、Android 或其他机体的实测。完整条件与指纹见 `verification-2026-11-21-night-performance.json`。

```sh
luajit tools/native-player-tests/check_night_barrage_view.lua
luajit tools/native-player-tests/check_source_csharp_values.lua
python tools/profile_windows_cases.py --case th39-39060 --out windows/build/night-performance-new --full-game --frames 6000 --fps 60 --shoot --engine-stats
```

## 2026-11-20：结界、绑定发射器与多受击目标

春雪以原 `Character.Update` 的按下沿、正在执行的雷和 `SWudi` 条件处理 X。爆结界后继续按住 X 不会再放雷；结界与雷分别使用 `SWudi`、`BWudi`，不再把两者写成宿主估算的保护倒计时。早苗高速雷第 300 帧结束无敌而演出仍继续的边界也单独验证。

夏夜祭“八百里的烈焰”的持续降帧根因是绑定对象的删除顺序：父弹在弹体更新阶段出屏删除，发射器下一帧因父弹无效而停止跟随，冻结在边界内的旧坐标并继续发弹。原作 `BindingObj` 即使移出列表仍保留最终坐标。现在删除前保存绑定数值，发射器继续跟到最终位置并出屏回收；发射器统一使用 `BaseEnemyPlane` 边界，不再误用它所发射线的“仅按寿命回收”规则。另恢复各弹型 Region/OutsideRegion、换弹型重置边界、OutBound 的赋值副作用，以及 181–185 弹型每四帧换图的动画。初次短窗口和孤立边界测试没有覆盖这一累积链条，故新增整张符卡的原生计数及 7200 帧逻辑检查。

永夜副 Boss 既缺少 Boss 索敌标记，又把 Lua `_colli` 写入后读回的旧引擎 `colli` 再设回去，导致受击开关一直关闭；使魔的同类读回错误一并修正。双 Boss 普通武器共用原 `BossStage.DamageRecord` 的逐帧上限和卡片血量。祈华梦原机体的索敌列表只枚举本作对象，避免宿主练习/顺序载体覆盖六面光背的优先级。

以下检查均对应本次反馈。Mac 原生测试使用隔离存档，实际长按 X、调用碰撞入口、射击双 Boss 两侧、绘制弹体四帧动画，并检查光背锁定和伤害转移。长时间回收测试记录该符卡的存活对象、冻结发射器和实际帧率；LuaJIT 压力检查用于补充更长窗口，不代替原生帧率测量。

`verification-2026-11-20-summer-recycling.json` 保存原生前后对照。在相同第 3300 帧，修复前冻结发射器为 714、帧率约 12.5，修复后为 0、约 60.4；修复后继续到 3600 帧通过。7200 帧逻辑压力窗口的管理表峰值为 1613，后期数量保持周期变化，没有线性累积。修复前原生观察关闭累积断言以记录降帧，150 秒时仍未跑到 3600 帧而超时，不计为通过；恢复断言后旧绑定逻辑在 600 帧即被检出。

```sh
python3 tools/native-player-tests/native_logic.py --variant feedback --levels 35 --machine sanae --frames 550 --out /tmp/feedback-spring
python3 tools/native-player-tests/native_logic.py --variant feedback --levels 37 --card 39050 --frames 700 --out /tmp/feedback-night
python3 tools/native-player-tests/native_logic.py --variant feedback --levels 38 --card 68041 --frames 3600 --timeout 100 --out /tmp/feedback-summer
python3 tools/native-player-tests/native_logic.py --variant feedback --levels 39 --card 70604 --frames 700 --out /tmp/feedback-theis
luajit tools/th40-tests/recycling.lua 7200
```

## 2026-11-19：跨作品练习与特殊系统 HUD

复现路径为永夜抄符卡练习 → 返回标题 → 祈华梦符卡练习并立即射击。旧代码在自机 `shoot` 中访问尚未加载的 `THEIS_plst00`，调用栈与反馈截图一致：音效要等 Boss 入场任务执行，而自机可能先射击。现在自机绑定时同步加载原作音效和相关效果到全局资源池，不依赖 Boss 的启动时机。

同时修复两处往返练习的资源失效：夏夜祭自机图集缓存保留了已释放的关卡图片；祈华梦同名 `star_big2` 的关卡 UV 覆盖宿主全局图片参数，返回其他作品后指向已释放的纹理。自机图集改用全局资源，图片 UV、尺寸、颜色缓存分别按引擎的 global/stage 池查找。

春雪的 `CrazyStorm.SetPos(pos,true)` 原意是 `ppos=pos-opos`，在绘制和命中时平移整份效果。旧适配只移动发射器，已有的环形粒子没有移动。现在保持原事件坐标，统一平移现存粒子、拖影、激光和命中位置；固定的 e30 屏幕效果保持原坐标。

春雪与永夜接入原始 `SpecialSystem.Draw`，使用原始切片、数值、动画和数字，补上樱花条与灯笼能量 HUD。永夜练习初始能量按原作设为 2。两种练习入口均显示这些系统；竖屏也显示祈华梦的四色计数、染色连锁及栖霞园 Rank 状态。新增春雪 HUD 素材经解码前后 RGBA 对照，来源记录于 `hud_sources.json`。

真实 Mac 引擎回归使用临时存档，在同一进程保留资源池和机体缓存：11 作分别切换到祈华梦，共 22 次练习；六作关卡/符卡练习各一次，横屏和竖屏各 12 项。检查实际射击音效、HUD 绘制、宿主图集恢复、粉色环现存粒子的跟随位置与 e30 固定效果，并保存截图。竖屏走 Android HUD 的同一 Lua 渲染路径；此项不代表 Android 设备或 Windows 引擎实测。

```sh
python3 tools/native-player-tests/native_practice_systems.py --suite cross --out /tmp/practice-cross
python3 tools/native-player-tests/native_practice_systems.py --out /tmp/practice-hud-landscape
python3 tools/native-player-tests/native_practice_systems.py --portrait --out /tmp/practice-hud-portrait
```

## 26.11.19-player-fidelity：本次反馈的修复范围

此前的发弹数量和 Bomb 检查没有覆盖以下行为，不能据此认定整体对齐。本次针对反馈修正：

| 作品 | 确认的缺口与修复 |
|---|---|
| 祈华梦 | 移除宿主对子机相对阵型 `sp` 的逐帧覆盖，保留原作 0.5 跟随系数；彩色道具恢复 26 帧飞出、4 帧停顿、逐步加速吸附、原作大小与拾取半径、3 帧动画；掉落数量不再合并，恢复原作散布；小夜点也使用原图与原控制器。 |
| 雪莲华 | 动画第一关键帧前保留 Sprite，切换动画控制器时重新计时；执行原 `Lan_ins_jiance` 生成锁定球，补齐三角函数、延迟任务、子对象淡出和 Unity 销毁对象的空值比较。已销毁组件的托管字段保留可访问，避免把球的 `dam` 引用直接抹成 nil。 |
| 永夜篇 | `39_selfbarrage1..5.png` 原来实际为 DX10 DDS。导出器现在真正解码成 PNG，包含同入口的 `spscore` 和 `bosslist`；全部 RGBA 像素与原 XNA 解码结果对照。 |
| 夏夜祭 | Boss 换图后重设引擎实际 `a/b`，避免只设置 `A/B` 而遗留图集的 2 像素半径；体术使用原 `BaseObject.HitCheck` 与出生 9 帧保护。 |

祈华梦本体按原图复核：灵梦切片 140×120，紫切片 138×138，本体 0.8 与全局 0.5 相乘后分别为 56×48、55.2×55.2。原图逐字节核对，实际渲染出口另检查 0.4 缩放。道具大小分别为红/蓝 2.25、绿 1.75、夜点 0.5，再应用全局 0.5。

对应验证入口（每例使用 `/tmp` 独立存档）：

```sh
python3 tools/native-player-tests/native_logic.py --variant fidelity --levels 39 --frames 280 --out /tmp/fidelity-theis
python3 tools/native-player-tests/native_logic.py --variant fidelity --levels 36 --card 38001 --frames 350 --out /tmp/fidelity-unity
python3 tools/native-player-tests/native_logic.py --variant fidelity --levels 37 --card 39001 --frames 280 --out /tmp/fidelity-night
python3 tools/native-player-tests/native_logic.py --variant fidelity --levels 38 --card 68001 --frames 180 --out /tmp/fidelity-summer
python3 tools/native-player-tests/check_reported_assets.py --night-content <永夜原作Content> --theis-source <祈华梦code/data>
```

专项检查移动中的子机相对位置/跟随、原作道具控制器逐字段结果、真实拾取边界、多次切换后的球和追踪、每次绘制均存在自机、灵梦主炮的实际绘制，以及复制实际 Boss 判定参数后的引擎内外边界碰撞。另检查实际截图中永夜主炮与副武器可见。这些证据仅覆盖上述反馈，不代表六作其余内容逐帧等价。

顺序模式、关卡练习和符卡练习共享原生自机。录像初态保存机体和版本号，早期录像根据原有的项目机体播放。符卡练习沿用项目的无敌规则。

- 春雪篇 4 台：原始 `EquipShoot`、`Equipment`、`SelfBarrage`、`SingleBomb` 与 `SpecialSystem`；原子机轨迹、射击节拍、火力、Bomb、樱花开花／破裂与收集范围。
- 雪莲华 6 台：原 Unity 射击组件、94 个可达预制件、120 Hz 更新；高速／低速、三次形态切换、蓄力、动态倍率、结界释放与回流。第二个魔理沙机体使用独立的 `Center_yinqinai`，不再倒置第一机体的武器。
- 永夜篇 8 台：原 A/B 装备、普通／决死 Bomb、灯笼／支援自机／暴走状态机、能量和收集范围；本体用原始 `Character.DrawSprite` 及分部动画参数绘制。石化、定身、强制移动、衰老状态接入原作方法，保持灯笼暂停／恢复与禁射。
- 夏夜祭 4 台：原 `Shoot`、`SubPlaneCtrl`、子机滞后、诱导转向、射击计数与图集中心点；五种 Bomb 形态、恋恋护盾、绿结界优先级与红附魔伤害。
- 祈华梦 3 组：执行原自机类的射击、切换和六种高速／低速 Bomb；恢复禁射、锁速、冷却与幽幽子护盾破裂。
- 栖霞园 3 组：执行用户提供的完整原作中的自机类、装备系统和 `PowerRank`；原 Hyper、自动发动、暂停保险、决死、收集范围与六种武器形态。

六作分别使用原移动边界、相反方向键优先级、斜移系数和收集范围。原作 Bomb 自行处理伤害、消弹、保护和库存，避免重复叠加宿主的全屏伤害。原作没有被修改，导出后的脚本、数据和贴图均包含在游戏中。

C# 逻辑由 `csharp_logic.py` 按语法树转换；遇到不支持的语法会停止。兼容层保留零基数组、值类型复制、float32 字段、整数除法和参数数目重载。春雪篇灵梦／魔理沙／早苗的 2332 次发弹已与未修改 C# 实际运行的结果逐字段对照，详见 `oracle/README.zh-CN.md`。这份对照只证明列出的发弹字段；六作其余系统由下面的真实引擎专项覆盖。

## 六作原图与死亡流程

本轮覆盖春雪篇、雪莲华、永夜篇、夏夜祭、祈华梦、栖霞园；不修改 TH31–TH35 和 Like Dreamer。

`export_source_visuals.py` 保留原始像素、Sprite pivot、PPU、分部动画、道具与激光切片，输出 `THlib/native_player_visual_data.lua`。`visual_sources.json` 记录输入素材 SHA-256；游戏运行不依赖原工程目录。原图更换后，自机、自机弹与掉落物的判定独立恢复，避免零半径图集覆盖判定。

| 作品 | 贴图、缩放与旋转 | 死亡与消弹 |
| --- | --- | --- |
| 春雪篇 | 原 15 列行走图、四帧转向、主炮透明度、鱼雷切片、大小道具 | 原 e14 演出；30 帧扣命、31 帧回场、95 帧恢复控制；原扩散范围，保留 Invincible 弹 |
| 雪莲华 | Unity 原 Sprite/AnimationClip；音符、炎弹、雪花动画；原敌机、主炮及激光贴图 | 120 Hz 死亡计时；死亡波延迟 100 tick；保留无敌弹，直线激光截短、曲线激光按段裁切；201 tick 复活位置 |
| 永夜篇 | 原 CharacterSet 分部动画、独立帧间隔、跟随延迟、旋转与偏移；原道具光晕和激光 | 原 e79–e82 演出；60 帧扣命、61 帧回场、125 帧恢复控制；保留 Invincible/indestructible 弹，敌机死亡后已发出的弹继续运行 |
| 夏夜祭 | 原行走图、低速特效、道具旋转；激光使用原图集颜色与 UV | 原 Emitter 粒子、20 帧决死、30 帧 BulletRemover；保留 UnRemoveable；绿结界使用 10 帧、半径 500 的小消弹器 |
| 祈华梦 | 动画渲染统一乘原 globalimagescale=0.5；原低速指针与道具动画 | 原 psi 粒子与延迟扩散圈；仅删除普通弹组，保留无敌弹和激光；40 帧后回场 |
| 栖霞园 | 原 12 帧待机、4+8 帧转向、自机弹、命中特效及激光；原 enemy/enemy2 样式表 | 原 psi 粒子与扩散圈；仅删除普通弹组，保留无敌弹和激光；原复活曲线与敌机死亡特效 |

跨引擎仍有表现差异：Unity 粒子／材质、夏夜祭 3D 装饰特效和部分界面演出仍由当前引擎表达；没有宣称整作的着色器、随机序列和分数体系逐位等价。Windows Sub 未执行本轮原生回归。

专项回归使用隔离存档，检查原图主炮、自机和道具判定、范围内普通弹删除、无敌弹和范围外子弹保留、扣命与复活：

```sh
python3 tools/native-player-tests/native_source_parity.py --out /tmp/source-parity
```

## macOS 真实引擎回归

```sh
python3 macos/build.py --update-assets
BOSSRUSH_MAC_TEST_MACHINE=youmu python3 tools/th37-tests/native.py --sequence thmhj2_lunatic --frames 350 --out /tmp/player-th37
BOSSRUSH_MAC_TEST_MACHINE=marisa_b python3 tools/th38-tests/native.py --sequence thasl_lunatic --frames 350 --out /tmp/player-th38
BOSSRUSH_MAC_TEST_MACHINE=mokou_b python3 tools/th38-tests/native.py --sequence thmhj3_lunatic --frames 350 --out /tmp/player-th39
BOSSRUSH_MAC_TEST_MACHINE=yukari python3 tools/th38-tests/native.py --card 38002 --repeat --frames 350 --out /tmp/player-practice
```

测试使用独立的临时存档。顺序模式用实际射击命中原生敌机，再通过接触碰撞触发决死、扣结界和扣命。练习检查机体资源在重开后仍可用，并对比同种子的场内状态。


## 敌机击破与3D道中（26.11.18-source-scenes）

延续上文六作范围。春雪篇接入六色e7–e12击破；永夜篇导出34套敌机/使魔击破配置，保留原拖曳速度和独立演出层；雪莲华导出九个击破prefab、27个Sprite与九段AnimationClip，按敌机配置选择八套实际使用的演出，空占位prefab保持无演出。夏夜祭使用原EndEnemy及十片40帧三维旋转碎片。祈华梦、栖霞园继续执行原始击破类。

春雪篇使用完整XNA模型，恢复阶段4的1920/3120/11100帧场景转换、模型预备/激活、UV、循环拼接、相机插值和Boss/BGM/模型到达等待。零值相机轴按原代码保留旧值；投影沿用原640×480到战斗区的裁切关系。夏夜祭恢复七个Environment场景、原阶梯/祭坛网格、雾效、云层、相机移动和黑幕转场。雪莲华停止使用LOD，按原Mesh、材质和纹理分别缓存批量顶点。

原生网格提交接口只在加载时解析Lua顶点，逐帧变换在C++完成；深度只读与透明材质的深度写入分别设置。原始数据与贴图均在仓库内，运行不依赖本地原工程。导出入口是`tools/th37-tests/export_scene.py`、`tools/th38-tests/export_enemy_death.py`、`tools/native-player-tests/export_enemy_death.py`与`tools/th40-tests/export_scene.py`，各目录的sources.json保留输入SHA-256。春雪篇导出器的`--unpacked-models`需提供已解压的XNB Model目录，保留模型顶点而不重采样。

这些修改恢复原数据和主要可见行为；不表示跨引擎逐像素等价。Unity的GrabPass特殊材质、粒子模拟以及原作float32/随机序列仍由兼容层表达，Windows Sub未执行本轮原生渲染回归。

```sh
luajit tools/native-player-tests/check_scene_state.lua
luajit tools/check_native_background_tracks.lua
luajit tools/th40-tests/sequence.lua
python3 tools/native-player-tests/native_scenes.py --out /tmp/source-scenes
python3 tools/native-player-tests/native_enemy_death.py --out /tmp/source-enemies
```

原生测试使用隔离存档，保存截图和日志；击破测试实际调用敌机Kill或原作击破类，检查演出被创建、没有碰撞及到期回收。背景测试验证真实Metal网格提交，LuaJIT测试覆盖八条春雪路线、七条雪莲华路线、永夜篇道中及62套符卡/8套Last Word背景，另检查七个夏夜祭场景的转换和对象回收。

## 自机与敌机判定修正（26.11.19-player-collision）

祈华梦三组机体改为执行原始 `reimu.lua`、`marisa.lua`、`mokou.lua`，资源名称加前缀隔离。灵梦/紫恢复八帧行走、六帧切换、原子机阵型和跟随、诱导锁定、主炮/副武器及命中特效；原作构造器决定缩放、中心点和自机弹判定。`export_theis_players.py --source <原作 code/data>` 同步脚本和 PNG，`native_players/sources.json` 记录原始输入 SHA-256。桥接层替换资源装载和宿主自机基类；后续校准进一步接入了原主动 Bomb、保护与锁速。

`THlib/native_actor_collision.lua` 分别在体术和自机弹命中阶段设置判定，恢复后保留精灵旋转。判定不再依赖贴图自带的零尺寸。LuaSTG-x 的 `rect=false` 是圆形，非等比椭圆显式选择 `ellipse`；Windows Sub 继续使用原布尔接口。

春雪篇和永夜篇原作将自机弹半径同时加到受弹矩形的横纵边界；碰撞阶段临时使用轴对齐弹框，保留矩形角落的命中，结算后恢复自机弹的绘制旋转和形状。耐久卡同时关闭体术与受弹，Boss 不吸收自机弹。

| 作品 | 原始依据与修正 |
| --- | --- |
| 春雪篇 | `Enemy.JudgeBody` 使用自机中心与 `judgeSize/7` 矩形；受弹使用 `judgeSize/2` 矩形。Boss 受弹半框 35×50，体术使用各 Boss 的 judgeSize/2；耐久卡关闭体术。 |
| 永夜篇 | 按原场地 2/3 比例恢复敌机受弹矩形与体术椭圆；Boss 受弹半框为 35×50 再乘 2/3。副 Boss 恢复体术组。使魔出现 20 帧后受弹，60 帧后开放体术；耐久卡关闭 Boss 体术。 |
| 雪莲华 | 分别读取 `a48_4/pdbj` 与 `a48_5/sdbj`，不再共用受弹半径；Boss/副 Boss 分别读取 `a51_1` 和 `a51_2`。 |
| 夏夜祭 | 普通敌机默认 Region 从 3 改回 4，特殊类型保留各自原值，随每帧缩放更新。保留 `BaseObject.HitCheck` 的非等比缩放分支、目标半径加减方向与出生前九帧无判定。 |
| 祈华梦、栖霞园 | 保留原始构造器及脚本设置的判定尺寸、旋转；避免行走图切换清零。栖霞园 Boss 的受弹框和独立体术代理继续分开。 |

```sh
luajit tools/native-player-tests/check_actor_collision.lua
python3 tools/native-player-tests/native_actor_collision.py --out /tmp/actor-boundaries
python3 tools/native-player-tests/native_theis_player.py --out /tmp/theis-player-render
python3 tools/native-player-tests/native_source_parity.py --out /tmp/source-parity
python3 tools/native-player-tests/native_source_parity.py --levels 39 --machine marisa --out /tmp/theis-marisa
python3 tools/native-player-tests/native_source_parity.py --levels 39 --machine mokou --out /tmp/theis-mokou
```

边界专项通过真实引擎的 `CollisionCheck` 检查矩形四角、横纵边界、椭圆角落以及贴图覆写；自机专项实际计数灵梦/紫本体及子机绘制，并覆盖高速/低速切换。以上记录该版本的判定修正和验证范围；后续逻辑校准见下文。

## 自机逻辑回归（26.11.19-player-logic）

`native_logic.py` 在实际 macOS 引擎中运行，每例使用独立存档；通常 700 帧，栖霞园为 1200 帧。断言覆盖库存、无敌、禁射、冷却、切换、自动发动与状态恢复；特效武器另核对敌机／Boss 命中顺序、镜像缩放和永夜篇每帧共享伤害上限。可使用 `--machine` 逐机运行，高／低速 Bomb 使用 `--variant high`／`slow`；永夜篇的 `slow` 指决死 Bomb。

```sh
python3 tools/native-player-tests/check_csharp_source.py
luajit tools/native-player-tests/check_movement.lua
python3 tools/native-player-tests/native_logic.py --levels 35,36,37,38,39,41 --out /tmp/player-logic
python3 tools/native-player-tests/native_logic.py --levels 35 --variant system --out /tmp/sakura
python3 tools/native-player-tests/native_logic.py --levels 37 --variant system --out /tmp/lantern
python3 tools/native-player-tests/native_logic.py --levels 37 --variant status --out /tmp/negative-status
python3 tools/native-player-tests/native_logic.py --levels 35,37 --variant damage --out /tmp/effect-damage
python3 tools/native-player-tests/native_logic.py --levels 41 --variant passive --out /tmp/hyper-insurance
python3 tools/native-player-tests/native_source_parity.py --out /tmp/player-source
```

通过的案例清单及覆盖边界保存在 `verification-26.11.19-player-logic.json`。

本轮另修复了 LuaSTG-x 碰撞回调改变对象组／类时迭代器失效的崩溃；栖霞园灵梦的原始慢速弹击破回调会触发这条路径。碰撞组在回调前建立对象快照，保持原遍历顺序。

离线导出入口及输入如下；所有目录的 `sources.json` 记录原始输入 SHA-256。`parser-lib` 目录需安装 `tree-sitter`、`tree-sitter-c-sharp`，导出还需 Pillow、PyYAML、pycryptodome；游戏运行无需这些 Python 依赖。

```sh
python3 tools/native-player-tests/export_mhj_players.py --spring <春雪篇C#目录> --night <永夜篇C#目录> --night-content <永夜篇Content> --parser-lib <解析器目录>
python3 tools/th37-tests/export.py --source <春雪篇恢复工程根目录> --player-only
python3 tools/th39-tests/export.py --source <永夜篇恢复工程根目录> --content <永夜篇Content> --player-only
python3 tools/native-player-tests/export_unity_players.py --assets <雪莲华Assets> --parser-lib <解析器目录>
python3 tools/native-player-tests/export_summer_players.py --source <夏夜祭Shooting源码目录> --game <夏夜祭完整游戏目录> --parser-lib <解析器目录>
python3 tools/native-player-tests/export_bdb.py --scripts <栖霞园解包脚本目录> --assets <栖霞园解包素材目录>
```

## 练习菜单与启动修正（26.11.19-practice-menu）

雪莲华的原 C# 武器会对 `Bossmove` 组件继续调用 `GetComponent`，目标适配组件现在与普通组件一样提供查询／添加接口。新增实际 Boss 符卡练习回归，不再只用没有 Boss 的道中验证自机。

关卡练习按十二作的原作阶段展开为 106 个入口，包含各面、Extra／Phantasm、永夜抄 4A／4B 和 Final A／B；选关后执行原顺序模式的完整单面流程，结束即返回标题。练习标记和章节名在录像初态前写入；完整顺序模式会清除该标记。特殊独立攻击仍可从符卡练习选择。

关卡练习记住作品、章节、原作机体与 Like Dreamer 装备；符卡练习恢复页签、过滤条件、稳定卡号与机体。选择保存在当前存档中，退出并重新启动后仍可恢复。没有移动原符卡注册数组或历史录像索引。

首次启动直接进入标题，用户名与玩家标签统一为 `AAAA`。调试入口默认开启；`88888` 只由真正的标题菜单计数，隐藏子菜单不再重置输入。自动更新公告由 `GameFeatures.updateNotice=false` 暂停，版本迁移仍执行。

```sh
luajit tools/check_debug_mode.lua
luajit tools/check_practice_options.lua
luajit tools/check_sequence_mode.lua
luajit tools/check_original_practice.lua
python3 tools/native-player-tests/native_logic.py --levels 36 --card 38002 --machine reimu --out /tmp/unity-boss-practice
python3 tools/native-player-tests/native_logic.py --levels 36 --chapter 4 --out /tmp/unity-stage4-practice
python3 tools/native-player-tests/native_practice_options.py --out /tmp/practice-options
python3 tools/native-player-tests/native_practice_options.py --restore --out /tmp/practice-options
```

菜单原生回归使用隔离存档，实际从标题进入雪莲华四面和符卡练习、返回标题并重建菜单，核对恢复位置；还检查空存档的默认用户名、未弹出公告、默认调试入口，以及存在隐藏子菜单时返回标题后连续五次按 8。第二次进程检查上次选项已写入磁盘。

### 扣命后的入场与输入锁（2026-12-04）

`THlib/player/respawn.lua`只在真正miss结算后建立等待/入场状态。项目自机按本地TH10的30帧死亡等待和60帧入场，从场地下方32单位移到下边界上方48单位。各作原生机体保留原有死亡等待、消弹与结算，入场终点和禁控期限沿其后端接入；原本没有缓慢入场的机体补齐入场。Like Dreamer在桥接层区分原作免死雷与实际扣命，并同步其逻辑坐标。

键盘事件、普通移动、触屏直接移动及“锁定期间仍可拖动”的补偿路径共用此锁；活动触点每帧重设到自动移动后的位置，解锁时不追赶旧目标。决死成功、自动雷及雪莲华只破结界均不进入这套状态。续关显式清除旧状态。

无敌按TH10原作计时：复活入场开始时设置280，设置当帧就递减为279，60帧入场完成时剩219；恢复操作时不重新补时。原作`th10.exe` SHA-256为`2f14760b6fbbf57549541583283badb9a19a4222b90f0a146d5aa17f01dc9040`，死亡等待阈值在`0x425B9D`，入场设置在`0x425CEB`，同帧递减在`0x425E46`，入场60帧转正常状态在`0x425902`。不能把口头的“约3.5秒”解释为入场后再加210。Like Dreamer同步自己的`invulnerableFrames`及宿主字段。新录像保存`__miss_protect_version=2`；值1保留6.12.06.11的旧规则，缺省保留更早版本的规则。

`check_th10_respawn_source.py --exe <原版th10.exe>`需要`pefile`和`unicorn`，只读校验exe指纹并执行原设置、递减及浮点转整数函数，逐帧核对280次更新。机器码摘录在`tools/th3x-tests/evidence/th10-respawn-protect-2026-12-06.asm`；该片段检查不等同于原作整局实测。

`luajit tools/native-player-tests/check_respawn.lua`覆盖正式普通miss、入场每帧计时与无敌结束边界、三个版本的录像、键盘/触屏输入、TH10路径、六作死亡时钟、结界例外及Like Dreamer原作结算；`check_deathbomb.lua`保留决死边界检查。`tools/check_multi_boss_rings.lua`和`tools/check_boss_death.lua`检查死亡演出期间全部血圈隐藏、存活Boss恢复，以及多Boss演出/停火时序。这些是Lua逻辑与绘制提交检查，不代表Android原生实测。

### 项目灵梦的风神录A型显示

项目灵梦主炮判定从风神录A的SHT读取18×48全尺寸，宿主半宽9、半高24；普通与高火力追加诱导弹从同一SHT读取16×16全尺寸，半宽/半高为8。三路均保持轴对齐，碰撞阶段临时归零角度，随后恢复飞行角及命中特效朝向。`reimu_collision_native.lua`供独立Sub进程通过真实CollisionCheck验证主炮与诱导弹在不同弹道角的方框边界，逻辑回归还由`check_actor_collision.lua`、`check_reimu_support_homing.lua`覆盖。

`THlib/player/reimu/th10_style.lua`读取已导出的`players/10.lua`中`pl00a`的满火力四子机位置，沿原桥的0.3跟随及百分之一像素截断更新高速/低速队形。普通子机弹与高火力追加诱导弹共用`10/pl00`的原作ANM7、命中ANM8；预载实际精灵，运行时动画状态进入共用VM池。发弹间隔和速度也读取同一SHT：主炮每3帧、速度24；普通与高火力追加诱导弹每5帧、速度12。单颗伤害按旧伤害×新间隔/旧间隔换算，并沿用现有1.2倍火力：当前分别为1.8、0.9、0.4875，各路理论DPS为72、43.2、23.4；追加诱导弹仍只在man≥80时出现。本次判定调整未改变伤害、发弹间隔与弹速。

`check_reimu_th10_style.lua`对照现有TH10原作机体桥的480帧、1920个子机位置点，并检查真实精灵、30帧命中特效和回收；`check_reimu_support_homing.lua`检查主炮、普通弹与高火力追加弹的原参数和重新索敌；`check_reimu_trail_render.lua`检查两类弹的ANM绘制入口、强化缩放及伤害字段只读。检查命令均为`luajit tools/native-player-tests/<脚本名>`。
