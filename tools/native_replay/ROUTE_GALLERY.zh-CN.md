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

## 网页与离线文件

入口：[弹幕安全区与实际走位](https://danmaku-refuge-replay-lab.heroicoats128.chatgpt.site)。站点为所有者私有，项目ID为`appgprj_6b1a237e84f08191b18d0c036c1f5f99`。实际发布地址、站点源码commit及发布版本登记在[`route_gallery_20261210.json`](route_gallery_20261210.json)。同一账号可从网页版打开，无需访问这台Mac的绝对路径。

每条记录有独立HTML，内嵌压缩后的展示轨迹、逐帧实际自机位置、必要操作和原贴图。页面可以保存后离线打开。浏览器地址的`#t=帧&view=full/local/bottom`保存当前视图，刷新或复制链接可还原；浏览器本地存储只记查看偏好，不保存唯一一份运行数据。网页版的目录、每张逐帧切换、局部视角、跳转事件、刷新恢复和360宽度已实际检查。

显示沿用原来的“实际走位”控件。普通弹由项目正式原作ANM选择主贴图和色号，按相应原尺寸绘制；随弹道旋转的类型沿观测轨迹方向旋转。红色幻想乡的大小玉分别取原弹型，妹红八非使用原方弹。移植宿主的激光取实际长度、宽度、方向和对应贴图；原版TH10对照的激光仍显示实际判定矩形，不冒充完整光效还原。轨迹拟合只为压缩展示，误差单独登记，不送回求解器。

## 保存分层

1. **私有站点版本**保存约20MB的独立交互页、压缩展示数据及清单。站点源码commit固定对应发布版本，后续算法修改应建立新版本，不覆盖旧结果的来源说明。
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

`export_route_gallery.py`只导出站点文件，不自行改变分享权限或发布。托管项目的`.openai/hosting.json`固定站点ID，按Sites工作流保存并发布对应源码commit。将来换内核时，导出器拒绝混入另一内核的原版记录。原始归档可恢复校验，不能用旧的零碰撞结果为另一版内核背书。本轮没有据这些运行宣布人类难度排序已经对齐。
