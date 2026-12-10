# 七张样例的本地交互图

当前求解方法见[`WEIGHTED_REGIONS.zh-CN.md`](../threat_v2/WEIGHTED_REGIONS.zh-CN.md)。候选对象是二维连通安全区，面积、移动、操作、输出、弹速与密度使用同一综合代价。旧试验的截面宽度与逐级比较不再用于当前在线选择。

每张HTML内嵌同一次运行的实际自机坐标、弹场、必要操作、原贴图及15/60/120帧安全区，不依赖HTTP服务或部署。图上的安全区来自求解器直接导出的预测栅格；展示端不重新推算。快照帧、内核指纹、原版或移植宿主来源均在页面中标明。

三档区域表示从该快照起原地停留时的预测自由区；移动路径使用随输入路径对齐的二维自由域。运动中的点不在某档原地停留区内，并不能单独证明路径碰撞。真实碰撞仍独立逐帧核对。

播放器沿用逐帧切换、播放、事件跳转、峰值2秒、全程路线及局部视角，另可切换安全区档位。地址片段保存当前帧与视角，本地存储只记查看偏好。每次新算法生成`versions/<内核SHA-256前16位>/`，总入口更新相应卡名的链接，旧版页面保留为对照，不用另一轮数据冒充原页面。

## 数据范围

本轮轻量结果见[`weighted_regions_20261210.json`](weighted_regions_20261210.json)，包含完整时限的峰值分数、原版闭环、验证结果和本地持久归档位置。七张样例通过物理检查；荷取接近零及红色幻想乡与二百十日接近的体感评分目标仍未全部达到，结果中明确保留未通过标记。

七张移植宿主样例均检查完整时限，采用采样自机和真实方向键反馈，不等同于原版击破。评分采用必要操作的峰值1秒与2秒窗口，主评分为峰值2秒，不使用整卡时间平均。

| 条目 | 完整宿主帧 | 登记键 |
| --- | ---: | ---: |
| 灭罪「正直者之死」 | 4203 | 2900043 |
| 妹红关底八非 | 3603 | 2900048 |
| 「红色幻想乡」（Lunatic） | 8403 | 3000005 |
| 「风神之神德」 | 9003 | 3300001 |
| 荷取关底一非 | 3603 | 3300003 |
| 风神「二百十日」 | 3603 | 3300013 |
| 「无双风神」 | 1083 | 3300015 |

原版神德、无双、荷取另作闭环对照，实际发弹、自机狙、移动、碰撞与伤害都由原版更新。无双允许显式设置一次版边初始位置`(184,-208)`，此后只输入按键。TH10四面从三面连续播放以规避原版录像起播问题；其他面不套用这项限制。原版选段不混入完整时限评分表。

零碰撞只证明物理可执行，不能单独证明走法自然或真人难度排序已经校准。用户指出的窄缝、过大横拉与旧版本差异，都须在对应内核的数据中检查。

## 保存方式

- 远端可用的最后一轮完整展示数据保存在[`docs/route-gallery/latest/`](../../docs/route-gallery/latest/)，使用相对路径分块脚本；拉取后直接打开`index.html`。完整ZIP与校验说明见[交付入口](../../docs/route-gallery/README.md)。该目录只含最后一轮，不包含历史HTML。
- 本地HTML集合保存可独立打开的交互页、同版评分表及清单，不加载远端资源。
- 项目Git保存求解器、采样与导出工具、方法说明、轻量结果汇总和浏览器所需的最后一轮展示数据；原始逐帧几何另行归档。
- 完整原始归档保存在本机持久目录，包含源码快照、逐帧观测、坐标、指令、事件、区域及验证记录。归档清单逐文件登记SHA-256；APFS同卷复制使用独立文件身份，不依赖临时文件继续存在。原版exe、DAT、用户录像和存档不复制进交付归档。

## 同次运行的复现流程

```sh
python3 tools/threat_v2/run_refuge.py --run-dir /path/new-run \
  --keys 2900043,2900048,3000005,3300001,3300003,3300013,3300015 \
  --batch-size 1 --workers 3 --diagnostic --start-area=0,-208 \
  --start-area-for 3300015:184,-208 --record-view
python3 tools/threat_v2/score_refuge.py --run-dir /path/new-run \
  --out /path/new-run/results.json --report /path/new-run/report.md
python3 tools/threat_v2/finalize_recorded_view.py --base-run /path/new-run \
  --out-dir /path/new-view
python3 tools/native_replay/update_local_gallery.py --gallery /path/local-html \
  --mac-view /path/new-view --native-run /path/shintoku-native \
  --native-extra /path/musou-native --native-extra /path/nitori-native \
  --stylesheet /path/visualize/assets/visualize.css
python3 tools/native_replay/archive_route_gallery.py --mac-run /path/new-run \
  --mac-view /path/new-view --out-dir /path/durable-raw \
  --native-run /path/shintoku-native --native-run /path/musou-native \
  --native-run /path/nitori-native --validation /path/validation
```

`--kernel-source`可指定独立源码快照；实际编译字节与指纹保存在运行目录中。生成展示时逐帧核对观测头部坐标、正式路线和执行反馈，不为画图再求解另一条路线。原版与移植记录必须来自同一内核，否则导出器拒绝混用。

早期结果保留在[`route_gallery_20261210.json`](route_gallery_20261210.json)及[`nonlinear_room_20261210.json`](nonlinear_room_20261210.json)，只作历史记录，不作为当前内核的验证依据。
