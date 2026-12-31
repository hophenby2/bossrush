# Windows发行资源

交付文件名统一为 `Touhou Collection-Windows-<版本>-<容量档>.zip`，与安卓的 `Touhou Collection-Android-<版本>-<容量档>.apk` 共用品牌名。

`tools/package_windows.py` 同时生成完整ZIP与两个可单独交付的DAT。解压完整ZIP后仅有 `LuaSTGSub.exe`、`d3dcompiler_47.dll`、`xaudio2_9redist.dll`、`launch`、`code-<版本>.dat` 与 `resources-<资源版本>-<档位>.dat`。版本采用去掉 `202` 前缀的 `Y.MM.DD.N`，例如 `6.12.06.8`。不附带说明文档、中继服务、许可证副本、来源清单或玩家数据。构建记录与校验文件放在 `windows/dist/reports/`。

DAT是UTF-8文件名、Deflate压缩、ZipCrypto加密的ZIP，密码为 `9961`。创建需要PATH中的7-Zip；游戏读取使用Sub原生 `lstg.LoadPack(包名,'9961')`，不需要在玩家电脑安装7-Zip，也不把资源解压到运行目录。

Lua脚本、启动及显示逻辑、文件索引、续玩源码指纹放在代码DAT；图片、音乐、音效、字体、粒子、着色器与其他非Lua文件放在资源DAT。图片别名与图集矩形虽然采用Lua数据表表示，也归资源DAT，确保代码更新不会迫使玩家重下媒体。

单独DAT位于 `windows/dist/dat/<档位>/`。打包按全部资源的路径和字节计算内容指纹，自动查找此目录中相同档位、相同内容的已有资源DAT；复用时保留旧文件名、资源版本与全部字节。代码DAT内的 `windows/package.lua` 声明唯一配套资源名和内容指纹，资源DAT内的 `windows/resources.lua` 用于核对。外部验证记录的 `dat.update_files` 列出本次需要交付的DAT；同版本重建保留首次双包交付清单。也可用 `--resource-base <旧资源DAT>` 从其他输出目录显式复用，内容不符会停止打包。

首次迁移需发完整ZIP一次，以安装新的 `launch`。之后代码更新只发布新的 `code-<版本>.dat`；媒体内容变化时发布新代码DAT与新资源DAT。玩家把DAT放到游戏目录即可，无需改名或替换启动器。启动器按四段数字选择最新代码版本，读取它声明的资源版本；旧代码DAT可保留，新代码仍使用的旧资源DAT必须保留。缺失或错配资源时明确报错，不自动回退旧代码。不同容量档的代码和资源应放在各自游戏目录。若更换引擎、DLL或启动协议，则仍需发布完整包；首次迁移前的 `game.dat` 不能单靠新DAT升级。

`windows/archive.lua` 处理Lua的 `dofile`、`loadfile`、`require` 与只读文本IO，并依据跨两个DAT的包内索引纠正路径大小写。用户目录仍由原生IO读写。`windows/assets.lua` 保持重复图片的逻辑名称；位图字体依赖保留实体成员。包内源码指纹供续玩兼容性判断，运行时仅保留必要依赖描述，发行记录不进入DAT。

压缩版继续复用同提交、同档位的安卓预处理媒体，Windows字体保留原始文件。预处理元数据位于 `android/build/build-profile.json`，不进入APK。两端实际资源由 `android/asset_policy.py` 的白名单筛选；来源与文档仍保留在源码仓库。

预处理媒体含图集时，Windows同样打入页面和 `windows/asset_atlases.lua`，由 `windows/atlas_textures.lua` 保留散图尺寸、偏移裁图UV并按资源池共享一次上传。不能只取 `asset_variants.lua` 中的整页文件当作每张散图。`CreateSourceTextureAlias` 由当前原生补丁提供，精灵仍持有真实纹理引用；对象池重置不清除纹理元数据。

原生封包位置索引补丁位于 `patch_archive_index.py`，通过 `build_source_mesh.py` 接入锁定的干净Sub源码。挂载时扫描一次中央目录，按成员位置查找，不缓存解密后的全部文件；卸载时随封包对象销毁。压缩、加密、密码错误与CRC检查仍由原生minizip处理。

专项检查：`python tools/check_windows_archive_index.py --engine <引擎>`；`python tools/check_windows_atlases.py --engine <引擎> --work-dir <独立目录>`。后者检查原生共享别名、资源池回收，以及精灵、动画、直接纹理绘制与散图的逐像素截图对照。加载采样用 `tools/profile_windows_loading.py <发行包> --work-dir <独立目录> --output <JSON>`，可用 `--engine` 指定候选原生程序，`--source-files` 显式叠加当前源码，`--cpu-timing` 额外记录当前线程CPU耗时。包含耗时有重叠，汇总各API时使用独占耗时。

安卓发行版默认不包含性能探针、画面检查和旧编辑器素材；开发诊断另用 `--include-diagnostics`。当前关闭的联网与存档同步资源不入包，若重新启用 `GameFeatures.coop/saveSync`，需同步恢复对应资源白名单。

验证命令：`python tools/check_windows_package.py windows/dist/<文件名>.zip`，检查外层结构、分包边界、依赖指纹、加密、正确/错误密码、CRC、文件完整性、同档媒体及字体依赖。`luajit tools/check_windows_launch.lua` 检查版本排序和依赖失败分支；`python tools/check_windows_split_dat.py --engine <引擎>` 检查资源不变时仅交付代码、资源变化时交付双包，并在独立目录实际启动连续三个代码版本、解码图片与音效。实际引擎检查必须在只有DAT和必要外部文件的独立目录运行，不允许从源码目录回退读取缺失资源。

加载对比使用 `tools/benchmark_windows_archives.py <发行包> --work-dir <独立目录> --output <报告路径> --runs 5`。工具从同一批媒体生成加密/未加密ZIP，核对成员CRC、大小、压缩方法及加密头长度差；双DAT输入会临时合并为单DAT以比较解密成本，不代表正式双包的挂载耗时。两份包均应用当前的默认调试开关。每次使用新进程和独立玩家目录，先预热文件缓存，再交替测量。报告分别记录挂载、脚本初始化、资源准备及主菜单首帧，不能把热缓存结果当作磁盘冷缓存结果。


## TH11、TH12、TH16、TH02、TH04、TH05 和秋霜玉

各作的练习、顺序和战记入口共用对应的 Sub 接口。更新这些 Lua 代码时，配套的 `LuaSTGSub.exe` 也需要重建。打包工具会检查程序是否包含六作的绑定和秋霜玉的导出函数。基础包沿用原来的两个 DLL。

[连缘本地测试](../tools/lenen-tests/README.md)另外使用 x64 的 `bossrush_lenen.dll`。本地目录和运行库都已生成时，打包脚本将它放到 `LuaSTGSub.exe` 旁边。安装 Le01、Le02 或 Le03 需要接口版本 8 的 DLL、对应的关卡目录、`rewards.lua` 和 `media/ready.lua` 标记，单独替换代码 DAT 无法完成安装。顺序模式的原作界面还需要本机导入的 `hud` 目录及其 `ready.lua` 标记。这个 DLL 内含本机导入的原程序段，连同包含它的 ZIP 仅供本机验证。

- TH11、TH12 和 TH16 通过 Sub 音频解码器读原始音效，支持 DAT 内路径。每个音效槽用一个 XAudio2 立体声声源，按原作参数分别计算左右声道衰减，接入原有音效音量设置。
- TH16 直接向 Sub 当前的 D3D11 渲染目标提交图元。独立处理十种混合、顶点雾、深度读写、逐轴寻址和采样，提交后恢复 Sub 的绘制状态。
- PC-98 三作分别上传前后景 RGBA8 画面，战记词条使用预乘混合。原声复用 `tools/official-six/pc98-pmd-source.json` 锁定的 PMD 和 YMFM 源码，按单调时钟更新，48 kHz 双声道 PCM 送入音乐通道。
- [秋霜玉](../mod/GAME/original/ssg/README.zh-CN.md)以 C++23 编译并链接进 EXE，LuaJIT 通过 `ffi.C` 读取 `BRSSG_*` 符号。SSG 许可随资源 DAT 中的 `windows/SSG-LICENSE.txt` 分发。

在 Windows x64 安装 Visual Studio 2022 C++、Windows SDK、CMake、Git 和 Python 后，从项目根目录执行以下 PowerShell 命令。已有锁定版本的干净 Sub 源码时可跳过克隆。

```powershell
$lock = Get-Content -Raw windows/engine.lock.json | ConvertFrom-Json
git clone --no-checkout $lock.repository windows/build/official-sub
git -C windows/build/official-sub checkout --detach $lock.commit
git -C windows/build/official-sub submodule update --init --recursive
python windows/build_source_mesh.py --no-install
python windows/check_official_six.py
```

检查程序在临时目录直接运行新编译的 Sub，逐槽调用 194 个音效，检查 TH16 七个章节开头各 180 帧中的七次绘制，以及 PC-98 三作各 120 次刷新与前后景上传。另用固定的歌曲和音效命令比对每作 102,085 个立体声采样的摘要。另在秋霜玉的六个普通关卡和 Extra 各推进 600 帧，检查分层绘制、音效、触控和弹池回调。此检查不覆盖全部符卡、道中、顺序通关或战记路线。通过后可用 `python windows/build_source_mesh.py` 安装到本地散装目录，再按原流程封包。

独立的 GPU 回读和 XAudio2 队列检查可在 x64 开发者命令提示符执行。测试需要可用图形和音频设备。

```bat
cl /std:c++20 /utf-8 /EHsc windows\tests\six_native.cpp /Fo:windows\build\six_native.obj /Fe:windows\build\six_native.exe d3d11.lib d3dcompiler.lib dxgi.lib xaudio2.lib ole32.lib
windows\build\six_native.exe
```
