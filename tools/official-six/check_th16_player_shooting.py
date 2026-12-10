#!/usr/bin/env python3
"""TH16原始双射击时钟及主/季节SHT射击组调度。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from export_modern_players import parse
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local S=dofile('mod/GAME/original/16/player_shooting.lua');local M=dofile('mod/GAME/original/16/player_motion.lua');local T=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local out,calls={},{};local p=M.new(c.character,c.season,c.power,c.level,{},true);p.state=1
 if c.mode==0 then
  S.init(p,{fire=function(a,b)calls[#calls+1]={a,b}end})
  for n=0,383 do
   calls={};p.state=n%87>=80 and 4 or 1;S.tick(p,n%27<14,c.scale)
   local row={};for _,t in ipairs({p.short_time,p.long_time})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do row[#row+1]=t[k]end end
   row[#row+1]=#calls;for _,v in ipairs(calls)do row[#row+1]=v[1];row[#row+1]=v[2]end
   for i,v in ipairs(row)do row[i]=string.format('%.17g',v)end;print(table.concat(row,' '))
  end
 else
  p.focused=c.focused;S.init(p,{shoot=function(ref,time)calls[#calls+1]={ref,time}end})
  for n=0,119 do calls={};S.schedule(p,n%15,n);local row={#calls};for _,v in ipairs(calls)do row[#row+1]=v[1];row[#row+1]=v[2]end;print(table.concat(row,' '))end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);owner=o.scratch;main=owner+0x40000;season=owner+0x50000;calls=[];mode=[0]
    o.pack(0x4a6ef8,'I',owner)
    def hook(uc,address,length,user):
        if address==0x445470 and mode[0]!=0:return
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address==0x445470:calls.append(list(o.unpack(sp+4,'2i')));pop=8
        else:
            # LTCG的create入口参数通过固定原始函数的栈读取；只截获分配后的创建边界。
            ref,time=o.unpack(sp+4,'2i');calls.append([ref,time]);pop=12
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x445470,0x444e10):o.uc.hook_add(UC_HOOK_CODE,hook,begin=at,end=at)
    cases=[dict(mode=0,character=0,season=0,power=400,level=6,scale=scale)for scale in(.5,.995,1,1.5)]
    for character in range(4):
      for subseason in range(5):
       for variant in range(2):cases.append(dict(mode=1,character=character,season=subseason,power=(character+subseason+variant)%5*100,level=(subseason+variant)%7,focused=bool(variant),scale=1))
    expected=[];main_names=('pl00','pl02','pl03','pl01');season_names=('pl00sub','pl02sub','pl03sub','pl01sub','pl04sub')
    for c in cases:
        mode[0]=c['mode'];o.write(owner,bytes(0x2c900));o.pack(0x4a5788,'f',c['scale']);o.pack(owner+0x165a8,'i',1)
        if mode[0]==0:
            o.pack(owner+0x165cc,'iifII',-2,-1,-1,0,1);o.pack(owner+0x165e0,'iifII',-2,-1,-1,0,1)
            for n in range(384):
                calls.clear();o.pack(owner+0x165a8,'i',4 if n%87>=80 else 1);o.pack(0x4a52c8,'I',int(n%27<14));o.call(0x4455d0,ecx=owner)
                expected.append([*o.unpack(owner+0x165cc,'iifII'),*o.unpack(owner+0x165e0,'iifII'),len(calls),*(v for pair in calls for v in pair)])
        else:
            for address,name in((main,main_names[c['character']]),(season,season_names[c['season']])):
                raw=(a.inputs/'th16'/(name+'.sht')).read_bytes();o.write(address,raw);count=struct.unpack_from('<H',raw,2)[0];base=0x190+count*4
                for i in range(count):o.pack(address+0x190+i*4,'I',address+base+struct.unpack_from('<I',raw,0x190+i*4)[0])
            o.pack(owner+0x2c788,'2I',main,season);o.pack(owner+0x165c8,'I',int(c['focused']));o.pack(0x4a57e4,'3i',c['power'],400,100);thresholds=(0,100,230,390,590,840,1140,1140);o.pack(0x4a5838,'8i',*thresholds);o.pack(0x4a5808,'i',thresholds[c['level']])
            for n in range(120):calls.clear();o.call(0x445470,args=(n%15,n),ecx=owner);expected.append([len(calls),*(v for pair in calls for v in pair)])
    with tempfile.TemporaryDirectory(prefix='th16-player-shooting-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert got==want,(n,got,want)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],clock_frames=1536,schedule_frames=4800,cases=len(cases),max_absolute_error=0,
      scope='完整4455D0时钟（445470为记录边界）及完整445470主/季节SHT调度（444E10创建为记录边界）；四倍率、四机体五季节、长短周期、快慢表。子弹池为空且持续激光未占用；不含子弹创建、动画、命中/射击画面。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in('player_shooting.lua','players.lua','player_tables.lua','timer.lua')})
    (ROOT/'tools/official-six/verification-th16-player-shooting.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16双射击时钟/两类射击组通过',len(expected),'帧，最大差0')
if __name__=='__main__':main()
