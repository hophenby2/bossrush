# 六作原生移植工作记录

目标分支：`codex/theis-dreamer-native-sequence`。这批工作使用独立工作目录
`/Users/happyelements/origin/Boss Rush HD-native-six`，不修改正在其他分支上工作的目录。

## 当前边界

这六作尚未作为完整可玩作品登记到练习、顺序或随机入口。现有作品编号和存档索引没有调整。

| 作品 | 已落地内容 | 仍需实现 |
| --- | --- | --- |
| th11 地灵殿 | 36份ANM、20份ECL、851个子程序；共用栈/调用/时钟后端 | 对象指令、发射器/子弹/激光、Boss阶段、绘制、自机与作品系统、入口 |
| th12 星莲船 | 38份ANM、12份ECL、874个子程序；共用后端 | 本作对象指令和弹幕、自机、UFO系统、绘制与入口 |
| th16 天空璋 | 38份ANM、22份ECL、788个子程序；共用后端 | 本作对象指令和弹幕、现代ANM后端、自机、季节系统、绘制与入口 |
| th02 封魔录 | 135个资源的哈希目录、34份结构化BFNT数据 | 道中/Boss、自机、资源解码及入口；部分源文件引用固定版本的ReC98 |
| th04 幻想乡 | 290个资源的哈希目录、54份结构化数据；七面STD波次与敌机指令Lua执行器 | 敌机完整更新/伤害、弹幕、Boss、绘制、自机及入口 |
| th05 怪绮谈 | 440个资源的哈希目录、55份结构化BFNT数据 | 本作STD/敌机/Boss、自机、资源解码及入口 |

Windows三作共导出77,178条指令，逐条核对二进制中的地址、时间、长度和参数个数。
`ecl_manifest.json`、`pc98_manifest.json`及原有ANM清单保存源码提交与资源身份。
这些资料和专项检查不代表整作弹幕、自机或原生画面已通过验收。

`modern_vm.lua`实现已核对的共用表达式栈、word重解释、同步调用、局部变量、等待、跳转和难度掩码。
各作对象指令和全局变量必须由宿主明确实现，缺失时立即报错。
原图/动画数据的导出也不表示现有`OriginalANM`已经支持TH12/16全部指令。

`pc98/th04_vm.lua`使用原作1/16像素、字节角、16位回绕和数学查表。
时长N的移动/等待执行N+1次再转下一条；不能改成宿主常用的N帧任务等待。
STD波次仅在原帧号相等时派发，每次至多一个波次；中Boss活动时仍消耗被跳过的波次。

## 原始来源与HDI

源码位于`/Users/happyelements/origin/touhou-sources/`。th04检出`port/modern-64`，其他五作检出`main`。
固定提交见两份manifest；后续更新源码时必须重做受影响的对照，不能直接沿用旧验证记录。

资料缓存位于`/Users/happyelements/origin/workspace/native-six-inputs`，不进入发行包。
Windows三作来自用户指定的`/Users/happyelements/crack/thtkGUI-th20tr`，原始日文EXE哈希均匹配各仓库记录。
PC-98三作来自`/Users/happyelements/Downloads/东方旧作整合/dosbox-x/jp.hdi`。
三个目录的四个程序分别通过上游`config/targets.toml`核对，源镜像保持只读。
不导出原作配置、分数和录像到运行包。

th04官方`prepare_assets.py`只下载字体与音源支持文件；游戏数据需要用户提供。
本地`MAIN.EXE`和`幻想郷ED.DAT`匹配其输入哈希，`東方幻想.郷`的原始哈希不同：
`f971298bab7d4418573d55f5f0e8d8c2444e452ab6000ea5cdd185eb609e03f1`。
因此没有将本地镜像标成官方准备脚本验证通过，也没有修改、重签或伪造输入哈希。
现阶段直接读取镜像中的原始资料；七面STD的Lua导出/执行已对照此资料及固定上游读取器。

同名资源按原始档案隔离：`a1`、`a2`、`a3`对应manifest记录的档案顺序，
例如th04两个档案的`GAMEFT.BFT`内容不同，不能用同一个导出文件覆盖。
BFNT四位精灵保留原调色板和像素；单色字库完整保存原始字节，未借用四位解码或猜测调色板。

## 重现

在项目根目录运行，输出缓存目录必须是新目录，与来源目录相互独立。

```sh
python3 tools/official-six/import_sources.py \
  --sources /Users/happyelements/origin/touhou-sources \
  --windows-root /Users/happyelements/crack/thtkGUI-th20tr \
  --hdi /Users/happyelements/Downloads/东方旧作整合/dosbox-x/jp.hdi \
  --thtk /Users/happyelements/origin/workspace/tools/thtk/bin \
  --output /path/to/new-input-cache

python3 tools/official-six/export_ecl.py --inputs /path/to/new-input-cache
python3 tools/official-six/export_pc98.py \
  --inputs /path/to/new-input-cache \
  --sources /Users/happyelements/origin/touhou-sources \
  --thtk /Users/happyelements/origin/workspace/tools/thtk/bin

python3 tools/th3x-tests/export_original_anm.py \
  --source /Users/happyelements/crack/thtkGUI-th20tr \
  --thtk /Users/happyelements/origin/workspace/tools/thtk/bin \
  --cache /path/to/new-anm-cache --games 11,12,16 --register-core-images
```

## 已做验证

```sh
python3 -m unittest discover -s tools/official-six -p 'test_*.py'
luajit tools/official-six/check_modern_vm.lua
python3 tools/official-six/check_th04_vm.py \
  --source /Users/happyelements/origin/touhou-sources/th04 \
  --inputs /Users/happyelements/origin/workspace/native-six-inputs \
  --thtk /Users/happyelements/origin/workspace/tools/thtk/bin
```

磁盘/序列化边界9项通过。共用ECL后端检查覆盖三作的调用返回、局部变量、类型转换、
word重解释、32位整数回绕、C++负数取余、等待、跳转、难度掩码及缺失指令报错。
TH04对照直接编译固定上游的`stage_program.cpp`、`run_script`与数学/随机环源码，
逐行比较七面STD波次和每个脚本至多600帧的状态与发弹事件，总计21,359行一致。
具体范围与输出摘要见`verification-th04-vm.json`。
未做六作完整原生运行、伤害/自机验证或Android/Windows发行包验证。

## 下一步接入顺序

先补齐TH11具体对象宿主与发射器/变换后端，用原始阶段脚本驱动Boss和道中，再接资源系统、自机和界面。
以同样方法分别实现TH12、TH16的差异指令，不能仅重命名TH11的opcode。
PC-98三作保持独立的原作时钟与运动/碰撞口径，TH04现有道中后端继续接敌机更新、子弹和Boss。
每作完成后联查`content.lua`、练习/顺序目录、`stage_flow.lua`、随机卡池、原图无损清单及平台打包策略，再登记可运行入口。

代码依据[N0zoM1z0的六个重建仓库](https://github.com/N0zoM1z0)；直接改写的TH04执行器保留MIT许可，见`licenses/N0zoM1z0-MIT.txt`。
原作图像、音乐、程序和数据的权利仍属于原作者；本记录不改变其权属。
