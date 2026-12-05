# Windows发行资源

`tools/package_windows.py` 生成外层ZIP，解压后仅有 `LuaSTGSub.exe`、`d3dcompiler_47.dll`、`xaudio2_9redist.dll`、`launch` 与 `game.dat`。资源与Lua脚本均放在DAT内；不附带说明文档、中继服务、许可证副本、来源清单或玩家数据。构建记录与校验文件放在 `windows/dist/reports/`。

DAT是UTF-8文件名、Deflate压缩、ZipCrypto加密的ZIP，密码为 `9961`。创建需要PATH中的7-Zip；游戏读取使用Sub原生 `lstg.LoadPack('game.dat','9961')`，不需要在玩家电脑安装7-Zip，也不把资源解压到运行目录。

`windows/archive.lua` 处理Lua的 `dofile`、`loadfile`、`require` 与只读文本IO，并依据包内索引纠正路径大小写。用户目录仍由原生IO读写。`windows/assets.lua` 保持重复图片的逻辑名称；位图字体依赖保留实体成员。包内源码指纹供续玩兼容性判断，发行元数据不进入资源包。

压缩版继续复用同提交、同档位的安卓预处理媒体，Windows字体保留原始文件。预处理元数据位于 `android/build/build-profile.json`，不进入APK。两端实际资源由 `android/asset_policy.py` 的白名单筛选；来源与文档仍保留在源码仓库。

安卓发行版默认不包含性能探针、画面检查和旧编辑器素材；开发诊断另用 `--include-diagnostics`。当前关闭的联网与存档同步资源不入包，若重新启用 `GameFeatures.coop/saveSync`，需同步恢复对应资源白名单。

验证命令：`python tools/check_windows_package.py windows/dist/<文件名>.zip`，检查外层结构、加密、正确/错误密码、CRC、文件完整性、同档媒体及字体依赖。实际引擎检查必须在只有DAT和必要外部文件的独立目录运行，不允许从源码目录回退读取缺失资源。

加载对比使用 `tools/benchmark_windows_archives.py <发行包> --work-dir <独立目录> --output <报告路径> --runs 5`。工具从同一批媒体生成加密/未加密ZIP，核对成员CRC、大小、压缩方法及加密头长度差；两份包均应用当前的默认调试开关。每次使用新进程和独立玩家目录，先预热文件缓存，再交替测量。报告分别记录挂载、脚本初始化、资源准备及主菜单首帧，不能把热缓存结果当作磁盘冷缓存结果。
