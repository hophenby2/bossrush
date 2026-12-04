# 精灵图集合并

使用用户指定的 [lyonDan/PyTexturePacker](https://github.com/lyonDan/PyTexturePacker)，发行包名为`pytexturepacker-xxl`，导入名仍为`PyTexturePacker`。固定版本0.1.7及提交`fcbcc7f6242127e1346bf15db5badaf923e3e974`，见`texture_packer.lock.json`与`requirements-assets.txt`。构建会核对安装来源的Git提交，并将身份写入报告；切换提交会使图集缓存失效。旧环境先卸载PyPI的`PyTexturePacker`，再安装新依赖，避免两个发行包共享同一导入目录。

Mac 与 Android 构建默认开启，`--no-texture-atlases` 可关闭。只改变入包副本与纹理绑定，源素材、碰撞、动画和游戏时间轴保持原样。

```sh
python3 android/build.py --compression-profile 500mb --package-only
python3 macos/build.py --update-assets
```

## 哪些图片合并

`tools/atlas_usage.lua` 从真实机体、敌机、子弹、动画关键帧与 Prefab 数据提取依赖，并登记已核对的加载器和资源池；`android/atlas_usage.json` 保存结果及来源 SHA-256。当前范围为原生精灵、雪莲华的机体和 Boss 身体动画、弹雾与子弹特效，共 1106 个逻辑图片。其他目录不因文件名相似而自动加入。

`android/atlas_policy.py` 在入包去重后按唯一物理纹理分组：

- 必须是同一资源池、同一种已审核加载方式，尺寸须能放入扣除边距后的 1014×1014 区域。某个物理文件被未经审核的逻辑路径共用时，整张保留散图。
- 优先合并同一机体、敌机、Prefab 或动画中共同使用的图；共同生命周期的交并比至少为 0.5。
- 实战记录中的同渲染状态相邻绘制次数作为权重。静态重合度不足时，只有实际相邻且至少 80% 的较少出现场景也是另一张图的出现场景 才可分组。
- 一个组必须始终保留共同生命周期或共同实战场景，防止一个共享特效把互不相关的角色串成一页。每组至少 4 张物理图片；有实际相邻绘制证据的组合允许 2 张起，带间隔的矩形面积不超过 720 Ki 像素。
- 重复 UV、曲激光、原生粒子纹理、模型 UV、自定义采样器、越界取样或跨资源池的图片不参与合并。背景、立绘、字体和 3D 网格不在当前审核范围。

静态清单来源变化后必须重新生成，否则构建保留散图并在报告中记录 `stale-evidence`。运行记录的来源哈希不匹配时，忽略旧邻接权重，仍使用有效的静态依赖。

## 如何布局与验收

最大页面 1024×1024，禁用旋转和裁边，挤出 2 像素、间隔 2 像素。先用矩形模拟多种画布宽度，选取占用面积较小的 MaxRects 布局，再实际读图编码，裁掉页尾空白；单页放不下时允许多页。

每组同时满足以下条件才采用：纹理数减少、实际 ZIP 载荷减少、页面 RGBA 总面积最多增加 200%（合并后不超过原来的 3 倍）。否则保留原散图。PNG 和无损 WebP 按载荷选择较小者，逐图检查裁回后的 RGBA，整页编码后再次比较 RGBA，包括完全透明像素下的 RGB。核心贴图仍遵守 `core_images.json` 的无损规则。

构建报告 `build/texture-atlases.json` 逐组记录共同依赖、实际邻接次数、物理文件、页数、内存与载荷开销以及采用／拒绝原因。图集缓存以相对路径、输入内容和布局版本计算，移动源码目录不会使缓存失效。

当前版本的 JSON 矩形起点包含挤出边缘，清单坐标加 2 后才对应原始像素。输出 `asset_atlases.lua` 保存逻辑路径、页面、矩形和原尺寸；`asset_index.lua` 保留原枚举，`asset_variants.lua` 指向页面。

`android/lua/atlas_textures.lua` 在同一资源池只上传一次页面，用 `ResTexture:createWithTexture` 建立逻辑别名。`LoadImage`、`LoadAnimation`、`RenderTexture` 只偏移 UV，不重排透明对象。全局／关卡池分别计数；删除最后一个逻辑纹理才回收页面资源，已创建精灵由引擎继续持有引用。因此能减少相邻且渲染状态相同的纹理切换，不能消除着色器、混合方式或绘制顺序造成的批次边界。

## 更新依据与实战对照

```sh
python3 tools/generate_atlas_usage.py
python3 macos/build.py --update-assets --no-texture-atlases
BOSSRUSH_MAC_DATA=/tmp/bossrush-atlas-before BOSSRUSH_MAC_TEST=atlas-usage BOSSRUSH_ATLAS_TRACE=1 'macos/dist/Boss Rush HD.app/Contents/MacOS/BossRushHD'
python3 tools/generate_atlas_usage.py --trace /tmp/bossrush-atlas-before/bossrush/User/atlas-usage-trace.json

python3 android/tests/check_texture_atlas.py
luajit tools/check_texture_atlases.lua
```

`atlas-usage` 使用固定种子 27319，在混沌模式跑 30 张跨作品卡的固定窗口，自机持续射击，记录实际 draw call、逻辑／绘制耗时和截图。覆盖可用作品的 1／4／6 面及 Like Dreamer；每卡 600 个逻辑帧后主动切卡。它用于纹理分组与画面对照，不是每张卡全程性能结论。

正式性能 A/B 应关闭 `BOSSRUSH_ATLAS_TRACE`，分别构建开／关图集客户端，并使用独立数据目录。追踪仅在桌面诊断开关开启时安装包装，正常运行没有追踪开销。Mac 数据不能代替 Android 真机帧率结论。
