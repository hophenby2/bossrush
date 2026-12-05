"""发行白名单必须剔除资料与工具，保留真正参与加载的格式。"""
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from asset_policy import include_asset,include_engine_asset,DIAGNOSTIC_SCRIPTS

for path in ['THlib/UI/loading.README.zh-CN.md','Resources/UI/tech_tree/sources.json',
             'mod/GAME/th38/source_manifest.json','THlib/UI/font/NotoSansCJK-LICENSE.txt',
             'Resources/UI/tech_tree/frame_big.svg','relay/server.cjs','Update.txt',
             'THlib/save/web/vendor/jsQR.js','THlib/net/session.lua']:
    assert not include_asset(path),path
for path in ['core.lua','launch','manual','THlib/UI/font/score_new.fnt','THlib/player/graze.psi',
             'Resources/ports/theis/EISlib/lib/music.info',
             'Resources/ports/dreamer/res/likedreamer/text/text03.csv','shader/xna_cutout.hlsl',
             'mod/GAME/th37/xna_cutout.frag','THlib/save/resume.lua']:
    assert include_asset(path),path
for path in ['src/core/respool.lua','src/shader/ColorAdd.frag','res/font/WenQuanYiMicroHeiMono.ttf','res/dummy.png']:
    assert include_engine_asset(path),path
for path in ['res/creator/Scene/launcher.ccreator','res/xe/tool/pack.svg','res/ui/CheckBox/white_check.png','src/shader/default.fx',
             'src/xe/init.lua','src/game/Enemy.lua','src/imgui/init.lua','src/jit_test.lua']:
    assert not include_engine_asset(path),path
assert 'performance_probe.lua' in DIAGNOSTIC_SCRIPTS and 'main.lua' not in DIAGNOSTIC_SCRIPTS
print('运行包白名单、开发资料排除、源字体/粒子/翻译数据保留及诊断脚本分类通过')
