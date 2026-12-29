# 东方潮圣书 Sapphire Panlogism 1.01a

本地编号 TH53，关卡编号 51，战记编号 103。通过项目的 ph3 宿主加载原包中的 DNH 脚本。脚本虚拟机来自 [Natashi 的 ph3sx 源码](https://github.com/Natashi/Touhou-Danmakufu-ph3sx-2/tree/dcc8734ace596257c1cef6f067a087c45d7974e9/source/GcLib/gstd)，许可随 `native/bsm/sx/LICENSE` 保留。移植包括独立的命名空间、宽字符处理、平台无关的值类型和宿主函数。Windows Sub 链接 `BRSP_*`，macOS 与 Android 通过 `libbossrush_ssg` 调用。魔宝城与真珠岛仍使用原来的 ph3 open 虚拟机。

## 本地导入

在项目根目录运行。完整导入需要 macOS、Wine、MinGW-w64 的 `i686-w64-mingw32-g++`、Pillow 和本地 32 位 DirectX June 2010 的 `D3DCompiler_43.dll`。将 `DX86` 指向 DLL 所在目录。原 ZIP 不会被修改，导入工具不读取玩家的录像和存档。Git 忽略生成的 `Resources/SP/`，没有导入的客户端不显示这作。

```sh
macos/.cache/assets-venv/bin/python -B tools/sp-tests/import_game.py "$HOME/Downloads/Sapphire Panlogism.zip" --directx "$DX86"
macos/.cache/assets-venv/bin/python -B macos/build.py --update-assets
```

`--directx` 只在导入时使用。导入器核对程序、两个 DAT 和 32 位 DLL 的 SHA-256 后，在临时 Wine 前缀运行原包内的 `th_sp.exe`。临时工程仅使用本项目提供的两个 DNH 导入脚本，按原包的 `AddArchiveFile` 参数交给引擎加载。原版虚拟机的二进制文件读取接口在本机发生崩溃，所以这里使用纹理渲染和音频输出接口。

- `textures.dnh` 将贴图以点采样、无混合方式画到透明画布，保存为 PNG。超过 2048 像素的图按块处理。441 张图包括 440 个 PNG 和一个 BMP，重名的 BMP 另存为 `.bmp.png`。
- `sounds.dnh` 逐项请求原作音效，临时工程的 `wave.cpp` 实现离线 DirectSound 输出。48 个 WAV 按引擎报告的声道、采样率和长度验证。长音效按采样帧数去除流式缓冲区尾部，浮点采样转为 16 位 PCM。无需录制系统声音，也不会在系统或游戏目录安装音频驱动。
- 新生成的文件保存在 `Resources/SP/img` 和 `Resources/SP/se`。后续不传 `--directx` 会复用这两个目录。也可以用 `--media` 指向另一份完整导入目录。没有媒体文件时保留首次移植的简化绘制路径。只有完整导入才会启动原作音效控制脚本。
- 本地移植使用原引擎输出的像素与采样数据。文件编码、PNG 元数据、颜色舍入和原始封装可能不同。不要将原游戏、DLL 或导出的素材加入源码仓库。

其他打包机可以复用整份 `Resources/SP/`。在相应平台用项目原有的 Windows 源码构建和 Android 打包流程重编宿主。校验注册表需要上述提交的 ph3sx 源码目录。默认只比较，更新时显式添加 `--write`。

```sh
python3 -B tools/sp-tests/bindings.py "$PH3SX_ROOT"
```

导入器从符卡表和实际引用的战斗脚本建立练习目录。共 384 项，包括 208 个符卡难度或机体分支（119 个原符卡编号）、120 个非符分支、56 个道中片段。六面中 Boss 非符在独立练习时没有前一段道中的分身记录，使用原脚本提供的独立创建分支。六面 Lunatic 中 Boss 演出期间的空等待不单列。未被正式流程引用的备用脚本不进入目录，其中六面的 `_main_non02.dnh` 也未通过单独编译。顺序模式提供 Easy 至 Lunatic 六面、Extra 和 Carrefour。原机为灵梦、魔理沙、寅丸星和赫卡提亚，赫卡提亚使用项目特殊键切换。也可选择项目自机。

## 还原范围

- 运行原包中的关卡、敌机、弹幕、自机、道具和雨滴结算任务。菜单、输入、关卡切换、HUD 和战记词缀由 Boss Rush 负责。顺序模式跳过对话。练习单项以原脚本结束、超时或进入下一段为边界。
- 完整导入时，敌机、自机、头目、弹幕和道具使用原作图集，背景使用原作的低负荷二维背景。播放请求经原作音效脚本计算音量和左右声像。使用用户包里的 18 首音乐与循环点。无头验收检查资源解码、渲染命令、音效文件名和混音参数，未做扬声器听感验证。
- 函数注册表覆盖所选关卡的脚本入口。部分外部接口只处理本作实际用到的参数，部分特效和系统调用未实现。没有验证原作录像、计分或每帧画面的等价性。读数通过表示相应脚本在宿主内完成了测试路径。

## 验收

以下命令的输出目录应为空。原生探针检查实际发弹、渲染队列和结束状态。练习默认关闭射击，整面开启低速射击。游戏内批量验收启用保护，检查加载、渲染、脚本切换和退出清理。另用 `player.cpp` 关闭保护，检查四机放弹、重复请求、被弹扣命和复活。

```sh
D=$(mktemp -d)
for target in probe player media_probe; do
  clang++ -std=c++17 -O2 -DNDEBUG -Inative/bsm "tools/sp-tests/$target.cpp" native/bsm/sx_host.cpp native/bsm/sx/*.cpp -o "$D/$target"
done
python3 -B tools/sp-tests/matrix.py "$D/probe" --jobs 4 > "$D/matrix.log"
python3 -B tools/sp-tests/matrix.py "$D/probe" --sequence --jobs 3 > "$D/stages.log"
"$D/player" Resources/SP/script.bin > "$D/player.log"
"$D/media_probe" Resources/SP/script.bin > "$D/boss.tsv"
"$D/media_probe" Resources/SP/script.bin stg/stg1/boss/main_spell01.dnh > "$D/spell.tsv"
"$D/media_probe" Resources/SP/script.bin stg/stg1/stage01.dnh > "$D/road.tsv"
python3 -B tools/bsm-tests/headless.py --sp --out "$D/practice" --jobs 5 --steps 205
python3 -B tools/bsm-tests/headless.py --sp --out "$D/project" --machine project:reimu_player --cases 530001 530003 530005 530056 530059 530323 530384 --jobs 1
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank normal --machine project:reimu_player --out "$D/normal"
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank lunatic --machine marisa --out "$D/lunatic"
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank extra --machine shou --out "$D/extra"
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank carrefour --machine hecatia --out "$D/carrefour"
python3 -B tools/bsm-tests/headless.py --sp --mode war --out "$D/war"
```

Windows 诊断将同一组源码链接到 LuaJIT 进程。在 macOS 上通过 MinGW 和 Wine 运行，覆盖 FFI 和绘制队列。Android 诊断使用专用模拟器和带 `--include-diagnostics` 的 APK。

```sh
python3 -B tools/bsm-tests/check_windows.py --sp --luajit-src "$LUAJIT_WIN_SRC" --out "$D/win" --chapters > "$D/windows.log"
python3 -B tools/bsm-tests/android.py --sp --serial "$SERIAL" --install "$APK" --cases 530001 530003 530005 530056 530323 530384 --machines original:hecatia project:reimu_player --out "$D/andcase.json"
python3 -B tools/bsm-tests/android.py --sp --serial "$SERIAL" --mode sequence --rank normal --machines marisa --out "$D/andstory.json"
python3 -B tools/bsm-tests/android.py --sp --serial "$SERIAL" --mode war --out "$D/andwar.json"
```

三份 TSV 记录每个机体的一面道中、非符和符卡资源请求。检查项包括原版角色、头目、弹幕和符卡背景贴图、音效资源路径、增益和声像范围，任何替代图标都会使探针失败。

`report.py` 将逐项运行读数写入 `validation.csv`，其他模式的汇总写入 `validation.json`。CSV 中的 craft 0 至 3 依次为灵梦、魔理沙、寅丸星、赫卡提亚。mac_machine 是游戏内验收所用的机体，两批机体分配独立。

```sh
macos/.cache/assets-venv/bin/python -B tools/sp-tests/report.py --practice "$D/practice" --project "$D/project" --matrix "$D/matrix.log" --stages "$D/stages.log" --player "$D/player.log" --sequence "$D/normal" "$D/lunatic" "$D/extra" "$D/carrefour" --war "$D/war" --media "$D/road.tsv" "$D/boss.tsv" "$D/spell.tsv" --windows "$D/windows.log" --windows-stages "$D"/win/win-stage*.log --android "$D"/and*.json --out "$D/validation"
```
