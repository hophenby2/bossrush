# 虫姬系列 Boss 练习

关卡练习按整场选择。新增的符卡练习也以整场为单位，1.5 五面关底仍支持原来的三管单练。三个版本都使用项目自机，未改变顺序模式和随机卡池。

| 版本 | level | 道中对象，按一至五面排列 | 关底对象 | 隐藏 Boss |
| --- | --- | --- | --- | --- |
| 双人 Arcade 1.5 Ultra | 102 | 128、136、140、144、152 | 160、176、192、208、216 | 243 |
| 双人 Black Label God | 103 | 128、136、140、144、152 | 160、176、192、208、216 | 248 |
| Steam 虫姬 Ultra | 104 | 空、136、144、152、128 | 176、192、208、224、240 | 248 |

Steam 使用 dat12 的五面事件索引 101526b8。第一面事件表没有单独的道中 Boss。第二面编号 195 的演出会生成 192。第三面巨型虫体按卷轴位置调度各段炮台，部件各有耐久，不显示单一总血条。第五面道中 128 的事件在 10112d9c。隐藏 Boss 可直接练习，不需要在项目里满足原作路线条件。

## 数据来源

| 模式 | 逻辑模块 | 模块 SHA-256 | 纹理 |
| --- | --- | --- | --- |
| v15 | reco_normal.xex | cf13982ed0af96769a432666604322a759e4247a46e40259c575036925e38fcf | media/Rom/cg_v154.bin |
| black | kiniro_normal.xex | 8d1df7da086e7ce36e804cef43bf5afadaa5e66f7196a54bb2757be535c3681c | cg_black.bin |
| steam | dat12.bin | 0ed093036f17384c8e0e6f4b3ba96979bdd4c20db268f19cb1375c0042098afb | default.exe 的纹理页表和 res/DISKDATA/C/h*.bin |

graph.py 从对象构造表、受弹回调、弹种表和任务入口追踪控制流。emit.py 把基本块转成 Lua 函数，export.py 导出相应只读表，textures.py 按原作分图定义生成纹理页。运行时通过 LuaJIT FFI 在每场独立的工作区执行转换结果，按当前玩家位置、随机状态和实时伤害推进。运行包不读取原作目录、模拟器、MAME 录像或采样轨迹。新战斗的发弹逻辑仍保留寄存器和偏移寻址，不是逐段手写的弹幕脚本。

- mod/GAME/cave/catalog.lua 管理练习入口。已有 1.5 五面关底继续由 mod/GAME/futari15.lua 和原有的三管控制器负责。
- mod/GAME/cave.lua 负责 LuaSTG Boss、受弹部件、敌弹对象、图像与退出清理。model.lua 对接调度、碰撞登记和原作命中回调。scroll.lua 只推进练习所需的 Steam 卷轴和入场事件。
- slow.lua 将处理落接入宿主 timeslow。双人版按版本和场次使用处理落权重以及弹池、绘制和消弹计数，原三管用在场弹及布局数量。Steam 按原作分图的 32 像素纹理块计费，由 100862c0 的各面分支求等待帧数。未重建原作背景、道具、全部消弹特效和计分负载，处理落起止帧会有偏差。
- 原作外围服务由练习场替代或只记录调用次数。原作自机、音效、计分、完整过场和杂兵不在本次移植范围。Steam 第一面本体脚本会请求 2483 至 2492，分图登记函数在 1003936e 从 2482 跳到 2493，未找到其余登记来源，暂时不画这 16 个编号。第四面道中 348b 至 348d 则取自第 327 页背景图集。

## 导出与检查

使用 Python 3、Capstone、NumPy、Pillow、pefile 和 Unicorn。纹理解包需要把 unpack.c 编译成同架构动态库。Xbox 导出读取已加载对应模块的独立 Xenia 调试会话，会话目录下的 pid 记录该目录 xenia.exe 的进程号。使用前核对上表中的模块版本。Steam 直接读取本机游戏文件。省略 --textures 只更新控制器和表。图集变化后同步核对 android/core_images.json 中的弹图页。

```powershell
python -B -m tools.cave.export v15 $XboxRoot --session $RecoSession --textures $UnpackDll
python -B -m tools.cave.export black $XboxRoot --session $KiniroSession --textures $UnpackDll
python -B -m tools.cave.export steam $SteamRoot --textures $UnpackDll
luajit tools/cave/check.lua
luajit tools/futari15/check.lua
python -B tools/cave/native.py v15_160 black_248 steam_176 spell-steam_152
python -B tools/futari15/native.py
```

check.lua 默认检查所有新增战斗，以固定种子、移动目标和定期注入的伤害检查发弹、受弹和结算。可传入键名、逻辑帧上限和开始注入伤害的帧。指定上限时只检查该窗口，不要求结算。输出依次为战斗键、帧数、最大本体绘制数、最大判定框数、峰值弹数、是否绘制敌弹、注入次数、最大等待倍率、未登记图号数量、结束标记和异常信息。CAVE_DETAIL 可列出未登记图号及外围调用。

native.py 在 windows/build 下创建隔离目录。键名加 spell- 前缀可检查符卡练习，默认检查窗口为前 870 帧。它验证练习启动、录像入口识别和实际绘制，不能据此判断长演出后是否完成整战，也不能替代原作逐帧对照。
