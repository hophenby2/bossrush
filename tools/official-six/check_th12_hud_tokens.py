#!/usr/bin/env python3
"""4214B0/421690/421A60三色物理页、动画通知和收取特效调用顺序。"""
import argparse,hashlib,itertools,json,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local events={}
OriginalANM={signal=function(v,id)v.pending=id end,
 step=function(v)events[#events+1]='step:'..v.tag..':'..v.pending;v.pending=0 end,
 sprite=function(v,id)events[#events+1]='sprite:'..v.tag..':'..id end,
 new=function(game,file,id,_,_,_,_,context)
  events[#events+1]='create:'..id..':'..context.default_layer;return{tag=5,pending=0}
 end}
local H=dofile('mod/GAME/original/12/hud.lua')
for _,c in ipairs(dofile(arg[1]))do
 events={};local h={cursor=c.cursor,auxiliary={},runtime={scene={scale=1},resources={queue=c.queue}}}
 for i=1,4 do h.auxiliary[i]={tag=i,pending=0}end
 if c.op=='token'then H.token(h,c.value)elseif c.op=='flash'then H.token_flash(h,c.value)else H.rotate_tokens(h)end
 events[#events+1]='cursor:'..h.cursor;print(table.concat(events,'|'))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    h=o.scratch;dynamic=h+0x10000;front=h+0x20000;events=[]
    o.pack(0x4b43e4,'I',h)
    def tag(vm):return 5 if vm==dynamic else (vm-h-0x54b8)//0x4b4+1
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);r=o.unpack(sp,'I')[0];argc=0;value=0
        if address==0x455630:
            argc=1;vm=o.unpack(sp+4,'I')[0];events.append(f'step:{tag(vm)}:{o.unpack(vm+0x3c4,"h")[0]}');o.pack(vm+0x3c4,'h',0)
        elif address==0x454b80:events.append(f'sprite:{tag(uc.reg_read(REGISTERS["eax"]))}:{uc.reg_read(REGISTERS["ecx"])}')
        elif address==0x4615a0:
            argc=4;dest,script=o.unpack(sp+8,'2I');events.append(f'create:{script}:{uc.reg_read(REGISTERS["eax"])}');o.pack(dest,'I',5);value=dest
        elif address==0x461920:argc=1;value=dynamic
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+argc*4);uc.reg_write(REGISTERS['eip'],r)
    for at in(0x455630,0x454b80,0x4615a0,0x461920):o.uc.hook_add(UC_HOOK_CODE,service,begin=at,end=at)
    cases=[]
    for cursor,queue in itertools.product(range(3),itertools.product(range(4),repeat=3)):
        for op,values in(('token',(-1,0,1,2)),('flash',(0,1,-1)),('rotate',(0,))):
            cases.extend(dict(cursor=cursor,queue=list(queue),op=op,value=value)for value in values)
    expected=[]
    for c in cases:
        events.clear();o.write(h,bytes(0x6d50));o.write(dynamic,bytes(0x4b4));o.pack(h+0x6788,'i',c['cursor']);o.pack(h+0x6d44,'I',front)
        o.pack(0x4b0c4c,'3i',*c['queue'])
        for i in range(4):o.pack(h+0x54b8+i*0x4b4+0x3f8,'I',front)
        if c['op']=='token':o.call(0x4214b0,args=(h,c['value']&0xffffffff))
        elif c['op']=='flash':o.call(0x421690,args=(c['value']&0xffffffff,))
        else:o.call(0x421a60)
        events.append('cursor:'+str(o.unpack(h+0x6788,'i')[0]));expected.append('|'.join(events))
    with tempfile.TemporaryDirectory(prefix='th12-hud-tokens-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for c,want,got in zip(cases,expected,actual):assert got==want,(c,want,got)
    p=ROOT/'mod/GAME/original/12/hud.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='三张原始函数完整执行，三种cursor、全部4^3色值、收取/闪烁/轮换顺序；ANM工厂、查找、Execute和sprite绑定为调用记录边界，VM文件有效且回调为空；不含动画像素或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-hud-tokens.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12 UFO HUD',len(cases),'组通过')
if __name__=='__main__':main()
