#!/usr/bin/env python3
"""按固定上游符号与结构布局，从已验证的日文EXE导出TH11子弹类型表。"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import subprocess
from lua_data import lua

ROOT=Path(__file__).resolve().parents[2]


class PE:
    def __init__(self,data):
        self.data=data
        if data[:2]!=b'MZ':raise ValueError('不是PE可执行文件')
        header=struct.unpack_from('<I',data,0x3c)[0]
        if data[header:header+4]!=b'PE\0\0':raise ValueError('PE头无效')
        machine,count,_,_,_,optional_size,_=struct.unpack_from('<HHIIIHH',data,header+4)
        optional=header+24
        if machine!=0x14c or struct.unpack_from('<H',data,optional)[0]!=0x10b:
            raise ValueError('TH11应为32位x86 PE32')
        self.base=struct.unpack_from('<I',data,optional+28)[0]
        self.sections=[]
        for i in range(count):
            at=optional+optional_size+i*40
            size,rva,raw_size,raw=struct.unpack_from('<IIII',data,at+8)
            if raw+raw_size>len(data):raise ValueError('PE区段离开文件')
            self.sections.append((rva,raw_size,raw))

    def read(self,address,size):
        if size<0:raise ValueError('目标长度不能为负')
        rva=address-self.base
        for start,length,raw in self.sections:
            if start<=rva and rva+size<=start+length:
                return self.data[raw+rva-start:raw+rva-start+size]
        raise ValueError(f'目标数据不是完整文件映射：{address:x}+{size:x}')


def symbol_address(config,name):
    addresses={int(x,0) for x in re.findall(r'symbol = "[^"\n]*\b'+name+r'@@[^"\n]*", target = (0x[0-9A-Fa-f]+|[0-9]+)',config)}
    if len(addresses)!=1:raise ValueError(f'上游符号地址缺失或不唯一：{name}={addresses}')
    return addresses.pop()


def host_dispatch(pe):
    # 412E97的CMP/JA/MOVZX/JMP确认范围和两级表地址，不能将未实现分支当成空操作。
    prefix=bytes.fromhex('81f9c20000000f870b3d00000fb689f06d4100ff248dd46b4100')
    if pe.read(0x412e97,len(prefix))!=prefix:raise ValueError('TH11对象分发表入口与已确认版本不同')
    selectors=pe.read(0x416df0,0xc3)
    targets={op+256:struct.unpack('<I',pe.read(0x416bd4+selector*4,4))[0]for op,selector in enumerate(selectors)}
    return {'targets':targets,'noops':{op:True for op,address in targets.items()if address==0x416bae},
            'default':0x416bae,'selector_address':0x416df0,'target_address':0x416bd4}


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--source',required=True,type=Path)
    args=ap.parse_args()
    provenance=json.loads((args.inputs/'sources.json').read_text())['games']['11']
    exe=provenance['inputs']['exe'];data=Path(exe['path']).read_bytes()
    if hashlib.sha256(data).hexdigest()!=exe['sha256']:raise ValueError('日文EXE身份与导入记录不同')
    commit=subprocess.check_output(['git','-C',str(args.source),'rev-parse','HEAD'],text=True).strip()
    if commit!=provenance['commit']:raise ValueError('上游源码提交与导入记录不同')
    config=(args.source/'config/match-units.toml').read_text()
    start=symbol_address(config,'g_BulletTypes');end=symbol_address(config,'g_BulletClearScripts')
    stride=0xd0
    if end<=start or (end-start)%stride:raise ValueError('符号间距与BulletTypeRecord结构不符')
    pe=PE(data);raw=pe.read(start,end-start)
    types={}
    for i in range(len(raw)//stride):
        record=struct.unpack_from('<49ifii',raw,i*stride)
        types[i]={'script':record[0],'sprites':list(record[1:49]),'collision_size':record[49],
                  'draw_layer':record[50],'clear_kind':record[51]}
    result={'game':11,'exe_sha256':exe['sha256'],'source_commit':provenance['commit'],
            'virtual_address':start,'record_size':stride,'types':types}
    target=ROOT/'mod/GAME/original/11/bullet_types.lua'
    target.write_text('-- 从已验证日文EXE按上游BulletTypeRecord逐字段导出。\nreturn '+lua(result)+'\n')
    dispatch=host_dispatch(pe)
    dispatch['exe_sha256']=exe['sha256']
    (target.parent/'host_dispatch.lua').write_text('-- 原EXE对象分发表；只有指向已确认默认返回0地址的opcode才为空操作。\nreturn '+lua(dispatch)+'\n')
    # SecondaryPlayerInitialization/EmitterReset的实际寻址；只读取每个机体可用数量。
    player={'exe_sha256':exe['sha256'],'source_commit':provenance['commit'],
        'hitbox':list(struct.unpack('<2f',pe.read(0x4a7aa8,8))),
        'collect_extent':list(struct.unpack('<2f',pe.read(0x4a7ab0,8))),
        'focus_collect_extent':list(struct.unpack('<2f',pe.read(0x4a7ab8,8))),
        'raw_focus_field':list(struct.unpack('<2f',pe.read(0x4a7ac0,8))),
        'layouts':{},'option_scripts':{}}
    for selection,maximum in enumerate((4,4,4,8,4,4)):
        player['layouts'][selection]=list(struct.unpack('<'+str(maximum)+'i',pe.read(0x4a7ac8+selection*64,maximum*4)))
    for count in range(1,9):
        player['option_scripts'][count]=[struct.unpack('<i',pe.read(0x4a7c28+(count*8+i)*4,4))[0]for i in range(count)]
    # Aya灵击的反击弹是EXE内嵌描述符，回调是实际地址而不是SHT索引。
    retaliation=pe.read(0x4a3a50,0x34)
    period,phase,damage,*values=struct.unpack_from('<bbh6f',retaliation)
    option,kind,animation,hit,sound=struct.unpack_from('<bBhhh',retaliation,0x1c)
    callbacks=struct.unpack_from('<4I',retaliation,0x24)
    if callbacks!=(0x435030,0x435080,0,0):raise ValueError('TH11反击弹回调身份不同')
    player['retaliation']={'interval':period,'phase':phase,'damage':damage,'position':values[:2],
        'hitbox':values[2:4],'angle':values[4],'speed':values[5],'option':option,'kind':kind,
        'animation':animation,'hit_script':hit,'sound':sound,'raw_callbacks':list(callbacks),
        'callbacks':[0,0,0,0],'retaliation':True,'sha256':hashlib.sha256(retaliation).hexdigest()}
    # SampleSecondarySpecialDamage4 0x407239的MOV EDI确认与清除器共用这张五项表。
    if pe.read(0x407239,5)!=bytes.fromhex('bffc3d4a00'):raise ValueError('TH11特殊伤害脚本表引用不同')
    player['special_damage_scripts']=list(struct.unpack('<5i',pe.read(0x4a3dfc,20)))
    (target.parent/'player_constants.lua').write_text('-- 从已确认日文EXE按自机初始化和子机重置的实际索引域导出。\nreturn '+lua(player)+'\n')
    receipt={k:v for k,v in result.items() if k!='types'}
    # 原EXE 41F9E4/41F9EB的五难度点符初始值与上限，单位为百分之一点。
    rewards={'initial_value':[n*100 for n in struct.unpack('<5i',pe.read(0x4a79e8,20))],
             'maximum_value':[n*100 for n in struct.unpack('<5i',pe.read(0x4a79fc,20))],
             'exe_sha256':exe['sha256'],'addresses':[0x4a79e8,0x4a79fc]}
    (target.parent/'reward_constants.lua').write_text('-- 从日文EXE初始化表导出；保留点符的原始百分之一点单位。\nreturn '+lua(rewards)+'\n')
    receipt.update(records=len(types),byte_count=len(raw),data_sha256=hashlib.sha256(raw).hexdigest(),
                   source_files={p:hashlib.sha256((args.source/p).read_bytes()).hexdigest() for p in
                                 ('config/match-units.toml','src/BulletCommands.hpp')},
                   boundary='起点g_BulletTypes至下一符号g_BulletClearScripts；不导出未确认长度的消弹脚本表')
    (ROOT/'tools/official-six/th11-tables-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print(f'TH11 {len(types)}种子弹，{len(raw)}原始字节，来源及边界已记录')


if __name__=='__main__':main()
