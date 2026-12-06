# 新作接入 roguelike

`RogueTen` 从卡池版本10加入 TH37–TH43；版本11排除祈华梦 Lily White 的退场占位阶段。双 Boss 随机十战和接续模式继续使用原有来源，版本1–10的录像保持原集合和抽取顺序，升级保留版本10的筛选勾选。

## Boss 姓名来源

`mod/boss_name_catalog.lua`按内部level和稳定card_id保存提前报幕名单。祈华梦的
`ui.name`/`ui_names`是姓名图索引键，经`EISlib/boss/boss_index.lua`选择
`res/ui/ui_item_16_9_2.png`中y=1520的64×346列。宿主显示通过
`mod/GAME/ports/theis/boss_display_names.lua`读取贴图上的文字，例如
`Emitsu`对应“神光月绘光”、`Egg`对应“大型妖精”；原脚本的图片键保留。
幕华祭永夜通过`BossStage.DrawSide`和角色`BaseSet[4]`选取
`Graphics/Character/bossside.xna`的240像素姓名列；二面第3列可读文字为`God's Toy`，
旧导出值“廷达”已移除。
更新卡片或姓名资源后，可用`tools/profile_windows_cases.py --case catalogue`
配合`--export-boss-names mod/boss_name_catalog.lua`重新整理名单。

## 卡池

`rogue_ports.lua` 从正式注册的来源元数据建立标签，再由 `rogue_pool.lua` 进行交集筛选。新增内容不写入旧 ECL 导出器生成的 `rogue_pool_sources.lua`。

- 春雪：原章节难度 4/5/6，分别为 Lunatic / Extra / Phantasm。
- 雪莲华：来源键 `L/` 和 `EXA/`；L 分支和 L Last Spell 仍属于 Lunatic。
- 永夜篇：原章节难度 4/5/6；排除独立难度 9 以及普通章节中 `kind=2` 的 Last Word（包括「萤灯夜歌」）。
- 夏夜祭：当前后端导出的 L / EX，包括对应难度的 FSC。
- 祈华梦：`:Lunatic` 类和原七面 Extra；排除 Lily White 不可达的空占位阶段「非符6」。耐久判断读取内部原卡的时间，不能读取入口包装卡的 9999 秒。
- Like Dreamer：固定原始难度 3（Nightmare），归入 Lunatic，排除 Chaos。只加入单攻击和道中入口，排除重复的整场关底入口。原作没有命名符卡，攻击归为非符。
- 栖霞园：只收登记难度 4/5，排除 Easy / Normal / Hard。

新版默认开启新增作品、只选 Lunatic；Extra / Phantasm 共用开关。旧设置升级保留既有难度和类型勾选，并启用新增作品。两种随机模式及无尽路线均排除 Last Word，高级选项不再显示该开关；符卡练习仍可单独选择。

## 血量

七作内部都有直接使用原始 HP 的阶段判断；祈华梦和 Like Dreamer 还会自行重设真实 Boss 血槽。随机模式不修改这些数值或共享卡表，而把本次输入伤害换算为：

`宿主伤害 × 原作伤害单位 ÷ 当前阶段累计 HP 倍率`

继承方法和部件转伤链只换算一次；每个对象保留出生阶段的倍率。来源中的零 HP、不可受击、耐久、部件同步和原始阶段阈值继续由原后端处理。旧作品继续使用原有的实际 HP 缩放。

祈华梦六面光背的独立碰撞回调也在输入端应用`GameDrops.damage`，随后通过原作
`enemybase.damage`把伤害转给Boss。此前本体展开光背后绕过普通敌机的强化桥接，火力成长丢失，
但阶段HP倍率继续生效，因此强化后期几乎无法削血。宿主激光、Bomb及索敌同样使用原作派发入口，
不能只查类的`base.take_damage`而漏掉直接继承`object`的光背。退役对象仍按当前类确认伤害入口。
「从祗园精舍到诸行无常」的5秒开场无敌、20秒前渐进减伤及自机无敌时的减伤保留原值。

`luajit tools/check_theis_backlight_damage.lua`覆盖练习、未开启强化和强化模式；强化用100倍火力、
38阶段累计HP倍率741.247938检查实际光背回调、直接伤害、索敌和原作减伤，防止漏乘或重复换算。
Mac原生正式挑战入口以本卡为首卡、开启强化，100倍火力的同一次命中由漏算时的1.993533恢复为
199.353269，原生碰撞、直接转伤和索敌均通过。此窗口不是38卡整局或安卓设备实测，
记录见`tools/verification-theis-backlight-damage-2026-11-27.json`。

伤害单位由 `tools/calibrate_ports_hp.py` 按原作可选机体的完整低速满火力输出生成，采用与旧作相同的活跃击破时间中位数：

`S = 115.5 × median(1 / 完整DPS_i)`

等效宿主HP为 `原HP × S`；保留原HP数值域时，输入伤害乘 `1/S`。主炮、子机、激光、追踪、多段命中与蓄力释放周期都计入。永夜Boss/部件的共享受伤上限单独采样；Like Dreamer后端已有的×52仅计入一次。数据在 `mod/rogue_ttk_hp.lua`，采样口径与逐机体证据见 `mod/rogue_ttk_hp.README.zh-CN.md`、`tools/ports-hp/low_speed_hp.json`。

模式2保留4/5/6/7/7/9张的38战路线。同面同类卡耗尽后重新洗牌；同面缺少所需类型时优先从已选作品其他面抽取该类型，所有面均无该类型时用现有类型补齐。只在已选总卡池为空时拒绝开局。祈华梦一面道中、六面与EX的退场保护空非符不进入随机池，原练习索引保留。

## 连续切换与资源

`rogue_encounter.lua` 记录本场新建对象和关卡资源。切卡或退出先隔离旧对象的碰撞与回调，取消协程，再调用作品清理。仅设 `status='del'` 不足以阻止同帧碰撞访问已释放的音效。带 `_drop_owner` 的宿主自机弹和 Bomb 保持自身寿命，宿主自机、整局强化及关卡面板保留。

新七作的攻击脚本、弹图、立绘、音效和符卡背景接入`THlib/UI/loading.lua`启动队列，在主菜单出现前准备完毕，不再等随机模式开局才遍历卡池。先完成作品脚本与卡片注册，再动态展开所有可进入卡片的资源任务，最后执行`InitAllClass`；启动页会更新任务总数，并在全部完成后才切到主菜单。预加载不创建自机、Boss或虚假的随机对局，不推进战斗时间轴。夏夜祭同时准备A–D分支图层与立绘，启动阶段不依赖尚未选择的机体。

作品准备按资源范围去重：祈华梦整作一次，Like Dreamer每关一次，Boss类及卡片各一次。资源存入global池，在进程内复用；跨作品切卡、退出对局和原作资源集的Unload不再卸载这批素材。已驻留资源集使用完成标记，避免每次原作入口重新扫描全部切片。战斗中新建的stage素材按作品前缀归属，多作共同缓存；不因换作品而卸载。只有闲置缓存总量超过192 MiB时才按最近使用顺序淘汰，宿主、旧作ANM和其他作品的跨卡资源不划入当前卡。真正退出战斗时由框架统一释放stage池。

整批纹理沿用旧作启动时的直接加载路径，不逐图创建线程等待显示帧。加载页在每项任务后检查墙钟预算；单次GPU上传不能进一步切分。新对局继续记录`__rogue_preload_version=1`，开局只建立首个真实关卡背景，切卡只更新永夜等作品当前符卡演出状态。独立开发入口若绕过启动页，保留本局资源的准备回退；没有标记的旧录像和旧续玩继续同步入口。本次按用户要求未运行测试，未实测启动及切卡耗时。

进入战斗先提交与启动页共用的加载底图和进度条，再进行场景初始化。随机模式保留该画面到首个背景准备完成，完成状态显示后才露出战斗；其他异步入场准备也使用同一画面。读条覆盖转场遮罩，不再让准备阶段只显示黑底；不会为刷新读条推进弹幕时间轴。

永夜原始逐弹型音效表含27处`tan00.wav`，该名称未注册在发行包cue表中。预加载只准备已注册的cue，不因未实际播放的表项中断；真正播放仍由音效接口严格检查，不将缺失音效替换成其他声音。

随机模式只创建首张卡对应的真实关卡背景，并让它整局继续运行。其主对象、捕获器、资源和后续生成的背景粒子独立于单卡回收范围，粒子仍按原寿命结束。后续卡只叠加各自的符卡背景、立绘和攻击演出，跳过关卡场景构造、网格准备、时间轴预演及道中背景替换。永夜和夏夜祭使用独立符卡覆盖层，祈华梦、Like Dreamer与栖霞园跳过后续关卡背景构造器。关卡/符卡练习与顺序模式继续使用原有场景入口。

`tools/verification-rogue-entry-optimized-2026-11-20.json`记录的是此前包含关卡背景预演的实现，不能用其数据代表当前只加载符卡背景的切卡耗时。本次按用户要求未运行测试，也未采集新的性能数字。

栖霞园独立初始化原始难度和激光更新器。祈华梦和 Like Dreamer 由各自入口先加载攻击资源、再播放音乐；回到旧作品继续原有随机曲袋。

Like Dreamer 在随机模式保留原作 Boss 血条，侧栏使用宿主的残机、强化、阶段号和 HP 倍率，避免显示另一套自机库存或遮住随机模式信息。练习和顺序入口继续使用原作侧栏。

随机模式底部统一绘制项目原生血条与 Boss 位置指示器，忽略各作关闭宿主血条/箭头的显示标记，耐久阶段也保留显示。祈华梦读取内部 Boss 列表，Like Dreamer 读取其 Boss HUD 的真实阶段快照，不使用练习入口包装对象的占位血量；位置箭头在最后绘制并限制在场地横向边界内。

挑战和混沌模式的 Boss 血圈同样由共用 HUD 绘制，沿用宿主的血弧、进场填充和靠近淡化。祈华梦从原作卡片系统读取战斗状态，其余后端读取实际 Boss 或阶段快照；原作用于关闭专用 HUD 的显示标记不会关闭共用血圈。宿主 Boss 自身的血圈在这两个模式让位共用绘制，避免重复叠加；非战斗、等待与耐久阶段不绘制血圈。练习和顺序模式仍走各自原有 UI。

妖妖梦三姐妹、雪莲华副身体和永夜双 Boss 分别在各自位置绘制共享血槽的血圈；红魔乡“四重存在”分身读取各自独立 HP。每个身体独立处理靠近淡化、隐藏与删除，不把使魔占位 HP 当成 Boss 血槽，也不在底部重复统计共享血量。宿主 Boss UI 在练习和顺序模式同样补齐这些副身体的血圈。Like Dreamer 共用 HUD 枚举所有独立 Boss 的真实阶段快照，原作顶栏仍使用其代表 Boss。实际窗口、故障前后和范围见 `tools/verification-feedback-2026-11-26-12.json`。

## 运行回归

祈华梦六面光背在桥接层按主人与自身的实际位置差跟随，保留原作先推进任务、再更新光背及子部件偏移的顺序。Sub不把直接赋值的入场瞬移计入`dx/dy`，只沿用原读法会令光背、花炮台及受弹框留在屏幕外；二非与终符共用此修复，不改发弹参数或HP。`tools/check_theis_backlight_position.lua`覆盖瞬移、正常移动不重复积分、二非真实发弹、受弹目标切换和退场；`tools/check_theis_backlight_damage.lua`继续检查终符的免疫、原减伤及伤害单位换算。

```sh
luajit tools/check_rogue_hp.lua
luajit tools/check_rogue_hp_ring.lua
luajit tools/check_roguelike.lua
luajit tools/check_rogue_music.lua
luajit tools/check_dual_rogue.lua
python3 macos/build.py --update-assets
python3 tools/check_rogue_ports.py --out /tmp/bossrush-rogue-ports
```

原生专项通过真实 RogueTen 入口，检查新七作、L / EX / PH、道中、跨作交替、Like Dreamer 后期与最终攻击、真实 Boss/部件受伤倍率、返回标题重开和 `stage.Restart`。在隔离数据目录输出 JSON 与各作截图。超实时运行默认不向音频设备播放高频音效，但仍检查实际音效资源存在；没有覆盖全部卡片的完整击破，也不代表 Android 设备实测。

## 入场性能复测

```sh
STAGE_STRICT_NEW=1 luajit tools/check_rogue_preload.lua
STAGE_STRICT_NEW=1 luajit tools/check_rogue_resource_cache.lua
luajit tools/check_port_resource_reuse.lua
python3 macos/build.py --update-assets
python3 tools/profile_rogue_entry.py --out /tmp/bossrush-rogue-entry --frames 360
python3 tools/profile_rogue_entry.py --out /tmp/bossrush-rogue-moving --source TH39 --move-during-entry --frames 180
python3 tools/check_rogue_ports.py --out /tmp/bossrush-rogue-regression
```

采集包含全部准备显示帧及360个非准备帧，使用正常速度和垂直同步，屏蔽物理键鼠。峰值取同一显示帧的逻辑加绘制耗时，不把异步等待计为资源函数的CPU耗时。首次指本进程首次进入该作，没有清除系统文件缓存。`--move-during-entry` 专项在准备完成后、场景实际创建前强制改变自机位置，覆盖失效快照的重算路径。Lua 对照逐字段比较永夜593个背景粒子的完整可变状态与引用，资源专项检查同作复用、跨作别名隔离和退出回收。原生采样只证明这些入口窗口，不代替全部卡片的长时间帧率检查或 Android 实测。

运行中的移植符卡性能采集、批量弹体同步和行为对照见 `tools/runtime-tests/README.zh-CN.md`。这部分作用于共用后端，也覆盖其练习入口。
