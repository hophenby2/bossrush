# 六作 Android 暂停记录

按用户“为节省性能暂停验收，先提交并推送状态和进度”的要求保存。分支为 `codex/theis-dreamer-native-sequence`，基于 `317fc808ba6c732df8b86dc599e5db2f8ce66de5`。本轮没有签发六作 Android 全量通过，也没有发布安装包。

## 当前结果

当前计数只来自同一最终诊断 APK，旧版本、定位运行和中断前缀没有混入完整通过数。

| 范围 | 暂停时进度 | 全量目标 |
| --- | --- | --- |
| 完整批次 | 12 批通过，6 批中断，31 批未开始 | 49 批 |
| 练习 | 尚无完整批次通过；六批合计观察到 464 个完成前缀 | 12 批、1856 流程 |
| 连续顺序 | TH12、TH16 各以原作默认自机、项目灵梦完成 Lunatic / Extra；8 路线、28 章节 | 24 路线、82 章节 |
| 战记 | TH12、TH16 的随机及 33 词条专项；4 路线、152 战 | 13 路线、494 战 |
| 输入、显示及声音专项 | 18 项通过；包括原作自机横竖屏实际拖动 12 项、原作/项目自机竖屏 12 项，其中 6 项重叠；TH02 调度中断恢复包含在内 | 独立专项，不替代全量 |

六个中断练习批次如下。数字只表示该批次内已写入原始报告的完成记录，**不作为完整批次通过，也不与后续结果拼接签发通过**。

| 批次 | 完成前缀 / 计划 |
| --- | ---: |
| TH16 原作默认自机 | 64 / 156 |
| TH16 项目灵梦 | 60 / 156 |
| TH12 原作默认自机 | 122 / 156 |
| TH12 项目灵梦 | 118 / 156 |
| TH11 原作默认自机 | 58 / 188 |
| TH11 项目灵梦 | 42 / 188 |

TH11 的完整顺序及战记、TH02/04/05 的全量各模式、六作混合战记均仍待完成。本轮范围是 ARM64 安卓模拟器、原作默认自机及项目灵梦、Lunatic / Extra 目录，不外推全部难度、全部机体或 Windows。

## 已保存的修复和证据

- 六作原作自机接入实际拖动，在原作积分、限位和碰撞前提供输入，保留各作坐标单位；无触点时沿原方向键路径。最终 APK 的横竖屏实际拖动已通过。
- ProgramState 保留注册时的事件分发器和监听器，避免 Director 清理后 Lua 回收触发退出崩溃；声音空闲缓冲读取与工作线程使用同一把锁。
- TH02 魔理沙有限轮随机攻击的独立入口使用已核对种子，自然执行原 MAIN 到达所选攻击；连续顺序不套用该入口种子。三机体共 30 个自然入口及退出检查通过。
- PC-98 调度中断后完整推进 PMD，只将最新区间送入实时设备。最终 APK 实际暂停约 3.249 秒后推进 170355 个样本，其中 16755 个提交设备，153600 个历史样本不突发入队；原有设备积压检查保留。三作 PCM 及独立 CPU 重放证据另存。
- 逐关独立触控闭包会被 LuaJIT 调用守卫持有，连带保留旧世界；旧 APK 的 TH16 原作批次在完成 69 个流程后被低内存终止。修复采用共享调用入口和弱引用。热编译对照复现旧结构持有 48 个世界，修复后有触点、无触点各 48 个世界及自机均释放。新版 TH16 原作批次在 34、60 个流程附近采样均约 2.4GB；暂停于 64/156，**尚未原生重跑越过旧版 69 的终止位置或完成整批**。

主要凭据：

- [当前进度及 12 个完整批次原始结果](verification-six-android-progress.json)
- [实际拖动](verification-six-android-touch.json)、[竖屏单关](verification-six-android-portrait.json)、[声音中断恢复](verification-six-android-audio-recovery.json)
- [触控绑定的 JIT 回收](verification-native-touch-gc.json)、[TH02 魔理沙入口](verification-th02-marisa-entries.json)
- [原生 PCM](verification-pc98-native-audio.json)、[独立 PCM 重放](verification-pc98-audio-replay.json)

其余数值对照、Mac 渲染定向回归及历史结果仍各自保留原报告范围；不是本次 Android 全量通过凭据。

## 本机保留内容与恢复

最终 APK SHA-256：`b295a117cb666aeb706089f6880f6f03e5c4d49c34626e75198ecc00a0113ac6`。正式包内容指纹和源码指纹见进度 JSON。六台 AVD 使用 4096MB 内存和 `-no-window`；本次已停止调度、游戏进程并关闭这六台临时 AVD，未关闭用户其他设备或 ADB 服务。

- 冻结 APK、12 个完整批次及原始截图/日志：`/tmp/six-android-matrix-20261214-gc-fixed/`。
- 六批中断数据及各自的 `paused-partial-report.json`：该目录的 `interrupted-20261214-user-pause/`。这些输出已移出正式批次位置，后续工具会从批次头重跑，不误认作成功结果。
- 正式源码 4123 文件哈希：`/tmp/six-dec14-production-source-hashes.json`。
- 临时 AVD：`/tmp/bossrush-six-avd`；名称和启动参数：`/tmp/six-android-dec14-emulators.json`。其中 PID 是本次已关闭进程的历史记录，**不能直接用于后续发送信号**。
- 暂停详情：`/tmp/six-dec14-user-pause.json`。源码仓库不包含 APK、原始日志、截图、AVD 或密钥。

恢复时先确认冻结 APK、正式源码及完整批次证据仍匹配；设置 `ANDROID_AVD_HOME=/tmp/bossrush-six-avd`，按登记名称/端口重启六个隔离 AVD，保留无头和 4GB 配置。等待启动完成后记录新的 PID，并更新矩阵的 `emulators.json`，再执行：

```sh
PYTHONDONTWRITEBYTECODE=1 macos/.cache/assets-venv/bin/python tools/official-six/android_matrix.py \
  --apk /tmp/six-android-matrix-20261214-gc-fixed/application.apk \
  --out /tmp/six-android-matrix-20261214-gc-fixed \
  --timeout 43200 \
  --serials emulator-5554 emulator-5556 emulator-5558 emulator-5560 emulator-5562 emulator-5564
```

工具重新核对 12 个完整批次，其余 37 批重新领取，其中六个中断批次从头运行。只有 49 批全部完成并通过严格汇总，才能生成完整 `verification-six-android.json`。如 `/tmp` 证据被清理或正式内容改变，应使用新矩阵，不沿用本进度宣布新版本全量通过。

原先按用户优先级暂停的另一组 12 路 macOS 验收，已由另一会话自行从检查点接续并完成 1956 局；当前没有该组进程或待恢复批次，详见本机 `/tmp/six-dec14-paused-other-macos.json`。这组结果不计入六作 Android 进度。
