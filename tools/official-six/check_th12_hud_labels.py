#!/usr/bin/env python3
"""41E020原作Boss名、剩余星数及自机接近时的渐隐通知。"""
import argparse,hashlib,itertools,json,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local events,nextid={},1000
OriginalANM={signal=function(v,id)events[#events+1]='signal:'..v.tag..':'..id end,
 new=function(_,_,script,_,_,_,_,context)
  nextid=nextid+1;events[#events+1]='new:'..script..':'..nextid;return{tag=nextid}
 end}
local H=dofile('mod/GAME/original/12/hud.lua')
for _,c in ipairs(dofile(arg[1]))do
 events={};nextid=1000
 local h={runtime={chapter=c.chapter,scene={stage_setting=c.setting},controller={player={x=c.x,y=c.y}}},
  boss_visible=c.active,boss_label_faded=c.faded,stars={},star_count=c.count}
 if c.name then h.boss_name={tag=200}end
 for i=1,c.old do h.stars[i]={tag=300+i}end
 H.update_labels(h)
 events[#events+1]='state:'..(h.boss_label_faded and 1 or 0)..':'..(h.boss_name and h.boss_name.tag or 0)
 for i=1,10 do events[#events+1]=tostring(h.stars[i]and h.stars[i].tag or 0)end
 print(table.concat(events,'|'))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    h=o.scratch;p=h+0x10000;boss=h+0x20000;master=h+0x30000;vm=h+0x40000;events=[];nextid=[1000]
    for at,v in((0x4b43e4,h),(0x4b4514,p),(0x4b43dc,master)):o.pack(at,'I',v)
    o.pack(0x4b2ed0,'f',1)
    def service(uc,at,size,user):
        sp=uc.reg_read(REGISTERS['esp']);r=o.unpack(sp,'I')[0];n=0;value=0
        if at==0x455630:n=1
        elif at==0x461970:
            n=1;id=o.unpack(sp+4,'I')[0]
            if id:events.append(f'signal:{id}:{uc.reg_read(REGISTERS["ebx"])}')
        elif at==0x4615a0:
            n=4;dest,script=o.unpack(sp+8,'2I');nextid[0]+=1;o.pack(dest,'I',nextid[0]);value=dest;events.append(f'new:{script}:{nextid[0]}')
        elif at==0x461920:n=1;value=vm
        else:raise AssertionError(hex(at))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+n*4);uc.reg_write(REGISTERS['eip'],r)
    for at in(0x455630,0x461970,0x4615a0,0x461920):o.uc.hook_add(UC_HOOK_CODE,service,begin=at,end=at)
    positions=((-65,64),(-64,64),(0,79),(1,79),(-65,80),(-65,81))
    cases=[dict(chapter=ch,setting=s,x=xy[0],y=xy[1],faded=f,name=n,old=old,count=count,active=active)
        for ch,s,xy,f,n,old,count,active in itertools.product(range(1,8),(23,24),positions,(False,True),(False,True),(0,3,10),(-1,0,2,10),(False,True))];expected=[]
    for c in cases:
        events.clear();nextid[0]=1000;o.write(h,bytes(0x6d50));o.write(boss,bytes(0x2800));o.write(master,bytes(0x100))
        o.pack(h+0x6ccc,'I',0x4b2ed0);o.pack(h+0x6d38,'3i',-1,0,-1);o.pack(h+0x6d18,'I',8 if c['faded']else 0)
        o.pack(h+0x6c78,'I',200 if c['name']else 0);o.pack(h+0x6cf4,'i',c['count'])
        for i in range(c['old']):o.pack(h+0x6c7c+i*4,'I',301+i)
        o.pack(master+0x1c,'I',boss if c['active']else 0);o.pack(boss+0x2648,'2i',500,1000);o.pack(boss+0x26f8,'I',1)
        o.pack(p+0x97c,'2f',c['x'],c['y']);o.pack(0x4b0cb0,'i',c['chapter']);o.pack(0x4b0cb8,'i',c['setting']);o.call(0x41e020,edi=h)
        events.append('state:'+str(int(bool(o.unpack(h+0x6d18,'I')[0]&8)))+':'+str(o.unpack(h+0x6c78,'I')[0]))
        events.extend(str(n)for n in o.unpack(h+0x6c7c,'10I'));expected.append('|'.join(events))
    with tempfile.TemporaryDirectory(prefix='th12-hud-labels-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for c,want,got in zip(cases,expected,actual):assert want==got,(c,want,got)
    p=ROOT/'mod/GAME/original/12/hud.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='完整41E020的Boss名创建/退场、七面主/中Boss分支、十个剩余星槽及64/80和-64/0处渐隐滞后；ANM工厂/信号/执行/查找为记录边界，关闭Boss注释与对话分支；不含动画像素、其余HUD或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-hud-labels.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12 Boss名/剩余星数',len(cases),'组通过')
if __name__=='__main__':main()
