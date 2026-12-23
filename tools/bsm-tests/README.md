# 东方魔宝城 1.00

项目内编号为 TH51，关卡编号为 49。原版脚本来自用户提供的 th_bsm 1.00，入口为 script/th_bsm。引擎基线见 [ph3 open 固定提交](https://github.com/james7132/Danmakufu-ph3/tree/5c92f28e17b6ef3721a3ac4caa9de3af3164b51e)。原包的执行程序和 open 版均属 .1 pre6a 系列，构建时间和二进制不同。

## 移植范围

- native/bsm/ph3 保留上游 GcLib/gstd/Script.cpp 和 Script.hpp 的语法分析、字节码、变量、数组、微线程、事件及调度，移除了 Windows 头文件和系统编码依赖。上游许可见同目录 LICENSE。
- native/bsm/script.cpp 负责归档读入、相对路径、去重包含以及文件行号映射。绑定表取自 ph3 open 的 ScriptClient、DxScript、ScriptManager 与 TouhouDanmakufu/Common 的各脚本类。api.cpp、world.cpp 和 bridge.cpp 将这款游戏使用的接口接到项目。运动、弹图、延迟、碰撞和场景计时参考 StgCommon、StgShot、StgEnemy、StgIntersection 及 StgStageScript。
- Win64 将 C 接口直接链接到 Sub，LuaJIT 通过 ffi.C 查找导出。macOS 和安卓与秋霜玉共用 libbossrush_ssg，分别导出 BRBSM 和 BRSSG 符号。修改原生代码后须重建相应平台的客户端。
- 练习的 313 个难度入口由 157 个符卡、112 个非符和 44 个道中组成。前五面按中 Boss 调用点划分前后段，六面只有中 Boss 前的道中。二面中 Boss 非符执行三波后自行撤退。04a_SpellLW 由原作练习表单独开放。测试用的 _02b_Attack01、对话和演出没有注册为攻击。
- 顺序模式沿用项目的调试开关，支持 Easy、Normal、Hard、Lunatic 和六个原作机体，也可选择项目自机。逐面执行 Road、plural 和注册的子脚本，按原脚本选择机体分支及 Last Word。练习表中独立列出的攻击不会强行插入顺序关卡。1.00 未开放 Extra。
- 战记从 Lunatic 入口按项目规则选取，保留项目的 Last Word 过滤、词条以及项目自机。原作与项目自机间使用 384 × 448 坐标系和原生伤害率，项目伤害单位按 1 传入，未做六机体逐卡击破时间标定。

## 兼容范围

客户端采用魔宝城自带的 BackGroundLite 分支。原版 Direct3D 9 的 MQO 三维背景、HLSL 离屏合成与字体排印没有逐项还原。顺序模式自动推进对话，保留战斗前后的原脚本调度。资源池、菜单和练习结算使用本项目实现。当前只实现了魔宝城战斗所需的 ph3 接口子集，不能用该适配层直接运行任意其他 DNH 游戏。无头通过表示进场、有实际脚本发弹和渲染调用、到达结束条件并释放，不能据此推断所有画面、判定、道具、音效混合、计分与原 Windows 程序逐帧一致。

## 重现导出

在仓库根目录运行。GAME 指向包含 script 目录的 th_bsm 1.00，PH3 指向上述固定提交的根目录。导出器按 CP932 读取文本，以 UTF-8 写入长度分帧的 script.bin，按 ArchiveFile 目录解压图像。只读取游戏素材目录，排除原有存档和 replay。导出结果可独立运行。

```sh
python3 -B tools/bsm-tests/export.py "$GAME" "$PH3/source"
clang++ -std=c++17 -O2 -Inative/bsm tools/bsm-tests/probe.cpp \
  native/bsm/api.cpp native/bsm/world.cpp native/bsm/script.cpp native/bsm/ph3/Script.cpp -o /tmp/bsm-probe
python3 -B tools/bsm-tests/catalog.py /tmp/bsm-probe
python3 -B tools/bsm-tests/matrix.py /tmp/bsm-probe
python3 -B tools/bsm-tests/matrix.py /tmp/bsm-probe --keys 48
```

目录导出时执行各个难度和机体组合的 plural 脚本，枚举包含可选 Last Word 的路线。战斗执行时由原作判定是否达成触发条件。原生探针在不射击和持续低速射击下分别运行到脚本出口，不改敌机血量。若更改 Mac 诊断脚本，请同步执行下列命令。

```sh
python3 -B tools/official-six/export_android_diagnostics.py
python3 -B tools/official-six/export_android_diagnostics.py --check
```

## 客户端验收

macOS 使用应用克隆和隔离数据目录，每个入口经过真实选卡、战斗和返回菜单。测试开启自机保护以完整观察攻击，跳过部分显示帧，逻辑按原作 60 Hz 推进。练习按入口分批分配六个机体，每个入口运行一次。

```sh
python3 -B macos/build.py --update-assets
python3 -B tools/bsm-tests/headless.py
python3 -B tools/bsm-tests/headless.py --mode sequence --machine reimu_a --rank lunatic --steps 128
python3 -B tools/bsm-tests/headless.py --mode sequence --machine project:reimu_player --rank normal --steps 128
python3 -B tools/bsm-tests/headless.py --mode war --steps 96
```

安卓使用带诊断脚本的 APK 和专用模拟器，测试文件位于独立验证目录。ADB 需要位于 PATH 中或通过 --adb 指定。战记模式可通过 --mode war 单独检查。

```sh
python3 -B android/build.py --compress-audio --compact-music --optimize-fonts --include-diagnostics
python3 -B tools/bsm-tests/android.py --serial "$SERIAL" --install "$APK" --out /tmp/bsm-android.json
python3 -B tools/bsm-tests/android.py --serial "$SERIAL" --mode sequence --out /tmp/bsm-sequence.json
```

Windows 独立验证要求 LuaJIT 头文件与 Windows x64 lua51.dll。下列检查覆盖 Windows 可执行文件的符号导出、LuaJIT 数据布局、回调及脚本推进。完整 Sub 的图形、声音和菜单仍须在 Windows 上验证。

```sh
python3 -B tools/bsm-tests/check_windows.py --luajit-src "$LUAJIT_WIN_SRC" --out /tmp/bsm-win64 --chapters
```

## 随提交保存的验收记录

[validation.csv](validation.csv) 的每一行对应一个可选攻击入口。前半记录 macOS 客户端无头练习，后半记录带低速射击的独立核心运行。难度 0 到 3 依次表示 Easy 到 Lunatic。机体编号 0 到 5 依次表示灵梦 A/B、魔理沙 A/B、早苗 A/B。计时为 0 表示达到时限，负值表示脚本未启用倒计时。二面鳶子的非符以撤退结束。练习分别验证 79 个脚本入口在可用难度下的组合，每个入口不重复排列全部六种机体。

[validation.json](validation.json) 汇总顺序模式各面推进量、战记抽到的条目和各平台的验证范围。可用 report.py 从运行目录重建，--practice 接受多份 headless.py 输出目录，后续的单卡复测覆盖同一编号的旧记录。--sequence 和 --war 读取各自隔离目录下的 bsm-sequence.json 和 official-six-war.json。--firing 读取 matrix.py --keys 48 的标准输出，--win 接受按关卡保存的六份 check_core.lua 输出，安卓输入为 android.py 的 --out 文件。
