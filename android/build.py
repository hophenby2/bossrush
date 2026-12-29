#!/usr/bin/env python3
"""固定引擎版本，交叉编译并生成可侧载的安卓 APK；默认 ARM64，可选 x86_64 诊断。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import zipfile
import wave
import re
import struct
import zlib
from asset_policy import include_asset, native_font_images, include_engine_asset, DIAGNOSTIC_SCRIPTS
from apk_signing import load_identity, verify_certificate, PASSWORD_ENV

ROOT = Path(__file__).resolve().parent
GAME = ROOT.parent
CACHE = ROOT / '.cache'
BUILD = ROOT / 'build'
LOCK = json.loads((ROOT / 'engine.lock.json').read_text(encoding='utf-8'))
ABI = LOCK['abi']
DIST = ROOT / 'dist'
ENGINE = CACHE / 'LuaSTG-x'
NATIVE = BUILD / 'native-gfx'
OPTIMIZE_ASSETS = False
LOSSY_IMAGES = False
COMPRESS_AUDIO = False
OPTIMIZE_FONTS = False
TRANSPARENT_WEBP = False
COMPACT_MUSIC = False
COMPRESSION_PROFILE = None
TEXTURE_ATLASES = True
INCLUDE_DIAGNOSTICS = True  # 作为Mac资源模块调用时保留诊断能力；安卓发行入口默认关闭。
PROFILES = {
    '1gb': {'max_bytes':1000000000,'image_psnr':36,'image_qualities':(85,90,95),
            'music_compression':.95,'music_min_bitrate':80000,'sound_compression':.2},
    '750mb': {'max_bytes':750000000,'image_psnr':32,'image_qualities':(40,50,60,70,80,90,95),
              'music_compression':1.0,'music_min_bitrate':56000,'sound_compression':.5},
    # 500MB 档按 500 MiB 验收，保留现有包名与压缩参数。
    '500mb': {'max_bytes':500*1024*1024,'image_psnr':24,'image_qualities':(5,10,20,30,40,50,60,75,85,95),
              'music_compression':1.0,'music_min_bitrate':0,'music_sample_rate':11025,'music_mono':True,
              'music_bitrate_kbps':12,
              'sound_compression':1.0},
}
sys.path.insert(0, str(ROOT.parent / 'tools'))
from release_version import game_version


def prepare_manifest():
    """显示版本来自UI.lua；versionCode保留清单中的安装升级序号。"""
    source = (ROOT / 'AndroidManifest.xml').read_text(encoding='utf-8-sig')
    source, count = re.subn(r'android:versionName="[^"]*"',
                           lambda _: f'android:versionName="{game_version(GAME)}"', source)
    assert count == 1, 'AndroidManifest.xml必须声明一个versionName'
    path = BUILD / 'AndroidManifest.xml'
    write_utf8(path, source)
    return path


def resume_fingerprint(game, include_android=True):
    """对实际入包的游戏与移植 Lua 源码生成续玩版本指纹。"""
    files = {game / 'core.lua', game / 'launch.lua'}
    for folder in ['THlib', 'mod', 'Resources/System'] + (['android'] if include_android else []):
        files.update((game / folder).rglob('*.lua'))
    parts = []
    for path in sorted(files, key=lambda item: item.relative_to(game).as_posix()):
        data = path.read_text(encoding='utf-8-sig').replace('\r\n', '\n').encode('utf-8')
        parts.append(f'{path.relative_to(game).as_posix()}:{len(data)}:{hashlib.sha256(data).hexdigest()}')
    return hashlib.sha256('\n'.join(parts).encode('utf-8')).hexdigest()


def run(*args, **kwargs):
    print('+', ' '.join(map(str, args)), flush=True)
    subprocess.run(list(map(str, args)), check=True, **kwargs)


def executable(directory, name):
    """同一打包入口兼容 Windows 的可执行文件后缀。"""
    return Path(directory) / (name + ('.exe' if os.name == 'nt' else ''))


def write_utf8(path, text):
    """生成资源固定为 UTF-8/LF，避免 Windows 改写换行和中文编码。"""
    path.write_text(text, encoding='utf-8', newline='\n')


def asset_compression(path):
    # FreeType 默认通过 AAsset_seek 流式读取；字体压缩后反复跳读会重复解压。
    # Ogg 同样需要随机访问，已有自身压缩，直接存储也避免循环播放时再套一层解压。
    # WebP直接使用自身压缩，避免AAsset读取纹理时先解一层收益很小的ZIP压缩。
    return zipfile.ZIP_STORED if path.suffix.lower() in {'.ttf', '.otf', '.ogg', '.webp'} else zipfile.ZIP_DEFLATED


def prepare_wav(source, target):
    """入包副本去掉元数据，并把高位深整数PCM转为解码器支持的16位。"""
    with wave.open(str(source), 'rb') as audio:
        params = audio.getparams()
        samples = audio.readframes(params.nframes)
    width = params.sampwidth
    if width not in (1, 2, 3, 4):
        raise ValueError(f'不支持的PCM位深：{source}（{width * 8}位）')
    if len(samples) != params.nframes * params.nchannels * width:
        raise ValueError(f'WAV采样数据不完整：{source}')
    if width > 2:
        # PCM按小端交错存储；保留每个有符号样本的高16位，不混音、不重采样。
        converted = bytearray(len(samples) // width * 2)
        converted[0::2] = samples[width - 2::width]
        converted[1::2] = samples[width - 1::width]
        samples = converted
        params = params._replace(sampwidth=2)
    with wave.open(str(target), 'wb') as audio:
        audio.setparams(params)
        audio.writeframes(samples)


def copy_tree(source, target):
    shutil.copytree(source, target, dirs_exist_ok=True,
                    ignore=shutil.ignore_patterns('.git', '.DS_Store', '*.bat'))


def copy_runtime_tree(source,target,include):
    for path in sorted(source.rglob('*')):
        if path.is_file() and include(path.relative_to(source)):
            destination=target/path.relative_to(source)
            destination.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(path,destination)


def prepare_shaders(target):
    # GFX 通过 glslang 生成 SPIR-V，再转换为设备的 GLES shader；必须显式声明位置和 uniform 块。
    for source in target.glob('*.frag'):
        text = source.read_text(encoding='utf-8')
        uniforms = re.findall(r'^uniform vec4 (\w+);$', text, re.MULTILINE)
        text = re.sub(r'^uniform vec4 \w+;\n', '', text, flags=re.MULTILINE)
        # 0/1留给顶点/片元uniform块，主画面纹理为2，Sub附加纹理textureN从3开始。
        # GFX按Vulkan规则编译；遗漏附加采样器绑定会使整个效果在启动时编译失败。
        def sampler_binding(match):
            name = match.group(1)
            if name == 'u_texture':
                binding = 2
            else:
                slot = re.fullmatch(r'texture(\d+)', name)
                if not slot:
                    raise RuntimeError(f'后处理采样器未定义绑定：{source.name}/{name}')
                binding = 3 + int(slot.group(1))
            return f'layout(binding={binding}) uniform sampler2D {name};'
        text = re.sub(r'^uniform sampler2D (\w+);$', sampler_binding, text, flags=re.MULTILINE)
        text = text.replace('varying vec2 v_texCoord;', 'layout(location=1) in highp vec2 v_texCoord;')
        text = text.replace('gl_FragColor', 'cc_FragColor').replace('texture2D(', 'texture(')
        block = 'layout(std140, binding=1) uniform FSBlock {\n' + ''.join(
            '    vec4 ' + name + ';\n' for name in uniforms) + '};\n' if uniforms else ''
        prefix = 'precision highp float;\nlayout(location=0) out vec4 cc_FragColor;\n' + block
        write_utf8(target / source.name, prefix + text)
    write_utf8(target / 'common.vert', '''precision highp float;
layout(location=0) in vec4 a_position;
layout(location=1) in vec4 a_color;
layout(location=2) in vec2 a_texCoord;
layout(std140, binding=0) uniform VSBlock { mat4 u_MVPMatrix; };
layout(location=0) out highp vec4 v_fragmentColor;
layout(location=1) out highp vec2 v_texCoord;
void main() {
    gl_Position = u_MVPMatrix * a_position;
    v_texCoord = a_texCoord;
    v_fragmentColor = a_color;
}
''')


def prepare_posteffect_shaders(target):
    """两个后端都先注入Sub采样口径，再由Android转换GLSL版本。"""
    helper = (target / 'sampling.glsl').read_text(encoding='utf-8')
    for path in target.glob('*.frag'):
        text = path.read_text(encoding='utf-8')
        text = text.replace('precision highp float;', 'precision highp float;\nprecision highp sampler2D;')
        # 此时只替换效果正文；公共采样函数保留真正的纹理读取。
        text = text.replace('texture2D(u_texture,', 'subSampleScreen(')
        if 'uniform vec4 SCREENSIZE;' not in text:
            text = text.replace('uniform sampler2D u_texture;',
                                'uniform sampler2D u_texture;\nuniform vec4 SCREENSIZE;')
        anchor = 'varying vec2 v_texCoord;'
        if anchor not in text:
            raise RuntimeError(f'后处理shader上下文不匹配：{path.name}')
        write_utf8(path, text.replace(anchor, anchor + '\n' + helper))


def prepare_engine(archive=None):
    CACHE.mkdir(exist_ok=True)
    if not (ENGINE / 'CMakeLists.txt').exists():
        archive = Path(archive) if archive else CACHE / 'engine.zip'
        if not archive.exists():
            run('curl', '-fL', '--retry', '3', '-o', archive, LOCK['url'])
        digest = hashlib.file_digest(archive.open('rb'), 'sha256').hexdigest()
        if digest != LOCK['sha256']:
            raise RuntimeError('引擎压缩包 SHA-256 不匹配，请删除后重新下载')
        with zipfile.ZipFile(archive) as z:
            for name in z.namelist():
                if '..' in Path(name).parts or Path(name).is_absolute():
                    raise RuntimeError('压缩包路径非法')
            z.extractall(ENGINE)
    # 对固定版本施加最小构建修复，补丁检查原文防止版本漂移。
    patcher = ROOT / 'patch_engine.py'
    if patcher.exists():
        run(sys.executable, patcher, ENGINE)


def prepare_sprite_shaders(target):
    """Sub v0.21.129的顶点色与逐像素雾效；两平台共用相同公式。"""
    path = target / 'ColorAdd.frag'
    text = path.read_text(encoding='utf-8')
    for output in ('cc_FragColor', 'gl_FragColor'):
        before = f'{output}.rgb = v_fragmentColor.rgb + tex.rgb;'
        after = f'{output}.rgb = min(v_fragmentColor.rgb + tex.rgb, vec3(1.0));'
        if after in text:
            continue
        if text.count(before) != 1:
            raise RuntimeError(f'加色shader上下文不匹配：ColorAdd.frag/{output}')
        text = text.replace(before, after)
    write_utf8(path, text)
    for filename in ('ColorAdd.frag', 'ColorMulti.frag', 'Common.vert'):
        path = target / filename
        text = re.sub(r'\b(?:lowp|mediump)\b', 'highp', path.read_text(encoding='utf-8'))
        if filename.endswith('.frag'):
            text = text.replace('precision highp float;', 'precision highp float;\nprecision highp sampler2D;')
        write_utf8(path, text)
    vertex = (ROOT / 'sprite_shaders' / 'fog.vert').read_text(encoding='utf-8')
    fragment = (ROOT / 'sprite_shaders' / 'fog.frag').read_text(encoding='utf-8')
    for filename in ('Fog_Liner.vert', 'Fog_Exp1.vert', 'Fog_Exp2.vert'):
        write_utf8(target / filename, vertex)
    write_utf8(target / 'ColorMulti_Fog.frag', fragment)
    write_utf8(target / 'ColorAdd_Fog.frag', fragment.replace('#define SUB_COLOR_ADD 0', '#define SUB_COLOR_ADD 1'))
    write_utf8(target / 'ColorMulti_Screen.frag', fragment.replace('#define SUB_SCREEN 0', '#define SUB_SCREEN 1'))


def prepare_assets():
    assets = BUILD / 'assets'
    if assets.exists():
        shutil.rmtree(assets)
    assets.mkdir(parents=True, exist_ok=True)
    copy_runtime_tree(ENGINE/'src',assets/'src',lambda p:include_engine_asset('src/'+p.as_posix()))
    # 只修改入包资源，不依赖手动改过的引擎缓存，也不需要重编译原生库。
    prepare_sprite_shaders(assets / 'src' / 'shader')
    copy_runtime_tree(ENGINE/'res',assets/'res',lambda p:include_engine_asset('res/'+p.as_posix()))
    destination = assets / 'game'
    destination.mkdir(exist_ok=True)
    paths = []
    dimensions = {}
    asset_variants = {}
    optimized = {}
    audio_variants = {}
    music_variants = {}
    font_variants = {}
    font_images = native_font_images(GAME)
    if OPTIMIZE_FONTS:
        from font_optimizer import optimize_fonts
        font_paths={GAME/'THlib/UI/font/NotoSansCJKjp-Bold.otf':'game/THlib/UI/font/NotoSansCJKjp-Bold.otf',
                    ENGINE/'res/font/WenQuanYiMicroHeiMono.ttf':'res/font/WenQuanYiMicroHeiMono.ttf'}
        font_variants,records=optimize_fonts(list(font_paths),CACHE/'unicode-fonts')
        write_utf8(BUILD/'font-optimization.json',json.dumps({font_paths[p]:r for p,r in records.items()},ensure_ascii=False,indent=2)+'\n')
        for source,target in font_variants.items():
            if font_paths[source].startswith('res/'):shutil.copy2(target,assets/font_paths[source])
        print(f'字体保留全部Unicode和字形像素，减少{sum(r["source_bytes"]-r["packed_bytes"] for r in records.values() if r["converted"])/1048576:.2f} MiB',flush=True)
    if COMPRESS_AUDIO:
        from audio_optimizer import optimize_audio, optimize_music
        sources = [p for folder in ['THlib','Resources','mod'] for p in (GAME/folder).rglob('*')
                   if p.suffix.lower() in {'.wav','.flac'} and include_asset(p.relative_to(GAME))]
        profile=PROFILES.get(COMPRESSION_PROFILE,{})
        audio_variants, records = optimize_audio(sources,CACHE/'vorbis-sounds',
                                                 compression_level=profile.get('sound_compression',.2),game_root=GAME)
        write_utf8(BUILD/'audio-optimization.json',json.dumps(
            {str(p.relative_to(GAME)):r for p,r in records.items()},ensure_ascii=False,indent=2)+'\n')
        saved = sum(r['wav_zip_bytes']-r['ogg_bytes'] for r in records.values() if r['converted'])
        print(f'Ogg音效压缩：{len(audio_variants)}/{len(sources)}个，APK资源减少{saved/1048576:.2f} MiB',flush=True)
        music_sources = sorted((GAME/'Resources/ports/theis/res/music').glob('*.ogg'))
        if COMPACT_MUSIC:
            music_sources = [p for folder in ('music', 'Resources/ports/theis/res/music',
                'Resources/ports/dreamer/res/likedreamer/bgm', 'Resources/th43/music')
                for p in sorted((GAME/folder).glob('*.ogg')) if include_asset(p.relative_to(GAME))]
        options = {'compression_level': .95, 'minimum_bitrate': 80000} if COMPACT_MUSIC else {}
        if COMPRESSION_PROFILE:
            profile=PROFILES[COMPRESSION_PROFILE]
            options.update(compression_level=profile['music_compression'],minimum_bitrate=profile['music_min_bitrate'],
                           sample_rate=profile.get('music_sample_rate'),mono=profile.get('music_mono',False),
                           bitrate_kbps=profile.get('music_bitrate_kbps'))
        music_variants, records = optimize_music(music_sources, CACHE/'vorbis-music', game_root=GAME, **options)
        write_utf8(BUILD/'music-optimization.json', json.dumps(
            {str(p.relative_to(GAME)): r for p, r in records.items()}, ensure_ascii=False, indent=2)+'\n')
        saved = sum(r['source_bytes']-r['packed_bytes'] for r in records.values())
        print(f'Ogg音乐压缩：{len(music_variants)}/{len(music_sources)}首，APK资源减少{saved/1048576:.2f} MiB',flush=True)
    if OPTIMIZE_ASSETS:
        from asset_optimizer import optimize_images
        sources = [p for folder in ['THlib','Resources','mod'] for p in (GAME/folder).rglob('*.png')
                   if include_asset(p.relative_to(GAME))]
        profile=PROFILES.get(COMPRESSION_PROFILE,{})
        optimized, records = optimize_images(sources,CACHE/'lossless-images',GAME,LOSSY_IMAGES,
                                             transparent_webp=TRANSPARENT_WEBP,png_only=font_images,
                                             lossy_psnr=profile.get('image_psnr',36),
                                             lossy_qualities=profile.get('image_qualities',(85,90,95)),
                                             detail_limit=profile.get('image_detail_limit'),
                                             portrait_detail_limit=profile.get('portrait_detail_limit'),
                                             alpha_step=profile.get('image_alpha_step',1))
        report = {str(p.relative_to(GAME)):r for p,r in records.items()}
        write_utf8(BUILD/'asset-optimization.json',json.dumps(report,ensure_ascii=False,indent=2)+'\n')
        saved = sum(r['source_zip_bytes']-r['packed_zip_bytes'] for r in records.values())
        print(f'贴图优化：{len(optimized)}张，去重前APK资源减少{saved/1048576:.2f} MiB',flush=True)
    image_copies = {}
    image_duplicates = {}
    excluded = {}
    for name in ['THlib', 'Resources', 'mod', 'music', 'BadApple', 'shader',
                 'core.lua', 'launch.lua', 'manual', 'Update.txt']:
        source = GAME / name
        sources = sorted(source.rglob('*')) if source.is_dir() else [source]
        for source in sources:
            if not source.is_file() or source.name.startswith('.'):
                continue
            relative = source.relative_to(GAME)
            if not include_asset(relative) or source.suffix.lower()=='.hlsl':
                excluded[relative.as_posix()] = source.stat().st_size
                continue
            target = destination / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            if source.suffix.lower()=='.png' and OPTIMIZE_ASSETS:
                candidate = optimized.get(source,source)
                native = relative.with_suffix(candidate.suffix)
                digest = hashlib.sha256(candidate.read_bytes()).digest()
                if digest in image_copies and source not in font_images:
                    native = image_copies[digest]
                    image_duplicates[relative.as_posix()] = native.as_posix()
                else:
                    target = destination/native
                    if target.exists(): raise RuntimeError(f'优化资源路径冲突：{native}')
                    shutil.copy2(candidate,target)
                    image_copies[digest] = native
                if native != relative: asset_variants[relative.as_posix()]=native.as_posix()
            elif source in music_variants:
                shutil.copy2(music_variants[source], target)
            elif source in audio_variants:
                # 同名 WAV / FLAC 可同时存在，保留原扩展名以免转码副本互相覆盖。
                native = relative.with_suffix(relative.suffix+'.ogg')
                target = destination/native
                if target.exists(): raise RuntimeError(f'优化资源路径冲突：{native}')
                shutil.copy2(audio_variants[source],target)
                asset_variants[relative.as_posix()]=native.as_posix()
            elif source in font_variants:
                shutil.copy2(font_variants[source],target)
            elif source.suffix == '.lua':
                write_utf8(target, source.read_text(encoding='utf-8-sig'))
            elif source.suffix.lower() == '.wav':
                if not target.exists() or target.stat().st_mtime <= source.stat().st_mtime:
                    prepare_wav(source, target)
            elif not target.exists() or target.stat().st_mtime < source.stat().st_mtime:
                shutil.copy2(source, target)
            paths.append(relative.as_posix())
            if source.suffix.lower() == '.png':
                with source.open('rb') as image:
                    header = image.read(24)
                if header[:8] == b'\x89PNG\r\n\x1a\n':
                    dimensions[relative.as_posix()] = struct.unpack('>II', header[16:24])
                    if OPTIMIZE_ASSETS: dimensions[native.as_posix()]=dimensions[relative.as_posix()]
    atlas_frames={}
    if TEXTURE_ATLASES:
        from texture_atlas import prepare_atlases
        atlas_frames,atlas_report=prepare_atlases(destination,paths,asset_variants,dimensions,CACHE/'texture-atlases',GAME)
        write_utf8(BUILD/'texture-atlases.json',json.dumps(atlas_report,ensure_ascii=False,indent=2)+'\n')
        print('PyTexturePacker图集：%d个逻辑图片，%d→%d张纹理，压缩载荷减少%.2f MiB，准备%.3f秒'%(
            atlas_report['logical_images'],atlas_report['textures_before'],atlas_report['textures_after'],
            (atlas_report['zip_bytes_before']-atlas_report['zip_bytes_after'])/1048576,atlas_report['prepare_seconds']),flush=True)
    from texture_atlas import manifest as atlas_manifest
    shutil.copy2(GAME/'native/bsm/ph3/LICENSE',destination/'ph3-LICENSE.txt')
    shutil.copy2(GAME/'native/bsm/sx/LICENSE',destination/'ph3sx-LICENSE.txt')
    shutil.copy2(GAME/'native/ssg/upstream/LICENSE',destination/'SSG-LICENSE.txt')
    write_utf8(destination/'asset_atlases.lua',atlas_manifest(atlas_frames))
    write_utf8(BUILD/'asset-pruning.json', json.dumps(excluded, ensure_ascii=False, indent=2)+'\n')
    print(f'裁剪开发资料及宿主已替代资源：{len(excluded)}个', flush=True)
    if OPTIMIZE_ASSETS:
        write_utf8(BUILD/'image-deduplication.json',json.dumps(image_duplicates,ensure_ascii=False,indent=2)+'\n')
        print(f'相同图片入包去重：{len(image_duplicates)}份，逻辑名称与独立纹理资源保留',flush=True)
    # assets 无目录遍历接口，用打包清单提供确定性枚举与大小写纠正。
    seen = {}
    for path in paths:
        if path.lower() in seen:
            raise RuntimeError(f'存在大小写冲突：{path} / {seen[path.lower()]}')
        seen[path.lower()] = path
    write_utf8(destination / 'asset_index.lua', 'return ' + '{\n' + ''.join(
        '  ' + json.dumps(p, ensure_ascii=False) + ',\n' for p in paths) + '}\n')
    write_utf8(destination / 'asset_dimensions.lua', 'return {\n' + ''.join(
        '  [' + json.dumps(p, ensure_ascii=False) + ']={' + str(size[0]) + ',' + str(size[1]) + '},\n'
        for p, size in sorted(dimensions.items())) + '}\n')
    write_utf8(destination/'asset_variants.lua','return {\n'+''.join(
        '  ['+json.dumps(src,ensure_ascii=False)+']='+json.dumps(dst,ensure_ascii=False)+',\n'
        for src,dst in sorted(asset_variants.items()))+'}\n')
    copy_runtime_tree(ROOT/'lua',destination/'android',
        lambda p:p.suffix=='.lua' and (INCLUDE_DIAGNOSTICS or p.name not in DIAGNOSTIC_SCRIPTS))
    if COMPRESSION_PROFILE:
        commit=subprocess.check_output(['git','-C',str(GAME),'rev-parse','HEAD'],text=True).strip()
        write_utf8(BUILD/'build-profile.json',json.dumps(
            {'version':game_version(GAME),'profile':COMPRESSION_PROFILE,'source_commit':commit,
             'architecture':ABI,'texture_atlases':TEXTURE_ATLASES,**PROFILES[COMPRESSION_PROFILE]},
            ensure_ascii=False,indent=2)+'\n')
    for script in (destination / 'android').glob('*.lua'):
        write_utf8(script, script.read_text(encoding='utf-8-sig'))
    copy_tree(ROOT / 'shaders', destination / 'android' / 'shaders')
    expected_shaders = {p.stem for p in (GAME / 'shader').glob('*.hlsl')}
    ported_shaders = {p.stem for p in (destination / 'android' / 'shaders').glob('*.frag')}
    if expected_shaders != ported_shaders:
        raise RuntimeError(f'后处理移植清单未对齐：缺少{expected_shaders-ported_shaders}，多出{ported_shaders-expected_shaders}')
    prepare_posteffect_shaders(destination / 'android' / 'shaders')
    prepare_shaders(destination / 'android' / 'shaders')
    modes = (ENGINE / 'src/core/corefunc.lua').read_text(encoding='utf-8')
    modes = modes.split('local shader_path = ', 1)[1].split('local _capture = {}', 1)[0]
    modes = modes.replace("lstg.RenderMode:getByName(''):setAsDefault()",
                          "lstg.RenderMode:getDefault():setProgram(lstg.RenderMode:getByName(''):getProgram())")
    write_utf8(destination / 'android/render_modes.lua',
        '-- 来自固定版本 LuaSTG-x core/corefunc.lua 的渲染模式与雾效。\nlocal shader_path = ' + modes)
    write_utf8(destination / 'android/resume-version.txt', resume_fingerprint(destination))
    write_utf8(destination / 'android/net-version.txt', resume_fingerprint(destination, include_android=False))
    shutil.copy2(ROOT / 'lua' / 'main.lua', assets / 'src' / 'main.lua')
    # APK 直接保存原始资源，桌面 User/ 和 replay/ 从未参与打包。
    print(f'已准备 {len(paths)} 个游戏资源文件', flush=True)
    return assets


def native_build(sdk, ndk, jobs):
    from build_luajit import build as build_luajit
    luajit = build_luajit(ndk, jobs, ABI)
    native = NATIVE
    run('cmake', '-S', ENGINE, '-B', native, '-G', 'Ninja',
        f'-DCMAKE_TOOLCHAIN_FILE={ndk}/build/cmake/android.toolchain.cmake',
        f'-DANDROID_ABI={ABI}', '-DANDROID_PLATFORM=android-28',
        '-DANDROID_STL=c++_shared', '-DCMAKE_BUILD_TYPE=Release',
        f'-DBOSSRUSH_LUAJIT_LIBRARY={luajit}',
        '-DCMAKE_POLICY_VERSION_MINIMUM=3.5',
        '-DCMAKE_CXX_SCAN_FOR_MODULES=OFF',
        '-DALSOFT_ENABLE_MODULES=OFF',
        '-DALSOFT_RTKIT=OFF',
        '-DLSTGX_NO_LIVE2D=ON', '-DLSTGX_NO_VIDEO=ON',
        '-DLSTGX_NO_YUESCRIPT=ON', '-DLSTGX_USE_GFX=ON',
        '-DFT_DISABLE_PNG=ON', '-DFT_DISABLE_BZIP2=ON', '-DFT_DISABLE_BROTLI=ON',
        '-DCMAKE_SHARED_LINKER_FLAGS=-Wl,-z,max-page-size=16384')
    run('cmake', '--build', native, '--target', 'cocos2dlua', '-j', jobs)


def build_ssg(ndk,jobs):
    # 独立 NDK 库也随源码快照构建，避免只更新 Lua 时遗留旧的 C ABI。
    sys.path.insert(0,str(GAME/'tools/ssg-tests'))
    from build_native import build
    cache=BUILD/'ssg'
    target=cache/'libbossrush_ssg.so'
    build(target,cache,ndk=ndk,abi=ABI,jobs=jobs)
    return target


def lenen_library():
    library = GAME/'.cache/lenen'/ABI/'libbossrush_lenen.so'
    if (GAME/'Resources/LenEn').is_dir() and library.is_file():
        return library


def lenen_digest():
    library = lenen_library()
    return hashlib.sha256(library.read_bytes()).hexdigest() if library else '-'


def package_apk(sdk, ndk, assets, ssg):
    tools = max((sdk / 'build-tools').iterdir(), key=lambda p: tuple(map(int, p.name.split('.'))))
    platforms = sorted((sdk / 'platforms').glob('*/android.jar'))
    android_jar = platforms[-1]
    java_home = os.environ.get('JAVA_HOME')
    javac = executable(Path(java_home) / 'bin', 'javac') if java_home else Path(shutil.which('javac'))
    keytool = executable(javac.parent, 'keytool')
    java_runtime = executable(javac.parent, 'java')
    classes = BUILD / 'classes'
    classes.mkdir(exist_ok=True)
    java = ENGINE / 'frameworks/cocos2d-x/cocos/platform/android/java'
    jars = list((java / 'libs').glob('*.jar'))
    sources = list((java / 'src').rglob('*.java'))
    sources += list((ROOT / 'java').rglob('*.java'))
    resources = BUILD / 'resources'
    resources.mkdir(exist_ok=True)
    gen = BUILD / 'gen'
    gen.mkdir(exist_ok=True)
    java_res = java / 'res'
    resource_args = []
    for index, source in enumerate((java_res, ROOT / 'res')):
        if any(source.rglob('*.xml')):
            compiled = BUILD / f'resources-{index}.zip'
            run(executable(tools, 'aapt2'), 'compile', '--dir', source, '-o', compiled)
            resource_args.append(compiled)
    run(executable(tools, 'aapt2'), 'link', '-o', BUILD / 'resources.apk', '-I', android_jar,
        '--manifest', BUILD / 'AndroidManifest.xml', '--java', gen,
        '--auto-add-overlay', *resource_args)
    sources += list(gen.rglob('*.java'))
    source_list = BUILD / 'java-sources.txt'
    source_list.write_text('\n'.join('"' + p.as_posix() + '"' for p in sources), encoding='utf-8')
    run(javac, '-encoding', 'UTF-8', '-source', '11', '-target', '11',
        '-classpath', os.pathsep.join(map(str, [android_jar] + jars)), '-d', classes, '@' + str(source_list))
    dex = BUILD / 'dex'
    dex.mkdir(exist_ok=True)
    # 汇成一个输入，避免 Windows 命令行长度上限；直接调用 Java 也无需执行 bat。
    class_archive = BUILD / 'classes.jar'
    with zipfile.ZipFile(class_archive, 'w', compression=zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(classes.rglob('*.class')):
            archive.write(path, path.relative_to(classes).as_posix())
    run(java_runtime, '-cp', tools / 'lib/d8.jar', 'com.android.tools.r8.D8',
        '--min-api', '28', '--lib', android_jar, '--output', dex, class_archive, *jars)
    unsigned = BUILD / 'unsigned.apk'
    shutil.copy2(BUILD / 'resources.apk', unsigned)
    libs = [ssg,*sorted(NATIVE.rglob('*.so'))]
    if lenen_library():
        libs.append(lenen_library())
    if not any(p.name == 'libcocos2dlua.so' for p in libs):
        raise RuntimeError('原生引擎尚未生成 libcocos2dlua.so，不能生成空壳 APK')
    triplet = {'arm64-v8a':'aarch64-linux-android', 'x86_64':'x86_64-linux-android'}[ABI]
    cpp = next(ndk.glob(f'toolchains/llvm/prebuilt/*/sysroot/usr/lib/{triplet}/libc++_shared.so'))
    libs.append(cpp)
    strip = next(ndk.glob('toolchains/llvm/prebuilt/*/bin/llvm-strip' + ('.exe' if os.name == 'nt' else '')))
    staging = BUILD / 'stripped-libs'
    staging.mkdir(exist_ok=True)
    lib_names = set()
    with zipfile.ZipFile(unsigned, 'a', allowZip64=False, compression=zipfile.ZIP_DEFLATED, compresslevel=9) as apk:
        apk.write(dex / 'classes.dex', 'classes.dex')
        for lib in libs:
            if lib.name not in lib_names:
                lib_names.add(lib.name)
                # 防止复用另一架构的库或混入宿主程序；不能只改APK中的目录名。
                with lib.open('rb') as source:
                    header = source.read(20)
                machine = {'arm64-v8a':183, 'x86_64':62}[ABI]
                if len(header) < 20 or header[:6] != b'\x7fELF\x02\x01' or struct.unpack_from('<H', header, 18)[0] != machine:
                    raise RuntimeError(f'原生库与目标架构{ABI}不匹配：{lib}')
                target = staging / lib.name
                shutil.copy2(lib, target)
                run(strip, '--strip-unneeded', target)
                apk.write(target, f'lib/{ABI}/' + lib.name)
        for path in sorted(assets.rglob('*')):
            if path.is_file():
                apk.write(path, 'assets/' + path.relative_to(assets).as_posix(), compress_type=asset_compression(path))
    sign_apk(tools, keytool, unsigned)
    write_utf8(BUILD/'packaged-ssg.sha256',hashlib.sha256(ssg.read_bytes()).hexdigest())
    write_utf8(BUILD/'packaged-lenen.sha256',lenen_digest())


def sign_apk(tools, keytool, unsigned):
    identity, keystore, signing_env = load_identity(keytool)
    aligned = BUILD / 'aligned.apk'
    run(executable(tools, 'zipalign'), '-f', '-p', '4', unsigned, aligned)
    dist = DIST
    dist.mkdir(exist_ok=True)
    # 签名中间件留在build；dist顶层只发布带版本号的APK，不再复制debug包。
    output = BUILD / 'signed.apk'
    idsig = Path(str(output) + '.idsig')
    if idsig.exists():
        idsig.unlink()
    signer = [executable(keytool.parent, 'java'), '-jar', tools / 'lib/apksigner.jar']
    run(*signer, 'sign', '--ks', keystore, '--ks-key-alias', identity['alias'],
        '--ks-pass', 'env:' + PASSWORD_ENV, '--key-pass', 'env:' + PASSWORD_ENV,
        '--v4-signing-enabled', 'false', '--out', output, aligned, env=signing_env)
    verification = subprocess.run(list(map(str, [*signer, 'verify', '--verbose', '--print-certs', output])),
                                  check=True, capture_output=True, text=True)
    print(verification.stdout, end='', flush=True)
    verify_certificate(verification.stdout, identity)
    digest = hashlib.file_digest(output.open('rb'), 'sha256').hexdigest()
    if COMPRESSION_PROFILE and output.stat().st_size>=PROFILES[COMPRESSION_PROFILE]['max_bytes']:
        raise RuntimeError(f'{COMPRESSION_PROFILE} APK超过预算：{output.stat().st_size}字节')
    # 用户包名只保留平台、正式版本和容量档位；架构与源码提交放构建记录。
    suffix='-'+COMPRESSION_PROFILE.upper() if COMPRESSION_PROFILE else ''
    release = dist / f'Touhou Collection-Android-{game_version(GAME)}{suffix}.apk'
    output.replace(release)
    reports = dist / 'reports'
    reports.mkdir(exist_ok=True)
    write_utf8(reports / (release.name + '.sha256'), digest + '  ' + release.name + '\n')
    write_utf8(BUILD / 'packaged-manifest.sha256',
               hashlib.sha256((BUILD / 'AndroidManifest.xml').read_bytes()).hexdigest())
    print(f'发行包：{release}\nSHA-256：{digest}\n报告与校验：{reports}', flush=True)
    if COMPRESSION_PROFILE:
        shutil.copy2(BUILD/'build-profile.json',reports/(release.stem+'-build-profile.json'))
        for name in ('asset-optimization','music-optimization','audio-optimization','font-optimization'):
            shutil.copy2(BUILD/(name+'.json'),reports/(release.stem+'-'+name+'.json'))


def main():
    global GAME, BUILD, NATIVE, DIST, ABI, OPTIMIZE_ASSETS, COMPRESS_AUDIO, LOSSY_IMAGES, OPTIMIZE_FONTS, TRANSPARENT_WEBP, COMPACT_MUSIC, COMPRESSION_PROFILE, TEXTURE_ATLASES, INCLUDE_DIAGNOSTICS
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game-root', type=Path, help='从指定的游戏源码快照打包，隔离工作区其他未提交改动')
    parser.add_argument('--engine-archive')
    parser.add_argument('--abi', choices=('arm64-v8a','x86_64'), default=LOCK['abi'],
                        help='默认ARM64；x86_64使用独立构建/交付目录，仅供模拟器对照')
    parser.add_argument('--assets-only', action='store_true')
    parser.add_argument('--optimize-assets', action='store_true', help='图片无损重压缩和相同文件去重，核心透明图保留PNG')
    parser.add_argument('--lossy-images', action='store_true', help='已登记核心无损，其余及未登记新图允许有损；默认WebP要求PSNR至少36dB，透明PNG的RGB误差最多3级；隐含--optimize-assets')
    parser.add_argument('--compress-audio', action='store_true', help='压缩WAV和祈华梦高码率音乐，保留采样率、声道与帧数')
    parser.add_argument('--optimize-fonts',action='store_true',help='保留全部Unicode和像素，去掉安卓未使用的布局替代字形')
    parser.add_argument('--transparent-webp',action='store_true',help='透明图片使用WebP，需要完整构建以启用对应的原生Alpha解码修复')
    parser.add_argument('--compact-music',action='store_true',help='全部BGM使用紧凑Vorbis档位，隐含--compress-audio')
    parser.add_argument('--compression-profile',choices=tuple(PROFILES),help='核心图片无损，其他资源按1gb/750mb/500mb档压缩；超预算停止发布')
    parser.add_argument('--texture-atlases',action=argparse.BooleanOptionalAction,default=True,help='使用PyTexturePacker合并已核对的原生精灵散图，保持像素和原始尺寸（默认启用）')
    parser.add_argument('--package-only', action='store_true')
    parser.add_argument('--include-diagnostics',action='store_true',help='额外放入开发诊断与性能探针；发行包默认不包含')
    parser.add_argument('--update-assets', '--update-lua', dest='update_assets', action='store_true', help='复用已经生成的原生库，更新 assets 并重新签名')
    parser.add_argument('--jobs', type=int, default=min(os.cpu_count() or 4, 8))
    args = parser.parse_args()
    ABI = args.abi
    # 隔离CMake、LuaJIT目标文件、打包中间件和安装包，保留正式ARM64构建。
    BUILD = ROOT / ('build' if ABI == LOCK['abi'] else f'build-{ABI}')
    NATIVE = BUILD / 'native-gfx'
    DIST = ROOT / ('dist' if ABI == LOCK['abi'] else f'dist-{ABI}')
    OPTIMIZE_ASSETS = args.optimize_assets or args.lossy_images or args.transparent_webp
    LOSSY_IMAGES = args.lossy_images
    COMPRESS_AUDIO = args.compress_audio or args.compact_music
    OPTIMIZE_FONTS = args.optimize_fonts
    TRANSPARENT_WEBP = args.transparent_webp
    COMPACT_MUSIC = args.compact_music
    COMPRESSION_PROFILE=args.compression_profile
    TEXTURE_ATLASES=args.texture_atlases
    INCLUDE_DIAGNOSTICS=args.include_diagnostics
    if COMPRESSION_PROFILE:
        OPTIMIZE_ASSETS=LOSSY_IMAGES=COMPRESS_AUDIO=OPTIMIZE_FONTS=TRANSPARENT_WEBP=COMPACT_MUSIC=True
    if args.game_root:
        GAME = args.game_root.resolve()
        if not (GAME / 'core.lua').is_file():
            parser.error('--game-root 必须包含 core.lua')
    if not args.assets_only:
        java_home = os.environ.get('JAVA_HOME')
        keytool = executable(Path(java_home) / 'bin', 'keytool') if java_home else shutil.which('keytool')
        if not keytool:
            raise RuntimeError('缺少JDK keytool')
        load_identity(keytool)
    BUILD.mkdir(exist_ok=True)
    manifest = prepare_manifest()
    prepare_engine(args.engine_archive)
    assets = prepare_assets()
    if args.assets_only:
        return
    sdk = Path(os.environ.get('ANDROID_HOME', str(Path.home() / 'Library/Android/sdk')))
    ndk = Path(os.environ.get('ANDROID_NDK_HOME', str(sdk / 'ndk' / LOCK['ndk'])))
    # Python 在有符号 2 GiB 处提前写入 ZIP64，zipalign 和 Android 只识别标准 APK 目录。
    # APK 偏移是无符号 32 位，预留 0xffffffff 哨兵值。
    zipfile.ZIP64_LIMIT = (1 << 32) - 2
    ssg=build_ssg(ndk,args.jobs)
    if args.update_assets:
        unsigned = BUILD / 'unsigned.apk'
        if not unsigned.exists():
            raise RuntimeError('请先完成一次完整构建')
        previous = BUILD / 'packaged-manifest.sha256'
        marker=BUILD/'packaged-ssg.sha256'
        previous_lenen=BUILD/'packaged-lenen.sha256'
        if (previous_lenen.read_text().strip() if previous_lenen.exists() else '-')!=lenen_digest():
            package_apk(sdk, ndk, assets, ssg)
            return
        if (not marker.exists() or marker.read_text().strip()!=hashlib.sha256(ssg.read_bytes()).hexdigest()
                or not previous.exists() or previous.read_text().strip()!=hashlib.sha256(manifest.read_bytes()).hexdigest()):
            # 安装清单在APK的二进制资源中；版本变更不能只替换Lua后沿用旧清单。
            package_apk(sdk, ndk, assets, ssg)
            return
        current = {p.relative_to(BUILD).as_posix(): p for p in assets.rglob('*') if p.is_file()}
        changed = []
        with zipfile.ZipFile(unsigned) as archive:
            if any(name.startswith('assets/') and name not in current for name in archive.namelist()):
                package_apk(sdk, ndk, assets, ssg)
                return
            for name, path in current.items():
                try:
                    entry = archive.getinfo(name)
                except KeyError:
                    changed.append(name)
                    continue
                crc = 0
                with path.open('rb') as resource:
                    while chunk := resource.read(1024*1024):
                        crc = zlib.crc32(chunk, crc)
                if entry.file_size != path.stat().st_size or entry.CRC != crc or entry.compress_type != asset_compression(path):
                    changed.append(name)
        if changed:
            # Windows 没有系统 zip；统一用 Python 更新，也保证中文文件名带 UTF-8 标记。
            changed_names = set(changed)
            replacement = BUILD / 'updated.apk'
            with zipfile.ZipFile(unsigned) as source, zipfile.ZipFile(
                    replacement, 'w', allowZip64=False, compression=zipfile.ZIP_DEFLATED, compresslevel=6) as target:
                for entry in source.infolist():
                    if entry.filename not in changed_names:
                        target.writestr(entry, source.read(entry))
                for name in sorted(changed):
                    target.write(current[name], name, compress_type=asset_compression(current[name]))
            replacement.replace(unsigned)
        tools = max((sdk / 'build-tools').iterdir(), key=lambda p: tuple(map(int, p.name.split('.'))))
        java_home = os.environ.get('JAVA_HOME')
        keytool = executable(Path(java_home) / 'bin', 'keytool') if java_home else Path(shutil.which('keytool'))
        sign_apk(tools, keytool, unsigned)
        return
    if not (ndk / 'build/cmake/android.toolchain.cmake').exists():
        raise RuntimeError(f'缺少 NDK {LOCK["ndk"]}：{ndk}')
    if not args.package_only:
        native_build(sdk, ndk, args.jobs)
    package_apk(sdk, ndk, assets, ssg)


if __name__ == '__main__':
    main()
