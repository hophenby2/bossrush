# 可选的原生精灵图集

使用[PyTexturePacker 1.2.0](https://github.com/wo1fsea/PyTexturePacker)，默认开启；通过`--no-texture-atlases`关闭。构建依赖登记在`requirements-assets.txt`。本功能只改变入包资源及纹理绑定，原始PNG、符卡数据和游戏时间轴保持原样。

```sh
python3 android/build.py --compression-profile 500mb --package-only --texture-atlases
python3 macos/build.py --update-assets --texture-atlases
```

目前只合并`Resources/native_players/source/`中不超过512×512的精灵，按同一原始素材/动画分组。直接使用原生UV的曲激光、重复采样的自机光束、被其他目录共用的物理图片、单组不足4张的图片保留独立文件。背景、字体、3D网格及其他作品贴图尚未纳入；不要直接扩大目录范围。

图集最大1024×1024，禁用旋转、裁边和Alpha染色，挤出2像素防止插值串色，并裁掉页面末尾空白。PNG与无损WebP按实际ZIP载荷选择较小者，不再对图集进行有损压缩。只有压缩载荷下降的组才启用。每个输入矩形和编码后的整页均比较RGBA字节，含完全透明像素下的RGB。

PyTexturePacker 1.2的JSON矩形起点包含挤出边缘，清单坐标加2后才对应原始像素。输出`asset_atlases.lua`保存原文件名、页面、矩形及原始尺寸；`asset_index.lua`保留原文件枚举，`asset_variants.lua`指向真实页面。图集缓存按相对文件名、内容及编码版本计算，不随源码工作目录变化而失效。

`atlas_textures.lua`在同一资源池只上传一次页面，用`ResTexture:createWithTexture`创建共享GPU纹理的逻辑资源。`LoadImage`、`LoadAnimation`及`RenderTexture`只增加UV偏移；原尺寸、中心、缩放、旋转、碰撞和动画参数保留。全局/关卡池的同名逻辑资源分开管理；删除最后一个逻辑纹理后移除页面资源，已创建精灵由引擎继续持有纹理引用。整池清除会重置引用计数。

专项检查：

```sh
python3 android/tests/check_texture_atlas.py
luajit tools/check_texture_atlases.lua
```

原生对照使用`BOSSRUSH_MAC_TEST=texture-atlas`，通过正式Mac构建流程分别生成关闭/开启图集的客户端，并为两次运行指定独立`BOSSRUSH_MAC_DATA`。每次重建相同803个逻辑纹理、精灵和动画，共测3轮，记录实际解码/上传/创建总耗时、不同GPU纹理数和RGBA显存估算；这不是整局帧率或安卓真机加载测试。

2026-12-04首批数据：Android 627个逻辑图片的597个物理文件合并为65页，实际APK减少901,520字节（约0.86MiB），3924张核心贴图RGBA一致。Mac批量加载中位数524.54→487.72毫秒，GPU纹理803→165，显存估算增加12.80MiB。旋转、翻转、非居中原点、动画与纹理四边形的对照截图共354像素有1色阶差异，其余像素一致；无几何或裁图差异。雪莲华原作魔理沙B的450帧射击场景通过。默认启用上述已核对范围，保留关闭开关；其他素材仍沿用散图。

同一原生受控场景绘制128个对象和一次清屏：draw call 129→44，顶点计数均为774。两种配置各3轮、63个采样帧均一致；未改变透明对象绘制顺序。
