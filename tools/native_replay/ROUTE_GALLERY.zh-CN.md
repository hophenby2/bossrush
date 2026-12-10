# 七张样例的交互图与保存方式

2026-12-10以同一内核`eac666c8d151d72ae61b3414611fb144280ffe4d9ba01604ca70e5c8fec5d6fd`重新运行七张移植宿主闭环，共33,501帧。七张都自然结束完整时限，原生与几何接触、站位容错失效、反应不足、非法位移均为0。完整弹场另作补录，实际位置和方向键指令与基准逐帧相同。没有更换发弹参数、难度评分公式或读取实际未来轨迹。

| 条目 | 完整宿主帧 |
| --- | ---: |
| 灭罪「正直者之死」 | 4203 |
| 妹红关底八非 | 3603 |
| 「红色幻想乡」（Lunatic） | 8403 |
| 「风神之神德」 | 9003 |
| 荷取关底一非 | 3603 |
| 风神「二百十日」 | 3603 |
| 「无双风神」 | 1083 |

移植宿主采用采样用自机，检查完整时限的避弹与输入反馈，不等同于原版实际击破。网页中另外保留上一轮同一内核已经完成的神德、无双、荷取三张原版闭环，共10条交互记录。默认优先打开这些原版对照，旁边另有移植宿主全时限入口。无双原版明确标注`(184,-208)`版边起步。原版、移植版、初始条件和时钟口径均分别登记，不能把不同来源当成同一场运行。

额外原版二百十日只跑完原录像给出的1239帧选段；零碰撞，但结束时Boss尚余61血，因此没有作为全招完成对照或默认入口。该选段完整保存在原始归档的`diagnostics/native-typhoon-window`，不是遗漏记录；七张移植宿主的完整核验不依赖它。

## 本地HTML入口

按用户更正，正式交付方式是本地独立HTML，不再以部署站点为查看入口。目录位置登记在[`route_gallery_20261210.json`](route_gallery_20261210.json)的`local_entry`。每张文件均内嵌样式、展示数据和原贴图，不要求启动HTTP服务。此前误部署的私有版本信息仅作为历史来源保留，本轮不继续发布。

七张旧版记录的零碰撞核验只证明物理可执行；用户已指出神德T1391与红色幻想乡T1168的窄缝择位仍不合理。不能把这些记录称作已对齐真人走法。新算法试验应独立保存内核指纹和结果，不覆盖旧版证据。

每条记录有独立HTML，内嵌压缩后的展示轨迹、逐帧实际自机位置、必要操作和原贴图。页面可以保存后离线打开。浏览器地址的`#t=帧&view=full/local/bottom`保存当前视图，刷新或复制链接可还原；浏览器本地存储只记查看偏好，不保存唯一一份运行数据。上一轮通过本机HTTP预览检查了目录、每张逐帧切换、局部视角、跳转事件、刷新恢复和360宽度；内置浏览器禁止file协议，因此不把该预览检查冒充file协议浏览器实测。

显示沿用原来的“实际走位”控件。普通弹由项目正式原作ANM选择主贴图和色号，按相应原尺寸绘制；随弹道旋转的类型沿观测轨迹方向旋转。红色幻想乡的大小玉分别取原弹型，妹红八非使用原方弹。移植宿主的激光取实际长度、宽度、方向和对应贴图；原版TH10对照的激光仍显示实际判定矩形，不冒充完整光效还原。轨迹拟合只为压缩展示，误差单独登记，不送回求解器。

## 保存分层

1. **本地HTML集合**保存独立交互页、压缩展示数据及清单。每次算法修改保存新目录与内核指纹，不覆盖旧结果。无需部署或远程插件运行时。
2. **项目Git**保存求解器、采样/导出工具、轻量结果汇总及站点版本引用。图中的卡片索引与真实目录核对；荷取一非为3300003，二百十日为3300013。
3. **完整原始归档**保存逐帧观测、实际位置、指令、事件、元数据和源码快照，当前约1.16GB、229文件。位置见汇总JSON的`raw_archive`，各文件有相对路径、字节数和SHA-256。Mac的APFS同卷采用写时复制，文件身份独立，原临时文件被删除或改写不会破坏归档；不把临时目录当长期存储。

私有站点只装载查看所需数据，没有上传原版exe、DAT、用户录像或存档。完整原始归档目前保存在本机持久目录；云端保存的是可直接查看和离线重开的展示数据，不能声称完整原始观测也已云备份。

## 复现入口

```sh
python3 tools/threat_v2/run_refuge.py --run-dir /path/new-run \
  --keys 2900043,2900048,3000005,3300001,3300003,3300013,3300015 \
  --batch-size 1 --workers 2 --diagnostic --start-area=0,-208
python3 tools/threat_v2/capture_refuge_view.py --base-run /path/new-run \
  --run-dir /path/new-view --workers 2 --scene-only
python3 tools/threat_v2/build_route_collection.py --run-dir /path/new-view \
  --out-dir /path/fragments
python3 tools/native_replay/export_route_gallery.py --mac-dir /path/fragments \
  --out-dir /path/site/dist --stylesheet /path/visualize/assets/visualize.css \
  --native-run /path/shintoku-native --native-run /path/musou-native --native-run /path/nitori-native
python3 tools/native_replay/archive_route_gallery.py --mac-run /path/new-run \
  --mac-view /path/new-view --out-dir /path/durable-raw \
  --native-run /path/shintoku-native --native-run /path/musou-native --native-run /path/nitori-native
```

`export_route_gallery.py`只导出独立文件，不改变分享权限或发布。将来换内核时，导出器拒绝混入另一内核的原版记录。原始归档可恢复校验，不能用旧的零碰撞结果为另一版内核背书。本轮没有据这些运行宣布人类难度排序已经对齐。

## 后续修正：连续非线性空间惩罚

按用户要求，改空间代价函数而非提高空间的排序优先级。以游戏坐标的净宽`w`计算`P(w)=max(20/w-1,0)^4`（仅分母有数值保护）：2像素为6561，5像素为81，10像素为1，15像素约0.0123，20像素起为0。到达20像素后不继续奖励更远、更大的空地。

净宽是落点所在连通截面的两侧距离之和，不能把同一静态通道内的偏心站位误称为整个区域缩小。每帧检查水平、竖直及两条对角线中最窄的截面；落脚项在拟停留窗口内取时间平均，区分孤立弹短暂经过和持续困在小区域。路径保留原有空间负担，并计实际路程/20，避免宽路的空间惩罚归零后，远距离移动也变成零成本。真实碰撞容错仍为1，未更改弹体判定、加速度假设、难度评分公式或未来轨迹输入。

这版46项策略回归和区域专项通过。红色幻想乡的移植宿主完整运行8403帧；神德原版闭环2949帧实际击破。两张的物理接触、容错失效、反应不足、非法位移均为0，原版输入核对无差异。具体指纹与结果见[`nonlinear_room_20261210.json`](nonlinear_room_20261210.json)。其余旧图没有冒充本版重跑结果，交互图仍用于核查真人走法差距。

`update_local_gallery.py`将同版的补录与原版记录写入本地集合的`versions/<内核指纹>/`，保留旧版七张并添加相对链接；每页均为独立文件，不部署或依赖远端资源。默认显示红色幻想乡T1168与神德T1391：

```sh
python3 tools/native_replay/update_local_gallery.py --gallery /path/local-html \
  --mac-view /path/new-mac-view --native-run /path/new-native \
  --stylesheet /path/visualize/assets/visualize.css
```
