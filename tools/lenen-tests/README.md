# 连缘 1.20a 与 1.21a

Le01《连缘无现里》、Le02《连缘蛇丛剑》和 Le03《连缘灵烈传》按作品单独安装。入口包括符卡练习、章节练习、顺序模式及战记卡池。顺序模式仍使用项目原有的调试开关。未安装相应目录及配套运行库时不注册该作。

| 作品 | 项目脚本 / level | 原版符卡名文件 | 首领阶段 | 道中阶段 | 练习总数 | 章节选项 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Le01 | TH54 / 52 | 185 | 825 | 150 | 975 | 81 |
| Le02 | TH55 / 53 | 141 | 1,132 | 216 | 1,348 | 108 |
| Le03 | TH56 / 54 | 195 | 1,128 | 184 | 1,312 | 120 |

目录按原作机体路线、难度、面和时段区分，包含非符、符卡、耐久和道中。每作覆盖一至六面和 Extra。Le01 有 3 个机体，Le02 有 4 个，每个机体按 4 档通常难度和 3 档 Extra 参数登记。原版未解锁的参数也可用于练习。首领卡先注册，保留此前的练习索引。道中卡占每面预留的 28 和 29 号槽。顺序模式按时间轴重新排序。Le01 第六面中首领之后原作没有第二波敌人，保留 900 帧间隔。Le02 第六面附加耐久可在顺序模式满足云花条件后触发，也可独立练习。战记沿用原卡池规则，使用通常第 4 档和 Extra 第 1 档。选择可配置的单人卡池可以单独打开道中。

### Le03 1.21a

导入器核对 1.21a 的程序摘要，调用本作的关卡表初始化入口 `427b70` 和攻击分配入口 `42f210`。时钟表从 `0x124` 起，结束位置从 `0x145c` 起。通过 `49b180`、`49bce0` 在 26 个场景观察到 3,726 架敌机。第四、六、八面只有一个首领战区段。第八面没有道中敌机，保留开场等待。第六面第 7 号槽的五个符名共用同一场战斗，随原作状态换名。

四组机体各有四条通常路线和三条 Extra 路线。顺序模式采用这版原作的画框、难度牌和符卡栏，原作机体还显示魂数和后卫火力。普通 Bomb、Flash 和失误会切换前后卫。按 `4f57f9` 在 Extra 结束时检查是否收集至少 1,000 个魂，达到时继续 EX+α。项目机体没有原作的魂计数。所有机体都可以直接练习 EX+α。章节练习和战记沿用项目界面。

媒体清单包含 122 张战斗贴图、19 张界面贴图和 58 个短音效槽。剧情从本机 ZIP 导入 80 份脚本，共 1,727 页。首组机体满火力持续低速射击 600 帧时共发射 3,400 发，每发计一次命中合计 100,200 伤害。血量换算使用这次测量值。角色移动、碰撞和消弹仍由宿主配合执行，背景动画、特效、字体、魂瓶表现、剧情结局条件和计分细节尚未逐帧对照。没有导入配乐。

本机 macOS 无头客户端分别使用原作四组自机和项目自机，各完成 28 条顺序路线与 12 次 EX+α 独立章节练习。两轮各覆盖 680 张符卡（含 12 张耐久）、448 段非符、184 段道中，按目录去重合计 1,312 项。12 条原作 Extra 路线均满足进入 EX+α 的条件，隐藏章节的单独练习另行验收。顺序路线都检查了对应机体、难度和原作 HUD，练习及战记检查不显示该 HUD。

项目自机无非耐久打满时限。原作自机有 5 项打满时限。单独练习时，八尾吕智与宿祢的 `562222`、`562822`、`563122` 和雀巳的 `567087` 以正常库存每 600 帧按一次低速 Bomb，分别在 610、892、1,120 和 6,764 帧击破。雀巳的 `567387` 另在临时诊断客户端通过方向键移动到纵坐标 0，在 5,744 帧击破。所有测试使用无敌和自动操作，不代表无伤通关。

本机用 macOS 和 Wine 下的 Windows x64 DLL 分别跑完 1,128 项首领首帧结算，用原作自机测试换人、失误、普通 Bomb 与 Flash。macOS 另用满血目标和移动输入，把 93 个不同的首领行为和 12 段代表性道中跑到原定时限，共 398,400 帧。Windows 未在图形客户端验收。

Android ARM64 用独立模拟器和诊断目录测试。以八尾吕智与宿祢组跑 Extra，正常路线在 1,419 魂进入 EX+α。加入一次失误的测试在 1,417 魂进入，失误前前卫火力 11、后卫火力 2，复活时切换到后卫并保留火力 2。另测符卡练习、普通 Bomb、Flash 和两种战记入口。模拟器没有遍历三作的全部路线。

下节至“血量单位”主要记录 Le01、Le02 的实测数据和共用流程。

### 关卡数据

在测试存档中用原程序加载每个场景，在第一帧记录已经创建的敌机的数值属性。Le01 的关卡初始化和更新入口分别为 `492450`、`492e60`，Le02 为 `486150`、`486b50`。观测脚本只接受校验通过的本地 1.20a。原程序正常读取游戏资料，脚本不解析归档。仅在本地保留结构化敌机数据，不保存进程地址。Le01 的 26 个场景共有 11,088 架敌机，Le02 的 25 个场景共有 4,326 架。多个机体共用原作的同一关卡数据，Extra 按原版选择共用或分支场景。实际发弹仍依赖运行中的难度和玩家位置。

中首领和关底时刻从原版管理器偏移 `0xfc + 12 × 关卡号` 读取。开场和中首领后半分别以原作关卡时钟为起点。运行库按原作顺序先更新移动、发弹、自定义子弹运动与激光，再激活到时的敌人。玩家击破敌人会停止它之后的发弹。切段时回收这一段的敌机、敌弹和光束，不跨中首领保留残弹。导入器另从用户 ZIP 的 `text_img` 目录装入原版标题、关卡说明、首领名牌、Bomb 和 Flash 名牌。按原包 `talk_6_*_1`、`talk_7_*_1` 和名牌图核对，Le01 第六面关底为 Clause，Extra 关底为 Senri Tsurubami。两作的雀巳都没有独立提供的 Bomb 和 Flash 名牌，沿用数值显示。标题在第一架敌机出场时收起，名牌在首波子弹出现时收起。

### 机体和范围

可选择项目机体，或选择各作的原作射击。自机弹、子机及光束逻辑使用对应版本的数值函数。普通 Bomb 采用原版触发和逐帧更新，擦弹为 Flash 充能。移动和命中对接项目控制器。

### 原版图像和音效

`media.py` 使用两份指定版本的原程序、Wine、apitrace 15.0.1 win32 和 ImageMagick 7。所有步骤都在新建的临时目录中执行。原程序自己打开游戏数据，导入器不读取归档内部结构。它从 Direct3D 9 跟踪里选择完整的第零级纹理上传，核对宽高、行跨度和像素摘要，去除行末填充并写为 RGBA PNG。首次菜单加载时把 DxLib 自带的异步加载开关设为关闭，固定弹图和音效的登记顺序。切关卡前结束这次菜单观察，实际场景另用默认加载方式运行。测试进程退出时跟踪尾部可能不完整，导入只接受清单匹配的已完成上传，缺一项就拒绝安装。

临时前缀使用项目的离线 DirectSound 设备。Le01 的 `40e210` 和 Le02 的 `40e330` 两个初始化函数各发出 53 次音效请求，其中 `e_shot_00.wav` 出现两次。每次有三份用于重叠播放的缓冲，三份 PCM 及格式都必须与登记值一致。原始 24 位音效去除低八位，其余保持 16 位。没有录制系统声音，不导出配乐。两作分别使用 87、89 张贴图及各 53 个音效槽，包括全部 44 种弹图、十种杂兵、八种道具、机体、关底和分身以及各面背景图。角色图、音频、渲染跟踪和原程序不纳入源码。

子弹图像索引来自弹体的种类和颜色。旋转取外层弹位的附加角，并按原绘制标志叠加运动角和直角。弹体 `+0x10` 表示混合设置，`+0x14` 是透明度，`+0x30` 才是双精度缩放值。按旧字段判断隐藏会错误隐藏可见弹。数值库接口版本为 8，更新时需要重新构建各端运行库。音效标记来自数值库实际写入的 16 字节记录，每个逻辑帧读取并清除请求位。

### 顺序模式的原作界面

完整路线使用各自版本的 640×480 画框，战斗区左上角在 (32,16)，宽 384、高 448。横竖屏都等比缩放，保留计分栏、难度牌、左侧量表和下方的敌人位置标记。原作与项目机体都使用这套界面。符卡练习、章节练习和战记仍用项目界面。

Le01 额外导入 19 张 HUD 贴图，按角色选择三套画框。Le02 导入 24 张，云花按 0 至 5000 依次填充五瓣。每作包含七个难度牌。星形来自游戏实际绘制的字形遮罩，素材清单只记录摘要。符卡名、序号和机体名由项目字体排印，序号按当面符卡目录计算。道中开场的原作文字图显示在右栏。项目机体没有原作的两种点数，计数位置用横线，左侧显示项目 Bomb 恢复进度。

已有完整的媒体目录时，可以单独补齐 HUD。将下方导入命令中的 `media.py` 改为 `media.py --hud-only`，然后重新构建运行库并打包。完整导入默认包括 HUD。每作在所有贴图核验通过后才会写入 `hud/ready.lua`。缺少标记时沿用项目界面。接口 8 保留总点和得点，增加前后卫、魂、Flash 和多段符名状态。三个平台需要一起重建运行库。

### 道具、火力与剧情

选择原作机体时，通常路线和 Extra 都以火力 0 开局。符卡和选章练习按项目惯例从 500 开始。原程序用状态字节 `+0x14` 区分 Extra，开局火力 250、残机 9 的开关位于 `+0x19`，两者相互独立。Le01 的 `42b13c`、`48ea0c`、`48eaa4` 和 Le02 的 `423f3c`、`423f58` 可核对初始化。标准开局按难度索引 0、1、4 给 3 残机，其他难度给 2 残机。

被击后扣 100 火力，最低为 0，Bomb 库存恢复至该机体的初始值。原作 `4c5812..4c58c3` 和 `4b98b3..4b9964` 在机体上方 20 像素处分发十个 0 号道具，交给与杂兵掉落相同的原作函数。复活时序、练习失败与重试仍由项目管理。

击破道中敌人后按该敌机 `+0x80` 起的六个掉落编号出物。自机运行库执行原作生成、移动、回收与拾取函数。自动回收线为原作纵坐标 100，近身吸取半径由机体决定。原作机体的分数由自机运行库统一记账。玩家选用项目机体或进入战记时，沿用项目对应模式的成长规则。

顺序模式加载原 ZIP 中的 51 和 72 份 `talk_dat` 文件。根据所选角色、关卡和战斗进度显示原文。按射击翻页，按住低速和射击跳过本段。原作机体完成第六面时自动选择结局，项目机体仍可用左右键切换结局文本。练习和战记不插入对话。

### 阶段奖励、消弹和云花

导入时从两作的 `+0xad4` 表读取各阶段的原始奖励值，按练习 ID 写入 `rewards.lua`。数值精度保持原样。更新旧目录时需要重新执行 `import_game.py` 并重建运行库。已有同版场景记录和图像音效时不需要重新采集。

* 符卡结束时用 `4318f0` 和 `42a940` 按实际剩余时间、耐久标记和收取状态计算。未收取时按原函数给出基础值的十分之一。积分已在原作运行库记入，宿主的符卡奖励显示该值，不重复加分。
* 击中、击破、道具拾取及符卡得分共用自机积分。Le01 使用 `4c4b80` 检查加残机阈值，Le02 使用 `4b89c0` 处理云花倍率和阈值。依次为一千万、两千万、三千万、五千万、一亿。道具直接增加的残机另计。
* 运行 `430090` 和 `429050` 取得原作每个阶段分发的道具列表。通常为 15 件，特殊阶段为单件。切换时仅对仍存活的子弹产生 6 号消弹道具，光束不出物。普通 Bomb 和 Flash 的消弹也区分免疫弹和转向弹。原版飘分文字由宿主计分界面替代，保留拾取连锁及 50 帧空档复位。
* Le02 在 `4c306b` 先结算杂兵分再增加 10 云花，收取符卡时从 `42aa20` 读取 343 的增量。量表上限为 5,000。当前原作机体顺序模式在用尽残机时结束，不提供续关。按 `4c6957` 在第六面结算时检查云花至少 3,000、未续关且未执行过追加战。满足时接入当前机体、难度的第 12 号槽。按 `4c58f1..4c5a41` 在第 100 帧起每隔 60 帧扣 1,000 云花，从第 200 帧起逐个增加相应残机。完成追加战使用第 2 号结局，普通通关使用第 0 号结局，参见 `4cb4a7` 和 `4765a7`。

### 已知差异

当前只实现静态组合背景，未复现原作的滚动、视差、全部混合和特效。角色动作与对话使用项目的显示框架和原作战斗图，未复现全部立绘表情和分支解锁条件。没有使用原版配乐。音量、混响、连发抑制和部分宿主动作音效仍与原版有差别。原作自机的击中和拾取仍由宿主碰撞时序驱动，原版飘分、部分演出、关底结算奖励、剩余残机折分、续关及跨局解锁未完全接入，最终分数尚未与原版逐帧对齐。保护自机的自动验收只能证明相关流程和数值有运行。

### 双目标受击

原程序分别在 Le01 的 `4cfc54` 和 Le02 的 `4c4de1` 检查第二目标是否处于出场状态。Le02 的 `42c108` 从第二目标读取位置和判定半径，`4c4fc0` 和 `4c5177` 把普通弹和光束收到的伤害扣在第一目标的生命值上。Le01 对应扣血入口为 `4cff8c` 和 `4d0145`。项目中使用独立判定体把命中转交给同一首领，避免全屏 Bomb 重复扣血，退场和切段都回收判定体。碰撞仍由项目引擎判定，两侧判定重合时的命中顺序没有逐帧核对。

### 血量单位

两作的首个原版机体在低速、火力 500、连续射击 600 帧时，各发射 3,400 发自机弹。按每发都命中一次、只累计弹体伤害计算，共 93,000 点，即每秒 9,300 点。测量入口是 Le01 的 `0x48a510` 和 Le02 的 `0x47baf0`。项目基准使用 `tools/official-six/calibrate_th02_project_hp.py` 的 115.5 点每秒。首领在项目中的生命值按 `原 HP × 115.5 / 9300` 换算，传回原作攻击逻辑时按剩余比例恢复到原单位。这个基准不包含移动造成的命中损失、炸弹伤害和各机体的火力差异。耐久段按原倒计时运行。

## 本地导入和构建

原程序只在本地导入。导入器核验各作相应版本的程序摘要，提取 Boss 参数和名称。构建时把指定版本的 PE 代码、常量和数据段嵌入本机运行库。导出的游戏运行时无需再启动原程序。只在 Unicorn 的隔离内存中调用数值函数，保留游戏自己的发弹、移动、随机数和空弹位分配。运行时无需 Wine、Python 或下载目录。

本机生成的 `Resources/LenEn` 和 `.cache/lenen` 已排除在 Git 之外。运行库含原版程序段，含该运行库的安装包仅供本地验证。变更导入的作品或 `native/lenen/bridge.cpp` 后应重新编译各端运行库并重新打包。

从项目根目录使用 Python 3.10+。Mac 使用 Xcode 命令行工具和 LuaJIT。首次采集需要本机 Wine、WineDbg、sandbox-exec、MinGW-w64、ImageMagick 7 和 [apitrace 15.0.1 的 win32 发行版](https://github.com/apitrace/apitrace/releases/tag/15.0.1)。将解包后的工具目录传给下方的 `--apitrace`，脚本核对其中两个工具文件的 SHA-256。采集器只使用新建的临时 Wine 前缀及测试目录。重新导入相同版本时可以复用 .cache/lenen 中的观测结果。

```sh
python3 -m venv .cache/lenen/env
py=.cache/lenen/env/bin/python
"$py" -m pip install unicorn==2.1.4
"$py" -B tools/lenen-tests/observe.py "$HOME/Downloads/Le01_1_20a.zip" "$HOME/Downloads/Le02_1_20a.zip"
"$py" -B tools/lenen-tests/import_game.py "$HOME/Downloads/Le01_1_20a.zip" "$HOME/Downloads/Le02_1_20a.zip"
"$py" -B tools/lenen-tests/media.py --apitrace .cache/lenen/apitrace-15.0.1-win32 "$HOME/Downloads/Le01_1_20a.zip" "$HOME/Downloads/Le02_1_20a.zip"
"$py" -B tools/lenen-tests/check_balance.py "$HOME/Downloads/Le01_1_20a.zip" "$HOME/Downloads/Le02_1_20a.zip"
"$py" -B tools/lenen-tests/build_native.py
python3 -B macos/build.py --update-assets
```

安装 Le03 时，依次给上述 `observe.py`、`import_game.py`、`media.py` 和 `check_balance.py` 传入 `"$HOME/Downloads/Le03_1_21a.zip"`，媒体步骤保留 `--apitrace` 参数。然后重建运行库。三作共存时旧版 LuaSTG-x 的 4,096 个类槽会耗尽。首次升级需去掉 macOS 和 Android 构建命令的 `--update-assets`，使引擎应用 8,192 个槽的补丁。

Windows x64 和 Android ARM64 使用同一份 C++ 源码。在 macOS 上用 MinGW-w64 或 Android NDK 交叉编译。下面的命令使用 Unicorn 2.1.4 源码包，构建时只打开 x86 指令集，输出静态库。

```sh
sdk="$(mktemp -d /tmp/lenen-sdk.XXXXXXXX)"
mkdir -p "$sdk"
"$py" -m pip download --no-deps --no-binary=unicorn -d "$sdk" unicorn==2.1.4
tar xf "$sdk/unicorn-2.1.4.tar.gz" -C "$sdk"
build_lenen_sdk() {
    local dst="$1"
    shift
    cmake -S "$sdk/unicorn-2.1.4/src" -B "$sdk/$dst" -G Ninja \
      -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
      -DUNICORN_BUILD_TESTS=OFF -DUNICORN_ARCH=x86 -DBUILD_SHARED_LIBS=OFF \
      -DUNICORN_LEGACY_STATIC_ARCHIVE=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON "$@"
    cmake --build "$sdk/$dst" -j 3
}
build_lenen_sdk win -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
  -DCMAKE_C_COMPILER=x86_64-w64-mingw32-gcc -DCMAKE_CXX_COMPILER=x86_64-w64-mingw32-g++
"$py" -B tools/lenen-tests/build_native.py --target windows --sdk-build "$sdk/win"
ndk="$HOME/Library/Android/sdk/ndk/26.3.11579264"
build_lenen_sdk android -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-24 -DANDROID_STL=c++_static
"$py" -B tools/lenen-tests/build_native.py --target android --ndk "$ndk" --sdk-build "$sdk/android"
```

Windows 的 `tools/package_windows.py` 会把本地 DLL 放在引擎旁。Android 的 `android/build.py` 会按架构附带本地 SO，更新资源时校验运行库指纹。Android 诊断需要 `--include-diagnostics`。

## 验证

Le03 单独指定 `--game 3`。以下命令检查四组原作机体、所有首领的首帧结算、28 条路线和 12 次 EX+α 独立练习。去掉两条命令中的 `--route-pilots` 和审计命令中的 `--rewards` 可改测项目机体。无头测试使用无敌及自动操作，报告区分击破、耐久和非耐久打满时限。

```sh
export BOSSRUSH_LENEN_LIBRARY="$PWD/.cache/lenen/libbossrush_lenen.dylib"
luajit tools/lenen-tests/check_le03.lua all
luajit tools/lenen-tests/check_le03_gate.lua
for stage in 1 2 3 4 5 6 7 8; do
    luajit tools/lenen-tests/check_bridge.lua 3 "$stage" full
done
unset BOSSRUSH_LENEN_LIBRARY
run_dir="$(mktemp -d)/le03"
python3 -B tools/lenen-tests/headless.py --game 3 --routes --route-pilots --fire --track --capture --jobs 3 --timeout 1400 --out "$run_dir"
python3 -B tools/lenen-tests/summarize_routes.py "$run_dir" --game 3 --route-pilots --media --rewards
python3 -B tools/lenen-tests/headless.py --game 3 --mode war --fire
python3 -B tools/lenen-tests/headless.py --game 3 --mode war --fire --road-war
```

前两作及共用功能的验证命令如下。

```sh
export BOSSRUSH_LENEN_LIBRARY="$PWD/.cache/lenen/libbossrush_lenen.dylib"
for game in 1 2; do
    for stage in 1 2 3 4 5 6 7; do
        luajit tools/lenen-tests/check_bridge.lua "$game" "$stage"
        luajit tools/lenen-tests/check_bridge.lua "$game" "$stage" full all
        luajit tools/lenen-tests/check_bridge.lua "$game" "$stage" full roads
    done
done
luajit tools/lenen-tests/check_pilots.lua
luajit tools/lenen-tests/check_items.lua
luajit tools/lenen-tests/check_rewards.lua all
luajit tools/lenen-tests/check_flower.lua
luajit tools/lenen-tests/check_story.lua
unset BOSSRUSH_LENEN_LIBRARY
python3 -B tools/lenen-tests/headless.py --full --capture --jobs 3 --timeout 720
python3 -B tools/lenen-tests/headless.py --full --fire --jobs 3 --timeout 720
python3 -B tools/lenen-tests/headless.py --routes --fire --jobs 3 --timeout 1200
run_dir="$(mktemp -d)/pilots"
python3 -B tools/lenen-tests/headless.py --routes --route-pilots --fire --track --jobs 3 --timeout 1200 --out "$run_dir"
python3 -B tools/lenen-tests/summarize_routes.py --route-pilots --media --rewards "$run_dir"
python3 -B tools/lenen-tests/headless.py --mode sequence --pilot 0 --fire --test-miss
python3 -B tools/lenen-tests/headless.py --game 2 --mode practice --cases 556420 --pilot 3 --track --fire
python3 -B tools/lenen-tests/headless.py --game 2 --mode practice --cases 557055 557355 --pilot 3 --fire
```

`check_bridge.lua` 默认每个函数取一组通常难度 1 或 Extra 参数 4，满血运行至计时结束。传 `full all` 对每条机体和难度配置跑满时限，传 `360 all` 只检查前 360 帧。`headless.py` 走 macOS 客户端真实入口，每个进程使用独立存档。计时测试默认不射击并保护自机。可用 `--fire` 单独检查射击路径。`check_native.cpp` 是 Windows 和 Android 的运行库调用检查。

加上 `--routes` 时，测试工具读取导入目录生成各机体、难度的完整顺序模式路线，并将第六面附加符列为单独练习。加上 `--route-pilots` 会按表中角色选择同名原作机体。脚本逐一比对实际结束的 ID 和顺序，检查每段是否至少运行了一帧。`summarize_routes.py` 另核对时长、耐久、机体和出场数，并单列打到时限的非耐久攻击。`--rewards` 检查积分、奖励、云花分支及追加战计时。连贯路线解锁的附加符在 `unlocked` 中另记，统计不重复 ID 时按独立练习计入。运行库测试 `check_rewards.lua all` 另在每个首领攻击的初始帧检查掉落列表，并使用测试数值单独验证积分阈值。`check_flower.lua` 通过击破与收卡事件构造量表边界，逐帧核对 3 至 5 残机的发放。客户端路线使用原作参数。

`--media` 检查素材绘制、音效请求、原作机体初始火力和拾取，以及每条通常路线的 13 段、Extra 的 3 段剧情。顺序模式会等到整条路线结算成功。默认固定站位，`--track` 使用方向键跟随首领。雀巳射击函数在火力低于 100 时只有环绕弹，参见 Le02 的 `47fa40`。此时测试还会向道中敌人和首领靠近，火力足够后退至场地下方。测试不修改坐标、伤害或敌人参数。

`--test-miss` 在顺序或选章练习中主动调用一次被击处理，检查残机和火力扣减、掉落以及后续流程。符卡练习会在被击时立即进入重试选单，不能用于复活测试。每个测试使用单独的数据目录。测试会加速逻辑帧，保护自机，按间隔绘制，不检验无伤通关能力或真机性能。

### Android 模拟器

使用装有 ARM64 诊断包的专用模拟器。下方的 `serial` 要替换成该模拟器在 `adb devices` 中显示的序列号。脚本只在测试目录中写入请求，结束后还原原有诊断标记。启动 15 秒后，若连续两次没有查到客户端进程，脚本会查询 Android 进程退出记录并报告原因。

```sh
python3 -B tools/lenen-tests/android.py --serial "$serial" --game 1 --mode practice --fire --out .cache/lenen/a1.json
python3 -B tools/lenen-tests/android.py --serial "$serial" --game 2 --mode sequence --route le02_0_1 --fire --out .cache/lenen/a2.json
python3 -B tools/lenen-tests/android.py --serial "$serial" --game 2 --mode war --fire --out .cache/lenen/war.json
```

### 运行边界

Le01 额外关第 19 号槽在 tick 2600 会发生除零。原版对照工具保留异常，游戏桥仅在这个确定位置回收非有限坐标的子弹并计数。其他阶段的非有限坐标仍视为错误。详见 [Le01 原版轨迹对照与地址记录](LE01.md)。

## 顺序界面验收

`check_hud.lua` 不依赖原包，检查横竖屏的战斗区尺寸、默认触控位置、手动布局以及未安装贴图时的回退。安卓竖屏下默认的暂停、低速与 Bomb 键放在画框外。完整路线另在客户端检查画框、首领面板、角色和难度。使用 `--capture` 可在每个用例的 `bossrush/snapshot` 下检查道中和首张符卡的 `sequence-hud.png`。Le02 的 120 秒与 203 秒长计时使用三位秒数，并为百位腾出血条右侧空间。进入追加战时另存 `sequence-clock.png`。加入 `--portrait` 会在竖向诊断窗口中使用安卓的布局路径。练习和战记验收会检查原作面板是否误入。下例对 Le01 使用原作机体，对 Le02 使用项目机体。

```sh
luajit tools/lenen-tests/check_hud.lua
python3 -B tools/lenen-tests/headless.py --game 1 --routes --route-pilots --fire --track --capture
python3 -B tools/lenen-tests/headless.py --game 2 --routes --fire --track --capture --portrait
```

## 接口版本 6 验收

对应提交 `82498e99`，两个游戏均为本机提供的 1.20a。运行库以 1,957 个攻击的第一帧逐项检查奖励和道具列表，再用独立的云花边界测试覆盖 2,999、3,000、3,999、4,000、4,999、5,000 六个值。Windows x64 的 Wine + LuaJIT 测试抽查了 74 和 76 个首领攻击。奖励、拾取、全部 7 台自机和剧情逐页测试的输出与 macOS 一致。Windows 未测试完整客户端。

### macOS 客户端

原作机体配合方向键跟随、持续射击及自机保护。49 条顺序路线和 16 个附加符独立练习全部结束。按练习 ID 去重共 2,323 条，包括道中 366、非符 800、符卡 1,157。Le02 的 16 条通常路线全部实际进入对应的第六面追加战，重复的独立练习另计。阶段结算次数合计 1,973，逐场核对奖励类型、道中出场数、卡片时限和结局。下表为顺序模式的累计计数，不包括单独练习。

| 作品 | 完整路线 | 剧情段数 | 首领掉落件数 | 消弹道具件数 | 获得残机数 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Le01 | 21 | 183 | 11,283 | 301,810 | 84 |
| Le02 | 28 | 244 | 15,524 | 216,078 | 231 |

* 同一条 `le02_0_1` 路线，持续射击时以 5,000 云花进入 `550492`，完成 67 段并选择第 2 号结局。全程不射击的一次独立对照为 0 云花，完成 66 段，选择第 0 号结局。两条路线都等到客户端报告成功结算。
* Le01 的 `545930`、`546230` 两条非耐久攻击在连续验收中到时。按同一机体进入单卡，使用正常库存、每 600 帧尝试一次低速 Bomb，分别在 1,445 和 1,806 帧击破，时限均为 3,600 帧。
* 另用 11 个进程跑完 25 段，覆盖两作选章复活、单卡、普通 Bomb 与 Flash、单人道中战记和词缀战记。每个战记进程只完成一场。

### Android ARM64 诊断包

2 GB 的独立无窗口模拟器第一次运行在第一面被系统终止，退出原因是 `LOW_MEMORY`。使用同一份 APK 将模拟器调至 4 GB 后通过 6 组共 94 段，均报告 `GL error=0`。包括 Le02 通常路线 67 段和追加结局、Le01 Extra 23 段，以及两作各一场战记和各一次练习。Le01 Extra 注入一次被击，102 帧后恢复射击。此次结果不能证明 2 GB 设备可运行。

```sh
python3 -B tools/lenen-tests/android.py --serial "$serial" --game 2 --mode sequence --route le02_0_1 --pilot 0 --track --fire --timeout 1800 --out .cache/lenen/le02-cloud.json
python3 -B tools/lenen-tests/android.py --serial "$serial" --game 1 --mode sequence --route le01_1_4 --pilot 1 --test-miss --fire --out .cache/lenen/le01-extra.json
```

两端对照了 426 个资源和脚本文件。其中两个共用 Lua 文件在打包时统一了换行符。完整报告在本机 `macos/dist/reports/lenen/rewards-validation.json`，包含重复练习、分支对照、运行库输出、2 GB 退出原因以及 4 GB 复测。以下记录保留早期版本的实测范围。

## 早期素材与成长版验收

本次使用 1.20a 的两个本地游戏包，运行代码对应 `1158c50b`。独立导入的常规贴图、音效及标记各 133 和 135 个文件逐字节一致。另将每作的八张道具图与另一场景中同名上传的 RGBA 像素单独比对，一致。对照了 Mac 和 Android 两个应用中的 421 个本地文件，包括原作资源及运行脚本。两个包中 `media.lua` 和 `story.lua` 比提交版各多一个末尾空行。

### macOS 无头客户端

使用对应原作机体、射击和方向键跟随跑完 49 条完整顺序路线，并单独进入 16 张仅供练习的附加符。核对顺序、道中出场、原作素材调用、计时和结算。

| 作品 | 顺序路线 | 独立练习 | 道中 | 非符 | 符卡（含耐久） | 耐久 | 逻辑帧 | 道中出场数 | 剧情进入次数 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Le01 | 21 | 0 | 150 | 336 | 489 | 18 | 1,115,554 | 34,548 | 183 |
| Le02 | 28 | 16 | 216 | 464 | 668 | 40 | 1,869,513 | 19,752 | 244 |

Le01 的 `545930` 和 `546230` 两组雀巳终符在持续射击、方向键跟随的条件下到达 3,600 帧时限。单独练习仍然到时。按正常库存每 600 帧尝试一次低速 Bomb 后，分别在 1,487 和 1,807 帧击破。其他非耐久攻击均在连续验收中提前结束。复测不修改弹幕、生命值或库存。

```sh
python3 -B tools/lenen-tests/headless.py --game 1 --mode practice --cases 545930 546230 --pilot 2 --fire --track --bomb-every 600
```

另在 24 个客户端进程中抽查单卡、选章和战记，共 197 段。两作分别测试了词缀战记和单人道中，战记只验收到一场结束。全量与抽查都保护自机，未触发正常死亡。最后的复活修正另跑了 9 个进程、195 段，包含两作 Normal 六面和 Extra、第一面复活、双目标符卡及战记。Le01 和 Le02 第一面各注入一次被击，均在扣命后 102 帧恢复射击，其后分别击破 232 和 176 个道中敌人。Le02 雀巳 Extra 在 107 帧后恢复射击。双目标符卡 `557355` 记录到第二目标的有效受击。

`check_story.lua` 在独立 LuaJIT 中模拟翻页和结局选择，检查传给绘字接口的说话人、分页文字、顺序和退出清理。Le01 的 51 段 593 页和 Le02 的 72 段 1,090 页通过逐页检查。客户端自动验收会跳过对话，实际画面仅做抽查。音效只验证导入内容和引擎播放请求。

### Windows x64 运行库

macOS 上使用 Wine 和 x64 LuaJIT。两作各跑第一面 8 段，另验收全部 7 个机体。两作道中掉落、拾取、分数以及 5 档火力的被击测试输出与 macOS 本机逐行一致。未运行完整 Windows 游戏客户端。

### Android ARM64 模拟器

无窗口模拟器在独立存档中使用最终诊断包执行 6 个进程共 50 段。两作 Extra 各 23 段，均通过剧情、原作贴图、音效请求、掉落、拾取和结算检查。两作的自机均从 0 火力成长至 500。Le02 雀巳额外注入一次被击，107 帧后恢复射击。另测了 Le01 单人战记道中、Le02 词缀战记、Le02 的 `557355` 双目标符卡和 Le01 的 `540358` 道中普通 Bomb 与 Flash。全部通过，图形接口报告 `GL error=0`。双目标符卡的第二目标累计 1,648 次有效受击。Android 未逐条重跑 macOS 的 2,323 项。

```sh
python3 -B tools/lenen-tests/android.py --serial "$serial" --game 1 --mode sequence --route le01_1_4 --pilot 1 --fire --out .cache/lenen/le01-extra.json
python3 -B tools/lenen-tests/android.py --serial "$serial" --game 2 --mode sequence --route le02_3_4 --pilot 3 --fire --track --test-miss --out .cache/lenen/le02-extra.json
```

本机完整报告位于 `macos/dist/reports/lenen/media-validation.json`，含各批次请求、阶段 ID、每段计时、素材计数、被击复测和两个平台的补充测试。报告和客户端截图仅保留在本机。

## 早期数值版验收

| 作品 | 连续路线 | 附加练习 | 道中 | 非符 | 符卡含耐久 | 按路线累计敌机出场 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Le01 | 21 | 0 | 150 | 336 | 489 | 34,548 |
| Le02 | 28 | 16 | 216 | 464 | 668 | 19,752 |

在 macOS 客户端的隔离存档中用项目灵梦保护开火，按顺序对照每个 ID 的进入和结束。两作共 2,323 个不同条目。道中全部达到原始时限，54,300 次敌机出场与各场景的预期数量一致。58 条耐久符跑满时限，1,899 个其他首领攻击均在时限前结束。此轮检查位于原作机体的 Bomb 及贯穿弹修正之前。另在独立运行库里对每条道中按移动目标运行至关底，并检查实际激活数。

普通 Bomb 的调用入口为 Le01 的 `4c63b0` 和 Le02 的 `4ba450`。贯穿弹命中后保留原程序中标记为持续的弹位。修正前，雀巳在一面固定站位测试中出现过五次普通攻击到时。修正后，七个机体逐一完成一面前后道中及六段首领战，所有攻击都在时限前结束。专项测试注入普通 Bomb 按键、擦弹事件以及 Flash 按键，验证充能上限、触发和阶段回收。贯穿弹修正后的 macOS 测试包完成了 22 组练习、章节和首领战记检查，并复测七个机体与两场道中战记。下面的命令可以重测其中两组。

```sh
python3 -B tools/lenen-tests/headless.py --game 1 --mode sequence --pilot 2 --fire --test-bomb
python3 -B tools/lenen-tests/headless.py --mode war --road-war --fire
```

Android ARM64 专用模拟器用项目机体跑完两个作品的第一条 Normal 六面路线，Le01 共 64 段，Le02 共 66 段，另各跑完一场单人道中战记。加入普通 Bomb 和 Flash 后，两作 Extra 各跑完 23 段。贯穿弹修正后的 Android 包另用两作的雀巳跑完一面道中前半，检查射击、普通 Bomb 和 Flash 的触发。Android 未逐个重复全部 49 条路线。Windows 使用 Wine 下的 x64 LuaJIT 加载 DLL，测试 366 个道中入口的前 60 帧，两作各一面完整八段，以及七个机体的射击、激光和普通 Bomb。前 60 帧尚未涵盖全部刷怪。本机未找到具备当前分支全部原生接口的 Windows 引擎，未验证完整 Windows 客户端。

### 原作机体全路线和修正后复测

macOS 另以 `--routes --route-pilots --fire` 跑完 49 条路线和 16 个独立练习。Le01 为 1,190,163 帧，Le02 为 1,936,711 帧。2,323 个条目均有进入与结束，顺序和道中出场数与导入目录一致。此轮已包含贯穿弹修正，早于名牌和第二目标受击修正。固定站位有 10 个非耐久攻击在时限结束，按原机体重新进入独立练习，随机起点可能与连续路线不同。

| 关卡 | 首轮到时数 | 单独复测 |
| --- | ---: | --- |
| Le01 Extra 终符 | 4 | 藪雨和雀巳的其中两组用方向键跟随即可击破。雀巳另外两组在跟随时每 600 帧按一次低速 Bomb，分别在 1,445、1,807 帧击破。使用正常库存，没有注入擦弹。 |
| Le02 四面中首领 | 4 | 雀巳按左右键跟随目标后均在 3,600 帧前结束。Android 复测了其中一组。 |
| Le02 五面分身 | 2 | 修正第二目标受击后，雀巳固定站位、不用 Bomb 即可在 1,764、2,148 帧击破。 |

分身攻击的 16 种组合均在修正后重新进入练习并记录到分身命中扣血。另复测第五面顺序章节两组，首领和道中战记各一组。最终 Android 诊断包复测了 `557355`，使用方向键跟随，记录到 1,586 次第二目标命中扣血，2,312 帧结束。两个平台还检查了原版技能名牌以及 Le01 六面和 Extra 入口。完整数据和截图保存在本机 `macos/dist/reports/lenen/`，早期报告为 `stage-validation.json`。单独复测不代表同一局全程击破。

```sh
python3 -B tools/lenen-tests/headless.py --game 1 --mode practice --cases 545930 546230 --pilot 2 --fire --track --bomb-every 600
```

首领战的独立数值测试记录在早期报告中。按版本锁定的原程序执行全部 1,957 个首领条目，固定种子 42，目标逐帧移动，维持满血，共 7,274,460 帧。每组均有子弹或激光。Le01 `0x46f510` 在 9 组输入下各回收 156 发非有限坐标子弹。其他条目没有非有限坐标回收。

## 独立 macOS 应用

在安装了 Wine 的 macOS 上，从项目根目录运行以下命令。加上 `--smoke` 需要可用的 `x86_64-w64-mingw32-g++`。

```sh
python3 -B tools/lenen-tests/build_mac.py "$HOME/Downloads/Le01_1_20a.zip" --smoke
python3 -B tools/lenen-tests/build_mac.py "$HOME/Downloads/Le02_1_20a.zip" --smoke
open macos/dist/Le01.app
open macos/dist/Le02.app
```

启动器使用独立的 Wine 前缀，首次运行把游戏复制到 `~/Library/Application Support/Boss Rush HD/LenEn/<Le01 或 Le02>/game`，后续运行保留这份目录和存档。安装时只取用户本地 ZIP 中的程序、数据和必要文本，原 ZIP 保持不变。构建器不会覆盖已存在的应用，重复构建时可指定 `--out`。启动器在 macOS 沙盒中限制网络和文件写入，依赖本机的 Wine 和 `sandbox-exec`。

启动询问是否全屏时选择「いいえ」可使用窗口模式。按原包说明，方向键移动，Z 确认或射击，X 取消或使用炸弹，Shift 低速，Esc 暂停。

## 验收边界

`--smoke` 只在临时目录运行，选择窗口模式，按子进程 ID 查找窗口，验证消息响应并关闭测试进程。为避免 DxLib 在后台暂停渲染，探针只向自己创建的隐藏游戏窗口投递激活和 Z 键消息，不发送系统级按键。测试在隔离前缀中禁用 Wine 音频驱动，统计 Direct3D 9 的绘制与 Present 调用，退出后删除临时数据。正常启动不加这些诊断选项。

本机 1.20a 的窗口客户区为 640×480。在一次独立诊断中观察到游戏开始加载暂停文本和符卡名，之后仍持续向 Direct3D 提交画面。隐藏窗口无法可靠读取最终像素，且无法区分自动演示与玩家操作。测试不证明玩家可操作或完整通关。

Le02 1.20a 也已用本机 ZIP 通过独立启动测试。窗口为 640×480，记录到 13 次响应、1,997 次 Direct3D 9 Present 和 152,336 次绘制调用。程序 SHA-256 为 `22bba60f6250f95437c08cdcf1e1114ea16aa1537f26c4334f1a699dc37cb8c9`。这些数据只覆盖独立 Wine 运行。
