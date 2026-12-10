#!/usr/bin/env python3
"""41A6F0完整阈值函数：生命/超时转段及原始HUD倒计时发布。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local A=dofile('mod/GAME/original/12/actor.lua')
for _,c in ipairs(dofile(arg[1]))do
 local clock={-1,0};local a={life=c.life,frame=c.frame,frame_fraction=c.frame,flags=0x800000,slots={},host={event=function(name,_,x,y)if name=='clock'then clock={x,y}else assert(name=='timeout')end end}}
 for i=0,7 do a.slots[i]={life=-1,time=-1}end
 a.slots[c.index]={life=c.limit,time=c.time,life_script=1,time_script=2}
 local next=A.transition(a)or 0
 print(table.concat({next,a.life,a.life_remaining,a.baseline,a.frame,a.frame_fraction,a.flags,clock[1],clock[2],a.slots[c.index].life},' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    actor=o.scratch;host=actor+0x10000;distortion=actor+0x20000;o.pack(0x4b43e4,'I',host);o.pack(0x4b43cc,'I',distortion);o.pack(distortion+0x7c,'I',8)
    cases=[dict(zip(('life','limit','time','frame','index'),v))for v in itertools.product((0,80,500,1000),(-1,0,100,500),(-1,1,120,6000,6001,12000),(0,1,119,120,5999,6000,6001,12001),(0,3,7))];expected=[]
    for c in cases:
        o.write(actor,bytes(0x2800));o.pack(host+0x6d38,'2i',-1,0);o.pack(actor+0x2648,'i',c['life']);o.pack(actor+0x26f8,'I',0x800000)
        o.pack(actor+0x12ac,'iifII',c['frame']-1,c['frame'],c['frame'],0x4b2ed0,1)
        for i in range(8):o.pack(actor+0x270c+i*16,'4i',-1,-1,0,0)
        o.pack(actor+0x270c+c['index']*16,'4i',c['limit'],c['time'],1,2)
        next=o.call(0x41a6f0,ecx=actor)
        expected.append([next,o.unpack(actor+0x2648,'i')[0],o.unpack(actor+0x2650,'i')[0],o.unpack(actor+0x2658,'i')[0],
            *o.unpack(actor+0x12b0,'if'),o.unpack(actor+0x26f8,'I')[0],*o.unpack(host+0x6d38,'2i'),o.unpack(actor+0x270c+c['index']*16,'i')[0]])
    with tempfile.TemporaryDirectory(prefix='th12-thresholds-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for c,wanted,line in zip(cases,expected,actual):assert list(map(float,line.split()))==wanted,(c,line,wanted)
    p=ROOT/'mod/GAME/original/12/actor.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),scope='41A6F0完整阈值函数，八槽中的0/3/7槽、生命和超时返回、计时器重置、超时位、99秒钳位与负剩余时间；无函数桩，符卡门设存活位8以隔离额外失效分支；不含调用后执行新ECL或游戏内验收。')
    (ROOT/'tools/official-six/verification-th12-thresholds.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12原始阈值/倒计时',len(cases),'组通过')
if __name__=='__main__':main()
