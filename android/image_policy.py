"""只登记核心贴图；未登记的新增图片默认允许按非核心策略压缩。"""
from pathlib import PurePosixPath
from pathlib import Path
import json
import re

CORE_IMAGES=frozenset(json.loads(Path(__file__).with_name('core_images.json').read_text(encoding='utf-8')))


def is_core_image(path):
    name=str(PurePosixPath(str(path).replace('\\', '/')))
    return name in CORE_IMAGES or name.startswith('Resources/HSOB/') and name.endswith('.png')

def noncore_category(path):
    path = str(path).replace('\\', '/')
    if is_core_image(path):
        return None
    # 以下只给压缩报告和细节档位命名，不决定是否为核心。
    if path.startswith('Resources/th38/actors/'):
        return '雪莲华背景与立绘'
    if path=='Resources/ports/theis/res/ui/ui_stage_bg_16_9_1.png':
        return '祈华梦场外界面背景'
    if path.startswith('Resources/th43/performer/'):
        return '栖霞园开符立绘与界面演出'
    if path.startswith('Resources/th43/boss/Sonia/red_moon/'):
        return '栖霞园旧月亮背景序列'
    if path.startswith('Resources/th39/5bg-'):
        return '永夜篇五面场景纹理'
    if path in {'THlib/UI/loading.png', 'THlib/UI/ui_bg.png', 'THlib/UI/ui_bg2.png', 'THlib/UI/menu_bg.png',
                'THlib/UI/menu_bg2.png', 'THlib/UI/menu_bg_sub.png'} or path.startswith('Resources/UI/tech_tree/'):
        return '菜单与界面背景'
    if path.startswith('Resources/Special/') and path.endswith('_player_tachie.png'):
        return '菜单角色立绘'
    if re.fullmatch(r'mod/GAME/stage_pic(?:29|30|31|32|33)\.png', path):
        return '五作关卡预览'
    if path.startswith('Resources/BossBackGround/'):
        return '符卡背景'
    if path.startswith('mod/BG/'):
        return '道中背景'
    if path.startswith('Resources/Original/') and re.match(r'(stg\d+bg|stage\d+_|world\d+_)', PurePosixPath(path).name):
        return '原作场景纹理'
    if path.startswith((
        'Resources/th37/scene/', 'Resources/th37/media/',
        'Resources/th38/background/', 'Resources/th38/media/',
        'Resources/th39/scene/', 'Resources/th39/media/',
        'Resources/th40/Background/', 'Resources/th40/scene/', 'Resources/th43/background/',
        'Resources/ports/theis/res/background/',
        'Resources/ports/dreamer/res/likedreamer/optimized/background/',
    )):
        return '同人作品场景纹理'
    if path.startswith('Resources/th43/boss/') and (
        re.fullmatch(r'scbg\d*\.png', PurePosixPath(path).name) or '/bgch/' in path
    ):
        return '栖霞园符卡背景'
    if path == 'mod/th16AEX.png':
        return '旧入口预览'
    return '其他非核心贴图'
