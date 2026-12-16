# 秋霜玉接入

秋霜玉登记为 `TH50` / 内部 level `48`。原作默认自机为 VIVIT，提供广域、诱导和激光三种武器；练习与连续关卡也支持项目自机。五档难度为 Easy、Normal、Hard、Lunatic、Extra。原作没有符卡命名系统，练习按原脚本的道中、头目及攻击边界显示，共 224 项，不给攻击编造符卡名称。

## 来源与执行方式

逻辑与绘制取自用户指定的 `ssg` 工程。固定来源为 `nmlgc/ssg` 的 `dc63b340a7c184b456850972b89324d9a8f13c4f`，连同本地已有改动按字节导入 `native/ssg/upstream/`。`native/ssg/source_manifest.json` 保存逐文件 SHA-256、本地改动列表与来源地址，MIT 许可证保留在 `upstream/LICENSE`，三个平台均随包携带该声明。

游戏资源来自用户提供的《西方プロジェクト第一弾 秋霜玉》目录根部的 v1.005 数据，不采用其 `Ver1000` 子目录。导入保留 ENEMY.DAT 的 48 个条目、GRAPH.DAT 的 32 张图、SOUND.DAT 的 20 个 WAV 和 MUSIC.DAT 的 20 首 MIDI。归档与条目校验记录位于 `tools/ssg-tests/assets_manifest.json`。PNG 按原图左上角的调色板索引转透明，核心贴图均显式登记为无损资源。

运行时执行原始 C++ 的 ECL/SCL、定点运动、随机数、弹池、激光、碰撞、自机、武器、道具和转段逻辑。原作每 tick 为 16ms（62.5Hz），坐标为每像素 64 单位；Lua 层只负责宿主时钟、输入、资源、音频与绘制接口。原始绘制函数生成有序绘制命令，由各端的 RenderTexture 接口提交给 Metal、D3D11 或 GLES。宿主线段栅格化尚未与原 SDL 后端逐像素比较。对话使用原作录像提供的 `MsgEnabled=false` 跳过路径，标题、结局及对话界面仍使用项目流程。

连续关卡直接调用原始 `StageLoadFromBuffers`，保留同一个执行体的随机数、分数、残机和火力。普通完整路线从原作零火力开始，Extra 从满火力开始；项目符卡/关卡练习按项目惯例提供满火力。练习入口由三种武器和双人战的两种击破顺序实际运行导出，再从原始开局按记录的输入策略前滚，不通过改写敌机血量跳过阶段。成绩编号固定为 500001–500224，新增边界只能追加编号。

项目自机保留自己的射击、Bomb、死亡及资源账本。敌机代理使用原始敌机矩形和生成代号，命中经原始 `DamageApply` / `BossDamageApply` 在原作帧尾结算；装甲、无敌、部件减伤仍由原作处理。伤害单位通过三种原作武器的 Lunatic/Extra 满火力低速实测标定，记录见 `hp.lua` 与核心验收记录。

战记使用共享词条桥，秋霜玉桥编号为 `100`。位置变换使用原作 64 单位定点整数，在原始运动后、碰撞前应用；无词条时保留原始轨迹。退出时释放回调、判定代理、音频和贴图，恢复世界边界及绘制状态。

音效保留原始 PCM；正式资源管线仅规范 WAV 头。BGM 从原始 MIDI 以 macOS 系统 DLS 音源离线合成，循环点按上游 `LOADER.CPP` 的 MIDI BLAKE3 对应 pulse 换算，生成 OGG。音色属于系统合成结果，不等同于特定外置 MIDI 音源的录音。`tools/ssg-tests/music_manifest.json` 保存原 MIDI 身份、循环点、合成记录与 OGG 哈希。

## Windows 和 Android

两端复用 `tools/ssg-tests/build_native.py` 生成的 30 个编译单元。上游独立 DLL 的启动桩不参与链接。构建只读取仓库内固定的源码与资源。原作自机的拖动由 `native_touch.lua` 换算为 1/64 像素单位，在 VIVIT 的原始移动分支应用一次。没有拖动输入时保持原来的键盘路径，项目机体沿用自己的移动逻辑。

- Windows x64 把核心编入 `LuaSTGSub.exe`，LuaJIT 用 `ffi.C` 访问导出函数。需要同步更新 EXE 和 DAT，程序目录仍只有原来的两个 DLL。构建和正式 Sub 检查命令见 [Windows 说明](../../../../windows/package.README.zh-CN.md)。
- Android 在正式 APK 中包含 `lib/<ABI>/libbossrush_ssg.so`，与引擎共用 NDK 的 `libc++_shared.so`。更新资源时会检查核心库是否变化。诊断脚本只在指定 `--include-diagnostics` 时打包。

### Windows 核心对照

在具备 MinGW-w64、Wine 和 Windows x64 LuaJIT 的机器上执行。Windows 本机运行不需要 Wine。输出目录必须是新目录，程序在该目录的副本中生成标定数据。此测试程序使用与 Sub 相同的主程序符号查找方式，不含 Sub 的窗口、渲染和音频后端。

```sh
python3 tools/ssg-tests/check_windows_core.py --luajit-src '<含 lua.hpp 和 lua51.dll 的目录>' --out /tmp/ssg-win
```

### Android 游戏内检查

在独立模拟器上使用诊断 APK。以下命令中的 `$APK` 指向本次生成的 APK，各批使用不同的输出目录。练习可用 `--case-id` 定位攻击，省略后执行指定机体的 224 个入口。

```sh
python3 android/build.py --compress-audio --compact-music --optimize-fonts --include-diagnostics --jobs 8
python3 tools/official-six/android_native.py --apk "$APK" --install --kind practice --game 100 --machine wide --case-id 500001 --capture --realtime --steps 1 --probe-touch --out /tmp/ssg-touch
python3 tools/official-six/android_native.py --apk "$APK" --kind sequence --key ssg_lunatic --machine wide --capture --out /tmp/ssg-lunatic
python3 tools/official-six/android_native.py --apk "$APK" --kind sequence --key ssg_extra --machine project:reimu_player --capture --out /tmp/ssg-extra
python3 tools/official-six/android_native.py --apk "$APK" --kind war --game 100 --suite --capture --out /tmp/ssg-war-android
```

2026-12-16 的[平台检查记录](../../../../tools/ssg-tests/verification-platforms.json)包含 Windows x64 核心对照与 Android ARM64 无头模拟器的范围。Android 选测四种机体各一个练习入口，连续路线为广域 Lunatic 六章与项目灵梦 Extra，战记为 38 战和 33 种词条。验证使用固定输入和诊断无敌。尚未在正式 Windows Sub 客户端完成游戏内验收。

## macOS 构建与复现

运行包不读取本机原作目录。正式 Mac 构建自动编译并签名 `libbossrush_ssg.dylib`，与源码资源一起入包：

```sh
python3 macos/build.py --update-assets
```

独立核心和源码对照库可分别构建：

```sh
python3 tools/ssg-tests/build_native.py --out macos/.cache/ssg/libbossrush_ssg.dylib
python3 tools/ssg-tests/build_native.py --oracle --cache macos/.cache/ssg-oracle --out macos/.cache/ssg-oracle/libbossrush_ssg_oracle.dylib
```

编译器兼容处理只写入缓存：C++ 标准模块转普通头文件、Apple Clang 的 optional 初始化兼容，以及宿主前端/被动观察钩子。原始存档不改写。对照库关闭核心钩子，以相同编译器和原始输入逐帧比较。FFI 开局使用单一请求指针；含 C→Lua 词条回调的边界禁用 LuaJIT 编译，避免 ARM64 热调用栈传参和回入限制。

资源重新导入及目录生成：

```sh
python3 tools/ssg-tests/import_source.py /path/to/ssg
python3 tools/ssg-tests/import_assets.py /path/to/game-package
clang++ -std=c++23 tools/ssg-tests/render_midi.cpp -framework AudioToolbox -framework AudioUnit -framework CoreFoundation -o /tmp/ssg-render-midi
python3 tools/ssg-tests/import_music.py --renderer /tmp/ssg-render-midi
BOSSRUSH_SSG_LIBRARY="$PWD/macos/.cache/ssg/libbossrush_ssg.dylib" luajit tools/ssg-tests/export_catalogue.lua mod/GAME/original/ssg/catalogue.lua
```

资产导入需要 Pillow；MIDI 导出需要 Python `blake3`、ffmpeg 与 Apple AudioToolbox。正常构建使用仓库已生成的资源，不需要这些导出依赖。

## macOS 验证入口与范围

```sh
BOSSRUSH_SSG_LIBRARY="$PWD/macos/.cache/ssg/libbossrush_ssg.dylib" luajit tools/ssg-tests/check_core.lua /tmp/ssg-core.json
BOSSRUSH_SSG_LIBRARY="$PWD/macos/.cache/ssg/libbossrush_ssg.dylib" luajit tools/ssg-tests/check_differential.lua "$PWD/macos/.cache/ssg-oracle/libbossrush_ssg_oracle.dylib" /tmp/ssg-differential.json
python3 tools/ssg-tests/native.py --out /tmp/ssg-practice
python3 tools/ssg-tests/sequence_native.py --out /tmp/ssg-sequence --key ssg_lunatic --machine wide
python3 tools/official-six/war_native.py --game 100 --out /tmp/ssg-war --suite
python3 tools/ssg-tests/mechanics_native.py --out /tmp/ssg-mechanics --machine wide
```

实际引擎工具冻结应用、核对 Lua、核心库、原图像素、PCM 与脚本数据，使用独立存档目录和真实无头窗口。固定输入与诊断无敌用于检查攻击、击破、切关、绘制及清场，不代表无敌关闭时的人类游玩难度或全部词条组合。验收记录汇总在 `tools/ssg-tests/verification.json`，该记录仅覆盖 macOS arm64 / Metal。

`mechanics_native.py` 专项关闭诊断无敌，分别使用 `wide` 和 `project:reimu_player`，只等待关卡中的真实弹幕，检查实际受弹、Bomb 扣库存与返回标题清场。完整练习会逐次核对科技树界面类身份，覆盖反复返回标题导致原生类编号耗尽的修复。

本次验收完成 1,344 条核心击破/计时流程；核心对照共 1,868,275 帧、31,080 次弹池采样和 10,312 次绘制命令采样。实际游戏完成 224 项 × 三种原作武器及项目灵梦共 896 个练习组合、12 条连续/关卡练习路线、两批各 38 战的战记流程，以及两种自机关闭无敌的受弹/Bomb 专项。战记专项覆盖 33 种词条与 5 组联合效果。

修复包括原作/项目自机会话串用、完整路线机体选择、跨关残留代理及待结算伤害、战记重复血条与旧筛选迁移，以及反复返回标题时重复注册科技树类。延迟出现的子弹按真实初始化点标记出生，避免复用弹池槽位后继承上一颗弹的词条偏移。各批版本和核心库哈希分别归档，最新核心再次完成上述逐帧对照；这些记录不作为原 SDL 画面的逐像素对照结论。
