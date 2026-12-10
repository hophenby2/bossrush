#!/usr/bin/env python3
"""TH16真实活动链上的ID/Boss/存活/可受伤计数；无函数桩。"""
import argparse, hashlib, itertools, json, subprocess, tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua

ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local M=dofile('mod/GAME/original/16/enemy_manager.lua')
local bit=require('bit')
for _,c in ipairs(dofile(arg[1]))do
 local m={boss_ids={[0]=c.boss}};local actors={}
 for i,v in ipairs(c.actors)do
  local a={index=i,id=v.id,flags_low=v.flags,set_invuln={current=v.invuln}}
  actors[i]=a;if i==1 then m.first=a else actors[i-1].next=a end
 end
 local found=M.find(m,c.id);local boss=M.boss(m,0)
 print(table.concat({found and found.index or 0,boss and boss.index or 0,M.alive(m,c.id),M.enemy_count(m)},' '))
end
'''

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    manager=o.scratch;o.pack(0x4a6dc0,'I',manager);cases=[];expected=[];ids=(16,0xf0000011,66,153)
    for count,mask,invuln,query,boss_id in itertools.product(range(5),(0,1,2,0x10,0x20,0x80,0x31,0x2000000),(-1,0,1),
            (0,16,0xf0000011,-268435439,66,153,17),(0,16,0xf0000011,17)):
        actors=[dict(id=ids[n],flags=(mask if n%2==0 else 0),invuln=invuln if n%2 else 0)for n in range(count)]
        c=dict(actors=actors,id=query,boss=boss_id);cases.append(c)
        o.write(manager,bytes(0x190));o.pack(manager+0x48,'I',boss_id)
        positions={}
        for n,v in enumerate(actors):
            inf=manager+0x10000+n*0x6000;node=manager+0x80000+n*16;positions[inf]=n+1
            o.pack(inf+0x5740,'I',v['id']);o.pack(inf+0x120c+0x4060,'I',v['flags']);o.pack(inf+0x120c+0x4000,'i',v['invuln'])
            o.pack(node,'3I',inf,node+16 if n+1<count else 0,node-16 if n else 0)
        if count:o.pack(manager+0x180,'I',manager+0x80000)
        found=o.call(0x41a9c0,args=(query&0xffffffff,));boss=o.call(0x417580,args=(0,));alive=o.call(0x41a980,args=(query&0xffffffff,));damageable=o.call(0x41a8c0)
        expected.append([positions.get(found,0),positions.get(boss,0),alive,damageable])
    with tempfile.TemporaryDirectory(prefix='th16-enemy-query-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):assert list(map(int,line.split()))==want,(n,cases[n],line,want)
    path=ROOT/'mod/GAME/original/16/enemy_manager.lua'
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),runtime_sha256=hashlib.sha256(path.read_bytes()).hexdigest(),
                 scope='完整41A9C0/417580/41A980/41A8C0，无函数桩；空链、1..4敌机、带符号/无符号ID、Boss缺失回退最后对象、删除标志、可受伤门及无敌计数。不含创建/删除/调度或完整游戏。')
    (ROOT/'tools/official-six/verification-th16-enemy-queries.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机对象查询原EXE对照通过',len(cases),'组，所有结果完全一致')

if __name__=='__main__':main()
