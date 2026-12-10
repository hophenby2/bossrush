#!/usr/bin/env python3
"""按 TH12 初始化、子机刷新和射击回调的独立边界导出自机常量。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from export_th11_tables import PE,symbol_address
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--source',required=True,type=Path);a=ap.parse_args()
    info=json.loads((a.inputs/'sources.json').read_text())['games']['12'];identity=info['inputs']['exe'];raw=Path(identity['path']).read_bytes()
    assert hashlib.sha256(raw).hexdigest()==identity['sha256']
    assert subprocess.check_output(['git','-C',str(a.source),'rev-parse','HEAD'],text=True).strip()==info['commit']
    pe=PE(raw);config=(a.source/'config/match-units.toml').read_text();blocks={}
    def read(address,fmt):
        data=pe.read(address,struct.calcsize('<'+fmt));blocks[hex(address)]={'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()}
        return list(struct.unpack('<'+fmt,data))
    def named(name,fmt):return read(symbol_address(config,name),fmt)
    result={'exe_sha256':identity['sha256'],'source_commit':info['commit'],
        'hitbox':named('g_SessionReferenceValue04','3f'),
        'collect_extent':named('g_SessionReferenceValue0c','3f'),
        'focus_collect_extent':named('g_SessionReferenceExtent2','3f'),
        'raw_focus_field':named('g_SessionReferenceValue08','3f'),
        'layouts':{},'movement':{},'callbacks':{}}
    start=symbol_address(config,'g_ReferenceEmitterOffsetRows')
    # Refresh 的六种选择、每行 16 个整数；本作正常火力只读取前四个。
    for selection in range(6):result['layouts'][selection]=read(start+selection*64,'16i')
    directions=read(0x4a1148,'18i')
    for i in range(9):result['movement'][i]=directions[i*2:i*2+2]
    for family,count in [('Create',7),('Update',6),('Hit',2)]:
        result['callbacks'][family.lower()]=named('g_SecondaryShot'+family+'Callbacks',str(count)+'I')
    # 43A480 使用的追踪调速和转向常量，不取其他作品的同名机制。
    result['homing']={name:read(address,fmt)[0]for name,address,fmt in (
        ('range',0x4a3fc8,'f'),('acceleration',0x4a3e28,'d'),('max_speed',0x4a3e68,'f'),
        ('min_speed',0x4a3fb0,'f'),('speed_step',0x4a3fb8,'d'),('wide_turn',0x4a3fc0,'d'),
        ('narrow_turn',0x4a3ee8,'f'),('turn_scale',0x4a3fa8,'d'))}
    row=pe.read(0x4b3358,52);period,phase,damage,*values=struct.unpack_from('<bbh6f',row)
    option,kind,animation,hit,sound=struct.unpack_from('<bBhhh',row,28)
    assert struct.unpack_from('<4I',row,36)==(0,0x43aa50,0,0)
    result['burst']={'interval':period,'phase':phase,'damage':damage,'position':values[:2],
        'hitbox':values[2:4],'angle':values[4],'speed':values[5],'option':option,'kind':kind,
        'animation':animation,'hit_script':hit,'sound':sound,'callbacks':[0,4,0,0]}
    result['arc']={'range':read(0x4a3d88,'f')[0],'turn_angle':read(0x4a4098,'f')[0],
        'speed':read(0x4a3e00,'f')[0],'acceleration':read(0x4a3fa0,'d')[0]}
    result['special']={'beam_movement':read(0x4a43a8,'f')[0],
        'effect_descriptors':[read(0x4af160+i*24,'hH5I')for i in range(7)]}
    anm=(a.inputs/'th12/bullet.anm').read_bytes();offset=0;textures=[]
    while True:
        assert struct.unpack_from('<I',anm,offset)[0]==7
        textures.append(list(struct.unpack_from('<HH',anm,offset+10)))
        following=struct.unpack_from('<I',anm,offset+36)[0]
        if not following:break
        offset+=following
    result['special']['bullet_texture_sizes']=textures
    target=ROOT/'mod/GAME/original/12/player_constants.lua'
    target.write_text('-- 按日文 TH12 1.00b 自机原始符号和指令寻址导出。\nreturn '+lua(result)+'\n')
    receipt={'exe_sha256':identity['sha256'],'source_commit':info['commit'],'blocks':blocks,
        'bullet_anm_sha256':hashlib.sha256(anm).hexdigest(),
        'output_sha256':hashlib.sha256(target.read_bytes()).hexdigest(),
        'source_files':{n:hashlib.sha256((a.source/n).read_bytes()).hexdigest()for n in (
            'src/SessionReferencesInitialization.cpp','src/ReferenceEmitterRefresh.cpp','src/SecondaryShotFactory.cpp',
            'src/SecondaryShotBurst.cpp','config/match-units.toml')}}
    (ROOT/'tools/official-six/th12-player-tables-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 六种自机的初始化、子机布局、运动和射击回调表已导出')
if __name__=='__main__':main()
