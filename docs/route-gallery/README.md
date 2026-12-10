# 最后一轮走法交互图

打开 [`latest/index.html`](latest/index.html) 查看七张完整时限与三条原版闭环记录。远端拉取后可直接用浏览器打开这个文件；同目录 `data/` 包含实际走位、弹场、原贴图和15/60/120帧分级安全区，不需要原作文件或本机临时目录。

可下载[最后一轮完整包](https://github.com/hophenby2/bossrush/releases/download/refuge-routes-20261210-a5a18fcf/refuge-routes-latest.zip)，解压后打开 `index.html`。GitHub源码预览不执行HTML脚本，需先拉取源码或下载完整包。整个 `latest/` 目录也可直接交给静态HTTP服务。

本目录只保存最后一轮内核 `a5a18fcf94a16e9d` 的10条记录。安全区按原游程无损编码，每次只解码当前快照；外部脚本使用相对路径，无需 `fetch`、CDN或插件。数据按8MiB内容分块，避免将大页面作为单个Git文件保存。`latest/manifest.json` 登记所有文件、数据内容和来源HTML的SHA-256。

原始逐帧几何仍独立归档；本目录保存浏览器所需的全部展示数据。物理可执行性与体感评分校准状态见 [`latest/results.json`](latest/results.json)。

## 重新导出与校验

导出器只读取指定轮次，不重新求解路线。输出目录必须不存在，避免混入旧文件。

```sh
python3 tools/native_replay/package_latest_gallery.py \
  --source /path/to/final-gallery-version \
  --out /path/to/new-latest \
  --zip tools/native_replay/dist/refuge-routes-latest.zip

python3 tools/native_replay/package_latest_gallery.py \
  --out docs/route-gallery/latest --verify-only
```

打包时逐快照往返核对所有安全区区间，随后核对全部路线、贴图、弹场及区域的内容指纹。ZIP在本地 `tools/native_replay/dist/` 生成，不重复提交进Git；下载包与源码中的 `latest/` 为同一份内容。
