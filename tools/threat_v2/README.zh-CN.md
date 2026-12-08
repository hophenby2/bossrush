# 威胁度采样修复

**当前状态：安全区识别仍是诊断原型，尚不能发布人类难度排序。** [九张样例试跑](../../安全区九张样例试跑报告.md)与[无双风神、正直者走位修复](../../无双风神与正直者走位修复.md)保留为历史诊断，不代表当前修改已经通过九张、三个种子的验收。无碰撞不能证明必要操作的计数正确。

当前修正明确分开自由空间、自机走法与难度：子弹进入区域只更新实际占用，区域可缩小、分裂，也可在弹体离开后恢复。原走法仍安全时不发起避弹；不能将面积损失乘进分数。原走法可能是原地站立，也可能是已经选定的移动路线，因此必要停步也须检查原路线的真实风险。移动中遇到新威胁，要在12帧反应时间内继续原路线，不能立即停车。每三帧重验剩余路线及到达后的12帧停留；远期来弹不提前打断当前动作。当前模型名为 `causal_required_input_rate`，面积变化只作诊断。

历史事件的逐帧面积/可达性诊断默认不采集；需要排查时可设置 `BOSSRUSH_REFUGE_AREA_DIAGNOSTICS=1`。未采集的面积比例为 `null`，同时记录 `area_diagnostic_events`，不伪装成“区域没有变化”。实际规划仍计算自由分量，保存区域内移动的分量掩码证书并检查真实碰撞；关闭的是不参与控制与计分的旧事件面积复算。

拟合环形轮廓仅辅助通道跟随，不作为普通规划中的实心障碍。原地或原路线能通过真实弹粒之间的空隙，就保留这种走法。轮廓的身份更新另存 `identity.tsv`，并同时记录真实攻击的接触/反应窗口；计分前核对它没有掩盖一次真实反应不足。两段三连狙测试也检查出发时刻：使用已见弹场中的可行窗口，尽可能保留3帧迟按余量，避免过早移位让本波后续自机狙再瞄准新落点。

### 四作全量诊断与难度验收分开

当前要求先跑齐红魔乡、妖妖梦、永夜抄、风神录的全部符卡和非符。运行从实际练习目录发现383条，含52条道中Boss条目，排除杂兵道中。全量诊断使用同版本技术核验；难度参照仍标记为未通过，策略失败保留且不计零分。正式难度验收继续要求三个独立种子和登记的参照条件。

```sh
python3 tools/threat_v2/validate_refuge.py --technical-only --native-run /path/to/current-reference-run --out tools/threat_v2/refuge_technical_validation_20261208.json
python3 tools/threat_v2/run_refuge.py --run-dir /path/to/full-run --levels 29,30,32,33 --diagnostic --validation tools/threat_v2/refuge_technical_validation_20261208.json --batch-size 8 --workers 8
python3 tools/threat_v2/score_refuge.py --run-dir /path/to/full-run
python3 tools/threat_v2/plot_refuge.py --data tools/threat_v2/refuge_four_20261208.json
python3 tools/threat_v2/plot_refuge.py --data tools/threat_v2/refuge_four_20261208.json --keys 3300013,3300015,2900043,3300001,2900048 --out tools/threat_v2/figures/refuge_additional_reference_timeline.png
python3 tools/threat_v2/validate_refuge.py --technical-only --native-run /path/to/full-run --out tools/threat_v2/refuge_technical_validation_final_20261208.json
python3 tools/threat_v2/archive_refuge.py --run-dir /path/to/full-run
```

`--diagnostic`只将难度参照验收与全目录执行分开，继续要求当前源码和内核指纹、正式判定逐点对照、完整生命周期、逐帧采样、原生/几何接触一致及指令反馈。每卡没有有效判定记录时标为无可用分数；累计活跃计数按帧文件的float32存储精度核对，元数据保留精确整数。采样缺口会停止运行，走法失败则完整执行并保留失败事实。

当前全量结果见[完整报告](../../安全区换位全目录报告.md)及 `refuge_four_20261208.json`。`archive_refuge.py`将逐卡记录按作品分卷，归档内附文件哈希并重新逐文件读取核对；图与分数可以用提交中的记录复查，不依赖临时运行目录长期存在。归档保留关键帧，完整逐弹坐标是在运行时核对，没有逐帧落盘。

离线复查时，将该轮全部分卷解压到同一个新目录，再以该目录作为 `score_refuge.py --run-dir`。目录内的 `plan.json` 和各作品逐卡文件足以重算；计划中原来的临时路径仅保留为运行来源。重新绘图前将重算 JSON 的 `run_dir` 设为解压目录（评分器会自动写入）。原生重跑另需当前 Mac 构建；归档不包含安装包或玩家存档。

择位默认使用`--target-policy reserve`：在可达且通过正式几何检查的横向通道中，比较已观察弹体进入邻域的累计通量、二维持久后备空间与通道宽度；`nearest`保留为对照。进入量只用于选择站位，不进入难度公式、不读取发弹源位置、不对静止弹重复累计。默认从实际`(0,-176)`起步，没有边缘加分或卡名分支。`--start-area`仅用于比较粗粒度开局区域，记录实际步行过程，恢复/纳入结果时禁止混用不同开局和择位策略。

预热激光按实际阶段预测；反应12帧从威胁首次可见起计时，不能在每次移动结束时重新收费。固定站位不足以覆盖预测窗口时，先检查同一高度的时变通道，每次只执行3帧再观察。此类横向后备移动单独记录为`horizontal_fallback_moving_frames`，归类完成前`score_refuge.py`拒绝把它们当成零难度输出分数。它们通过正式碰撞检查，也不等于已经解决安全区身份与关闭计数。

**当前安全区计分入口：** [`run_refuge.py`](run_refuge.py)、[`score_refuge.py`](score_refuge.py)。[方法与参照](../../安全区换位方法与参照分析.md)以实际必须换位的频率为主量，使用原生自机反馈；全目录报告由后者在实际完整运行后生成，并单列策略失败。本次先交付[手长足长大人录像与走法专项](../../手长足长大人录像与走法修复.md)，不把参照验收冒充全目录重跑完成。下文的 F/O/K 合分和固定中央轨迹结果是历史诊断资料，不再作为当前难度评分。

新入口先运行 `validate_refuge.py`：正式判定逐点对照、合成安全区与原生参照的采样一致性全部通过后，才允许全目录运行；原生参照的走位通过状态另列，不等于所有策略均已解出。清单从本次包内实际练习目录获取，排除 `role=road` 和文花帖。`score_refuge.py`再检查每张卡的自然结束、连续宿主帧、记录总数、同版指纹及正式/几何接触时刻；不能用旧固定自机弹场替代新的反馈执行。图由`plot_refuge.py`生成。

当前实时安全区入口的20列几何以float64传输，保留Lua手写判定的双精度；宿主float32碰撞仍按原生运算顺序执行。关键帧为`snapshots.f64.gz`，帧状态仍为`frames.f32.gz`。下文旧归档的20列float32不是本次实时入口的精度，不能直接替代本次数据。全目录用`--batch-size 10 --workers 8`分批执行，每张卡保持完整自然结束窗口。

原生采样默认`BOSSRUSH_MAC_HEADLESS=1`：创建窗口时即设置不可见、不取焦点，并禁用该进程的菜单与Dock图标；原生逻辑、资源和碰撞仍运行。每张卡的`capture.json`保存开卡与结卡时实际读取的窗口状态，隐藏模式下只要可见、取得焦点或应用激活策略不正确就中止。仅人工调试可向`run_refuge.py`传`--show-window`；普通双击游戏不受影响。

时钟必须区分：帧状态第1列是卡片计时器，可在减速期间重复；第12列是从开卡起连续递增的宿主序号。路线、事件、`native_collision_ticks`及评分的秒数统一采用宿主序号/60，接触日志另存`source_frame`；不能拿重复的卡片计时器与宿主接触帧直接比较。

同一运行中途退出后可用相同目录恢复：入口先核对源码、内核、清单、种子、站位容错与批次大小，再逐批检查已迁入结果的完整结卡、状态流字节数及接触时刻。未完成的单卡从`init`重新运行，不拼接半段轨迹。`plan.json`保留各次执行的runner哈希、并发数和批次清单；八项`test_refuge_resume.py`验证完整批次恢复、缺失或截断拒绝、同版专项纳入及逐文件哈希核对。

`--adopt-native-run`可纳入同版已自然结束的完整原生专项。必须逐项核对当前实际目录、采样与内核指纹、种子、机体、容错、完整帧流和接触时刻；文件原样复制，保留源计划与逐文件SHA-256，策略失败也一并纳入。它不能采用旧版固定自机归档，不能为旧数据补写当前指纹，也不能拼接半张卡。本次扩大验收的335项完整记录与后续675项使用同一版物理采样。

实时实体判定另有`shape=15, role=4, part=202`的上下文行，与同父ID的`shape=9`配对：保存前帧自机位置、实体源位移和版边规则，用于还原外框推挤导致的出版命中。该行没有物理弹体，也不进入U。`hit_context.tsv`保留命中时的上下文，不能把它当作点弹绘制或按旧浮点几何格式直接评分。

[手长足长大人专项](../../手长足长大人录像与走法修复.md)保留用户两波原生录像的实测坐标、原图和三个种子的完整走法。连续激光通道内的上下跟随与穿过离散弹环的换区分开记录；闭合环壳只维护区域身份，实际穿越仍检查真实间隙。全目录门槛还要求该卡至少三个独立种子均无碰撞、无容错失效、无紧急反应，并具有正常上下路线。原生和几何接触须逐帧时刻一致；TH10的独立手写体术不能按NONTJT组整体排除。

## 历史原始流验收

2026-12-07曾完成1219/1219项固定自机完整采样与原始流独立验收，含1197个移植条目及22张原创卡，排除文花帖；缺项0、不完整0。21个无激活攻击条目均已按来源确认过渡/演出，单列而不记零分。修复与169项专项通过后才补采；实际结果见[完整采样验收报告](../../威胁度完整采样验收报告.md)及`complete_capture_20261207.json`。

691项完整旧记录经限定源码变更、对象源回调与逐文件SHA-256证明兼容后复用；528项来自曲线识别修复后的版本。实际采样指纹与原始值均保留。全目录旧评分入口仍停用，V2.1调参已撤回；新增限定几何的完整数据参数校验见下一节。R=1+min(U/28,3)及原合分权重保留。U查自机附近来弹的实测速度方向，不使用发弹源空间散布。

## 历史：2026-12-08全程不可达分部剔除后复算

当前结果见[不可达弹体剔除与重跑报告](../../威胁度不可达弹体剔除与重跑报告.md)，21组明细见`reachable_validation_20261208.json`。上一轮无双风神仍把远处激光端点的距离变化算作压力，旧报告读数已被本轮替代。

`reachability.py/.cpp`按完整活跃生命周期，检查每个判定分部能否接触控制器整条可动横线（y=−176，x=−184～184）。使用真实圆/旋转框/激光多边形与连续线段相交，并加入跨帧保守扫掠；只剔除全程不可达的成员。随后重新计算场、缝宽、U、K并重新规划路线，不按卡名屏蔽、不改攻击、不改权重。

沿用`parameters_host_reimu_20261207.json`中的参数数值，文件中旧的模型哈希仍保留为历史证据；当前数值实现与参数前后哈希见新结果中的`protocol`。既有三个种子的11张卡共21组完整复算，统计起止帧不变，不重新称为独立验证。完整原始采样保留，无需重采。

```sh
python3 tools/threat_v2/rerun_reachable.py --run-dir /tmp/bossrush-complete-current-20261207 --seed-run-dir /tmp/bossrush-complete-calibration-seeds-20261207 --previous-experiment-dir /tmp/bossrush-complete-calibration-20261207 --output-dir /tmp/bossrush-reachable-20261208
python3 tools/threat_v2/report_reachable.py --experiment-dir /tmp/bossrush-reachable-20261208 --previous-experiment-dir /tmp/bossrush-complete-calibration-20261207
```

“不可达”仅相对于上述固定横线和完整记录，不等于整个二维游戏场都安全。改变高度、可动范围或机体判定后必须重新筛选。

## 历史：完整数据参数校验（V2.2局部原型，已被上文替代）

结果见[完整数据参数校验与优化报告](../../威胁度完整数据参数校验与优化报告.md)。本轮按通用灵梦实际代码核定半径0、最大移速4.5，以0.5坐标网格表示位移；没有通过改变角色参数凑难度顺序。修正激光锚点沿轴滑动被误作横扫的压力，激光与自机的沿轴运动都只取真实判定边界的相对法向分量。普通弹K使用相对速度，R在对应帧乘局部压力。

主配置为`parameters_host_reimu_20261207.json`。五张参考卡（妹红八非、无双风神、水迷彩、二百十日、神德）各三个完整种子，另有六张留出卡；开发种子20260916、11111，冻结实现与参数后新增424242作最终验证，共21组实验。只比较25组角度尺度×操作权重的敏感性，没有未经标注就拟合卡名排名。

新入口`calibrate_complete.py`默认读取该机体配置，再用`relative_motion.py`计算相对运动项。只接已核对的schema4数据，旧指纹须通过有限变更与逐文件SHA-256证明；本轮实现仅支持shape0/2/3。其余形状会拒绝，不能把1219项采样验收说成1219项新评分已完成。

```sh
python3 tools/threat_v2/calibrate_complete.py --run-dir /tmp/bossrush-complete-current-20261207 --output-dir /tmp/complete-score
python3 tools/threat_v2/relative_motion.py --run-dir /tmp/bossrush-complete-current-20261207 --scores /tmp/complete-score --output-dir /tmp/complete-relative --parameters tools/threat_v2/parameters_host_reimu_20261207.json
```

这仍是固定y的理想控制器，不模拟真实按键按下/释放，也不把候选路线反馈到自机狙。局部高压、全程均值和累积压力分别报告，不输出人类通关难度排名。原始采样数值不改写。`score_all.py`的旧全目录圆化入口继续停用。

## 验收顺序

1. 核对原始脚本，区分等待/过渡条目与漏掉的攻击；不通过补弹、默认半径或拉高权重掩盖问题。
2. 修复采样环境、时钟、判定几何和生命周期；必要的移植运行时修复必须有原作证据。
3. 形状和时序测试通过后，仅用明确的采样键逐项做 Mac 原生专项验收。
4. 47项及新增手写入口的来源核对、原生文件完整性和语义检查均通过，且源码指纹一致，或有明确限定变更及逐文件哈希的兼容证明后，才允许全量重采。发现一项缺漏即停止整批，禁止继续给缺漏数据计分。

`capture_repairs_20261207.json` 保存 47 项矩阵。`capture_complete.py` 不指定 `--keys` 时检查门槛；`run_all.py` 旧入口停用。`score_all.py` 旧评分入口停用，尚未让新几何数据进入原来的圆化评分器。

## 新采样口径（schema 4）

`macos/lua/threat_capture.lua` 进入正式符卡练习，不射击，使用隔离的 `BOSSRUSH_MAC_DATA`，在卡的 init 开始计时、自然 del 结束。去掉 1800 帧上限；诊断探针截断显式标为未完成。关闭受击回调，不重写自机的 protect/death 状态，避免“弹幕结界”等读取无敌状态的脚本被永久冻结。

每宿主碰撞前采一次；雪莲华的每个 120Hz 源 tick 另采，保留其两个半帧。普通弹保留实际圆/椭圆/旋转框；激光保留端部长度、宽度、节点、活跃标志和包络。复合形状共用对象 ID，以 part 区分，不能在评分时把每个节点当作独立子弹重复累加。

20 个 float32 字段：`frame,id,part,shape,x,y,a,b,rot,group,color,active,role,source_tick,aux0,aux1,aux2,aux3,previous_x,previous_y`。

| shape | 原始几何和字段含义 |
| --- | --- |
| 0/1/2 | 圆/椭圆/旋转框；x/y 中心，a/b 半轴或半边长，rot 角度 |
| 3 | 锥端直线光；a/b=l1/l2，aux0=l3、aux1=宽度 |
| 4 | 胶囊；x/y 起点，a/b 终点，aux0 半径 |
| 5 | 曲线节点圆；part 节点序号，a/b 半径；原包络参数存 aux 与末两列 |
| 6 | MHJ 手动扫掠椭圆；a/b 含原作固定自机半径的半轴，aux0投影比例、aux1原弹型，末两列上一位置；投影在线段外时回退当前端点，不能按无限直线计算 |
| 8 | 夏夜祭自定义体术；a/b=region×width/height，rot 保留原作角度，aux0 标记等比缩放；非等比原算法对距离加目标半径后判定 |
| 9 | 永夜篇实体框；x/y 为宿主坐标，a/b 为原坐标中截断后的 left/top，rot 为原坐标角度；aux0/1 为整数宽高，aux2 为内部命中区比例，aux3 为投影比例；末两列上一位置。外框推挤不能视为全框致死 |
| 10 | 与该对象关联的遮罩；role=4，不是攻击弹；aux0 类型、aux1 顺序、aux2 圆形标志，保留前八个遮罩的组合顺序 |
| 11 | 永夜抄火花的旋转长框；x/y为中心，a=295、b=外判定宽度/2、rot=朝向，source_tick为原回调timer，aux0为内框宽度。直接在原spark_hit调用处采集，保留移动前的真实原点；不把四个动画层重复当成四束激光 |
| 12 | 栖霞园EIS激光；a/b=l1/l2，aux0=l3，aux1/2为实际端部/中部半宽（含原贴图判定倍率）。中段以一半长度为界线性增减，保留w0与w1两档；GHOST组也必须采集 |
| 13 | 雪莲华太阳力场；a/b为原float32横纵缩放，aux0为原半径6.4，末两列为原Unity坐标。判定为横纵边界与横轴半径圆的交集，按原函数float32顺序还原；不替换为椭圆 |
| 14 | 祈华梦4道中激光圈；a/b为内外半径，按原代码与自机半径相加减后比较到圆心距离；不受宿主colli开关控制 |

妖妖梦拖尾/灵体保存真正参与判定的1、2、8、14…历史节点，每个节点是全尺寸除以3后的轴对齐框；共用父对象ID。人偶的体术开关独立于可受弹开关。永夜抄卫星斩在原`contact_box`调用处记录斩击宽高，避免GHOST组漏采。

`frames.f32.gz` 每帧另存 12 项：时间、宿主记录增量、累计活跃记录数、对象数、自机 x/y/a/b、protect/death/hit、实际宿主 tick；逻辑帧与宿主 tick 分开保留缓速时间。`objects.jsonl.gz` 记录引擎分配代号与源函数位置。身份按原生 uid 区分，出生动画或脚本重置 timer 不产生新子弹，复用 Lua 表也不合并两个不同分配的对象。`capture.json` 的自然结束和几何状态必须再经过 `capture_audit.py` 核对文件字节数、逐帧连续性、记录总数和对象清单。即使通过文件核对，也必须确认该攻击应出现的弹/光实际出现；不能只看 complete=true。

祈华梦未标记曲线的专项见`validate_theis_curve.py`与`theis_curve_capture_20261207.json`；复用证明由`capture_reuse.py`核对，不能改写旧记录指纹。最终目录检查用`report_capture.py --run-dir /tmp/bossrush-complete-current-20261207 --compatibility-file tools/threat_v2/capture_compatibility_20261207.json --output tools/threat_v2/complete_capture_20261207.json`，逐流重读，不计分。

专项验证入口：`test_capture_geometry.lua`、`test_capture_audit.py`、`check_stage_scheduler.lua`、`tools/th38-tests/check_emitter_end_tick.lua`。所有结果仍是固定站位、固定种子下的观测；不外推为路线反馈或随机范围已覆盖。

## 历史入口与旧数据（已停用）

# 威胁度 V2 的全目录观测

本目录保留旧五卡原型，并增加当前练习目录的 Mac 原生采样与批量处理。2026-12-07 的结果见[原作实测报告](../../威胁度V2全目录实测报告.md)、[原作1197条CSV](reference_cards_20261207.csv)和[全量JSON](all_cards_20261207.json)。跑批范围固定为游戏内容提交 `07e07abe` 下的 1219 个条目，排除文花帖；报告只分析原作1197条，原创试验场22张仅保留在全量原始输出中，不纳入本轮结论。它不是全游戏难度排名器。

**以下为已停用的旧诊断口径。** V2.1配置和调参结论已撤回，旧分数不作为完整实测。当前完整采样已验收；新的限定几何参数校验见上文。

## 固定口径

`model.py` 的 `Parameters` 和计算公式沿用原 V2。该历史版本只增加 gzip 轨迹读取。新采样器 `macos/lua/threat_v2_export.lua` 观察正式符卡练习：不射击，自机固定 (0,−176)，不让受击消弹改变弹场；按卡 init 计时，每两宿主逻辑帧记录，最多 1800 帧，卡时限更短时相应截断。卡前加载不消费采样时间，自然结算后自动返回标题。

种子基数是 20260916，每条卡 init 时使用“基数 + 原练习注册索引 × 7919”。一次固定种子不提供随机坏波范围。长卡只有前 30 秒窗口，不证明后续阶段。

评分只分析 y=−176、x∈[−184,184] 的板底线。微避限制 |x|≤24；择位使用全宽。参考半径 0.75、移速 4、前视 120 帧、反应与重规划间隔各 12 帧等均未调参。原生轨迹差分用于速度；圆弹使用半径，普通弹统一取大半轴圆近似，直线激光取矩形；普通矩形弹的角部未覆盖，不能称为完整原生判定。曲线及缺失尺寸另列覆盖状态。路线改变不会反馈到发弹逻辑，因此自机狙、Boss 游走等结果是中央弹场下的条件估计。

## 复现

需要现有 Mac 构建环境、Python NumPy/Matplotlib 与 Clang。先通过正式管线更新应用资源，再执行采样；不要在采样进程运行时更新应用包。

```sh
python3 macos/build.py --update-assets

python3 tools/threat_v2/run_all.py \
  --run-dir /tmp/bossrush-threat-all-20261207 --workers 3

python3 tools/threat_v2/score_all.py \
  --run-dir /tmp/bossrush-threat-all-20261207 \
  --output tools/threat_v2/all_cards_20261207.json --workers 4

python3 tools/threat_v2/verify_acceleration.py \
  --run-dir /tmp/bossrush-threat-all-20261207 \
  --output tools/threat_v2/acceleration_parity_20261207.json

python3 tools/threat_v2/report_all.py \
  --run-dir /tmp/bossrush-threat-all-20261207
```

采样进程各用独立 `BOSSRUSH_MAC_DATA`，不接触源码目录的玩家数据。已关闭并写好元数据的轨迹会压缩为 `.f32.gz`；完成元数据用于续跑。诊断模式只在显式设置 `BOSSRUSH_MAC_TEST=threat-v2` 时启用。该历史版本曾允许采样同时计分；现已停用，不能按此方式重跑。

这批旧轨迹约4.6GB，已随过期试跑原始流清理；`/tmp/bossrush-threat-all-20261207`仅保留元数据和日志，旧JSON/CSV与图表仅作历史诊断。当前有效验收记录在`/tmp/bossrush-backend-verified-168-20261207`，完整重采在`/tmp/bossrush-complete-current-20261207`。不使用旧流补默认尺寸或重算分数。

## 数据与覆盖状态

每条轨迹由原生浮点记录构成，每行十个 float32：`frame,id,x,y,a,b,rot_deg,kind,group,color`。`kind=0` 为圆、`kind=1` 为矩形。加载时按对象身份差分加入 vx/vy。元数据记录最后一帧、记录数、缺失尺寸数、未覆盖几何数和结束原因。采样键是“level×100000+练习注册索引”，与原卡号 `id` 区分。

| 状态 | 含义 |
| --- | --- |
| `ok` | 满足本采集器及 V2 字段要求，给出三策略读数；不代表二维机制完整覆盖 |
| `sampled_curve` | 雪莲华曲线光使用原碰撞节点；相邻节点会重复累加压力，分数不宜与普通弹直接比较 |
| `partial_geometry` | 存在当前采集器未覆盖的几何，只有已记录子集的分数 |
| `unknown_collision` | 判定尺寸缺失，拒绝评分 |
| `no_active_geometry` | 窗口内没有可评分弹体记录，不把它解释为零威胁 |
| `no_supported_geometry` | 窗口内只有未覆盖几何，没有可评分的子集 |
| `runtime_error` | 采样发生运行异常或卡片未启动；本轮没有此状态 |

`radius_coverage=1` 只表示参与计算的记录有尺寸，不能替代上述几何覆盖状态。CSV 的 `frames` 是实际采样帧数；`collision_fraction` 是保守扫掠占用比例，不是原生死亡率。P10 是第 10 百分位；`movement_per_second` 采用全采样时长，不是必须移动的下界。各卡的评分统计从中央首次 F>0.1 起，同一卡三种策略使用同一窗口。

`accelerated.py` 缓存相同可见弹集合的压力场，`path_dp.cpp` 实现与原 Python 相同的动态规划，关闭浮点乘加融合以保持相同择路。`verify_acceleration.py` 对随机障碍场和真实轨迹逐值核对路线及全部策略分量。评分器没有读取卡名、原作排名或原创/移植标签来改变权重。

旧五卡的 `run.py` / `trace.lua` 使用 Lua 模拟；本轮全目录使用 Mac 原生流程，不能把两套采样及不同种子的数值混在一个排行榜里。
