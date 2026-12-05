"""从发行包补导双子星背景的PS混合；不修改原图，生成线性加深的等价减色图。"""
import argparse
import hashlib
import json
from pathlib import Path
import sys
sys.dont_write_bytecode = True

from PIL import Image
from UnityPy.export.Texture2DConverter import get_image_from_texture2d
from release_source import Source
from export_release_presentation import lua

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--data', type=Path, required=True)
    args = parser.parse_args()
    source = Source(args.data)
    manager = next(o for o in source.load('globalgamemanagers').objects.values()
                   if o.type.name == 'ResourceManager').read()
    resource = 'xuelianhua/prefab/boss/fuka_beijing/fuka_beijing6'
    prefab = next(p for name, p in manager.m_Container if name == resource)
    output = ROOT/'Resources/th38/spell_materials'
    output.mkdir(exist_ok=True)
    overrides, evidence = {}, {}

    def visit(go):
        components = [pair.component.deref() for pair in go.m_Component]
        scripts = {source.script(o)[0] for o in components if o.type.name == 'MonoBehaviour'}
        for obj in components:
            if obj.type.name == 'Transform':
                for child in obj.read().m_Children:
                    visit(child.read().m_GameObject.read())
            elif obj.type.name == 'SpriteRenderer':
                renderer = obj.read()
                material = renderer.m_Materials[0].read()
                shader = material.m_Shader.read()
                name = shader.m_ParsedForm.m_Name
                if name not in ('Custom/ps_jianqu', 'Custom/ps_xianxingjiashen'):
                    continue
                # 两者在发行版均以SrcAlpha/OneMinusSrcAlpha混合GrabPass结果。
                # 减去：dst - src*rgb*alpha；线性加深：dst - (1-src*rgb)*alpha。
                blend = shader.m_ParsedForm.m_SubShaders[0].m_Passes[-1].m_State.rtBlend0
                assert (blend.srcBlend.val, blend.destBlend.val, blend.blendOp.val) == (5, 10, 0)
                entry = {'blend': 'mul+rev'}
                sprite = renderer.m_Sprite.read()
                color = [renderer.m_Color.r, renderer.m_Color.g, renderer.m_Color.b]
                if name == 'Custom/ps_xianxingjiashen':
                    assert 'Tongyong_sr_color_to_shader' in scripts
                    texture = sprite.m_RD.texture
                    sprite.assets_file._cache[texture.path_id] = get_image_from_texture2d(
                        texture.deref().read(check_read=False), False)
                    image = sprite.image.convert('RGBA')
                    channels = image.split()
                    inverse = [channels[i].point([round(255-x*color[i]) for x in range(256)])
                               for i in range(3)]
                    result = Image.merge('RGBA', (*inverse, channels[3]))
                    file = output/(sprite.m_Name+'-linear-burn.png')
                    result.save(file, optimize=True)
                    entry.update(file=file.relative_to(ROOT).as_posix(), baked_color=True)
                else:
                    assert 'Tongyong_sr_Alpha_to_shader' in scripts
                overrides[go.m_Name] = entry
                evidence[go.m_Name] = {'shader': name, 'shader_id': shader.object_reader.path_id,
                    'sprite': sprite.m_Name, 'sprite_id': sprite.object_reader.path_id, 'rgb': color,
                    'rgba_sha256': hashlib.sha256(sprite.image.convert('RGBA').tobytes()).hexdigest()
                    if name == 'Custom/ps_xianxingjiashen' else None}

    visit(prefab.read())
    assert set(overrides) == {'sss', 'sss1', 'jianbian0', 'jianbian01'}
    target = ROOT/'mod/GAME/th38'
    (target/'spell_material_data.lua').write_text(
        '-- 发行版双子星的减色与线性加深；由export_spell_materials.py生成。\nreturn '+
        lua({'fuka_beijing6': overrides})+'\n', encoding='utf-8', newline='\n')
    manifest = {'resource': resource, 'nodes': evidence,
        'source_sha256': {name: hashlib.sha256((args.data/name).read_bytes()).hexdigest()
                          for name in ('globalgamemanagers', 'resources.assets', 'resources.assets.resS',
                                       'Managed/Assembly-CSharp.dll')},
        'formula': {'ps_jianqu': 'dst - texture.rgb * color.rgb * texture.a * color.a',
                    'ps_xianxingjiashen': 'dst - (1 - texture.rgb * color.rgb) * texture.a * color.a'}}
    (target/'spell_material_sources.json').write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2)+'\n', encoding='utf-8', newline='\n')
    print('双子星背景：4个原作材质节点，线性加深保留原Alpha并转换为等价减色图')


if __name__ == '__main__':
    main()
