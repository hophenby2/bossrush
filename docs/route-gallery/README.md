# 最后一轮走法交互图

打开 [`latest/index.html`](latest/index.html) 查看七张完整时限与三条原版闭环记录。远端拉取后可直接用浏览器打开这个文件；同目录 `data/` 包含实际走位、弹场、原贴图和15/60/120帧分级安全区，不需要原作文件或本机临时目录。

GitHub源码预览不执行HTML脚本；拉取仓库后，用浏览器打开本目录的`latest/index.html`即可。整个`latest/`目录也可直接交给静态HTTP服务。

当前走法按已见子弹的速度与方向取`a=0`，方向误差为±1°的小梯形。移动与等待基于安全区和连接通道的有效时间窗，共用面积、路程、输入、输出与来弹通量的加权代价；窄口后的空地不计入当前可用面积。页面解码同次运行保存的安全区，不重新求解走法。

本目录只保存最后一轮内核 `af55f1fe45b73c88` 的10条记录。安全区按原游程无损编码，每次只解码当前快照；外部脚本使用相对路径，无需 `fetch`、CDN或插件。数据按8MiB内容分块，分块文件名包含数据指纹，更新后使用新的缓存地址。`latest/manifest.json` 登记所有文件、数据内容和来源HTML的SHA-256。

原始逐帧几何仍独立归档；本目录保存浏览器所需的全部展示数据。物理可执行性与体感评分校准状态见 [`latest/results.json`](latest/results.json)。

## 重新导出与校验

导出器只读取指定轮次，不重新求解路线。输出目录必须不存在，避免混入旧文件。

```sh
python3 tools/native_replay/package_latest_gallery.py \
  --source /path/to/final-gallery-version \
  --summary tools/native_replay/direct_room_regions_20261211.json \
  --out /path/to/new-latest

python3 tools/native_replay/package_latest_gallery.py \
  --out docs/route-gallery/latest --verify-only
```

导出时逐快照往返核对所有安全区区间，随后核对全部路线、贴图、弹场及区域的内容指纹。最新记录及所有HTML数据直接提交在`latest/`目录中。
