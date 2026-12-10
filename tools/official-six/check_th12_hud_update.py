#!/usr/bin/env python3
"""完整41E020内Boss血条渐入、倒计时通知/精灵和声音发布的对应分支。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local sounds={}
OriginalANM={step=function(v)v.pending=0 end,signal=function(v,id)v.pending=id end,sprite=function(v,id)v.sprite=id end}
local real=dofile;dofile=function(path)
 if path=='mod/GAME/original/12/audio.lua'then return{queue=function(_,id)sounds[#sounds+1]=id end}end
 return real(path)
end
local H=dofile('mod/GAME/original/12/hud.lua');dofile=real
for _,c in ipairs(dofile(arg[1]))do
 sounds={};local s={master_flag=c.visible==1 and 1 or 0,boss_slots={},clock_seconds=c.seconds,clock_fraction=37}
 if c.visible~=2 then s.boss_slots[0]={life=c.life,total_life=1000}end
 local h={runtime={chapter=1,controller={lives=0,bombs=0,player={x=0,y=400}},resources={life_fragments=0,bomb_fragments=0},scene=s},life=0,bomb=0,
  life_fragments=0,bomb_fragments=0,lives={},bombs={},auxiliary={},paired={},gauges={[0]={.5,0}},bar=c.bar,previous_seconds=c.previous,
  boss_name={pending=0},stars={},star_count=0,boss_label_faded=false}
 for _,rows in ipairs({h.lives,h.bombs,h.auxiliary})do rows[1]={pending=0}end
 for i=1,2 do h.paired[i]={pending=0,sprite=-1}end
 H.update(h,1)
 print(table.concat({string.format('%.12g',h.bar),h.previous_seconds,h.paired[1].pending,h.paired[2].pending,
  h.paired[1].sprite,h.paired[2].sprite,h.gauges[0][1],sounds[1]or -1},' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    h=o.scratch;p=h+0x10000;boss=h+0x20000;master=h+0x30000;vm=h+0x40000;sounds=[];sprites={}
    for at,v in((0x4b43e4,h),(0x4b4514,p),(0x4b43dc,master)):o.pack(at,'I',v)
    o.pack(p+0x97c,'2f',0,400);o.pack(0x4b2ed0,'f',1)
    def service(uc,at,size,user):
        sp=uc.reg_read(REGISTERS['esp']);r=o.unpack(sp,'I')[0];n=0;value=0
        if at==0x455630:n=1;o.pack(o.unpack(sp+4,'I')[0]+0x3c4,'h',0)
        elif at==0x453d90:sounds.append(uc.reg_read(REGISTERS['edx']))
        elif at==0x454b80:sprites[uc.reg_read(REGISTERS['eax'])]=uc.reg_read(REGISTERS['ecx'])
        elif at==0x461920:n=1;value=vm
        elif at==0x4615a0:n=4;dest=o.unpack(sp+8,'I')[0];o.pack(dest,'I',1);value=dest
        elif at==0x461970:n=1
        else:raise AssertionError(hex(at))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+n*4);uc.reg_write(REGISTERS['eip'],r)
    for at in(0x455630,0x453d90,0x454b80,0x461920,0x4615a0,0x461970):o.uc.hook_add(UC_HOOK_CODE,service,begin=at,end=at)
    cases=[dict(seconds=s,previous=prev,life=life,bar=bar,visible=visible)for s,prev,life,bar,visible in itertools.product(
        (-1,0,4,5,9,10,99),(-1,0,4,5,9,10,99),(0,500,1000),(0,.4,1),(0,1,2))];expected=[]
    for c in cases:
        sounds.clear();sprites.clear();o.write(h,bytes(0x6d50));o.write(boss,bytes(0x2800));o.write(master,bytes(0x100))
        o.pack(h+0x6ccc,'I',0x4b2ed0);o.pack(h+0x6d38,'3i',c['seconds'],37,c['previous']);o.pack(h+0x6ce8,'f',c['bar']);c['bar']=o.unpack(h+0x6ce8,'f')[0]
        o.pack(h+0x6cf8,'f',.5);o.pack(h+0x6c78,'I',1);o.pack(master+0x1c,'I',0 if c['visible']==2 else boss);o.pack(master+0x3c,'I',c['visible']==1)
        o.pack(boss+0x2648,'2i',c['life'],1000);o.pack(boss+0x26f8,'I',1)
        for at in(0x4f48,0x53fc):o.pack(h+at,'I',vm)
        o.call(0x41e020,edi=h)
        expected.append([o.unpack(h+0x6ce8,'f')[0],o.unpack(h+0x6d40,'i')[0],o.unpack(h+0x4f14,'h')[0],o.unpack(h+0x53c8,'h')[0],
            sprites.get(h+0x4b50,-1),sprites.get(h+0x5004,-1),o.unpack(h+0x6cf8,'f')[0],sounds[0]if sounds else -1])
        assert len(sounds)<=1
    with tempfile.TemporaryDirectory(prefix='th12-hud-update-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for c,want,line in zip(cases,expected,actual):
        got=list(map(float,line.split()))
        for x,y in zip(want,got):maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-10,rel_tol=1e-10),(c,want,got)
    p=ROOT/'mod/GAME/original/12/hud.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),max_absolute_error=maximum,runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='完整41E020函数，Boss血条渐入/下降/无Boss清空、计时精灵、7/8/9通知和11/12声音；自机不触发HUD避让、无对话、关闭Boss注释分支，ANM执行/工厂/查找/绑定与声音为记录边界；不覆盖其它HUD更新分支或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-hud-update.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12 HUD血条/倒计时更新',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
