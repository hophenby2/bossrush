# 东方潮圣书 Sapphire Panlogism 1.01a

本地编号 TH53，关卡编号 51，战记编号 103。通过项目的 ph3 宿主加载原包中的 DNH 脚本。脚本虚拟机来自 [Natashi 的 ph3sx 源码](https://github.com/Natashi/Touhou-Danmakufu-ph3sx-2/tree/dcc8734ace596257c1cef6f067a087c45d7974e9/source/GcLib/gstd)，许可随 `native/bsm/sx/LICENSE` 保留。移植包括独立的命名空间、宽字符处理、平台无关的值类型和宿主函数。Windows Sub 链接 `BRSP_*`，macOS 与 Android 通过 `libbossrush_ssg` 调用。魔宝城与真珠岛仍使用原来的 ph3 open 虚拟机。

## 本地导入

在项目根目录运行。原 ZIP 不会被修改。导入工具不读取玩家的录像和存档。Git 忽略生成的 `Resources/SP/`，没有导入的客户端不显示这作。

```sh
python3 -B tools/sp-tests/import_game.py "$HOME/Downloads/Sapphire Panlogism.zip"
python3 -B macos/build.py --update-assets
```

在相应平台用项目原有的 Windows 源码构建和 Android 打包流程重编宿主。校验注册表需要上述提交的 ph3sx 源码目录。默认只比较，更新时显式添加 `--write`。

```sh
python3 -B tools/sp-tests/bindings.py "$PH3SX_ROOT"
```

导入器从符卡表和实际引用的战斗脚本建立练习目录。共 384 项，包括 208 个符卡难度或机体分支（119 个原符卡编号）、120 个非符分支、56 个道中片段。六面中 Boss 非符在独立练习时没有前一段道中的分身记录，使用原脚本提供的独立创建分支。六面 Lunatic 中 Boss 演出期间的空等待不单列。未被正式流程引用的备用脚本不进入目录，其中六面的 `_main_non02.dnh` 也未通过单独编译。顺序模式提供 Easy 至 Lunatic 六面、Extra 和 Carrefour。原机为灵梦、魔理沙、寅丸星和赫卡提亚，赫卡提亚使用项目特殊键切换。也可选择项目自机。

## 还原范围

- 运行原包中的关卡、敌机、弹幕、自机、道具和雨滴结算任务。菜单、输入、关卡切换、HUD 和战记词缀由 Boss Rush 负责。顺序模式跳过对话。练习单项以原脚本结束、超时或进入下一段为边界。
- 本地原包里的 `img.dat` 和 `se.dat` 无法用上游读取器直接载入。保留 ShotData 几何和判定，使用项目弹型、角色图形或标记和星空背景。原作贴图、音效、粒子、着色器和部分提示没有还原。导入了用户包里的 18 首音乐与循环点。无头验收不验证音乐听感。
- 函数注册表覆盖所选关卡的脚本入口。部分外部接口只处理本作实际用到的参数，部分特效和系统调用未实现。没有验证原作录像、计分或每帧画面的等价性。读数通过表示相应脚本在宿主内完成了测试路径。

## 验收

以下命令的输出目录应为空。原生探针检查实际发弹、渲染队列和结束状态。练习默认关闭射击，整面开启低速射击。游戏内批量验收启用保护，检查加载、渲染、脚本切换和退出清理。另用 `player.cpp` 关闭保护，检查四机放弹、重复请求、被弹扣命和复活。

```sh
D=$(mktemp -d)
for target in probe player; do
  clang++ -std=c++17 -O2 -DNDEBUG -Inative/bsm "tools/sp-tests/$target.cpp" native/bsm/sx_host.cpp native/bsm/sx/*.cpp -o "$D/$target"
done
python3 -B tools/sp-tests/matrix.py "$D/probe" --jobs 4 > "$D/matrix.log"
python3 -B tools/sp-tests/matrix.py "$D/probe" --sequence --jobs 3 > "$D/stages.log"
"$D/player" Resources/SP/script.bin > "$D/player.log"
python3 -B tools/bsm-tests/headless.py --sp --out "$D/practice" --jobs 4 --steps 212
python3 -B tools/bsm-tests/headless.py --sp --out "$D/project" --machine project:reimu_player --cases 530001 530003 530005 530056 530059 530084 530384 --jobs 1
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank normal --machine project:reimu_player --out "$D/normal"
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank lunatic --machine marisa --out "$D/lunatic"
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank extra --machine shou --out "$D/extra"
python3 -B tools/bsm-tests/headless.py --sp --mode sequence --rank carrefour --machine hecatia --out "$D/carrefour"
python3 -B tools/bsm-tests/headless.py --sp --mode war --out "$D/war"
```

Windows 诊断将同一组源码链接到 LuaJIT 进程。在 macOS 上通过 MinGW 和 Wine 运行，覆盖 FFI 和绘制队列。Android 诊断使用专用模拟器和带 `--include-diagnostics` 的 APK。

```sh
python3 -B tools/bsm-tests/check_windows.py --sp --luajit-src "$LUAJIT_WIN_SRC" --out "$D/win" --chapters > "$D/windows.log"
python3 -B tools/bsm-tests/android.py --sp --serial "$SERIAL" --install "$APK" --cases 530001 530056 530059 530323 530384 --machines original:hecatia project:reimu_player --out "$D/and-final.json"
python3 -B tools/bsm-tests/android.py --sp --serial "$SERIAL" --mode sequence --rank normal --machines marisa --out "$D/and-stage.json"
python3 -B tools/bsm-tests/android.py --sp --serial "$SERIAL" --mode war --out "$D/and-battle.json"
```

`report.py` 将逐项运行读数写入 `validation.csv`，其他模式的汇总写入 `validation.json`。CSV 中的 craft 0 至 3 依次为灵梦、魔理沙、寅丸星、赫卡提亚。mac_machine 是游戏内验收所用的机体，两批机体分配独立。

```sh
python3 -B tools/sp-tests/report.py --practice "$D/practice" --project "$D/project" --matrix "$D/matrix.log" --stages "$D/stages.log" --player "$D/player.log" --sequence "$D/normal" "$D/lunatic" "$D/extra" "$D/carrefour" --war "$D/war" --windows "$D/windows.log" --windows-stages "$D"/win/win-stage*.log --android "$D"/and-*.json --out "$D/validation"
```
