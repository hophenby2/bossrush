# 六作安卓模拟器验收

**2026-12-15 已通过 49/49 批。** 练习共 1856 个流程，顺序共 24 条路线、82 个章节，战记共 13 条路线、494 战。各作结果、接续过程和验证范围见 [验收记录](STATUS.android.zh-CN.md)，逐批证据见 [完整报告](verification-six-android.json)。

本轮覆盖 TH11/12/16/02/04/05 的正式符卡练习、连续顺序和战记入口。实际运行 ARM64 APK，保留原始 ECL/MAIN、自机和结束条件；诊断使用固定输入及无敌，不直接改写敌机 HP 或提前结束阶段。记录只证明对应 APK、设备和所列路线，不等同于 Windows 或所有安卓真机通过。

`export_android_diagnostics.py` 从已有 Mac 验收脚本生成安卓版本，适配请求路径、平台状态读取和战斗截图时点；更新、输入、原作结束条件及清场校验保持同源。安卓状态来自实际 `AndroidRendererInfo` 和 LuaJIT 平台信息，不伪造 Mac 窗口接口。生成文件列入 `DIAGNOSTIC_SCRIPTS`，正式发行默认排除。

携带诊断脚本且私有标记 `files/official-six-validation` 存在时，程序将存档根切到 `files/bossrush-six-validation/`，不访问正式玩家存档。测试工具只清理这个专用目录的截图。模拟器本身也使用临时 AVD，原有用户 AVD 的配置及数据不改写。

正式构建示例：

```sh
python3 tools/official-six/export_android_diagnostics.py --check
python3 android/build.py --compress-audio --compact-music --optimize-fonts --include-diagnostics --jobs 8
```

本轮保留原始贴图，使用压缩音频和精简音乐的诊断 APK；这是模拟器验收构建，不是公开发行或容量目标声明。每批会冻结 APK 副本，后续重新打包不会覆盖正在验证的产物。

按实际产物路径运行：

```sh
python3 tools/official-six/android_native.py --apk '<APK>' --out /tmp/six-android-th11 --install --kind practice --game 11 --capture
python3 tools/official-six/android_native.py --apk '<APK>' --out /tmp/six-android-th11-project --kind practice --game 11 --machine project:reimu_player --capture
python3 tools/official-six/android_native.py --apk '<APK>' --out /tmp/six-android-th11-sequence --kind sequence --key th11_lunatic --machine pl00a --capture
python3 tools/official-six/android_native.py --apk '<APK>' --out /tmp/six-android-th11-war --kind war --game 11 --suite
```

`--serial` 默认 `emulator-5554`。全量练习默认覆盖该作全部来源条目和 `timeout,defeat` 两种流程；`--case-id`、`--modes` 仅用于定位问题，不能作为全量通过依据。顺序和战记完整结束后检查返回标题及对象清场。每批输出 APK 哈希、包内代码/原生库及核心贴图身份、设备信息、运行结果、运行日志、logcat 和实际截图。

原作没有超时出口的攻击，`timeout` 流程先观察至少 6000 个逻辑帧，再沿真实射击击破退出，记录 `observed_endless_then_defeat`；不伪造原作超时或直接改写 HP。

练习和顺序基准每次绘制推进 16 个完整逻辑帧，战记同源基准固定为 8 帧。汇总的 `effective_steps_per_draw` 按实际执行脚本记录；早期战记请求中的通用 16 帧字段未被脚本使用，实际同样执行 8 帧。`--realtime --steps 1` 只适用于练习入口的正常帧率检查。

首次完整 NDK 构建发现 PMD FM/SSG 两处源码通过间接头文件使用 `std::to_string`，已补显式 `<string>` 依赖；该修复不改变音频算法。

首轮实际运行暴露了退出阶段的 JNI 生命周期崩溃：Director 已清理窗口和 Renderer 后，Java GLThread 仍可能再调用一次 nativeRender。正式引擎补丁在窗口与 Renderer 仍有效时才进入 mainLoop，避免空 Renderer 的 beginFrame；阶段本身的结束条件不变。

完整矩阵默认冻结一个 APK 运行，空闲模拟器领取剩余批次，避免较慢作品独占一台设备而其他设备闲置：

```sh
python3 tools/official-six/android_matrix.py --apk '<APK>' --out /tmp/six-android-matrix \
  --serials emulator-5554 emulator-5556 emulator-5558 emulator-5560 emulator-5562 emulator-5564
```

接续时保留已有完整结果和仍在运行的验收进程。若只更新诊断脚本，显式使用 `--upgrade-diagnostics`：逐项校验 APK 内容，只允许诊断脚本、签名以及经实际入包源码重新核对的派生续玩标识变化。Java、原生库、正式脚本、素材等其余条目必须逐字节相同；任何正式内容改变均须新开矩阵。各 APK 分别冻结，最终报告列出全部哈希和共同正式内容指纹。

`--prioritize war-11-suite war-02-random practice-05-project` 可让空闲设备优先领取指定批次，已开始的游戏继续运行；接续不会为了更换优先级重启游戏。

单次 `pidof` 空结果可能来自 ADB 短暂失联。宿主最多查询三次，间隔半秒。已记录进程号后，如果持续查不到、出现多个进程号或检测到替换，批次仍会失败。

若仅调度器中断，重新运行同一条矩阵命令即可接续仍在工作的 `android_native.py`。若单批监控也已退出，但原游戏进程、原请求和原始日志仍在，可用原单批命令移除 `--install`，加上 `--attach-pid <原游戏进程号>`，并将输出追加到该批原宿主日志。先核对设备上的 PID 与启动日志，确认没有其他监控操作同一批次。接续会核对设备、冻结 APK、源码、完整请求及运行编号。已确认的截图保留，只有显示帧计数仍在增加的待确认画面可以重拍。若游戏已退出或重启，归档旧输出并从批次开头重跑。

混合战记沿用正式抽卡逻辑。进入关卡时 `THlib/ext/ext_replay.lua` 会根据时钟生成 `lstg.var.ran_seed`，实际种子保存在 `report.seed`。请求中的 `seed` 无法单独保证抽中全部六作。若 38 战结束仍缺作品，保留该次记录，重新运行完整混合路线。最终汇总要求同一条路线包含全部六作。

目标为 49 批：六作分别用原作默认自机、项目灵梦完成全部条目的超时和击破（合计 1856 流程），两种自机各跑完整 Lunatic / Extra 顺序（24 路线 / 82 章节），六作分别跑随机战记及 33 词条专项，另跑六作混合（13 路线 / 494 战）。各批独立启动进程；失败保留原始结果和日志，不能签发完整通过。

每张截图同时登记当时的屏幕、战场范围和触屏按钮位置，加载页、淡入和已经结束的条目不作战斗截图。截图请求后诊断暂缓推进逻辑、继续实际绘制，等待至少三个显示帧，再由宿主调用 Android `screencap` 保存完整合成画面，确认后继续；不使用可能先于触屏命令完成的引擎内截图。工具检查全图、战场和触屏按钮区域是否全黑，拒绝仅凭更新、绘制计数认定画面正常；目录枚举固定一行一个文件。报告完成后继续观察退出回调两秒，避免立即停止应用掩盖 JNI 崩溃。`--profile`、`--render-probe` 和全部 `--probe-*` 只用于定位，汇总工具拒绝将这些对照计入矩阵。

实际截图发现了旧 Mac 验收也遗漏的共用渲染问题：GFX / Metal 用近端矩形模拟颜色清屏时会写入深度 0，离屏组恢复的默认深度状态又遮住后续二维绘制。补丁在清屏的实际执行点保存、关闭并恢复深度 / 模板状态；每次 BeginScene 从二维状态开始，三维调用继续显式启用原作深度。背景批次的深度切换也与绘制一同排队，GFX 模板开关改为独立的 STENCIL_TEST。触屏控件在最终屏幕层关闭深度，不继承原作三维状态。

长批次曾因诊断队列保留已结束执行体而被安卓低内存回收。练习在写入标量报告后释放已完成的队列项；战记身份集合改用弱键，有效对象仍由引擎对象表强引用并检查清场。在原有4GB模拟器上重跑完整批次，系统杀进程仍按失败处理。

竖屏下，TH12/16 的完整 640×480 原作界面按同一比例适配屏宽，保留原作 HUD；PC-98 沿用像素上传的 640×400 显示比例。场地与触摸映射使用相同缩放，不再让通用竖屏布局覆盖这些原生画面的视口。该调整只涉及显示和输入映射。

`verification-six-android-portrait.json` 记录六作各以原作默认自机和项目灵梦完成的 12 项竖屏单关回归；每张均为 Android 系统截图并核对触屏按钮。该报告不等于竖屏全部条目或正常帧率性能验收。截图确认文件通过同目录临时文件加原子替换提交，避免 GL 线程读到写入中的 JSON。

PC-98 连续顺序复用同一 MAIN，截图按本章经过的时间等待，并避开加载和淡入；累计执行体时钟不能作为新章画面已就绪的依据。原作换关黑场不计为战斗截图。

`verification-six-renderer-regression.json` 记录同一正式补丁在 Mac Metal 下对 TH11 92001、TH12 104000 的超时、击破共四流程及实际战场截图哈希；本轮没有将旧 Mac 全量计数当作修复后重新全量通过的证据。

原作六作的移动入口通过 `native_touch.lua` 接收拖动目标。速度在原作积分、限位、碰撞及子机更新前进入：现代作品保留 1/128 固定点和原时间倍率，PC-98 保留整数像素 / 1/16 像素及原 VF 周期。无触点时继续原方向键路径；死亡和对话锁仍由原作控制器处理。独立前置运行屏蔽触控，避免准备条目时消耗玩家输入。`android_native.py --probe-touch --realtime --steps 1` 使用实际 ADB 右拖、左拖并记录原作内部位置，汇总拒绝把此类输入专项当作完整矩阵。

`verification-six-android-touch.json` 是六作原作默认自机横屏、竖屏共 12 项实际拖动的记录，包含触点目标和原作内部坐标。开启截图时先确认首张战斗截图，再发送手势；手势期间的样本单独归档，避免长关结束时滚动历史已经丢弃早期输入。宿主工具必须正常退出；异常堆栈中的成功文案不能作为通过依据。

触控绑定使用共享调用入口及弱引用。逐关创建、捕获原作世界的闭包会成为 LuaJIT 热编译调用守卫的常量，完整 GC 也无法释放对应世界；TH16 原作批次曾在第 69 个流程后因此被低内存终止。`check_native_touch_gc.lua` 对照复现旧结构持有 48 个世界，验证修复后有触点、无触点两组均释放全部旧世界和自机；不通过清空 JIT 缓存或提高模拟器内存规避。记录见 `verification-native-touch-gc.json`，新 APK 已在同一台 4GB 模拟器上完成 TH16 原作整批 156 个流程。

封魔录魔理沙的魔法球在有限轮随机攻击后自行销毁，任意种子不能保证经过所有函数表条目。该阶段的独立练习和战记单战从已核对的种子 12345 自然执行原 MAIN，到达所选攻击后交还输入；连续顺序不使用该入口种子。不改写攻击编号、球 HP 或随机数游标。`check_th02_practice.lua --marisa <机体号>` 检查三种原作机体的该阶段入口和自然退出。

退出时 Lua 对象的释放可能晚于 Director。ProgramState 现在保留注册时的事件分发器和监听器，在析构时向同一个分发器注销后释放，避免晚到的 Lua 回收访问已清理的 Director。实际批次结束后仍继续观察退出日志。

PC-98 实时声音另覆盖调度中断：旧实现在进程恢复后把积压区间逐块送入八槽设备队列，约三秒的中断可触发 `PC98 PCM device stalled`。恢复时仍完整推进全部 PMD 纳秒区间并统计全部 PCM，仅将最新区间送到实时设备，原有设备积压检查保留；返回前台时重置宿主时钟。空闲缓冲数量也与音频工作线程共用同一把锁，避免并发读取可变栈。专项使用实际 SIGSTOP / SIGCONT，比较 PMD 样本推进量与设备提交量；该暂停操作只针对隔离模拟器内的诊断进程。

`verification-six-android-audio-recovery.json` 保存 TH02 同条件失败与恢复的证据。三作原生 PCM 的完整合成样本、实时提交计数及独立 CPU 逐字节重放另见 `verification-pc98-native-audio.json` 和 `verification-pc98-audio-replay.json`，不作为实体 PC-98 录音一致的证明。

天空璋的颜色及矩阵复制改用固定字段，保留相同三维位置、RGBA 和 16 项矩阵，避免变长返回切断 LuaJIT 调用方轨迹并产生大量临时表。二维 576 组原 EXE 顶点对照、三维 768 组及 D3DX 矩阵 384 组已通过；原有数值容差不变。
