# 东方真珠岛 1.12

项目编号 TH52，关卡编号 50。真珠岛和魔宝城共用 [ph3 open 的脚本虚拟机](https://github.com/james7132/Danmakufu-ph3/tree/5c92f28e17b6ef3721a3ac4caa9de3af3164b51e) 和项目的 `native/bsm` 运行层。上游许可在 `native/bsm/ph3/LICENSE`。Windows 的 Sub 直接链接 C 接口，macOS 和 Android 通过 libbossrush_ssg 调用。

## 本地安装

原包的《真珠島readme.txt》限制素材再分发。Git 不包含真珠岛脚本、素材和生成的运行包。每台打包机先在项目根目录用 Python 3 运行一次导入工具，参数指向解压后的原包。示例使用 macOS 下载目录。

```sh
python3 -B tools/hsob-tests/import_game.py "$HOME/Downloads/th_hsob_112"
```

工具识别包含 `dnh/script/th_hsob/Main.dnh` 和 `launcher.ini` 的 1.12 目录，也接受其父目录或 dnh 目录。它读取原版脚本和四个素材归档，保留原来的音乐循环点，转换打包器不接受的浮点 WAV，不读写原版的存档和录像。生成的 `Resources/HSOB/` 仅供本机使用。原包可以在导入后移走。

- Windows 在项目目录用重编的 Sub 启动。构建入口见 `windows/build_source_mesh.py`。
- macOS 和 Android 需要重新打包。已做过完整构建的工作区可用下面的命令。Android 的诊断入口只在加上 `--include-diagnostics` 后启用。
- 不导入时，真珠岛不会出现在三种模式的菜单中。导入后若要从客户端移除，将本机 `Resources/HSOB/` 移出项目并重新打包。请勿发布含原版素材的客户端。

```sh
python3 -B macos/build.py --update-assets
python3 -B android/build.py --update-assets --compress-audio --compact-music --optimize-fonts --include-diagnostics
```

## 游戏入口

- 练习里选择「真珠岛原作」。整面练习与顺序使用同一关卡脚本。单项练习按难度共 340 项，其中符卡 178 项、非符 106 项、道中 56 段。道中以中 Boss 和关底调用点为界。五面有两次中 Boss，Extra 使用原有的六个 ChapterIndex 入口。
- 顺序沿用项目调试模式开关，提供 Easy、Normal、Hard、Lunatic、Extra、Extra Easy。正篇每条路线六面，两条 Extra 各一面。单卡按原作 SpellData 中的练习版本注册，顺序由原作的 plural 脚本判定最终符卡的出现条件。正篇在六面战斗后结束。
- 战记在作品筛选中选择「真珠岛」，可使用 Lunatic 和 Extra，共 101 项候选。难度、道中、卡种和耐久等筛选会进一步缩小范围。战记使用项目自机。
- 练习和顺序可选项目自机，或先选灵梦、魔理沙、咲夜、辉夜，再选装备。正篇共有 36 种原作组合。Extra 可选黑、白或虹。虹色从七色中选两种，共 21 种配对，原作按色号排序。特殊键切换，低速加特殊键反向切换。其他装备的特殊键交给原作处理。

## 实现边界

`import_game.py` 处理 CP932、ph3 归档、弹图、练习表和道中截取。`native/bsm/hsob.inc` 补充原脚本需要的绑定。原作使用全屏坐标，默认游戏区左上角为 (32, 16)。移动边界同时作用于原作自机和项目自机。菜单、存档、结算和项目机体伤害由宿主处理。原作使用轻量背景分支，Direct3D 9 的三维背景、着色器合成和文字排印没有逐项复刻。对话自动推进，原版启动器、标题、结局和鉴赏功能不在接入范围内。

## 验收范围

| 环境 | 已验证内容 |
| --- | --- |
| 独立 ph3 运行层 | 340 项不射击与 340 项低速射击。Lunatic 六面、Extra、Extra Easy 按原脚本连续推进。 |
| macOS 无头游戏 | 340 个练习入口、四档正篇、两档 Extra、战记首轮 38 战。另测项目灵梦、虹色非默认配对，以及未安装真珠岛时魔宝城的练习回归。 |
| Windows x64 | Wine 中运行 LuaJIT 验证程序。道中、符卡、非符与正篇六面、Extra。 |
| Android ARM64 | 独立无窗口模拟器。原作灵梦和项目灵梦练习、Normal 正篇六面和战记首轮 38 战。最终 APK 另测虹色咲夜（蓝、黄）与项目灵梦的 Extra 道中、符卡、非符。 |

一次并发复测有一个进程在 Metal 着色器缓存初始化时超时，尚未进入游戏。验收工具已错开同批进程的启动时间，受影响的 55 项单独复测全部通过。表中各平台记录按实际验证的模式合并。Windows 七面和 Android 正篇、战记记录来自开发过程中的构建。调整图集和自机处理后，Windows 又验证了第一面和三个单项。

## 复测

从仓库根目录执行。输出使用临时目录，macOS 测试程序复制应用并使用独立的用户目录。Android 只对专用模拟器执行，使用验证存档。无头验收中开启无敌并按指定步数抽帧渲染，按脚本时限或实际击破退场。自机测试另行关闭无敌验证受击。

```sh
T=$(mktemp -d)
luajit tools/hsob-tests/menu.lua
c++ -std=c++17 -O2 -Inative/bsm tools/bsm-tests/probe.cpp native/bsm/*.cpp native/bsm/ph3/*.cpp -o "$T/probe"
c++ -std=c++17 -O2 -Inative/bsm tools/hsob-tests/player.cpp native/bsm/*.cpp native/bsm/ph3/*.cpp -o "$T/player"
"$T/player"
python3 -B tools/hsob-tests/matrix.py "$T/probe" --keys 0 > "$T/idle.log"
python3 -B tools/hsob-tests/matrix.py "$T/probe" --keys 48 > "$T/fire.log"
python3 -B tools/hsob-tests/matrix.py "$T/probe" --keys 48 --sequence > "$T/chapters.log"
python3 -B tools/bsm-tests/headless.py --hsob --out "$T/practice"
python3 -B tools/bsm-tests/headless.py --hsob --out "$T/sequence" --mode sequence --rank lunatic --machine reimu_0
python3 -B tools/bsm-tests/headless.py --hsob --out "$T/extra" --mode sequence --rank extra --machine sakuya_7
python3 -B tools/bsm-tests/headless.py --hsob --out "$T/war" --mode war
python3 -B tools/bsm-tests/check_windows.py --hsob --luajit-src "$LUAJIT_WIN_SRC" --out "$T/win" --chapters
python3 -B tools/bsm-tests/android.py --hsob --serial "$SERIAL" --install "$APK" --out "$T/and-practice.json"
python3 -B tools/bsm-tests/android.py --hsob --serial "$SERIAL" --mode sequence --out "$T/and-sequence.json"
python3 -B tools/bsm-tests/android.py --hsob --serial "$SERIAL" --mode war --out "$T/and-war.json"
python3 -B tools/bsm-tests/android.py --hsob --serial "$SERIAL" --cases 520279 520285 520302 \
  --machines original:sakuya_7_2_5 project:reimu_player --out "$T/and-extra.json"
python3 -B tools/bsm-tests/report.py --hsob --practice "$T/practice" --firing "$T/fire.log" \
  --sequence "$T/sequence/sequence-0/bossrush/User/bsm-sequence.json" "$T/extra/sequence-0/bossrush/User/bsm-sequence.json" \
  --war "$T/war/war-0/bossrush/User/official-six-war.json" --win "$T"/win/win-stage*.log \
  --android "$T/and-practice.json" --android-extra "$T/and-extra.json" --android-sequence "$T/and-sequence.json" --android-war "$T/and-war.json"
```

`LUAJIT_WIN_SRC` 指向含 lua51.dll 和头文件的 Windows x64 LuaJIT 源码目录。`SERIAL` 是专用模拟器序列号，`APK` 是本地诊断包。Windows 验证程序使用项目的 LuaJIT FFI 声明和原生库，检查脚本、发弹、目标、绘制指令、移动回调和释放，不覆盖 Windows Sub 窗口和图形驱动。完整逐项数据见 [validation.csv](validation.csv)，各平台汇总见 [validation.json](validation.json)。
