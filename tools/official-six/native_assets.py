"""无头运行前核对实际包内的原作纹理像素；冻结记录同时覆盖图片。"""
import hashlib,json,struct,wave
from PIL import Image
GAMES=(11,12,16)
def pixel_digest(path):
    with Image.open(path)as image:
        return hashlib.sha256(struct.pack('<II',*image.size)+image.convert('RGBA').tobytes()).hexdigest()
def manifest_paths(root):
    paths=[f'tools/official-six/th{game}-textures-manifest.json'for game in GAMES]
    if(root/'tools/official-six/previews-manifest.json').is_file():paths.append('tools/official-six/previews-manifest.json')
    return paths
def asset_hashes(root,app):
    hashes={}
    for relative_manifest in manifest_paths(root):
        manifest=json.loads((root/relative_manifest).read_text());game=relative_manifest.split('/')[-1].split('-')[0][2:]
        if 'records'in manifest:
            for row in manifest['records']:
                relative=row['path'];source=root/relative;packed=app/'Contents/Resources/game'/relative
                assert hashlib.sha256(source.read_bytes()).hexdigest()==row['sha256'],relative
                with Image.open(packed)as image:assert list(image.size)==row['size']and hashlib.sha256(image.convert('RGBA').tobytes()).hexdigest()==row['rgba_sha256'],relative
                hashes[relative]=pixel_digest(packed)
            continue
        for archive,info in manifest['archives'].items():
            for row in info['textures']:
                relative=f'Resources/Original/{game}/{archive}_{row["index"]}.png';source=root/relative;packed=app/'Contents/Resources/game'/relative
                assert hashlib.sha256(source.read_bytes()).hexdigest()==row['png_sha256'],('源纹理身份变化',relative)
                with Image.open(packed)as image:
                    assert list(image.size)==row['size'],('包内纹理尺寸不同',relative)
                    assert hashlib.sha256(image.convert('RGBA').tobytes()).hexdigest()==row['rgba_sha256'],('包内纹理像素不同',relative)
                hashes[relative]=pixel_digest(packed)
    # 历史冻结源码按其实际绘制后端校验依赖；当前后端缺失依赖仍然失败。
    if(root/'mod/GAME/original/16/anm_primitives.lua').is_file():
        relative='Resources/th43/effect/white.png'
        expected=hashlib.sha256(struct.pack('<II',16,16)+b'\xff'*1024).hexdigest()
        assert pixel_digest(root/relative)==expected and pixel_digest(app/'Contents/Resources/game'/relative)==expected,'无纹理图元的白纹理像素不同'
        hashes[relative]=expected
    state=root/'mod/GAME/original/16/render_state.lua'
    for relative in('shader/original16_color.frag','shader/original16_fog.frag','shader/original16_fog.vert'):
        if state.is_file()and'game/'+relative in state.read_text():
            source=(root/relative).read_text(encoding='utf-8-sig');packed=app/'Contents/Resources/game'/relative
            assert packed.is_file()and packed.read_text(encoding='utf-8-sig')==source,('TH16着色器未更新',relative)
            hashes[relative]=hashlib.sha256(source.encode()).hexdigest()
    ssg=root/'tools/ssg-tests/assets_manifest.json'
    if ssg.is_file():
        for archive in json.loads(ssg.read_text()):
            for row in archive['entries']:
                if archive['archive']=='MUSIC.DAT':continue
                relative='Resources/SSG/'+row['path'];source=root/relative;packed=app/'Contents/Resources/game'/relative
                if archive['archive']=='GRAPH.DAT':
                    for image_path in(source,packed):
                        with Image.open(image_path)as image:
                            assert list(image.size)==row['size']and hashlib.sha256(image.convert('RGBA').tobytes()).hexdigest()==row['rgba_sha256'],('秋霜玉贴图像素不同',relative)
                    hashes[relative]=pixel_digest(packed)
                elif archive['archive']=='SOUND.DAT':
                    assert hashlib.sha256(source.read_bytes()).hexdigest()==row['sha256'],('秋霜玉原始音效不同',relative)
                    # 正式资源管线会规范WAV头；采样参数和每个PCM字节必须完全相同。
                    with wave.open(str(source),'rb')as a,wave.open(str(packed),'rb')as b:
                        assert a.getparams()==b.getparams(),('秋霜玉音效格式不同',relative)
                        samples=a.readframes(a.getnframes());assert samples==b.readframes(b.getnframes()),('秋霜玉音效采样不同',relative)
                    hashes[relative]=hashlib.sha256(packed.read_bytes()).hexdigest()
                else:
                    assert hashlib.sha256(source.read_bytes()).hexdigest()==row['sha256']and packed.read_bytes()==source.read_bytes(),('秋霜玉原始资源不同',relative)
                    hashes[relative]=row['sha256']
        for row in json.loads((root/'tools/ssg-tests/music_manifest.json').read_text()).values():
            relative=row['path'];source=root/relative;packed=app/'Contents/Resources/game'/relative
            assert hashlib.sha256(source.read_bytes()).hexdigest()==row['sha256']and packed.read_bytes()==source.read_bytes(),('秋霜玉BGM不同',relative)
            hashes[relative]=row['sha256']
    return hashes
