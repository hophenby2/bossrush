#!/usr/bin/env python3
"""完整TH16 445A30：伤害区几何、间隔、去重、回调副作用、上限及记分。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local D=dofile('mod/GAME/original/16/player_damage.lua');local bit=require('bit')
for _,c in ipairs(dofile(arg[1]))do
 local events,score,bombs={},-999,0;local p=D.new({bomb_damage=function()if c.bomb_active then bombs=bombs+1;return c.bomb_damage end;return 0 end,
  hit=function(a)events[#events+1]=tonumber(a.bullet_index);a.damage=a.damage-2;if c.clear then a.flags=bit.band(a.flags,bit.bnot(1))end;return a.damage+5 end,
  score=function(n)score=n end})
 for i,r in ipairs(c.records)do local a=p.records[r.index]
  a.flags,a.damage,a.total,a.limit,a.period,a.last_enemy,a.callback,a.bullet_index=r.flags,r.damage,r.total,r.limit,r.period,r.last,r.callback,i-1
  a.motion.pos.x,a.motion.pos.y,a.motion.pos.z=r.x,r.y,.25;a.radius,a.width,a.height,a.angle=r.radius,r.width,r.height,r.angle
  a.time.current,a.time.previous=r.current,r.previous
 end
 local total,bomb,impact=D.sample(p,{state_time={current=c.frame,previous=c.previous},data={max_damage=c.maximum}},c.position,c.size,c.angle,c.radius,c.no_score,c.enemy)
 local out={total,bomb==nil and 77 or bomb and 1 or 0,impact and impact.x or -1,impact and impact.y or -2,impact and impact.z or -3,#events,score,bombs}
 for _,r in ipairs(c.records)do local a=p.records[r.index];for _,n in ipairs({a.flags,a.damage,a.total,a.last_enemy,a.hit_enemy})do out[#out+1]=tonumber(n)end end
 for _,n in ipairs(events)do out[#out+1]=n end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    owner=o.scratch;pool=owner+0xd114;pos=owner+0x30000;size=pos+16;hit=pos+32;impact=pos+48;sht=pos+128;bomb=pos+512;vtable=bomb+128;stub=o.returned+0x300;o.write(stub,b'\xc2\x08\x00');o.pack(0x4a6ef8,'I',owner);o.pack(owner+0x2c788,'I',sht);o.pack(0x4a6da8,'I',bomb);o.pack(bomb,'I',vtable);o.pack(vtable+12,'I',stub)
    state={};c={}
    def boundary(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0
        if address==stub:state['bombs']+=1;result=c['bomb_damage'];pop=8
        elif address==0x43e080:state['score']=o.unpack(sp+4,'i')[0];pop=4
        else:
            record=uc.reg_read(REGISTERS['ecx']);state['events'].append(o.unpack(record+0x88,'i')[0]);damage=o.unpack(record+0x74,'i')[0]-2;o.pack(record+0x74,'i',damage)
            if c['clear']:o.pack(record,'I',o.unpack(record,'I')[0]&~1)
            result=damage+5;pop=12
        uc.reg_write(REGISTERS['eax'],result&0xffffffff);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(stub,0x43e080,0x445d40,0x4474a0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[]
    for n in range(768):
        c=dict(frame=n%37,previous=n%37 if n%13==0 else n%37-1,position=dict(x=f((n%17-8)*3.125),y=f(128+(n%19-9)*2.5),z=0),
          size=dict(x=(8,32,64)[n%3],y=(8,16,48)[n%3],z=0)if n%2 else None,angle=f((n%11-5)*.17),radius=(0,4,16,32)[n%4],no_score=n%3==0,enemy=0 if n%7==0 else 17,maximum=(60,120)[n%2],bomb_active=n%5==0,bomb_damage=n%9*7,clear=n%2==0,records=[])
        o.write(pool,bytes(0x94*256));o.pack(owner+0x624,'2i',c['previous'],c['frame']);o.pack(sht+0x28,'i',c['maximum']);o.pack(bomb+0x30,'i',int(c['bomb_active']));o.pack(pos,'3f',*c['position'].values());o.pack(size,'3f',*(c['size'].values()if c['size']else(0,0,0)));o.pack(hit,'i',77);o.pack(impact,'3f',-1,-2,-3)
        for i in range(32):
            r=dict(index=i*7,flags=1|(2 if i%4 else 0)|(4 if i%5==0 else 0),damage=(i%7)*3-2,total=(n%9)*10,limit=40 if i%3==0 else 9999999,period=i%4+1,last=c['enemy']if i%5==0 else 0,callback=i%3,x=f((i%8-4)*12),y=f(128+(i%7-3)*8),radius=4+i%3*8,width=12+i%5*8,height=8+i%7*4,angle=f(.17*(i%9-4)),current=c['frame']+i-16,previous=c['frame']+i-16 if i%7==0 else c['frame']+i-17)
            c['records'].append(r);at=pool+r['index']*0x94;o.pack(at,'I6f',r['flags'],r['radius'],0,r['angle'],0,r['width'],r['height']);o.pack(at+0x1c,'3f',r['x'],r['y'],.25);o.pack(at+0x60,'iifII',r['previous'],r['current'],r['current'],0,1);o.pack(at+0x74,'8i',r['damage'],r['total'],r['limit'],r['period'],r['last'],i,0,r['callback'])
        cases.append(c);state={'events':[],'score':-999,'bombs':0};o.uc.reg_write(UC_X86_REG_XMM3,bits(c['angle']));result=o.call(0x445a30,args=(pos,size if c['size']else 0,bits(c['radius']),hit,impact,int(c['no_score']),c['enemy']));result=result-2**32 if result>=2**31 else result
        out=[result,o.unpack(hit,'i')[0],*o.unpack(impact,'3f'),len(state['events']),state['score'],state['bombs']]
        for r in c['records']:
            at=pool+r['index']*0x94;out.extend((o.unpack(at,'I')[0],*o.unpack(at+0x74,'2i'),o.unpack(at+0x84,'i')[0],o.unpack(at+0x8c,'i')[0]))
        out.extend(state['events']);expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-damage-sample-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert got==want,(n,[(i,x,y)for i,(x,y)in enumerate(zip(got,want))if x!=y][:12],len(got),len(want))
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),sampled_records=len(cases)*32,max_absolute_error=0,
      scope='完整445A30及完整403D30/4049C0几何；计时门、间隔、敌机去重、无记分采样、回调写回、命中位置、累计限额和SHT上限。Bomb虚调用、两种命中回调及43E080加分为显式返回/写回记录边界；未执行实际Bomb/子弹命中动画或游戏内画面。',code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in('player_damage.lua','collision_geometry.lua')})
    (ROOT/'tools/official-six/verification-th16-player-damage-sample.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16持续伤害采样通过',len(cases),'组、',len(cases)*32,'记录，差0')
if __name__=='__main__':main()
