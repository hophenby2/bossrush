"""只读导出雪莲华发行包的相机清屏、雾、材质顺序与动态天空输入。"""
import argparse
import hashlib
import json
import re
from pathlib import Path
import subprocess

from PIL import Image
from release_source import Source

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT/'Resources/th38/background/unity/sky'


def lua(value):
    if isinstance(value,dict):return '{'+','.join('['+lua(k)+']='+lua(v) for k,v in value.items())+'}'
    if isinstance(value,list):return '{'+','.join(map(lua,value))+'}'
    return json.dumps(value,ensure_ascii=False,allow_nan=False)


def rgba(c):
    return [c.r, c.g, c.b, c.a]


def material(ptr):
    m = ptr.read(); shader = m.m_Shader.read()
    name = shader.m_ParsedForm.m_Name
    floats = dict(m.m_SavedProperties.m_Floats)
    # 这几类是当前场景实际使用且包含Unity雾变体的材质；Sprites与动态天空不接受雾。
    fog = 1 if name in ('Standard','Mobile/Particles/Alpha Blended','Legacy Shaders/Particles/Alpha Blended') else 2 if name in (
        'Legacy Shaders/Particles/Additive','Legacy Shaders/Particles/Additive (Soft)','Particles/Priority Additive') else 0
    queue = m.m_CustomRenderQueue
    if queue < 0:
        tags = dict(shader.m_ParsedForm.m_SubShaders[0].m_Tags.tags)
        tag = tags.get('QUEUE', 'Geometry')
        match=re.fullmatch(r'(Geometry|Background|Transparent|AlphaTest)([+-]\d+)?',tag)
        assert match, (m.m_Name,tag)
        queue={'Geometry':2000,'Background':1000,'Transparent':3000,'AlphaTest':2450}[match[1]]+int(match[2] or 0)
        if name == 'Standard' and floats.get('_Mode',0) >= 2:queue = 3000
    return dict(shader=name, queue=queue, fog=fog, opaque=int(queue<=2500)), m


def cloud(m):
    textures = dict(m.m_SavedProperties.m_TexEnvs)
    floats = dict(m.m_SavedProperties.m_Floats);colors = dict(m.m_SavedProperties.m_Colors)
    images = []
    hashes = {}
    for name in ('_Octave0','_Octave1','_Octave2','_Octave3','_Octave_star'):
        env = textures[name]
        assert (env.m_Scale.x,env.m_Scale.y,env.m_Offset.x,env.m_Offset.y)==(1,1,0,0)
        tex=env.m_Texture.deref().read(check_read=False);image=tex.image.convert('RGBA')
        assert image.size == (1024,1024), (name,image.size)
        images.append(image);hashes[name]=hashlib.sha256(image.tobytes()).hexdigest()
    # 五张RGBA噪声图合入一个带循环边界的3×2图集；不缩放、不改变Alpha。
    # 各片各自fract取样，保留原双线性repeat，避免跨片串色。
    size,pad=1024,1;cell=size+pad*2
    atlas=Image.new('RGBA',(cell*3,cell*2))
    for i,image in enumerate(images):
        x,y=i%3*cell,i//3*cell;atlas.paste(image,(x+1,y+1))
        atlas.paste(image.crop((size-1,0,size,size)),(x,y+1))
        atlas.paste(image.crop((0,0,1,size)),(x+size+1,y+1))
        atlas.paste(image.crop((0,size-1,size,size)),(x+1,y))
        atlas.paste(image.crop((0,0,size,1)),(x+1,y+size+1))
        for dx,dy,sx,sy in ((0,0,size-1,size-1),(size+1,0,0,size-1),(0,size+1,size-1,0),(size+1,size+1,0,0)):
            atlas.putpixel((x+dx,y+dy),image.getpixel((sx,sy)))
    ART.mkdir(parents=True,exist_ok=True);atlas.save(ART/'cloud_octaves.png',optimize=True)
    sky = textures['_Sky'].m_Texture.deref().read(check_read=False).image.convert('RGBA')
    sky_color = textures['_Sky_color'].m_Texture.deref().read(check_read=False).image.convert('RGBA')
    assert sky.size==sky_color.size and sky.tobytes()==sky_color.tobytes(), '当前天空两次取色必须核对为同一图'
    sky.save(ART/'sky.png',optimize=True)
    return dict(atlas='sky/cloud_octaves.png',sky='sky/sky.png',noise_size=size,
                speed=floats['_Speed'],empty=floats['_Emptiness'],sharp=floats['_Sharpness'],
                color=rgba(colors['_CloudColor']),speedX=rgba(colors['_SpeedX']),speedY=rgba(colors['_SpeedY'])), hashes


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--data',type=Path,required=True)
    parser.add_argument('--luajit',type=Path,required=True)
    args=parser.parse_args();source=Source(args.data)
    output,manifest={},dict(source_sha256={},scenes={},skybox_materials=0)
    clouds={}
    for name,file in source.scene_names().items():
        if not name.startswith('Stage'):continue
        key=name[5:];path=ROOT/f'mod/GAME/th38/scenes/{key}.lua'
        if not path.is_file():continue
        env=source.load(file)
        manifest['source_sha256'][file]=hashlib.sha256((args.data/file).read_bytes()).hexdigest()
        script="local d=dofile('mod/GAME/th38/scenes/%s.lua');for i,n in ipairs(d.nodes)do print(i,n.name,table.concat(n.pos,','),n.sprite and 'SpriteRenderer' or n.mesh and 'MeshRenderer' or n.particles and 'ParticleSystemRenderer' or '')end"%key
        rows=subprocess.check_output([str(args.luajit),'-e',script],cwd=ROOT,text=True)
        nodes=[]
        for row in rows.splitlines():
            index,node,pos,kind=row.split('\t');nodes.append((int(index),node,list(map(float,pos.split(','))),kind))
        data=dict(cameras={},nodes={});output[key]=data
        for obj in env.objects.values():
            if obj.type.name=='RenderSettings':
                r=obj.read();assert not r.m_SkyboxMaterial.path_id,'发行包出现未导出的立方天空盒'
                data['fog']=dict(enabled=int(r.m_Fog),mode=r.m_FogMode,start=r.m_LinearFogStart,
                                 finish=r.m_LinearFogEnd,density=r.m_FogDensity,color=rgba(r.m_FogColor))
            elif obj.type.name=='Camera':
                c=obj.read();go=c.m_GameObject.read()
                if go.m_Name not in ('Camera_3D','Camera_3D_back'):continue
                assert not c.orthographic,'当前透视投影不接受正交相机'
                data['cameras']['main' if go.m_Name=='Camera_3D' else 'far']=dict(
                    clearFlags=c.m_ClearFlags,enabled=int(c.m_Enabled),depth=c.m_Depth,
                    rect=[c.m_NormalizedViewPortRect.x,c.m_NormalizedViewPortRect.y,
                          c.m_NormalizedViewPortRect.width,c.m_NormalizedViewPortRect.height])
            elif obj.type.name in ('SpriteRenderer','MeshRenderer','ParticleSystemRenderer'):
                r=obj.read();go=r.m_GameObject.read()
                if not r.m_Enabled:continue
                candidates=[n for n in nodes if n[1]==go.m_Name and n[3]==obj.type.name]
                if not candidates:continue
                tr=next(c.component.read() for c in go.m_Component if c.component.deref().type.name=='Transform')
                pos=tr.m_LocalPosition
                index,_,original,_=min(candidates,key=lambda n:sum((a-b)**2 for a,b in zip(n[2],[pos.x,pos.y,pos.z])))
                if sum((a-b)**2 for a,b in zip(original,[pos.x,pos.y,pos.z]))>.001:continue
                materials=[]
                # 粒子表只导出主粒子，第二槽是未启用的Trail材质（发行包常为null）。
                for ptr in r.m_Materials[:1] if obj.type.name=='ParticleSystemRenderer' else r.m_Materials:
                    info,mat=material(ptr)
                    if info['shader']=='Clouds/2D Dynamic Clouds':
                        if mat.m_Name not in clouds:
                            clouds[mat.m_Name],hashes=cloud(mat);manifest['cloud_rgba_sha256']=hashes
                        info['cloud']=clouds[mat.m_Name]
                    materials.append(info)
                field='sprite' if obj.type.name=='SpriteRenderer' else 'particles' if obj.type.name=='ParticleSystemRenderer' else 'materials'
                data['nodes'][index]={field:materials if field=='materials' else materials[0]}
        manifest['scenes'][key]=dict(cameras=len(data['cameras']),renderers=len(data['nodes']),fog=data['fog'])
    target=ROOT/'mod/GAME/th38/scenes'
    (target/'environment.lua').write_text('-- 发行包相机、距离雾和材质约束；由export_environment.py生成。\nreturn '+lua(output)+'\n',encoding='utf-8',newline='\n')
    (target/'environment_sources.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8',newline='\n')
    print('环境场景',len(output),'动态天空材质',len(clouds))


if __name__=='__main__':main()
