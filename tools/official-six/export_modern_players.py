#!/usr/bin/env python3
"""按三作独立结构导出SHT原始射击、移动和子机表；保留原始弧度及回调编号。"""
import argparse,hashlib,json,struct
from pathlib import Path
from lua_data import lua

ROOT=Path(__file__).resolve().parents[2]
LAYOUTS={11:(0x268,0x34,False),12:(0x268,0x34,False),16:(0x190,0x58,True)}
SOURCE_FILES={11:['src/SecondaryDamage.hpp','src/SecondaryPatternDispatch.cpp','src/SecondaryEmitterReset.cpp','src/SecondaryPlayerInitialization.cpp'],
              12:['src/SecondaryShotConfiguration.hpp','src/SecondaryShotFactory.hpp','src/SecondaryShotConfiguration.cpp','src/SessionReferencesInitialization.cpp'],
              16:['src/Player.h','src/Player.cpp']}


def parse(raw,game):
    table,stride,relative=LAYOUTS[game]
    if len(raw)<table:raise ValueError('SHT头部被截断')
    version,count=struct.unpack_from('<HH',raw)
    if version!=(4 if game==16 else 3):raise ValueError(f'SHT版本未经确认：{game}/{version}')
    if game==16 and count!=10:raise ValueError('TH16固定十个射击表指针的布局不匹配')
    header=table+count*(4 if relative else 8)
    if header>len(raw):raise ValueError('射击表索引被截断')
    result={'format':version,'speed':list(struct.unpack_from('<4f',raw,0x10)),
        'raw_radii':list(struct.unpack_from('<3f',raw,4)),
        'power_levels':struct.unpack_from('<i',raw,0x20)[0],'power_unit':struct.unpack_from('<i',raw,0x24)[0],
        'option_position_base':0x40 if relative else 0x28,'groups':[]}
    start=result['option_position_base']
    result['option_positions']=[list(struct.unpack_from('<2f',raw,p))for p in range(start,table,8)]
    if relative:result['max_damage']=struct.unpack_from('<i',raw,0x28)[0]
    for group in range(count):
        encoded=struct.unpack_from('<I',raw,table+group*(4 if relative else 8))[0]
        offset=encoded+(header if relative else 0)
        power=None if relative else struct.unpack_from('<i',raw,table+group*8+4)[0]
        if not(header<=offset<len(raw)):raise ValueError(f'射击表偏移越界：{group}/{offset:x}')
        shots=[];position=offset
        for _ in range(1024):
            if position>=len(raw):raise ValueError('射击表没有终止符')
            interval=struct.unpack_from('<b',raw,position)[0]
            if interval<0:break
            if interval==0 or position+stride>len(raw):raise ValueError('射击记录长度或周期无效')
            period,phase,damage,*floats=struct.unpack_from('<bbh6f',raw,position)
            if relative:
                option,kind,animation,sound,long_period,long_phase=struct.unpack_from('<BBhhbb',raw,position+0x20)
                callbacks=struct.unpack_from('<4I',raw,position+0x28)
                extra={'long_period':long_period,'long_phase':long_phase,'extra_1c':struct.unpack_from('<i',raw,position+0x1c)[0],
                       'extra_38':list(struct.unpack_from('<8I',raw,position+0x38))}
                hit=None
            else:
                option,kind,animation,hit,sound=struct.unpack_from('<bBhhh',raw,position+0x1c)
                callbacks=struct.unpack_from('<4I',raw,position+0x24);extra={'hit_script':hit}
            row={'offset':position,'interval':period,'phase':phase,'damage':damage,'position':floats[:2],
                 'hitbox':floats[2:4],'angle':floats[4],'speed':floats[5],
                 'option':option,'kind':kind,'animation':animation,'sound':sound,'callbacks':list(callbacks),**extra}
            shots.append(row);position+=stride
        else:raise ValueError('射击表条目数超过原始记录域')
        result['groups'].append({'offset':offset,'power':power,'shots':shots})
    return result


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--sources',required=True,type=Path)
    args=ap.parse_args();provenance=json.loads((args.inputs/'sources.json').read_text());receipt={}
    for game in LAYOUTS:
        info=provenance['games'][str(game)];items={}
        for name,identity in info['inputs']['files'].items():
            if not name.endswith('.sht'):continue
            path=args.inputs/f'th{game:02}'/name;raw=path.read_bytes();digest=hashlib.sha256(raw).hexdigest()
            if digest!=identity['sha256']:raise ValueError(f'SHT与导入身份不同：{name}')
            items[path.stem]={'sha256':digest,**parse(raw,game)}
        if not items:raise ValueError(f'没有原作射击表：{game}')
        target=ROOT/f'mod/GAME/original/{game}/players.lua'
        target.write_text('-- 由tools/official-six/export_modern_players.py按原始SHT及上游结构导出。\nreturn '+lua({'game':game,'source_commit':info['commit'],'tables':items})+'\n')
        receipt[str(game)]={'tables':len(items),'groups':sum(len(x['groups'])for x in items.values()),
            'shots':sum(len(g['shots'])for x in items.values()for g in x['groups']),
            'source_files':{n:hashlib.sha256((args.sources/f'th{game:02}'/n).read_bytes()).hexdigest()for n in SOURCE_FILES[game]},
            'output_sha256':hashlib.sha256(target.read_bytes()).hexdigest()}
        print(f'TH{game:02}：{receipt[str(game)]}')
    (ROOT/'tools/official-six/modern-players-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')

if __name__=='__main__':main()
