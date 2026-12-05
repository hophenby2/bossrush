# 主菜单标题图

正式素材为 `THlib/UI/title.png`，保留透明 RGBA；内置 `image_gen` 按旧版标题图编辑生成。原图可从提交 `93438572` 读取，原始生成结果保留在工具的生成目录，游戏仅依赖仓库内的正式素材。

新图原尺寸为 1821×864。菜单按旧画布的 564 像素宽度等比显示，竖屏在相同倍率上再乘 0.7。原路径已登记在 `android/core_images.json`，继续使用核心无损策略。

生成提示词如下：

```text
Use case: text-localization. Edit target: the supplied transparent raster game-title logo, currently reading TouHou on the top line and Boss Rush on the bottom. Produce a replacement production game-menu logo reading exactly "TouHou" on the first line and "Collection" on the second line. Replace Boss Rush with Collection; keep the upper TouHou wording and its distinct mixed-case tall serif treatment. Match the reference's specific style very closely: luminous ivory-white letter faces, dark brown inner bevel edges, very deep angular 3D extrusion stepping upward/right in vivid red at the left, orange above and gold/yellow at the right, hard dark drop shadows, an oversized red left T stem and a long golden underline under the bottom line. Collection must be one complete correctly spelled word: C o l l e c t i o n, with a large capital C and lower-case remaining letters in the same heavy elegant serif type; fit the word to the same overall width as the original lower line. Keep a compact wide two-line wordmark, approximately 2.1:1 overall canvas aspect ratio, closely matching the reference canvas 564 by 268 pixels and its padding, straight front-facing view. Preserve real transparent alpha around the wordmark and between letters; no solid rectangular background, no checkerboard printed into pixels. Preserve the red/orange/gold palette, dimensionality, underline, crisp small-size legibility, and composition. No extra slogans, icons, frames, new decorative motifs or additional wording. The only intended visible change is that the old lower wording Boss Rush becomes Collection.
```

## 战斗HUD底图

`THlib/UI/ui_bg.png` 同样使用内置 `image_gen` 编辑：把原底图中的 Bossrush 水印改为 Collection，保留暗蓝、青绿、紫色皱褶金属纹理和低对比衬线字。正式图为1672×941，绘制时按实际纹理尺寸映射到960×540逻辑画布，不依赖生成图的固定分辨率。

原始生成文件保留于工具目录 `exec-12c49d62-5528-4283-a3ff-5329206d3933.png`；运行时仅引用仓库内正式素材。生成提示词：

```text
Use case: text-localization. Edit target: the supplied 1920x1080 game HUD background image. Replace the embedded dark grey words 'touhou bossrush' with exactly 'touhou collection' (TOUHOU COLLECTION is also acceptable in the existing typography). Keep the top Touhou word, replace only the lower Bossrush word with Collection. Preserve the current placement and large low-contrast serif lettering, perspective, dark navy/teal/purple crinkled metallic texture, black vignette, dimensions and wide 16:9 composition. The title is a subtle background watermark, not a bright foreground logo. Do not add any text, icons or extra decoration; do not change other parts of the image.
```
