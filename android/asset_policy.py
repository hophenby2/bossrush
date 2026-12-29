"""各端共用运行资源白名单；文档、溯源清单、设计稿和开发工具不进入游戏包。"""
from pathlib import PurePosixPath
import re


DREAMER = 'Resources/ports/dreamer/res/likedreamer/'
DREAMER_BACKGROUNDS = {
    'StageBack1.png', 'StageBack1b.png', 'StageBack1c.png', 'StageBack1d.png',
    'StageBack2.png', 'Stage2Back.png', 'Stage3Back.png', 'Stage6Back.png',
    'Stage8Back1.png', 'Stage8Back2.png',
}
DREAMER_SYSTEM = {'ConfigNumber.png', 'Num_s.png', 'TextBox.png', 'TextIcon.png', 'WhiteBack.png'}
RUNTIME_SUFFIXES={'.lua','.png','.wav','.flac','.ogg','.ttf','.otf','.fnt','.psi','.hlsl','.vert','.frag'}
DIAGNOSTIC_SCRIPTS={
    'lenen_test.lua',
    'official_six.lua','official_six_test.lua','official_six_sequence_test.lua',
    'official_pc98_sequence_test.lua','official_six_war_test.lua','ssg_sequence_test.lua','ssg_test.lua','bsm_sequence_test.lua','bsm_test.lua',
    'atlas_usage_trace.lua','background_probe.lua','boss_visual_probe.lua','collision_check.lua',
    'content_check.lua','drops_check.lua','fog_check.lua','graphics_check.lua','image_probe.lua',
    'jit_constants_check.lua','performance_case.lua','performance_probe.lua','profiler.lua',
    'sequence_presentation_probe.lua',
}


def include_engine_asset(path):
    path=PurePosixPath(str(path).replace('\\','/'))
    if path.parts[0]=='src':
        if len(path.parts)>1 and path.parts[1] in {'xe','game','app','imgui','l2d','jit_test.lua'}:return False
        return path.suffix.lower() in {'.lua','.vert','.frag','.glsl'}
    # 编辑器和旧启动器的素材不会由项目的启动链加载。
    return path.as_posix() in {'res/font/WenQuanYiMicroHeiMono.ttf',
        'res/null.png','res/dummy.png','res/game/blank.png'}


def native_font_images(root):
    images = set()
    for folder in ('THlib', 'Resources', 'mod'):
        for font in (root/folder).rglob('*.fnt'):
            text = font.read_text(encoding='utf-8-sig')
            for bitmap, page in re.findall(r'(?im)^\s*Bitmap\s*=\s*([^\r\n]+)|\bfile="([^"]+)"', text):
                image = font.parent/(bitmap or page).strip().strip('"').replace('\\', '/')
                images.add(image.resolve())
    return images


def include_asset(path):
    path = str(path).replace('\\', '/')
    relative=PurePosixPath(path)
    if path in {'launch','manual'}:return True
    if path.startswith(('THlib/save/web/','THlib/net/')):return False
    if path in {'THlib/save/service.lua','THlib/save/transport.lua'}:return False
    if relative.suffix.lower() not in RUNTIME_SUFFIXES and not (
        path in {'Resources/BSM/script.bin','Resources/HSOB/script.bin','Resources/SP/script.bin'} or path.startswith('Resources/SSG/data/') and relative.suffix=='.bin'
        or
        path.startswith('Resources/ports/dreamer/res/likedreamer/text/') and relative.suffix=='.csv'
        or path in {'Resources/ports/theis/EISlib/lib/music.info','Resources/ports/theis/EISlib/lib/soundeffect.info'}
    ):return False
    if not path.startswith(DREAMER):
        return True
    relative = PurePosixPath(path[len(DREAMER):])
    folder, name = relative.parent.as_posix(), relative.name
    if folder == 'stage' and name in DREAMER_BACKGROUNDS:
        return False
    if folder == 'system' and relative.suffix == '.png':
        return name in DREAMER_SYSTEM
    if folder == 'player' and relative.suffix == '.png':
        return not name.startswith(('Pause', 'Unlock', 'StageClear'))
    if folder == 'bgm' and relative.suffix == '.ogg':
        return re.fullmatch(r'(Stage(?:[1-9]|10)|Boss[1-5])\.ogg', name) is not None
    return True
