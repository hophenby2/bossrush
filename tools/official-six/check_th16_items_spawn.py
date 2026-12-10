#!/usr/bin/env python3
"""原始430960物品工厂、LIFO复用、满池、延迟门及真实FSINCOS。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local old=dofile;local events
local function log(...)for _,x in ipairs({...})do events[#events+1]=x end end
dofile=function(path)
 if path=='mod/GAME/original/16/anm_manager.lua'then return{
  copy_into=function(m,a,script,v)log(1,script);return v or{flags_lo=0,color_1={0,0,0,0},pos={0,0,0},children={}}end,
  create=function(m,a,script,p)log(2,script,unpack(p));return{manager_id=1}end}
 elseif path=='mod/GAME/original/16/anm_vm.lua'then return{run=function()end}
 else return old(path)end
end
local I=old('mod/GAME/original/16/items.lua');dofile=old
for _,c in ipairs(old(arg[1]))do
 local w={animations={},item_spawn_count=0};local m=I.new(w,{scale=function()return 1 end,centered_sound=function(id)log(3,id)end})
 m.normal_free={600};m.cancel_free={4696};m.total_items_created=c.total;m.num_cancel_items_this_frame=c.cancel_count
 local last
 for step=1,3 do
  events={};local i=I.spawn(m,c.kind,c.pos,c.angle,c.speed,99,c.force);last=i or last
  local out={i and i.index or 0,m.total_items_created,w.item_spawn_count,m.count,m.normal_free[#m.normal_free]or 0,m.cancel_free[#m.cancel_free]or 0,
   last.state,last.kind,last.position.x,last.position.y,last.position.z,last.velocity.x,last.velocity.y,last.velocity.z,last.speed,last.angle}
  for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=last.time[k]end
  out[#out+1]=last.unk_c58;out[#out+1]=last.speed_towards_player;out[#out+1]=last.intangibility;out[#out+1]=last.unk_c64 or 0;out[#out+1]=last.force
  for _,x in ipairs(last.vm and last.vm.color_1 or{0,0,0,0})do out[#out+1]=x end
  for _,x in ipairs(events)do out[#out+1]=x end;for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
  if step==1 then I.release(m,i)end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    manager=0x5000000;o.uc.mem_map(manager,0x2000000);heads=(manager+0xe4b954,manager+0xe4b964);slots={600:manager+0x14+599*0xc78,4696:manager+0x14+4695*0xc78};pos=o.scratch;events=[]
    bullet_manager=0x8000000;o.uc.mem_map(bullet_manager,4096);o.uc.mem_map((bullet_manager+0x1403b24)&~4095,4096)
    o.pack(0x4a6ddc,'I',manager);o.pack(0x4a6dac,'I',bullet_manager);o.pack(0x4a6db8,'I',pos+0x3000)
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0
        if address==0x40d460:_,script=o.unpack(sp+4,'Ii');events.extend((1,script));pop=8
        elif address==0x40e5c0:
            out,script,p=o.unpack(sp+4,'3I');events.extend((2,script,*o.unpack(p,'3f')));o.pack(out,'I',1);result=out;pop=24
        else:assert address==0x45e150;events.extend((3,o.unpack(sp+4,'i')[0]));pop=8
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x40d460,0x40e5c0,0x45e150):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
    cases=[];expected=[]
    for kind,n in itertools.product(range(1,17),range(12)):
        c=dict(kind=kind,total=n%4*1024,cancel_count=(0,255,256,511,512,1023,1024)[n%7],pos=dict(x=(-256,-192,0,192,256)[n%5],y=128.125,z=.5),angle=(-1.75,0,1.125)[n%3],speed=(0,.5,2.2)[n%3],force=n%2);cases.append(c)
        for index,head in zip((600,4696),heads):
            ptr=slots[index];o.write(ptr,bytes(0xc78));o.pack(ptr,'4I',head,0,head,0);o.pack(head,'4I',0,ptr,0,0)
        o.pack(manager+0x1c972e0,'3i',c['total'],c['cancel_count'],0);o.pack(0x4a587c,'i',0);o.pack(pos,'3f',*c['pos'].values());last=0;count=0
        for step in range(1,4):
            events.clear()
            try:result=o.call(0x430960,args=(kind,pos,77,bits(c['angle']),bits(c['speed']),99,c['force']))
            except Exception as error:raise RuntimeError((c,step,hex(o.uc.reg_read(REGISTERS['eip']))))from error
            last=result or last
            if result:count+=1
            index=next((n for n,p in slots.items()if p==result),0)
            free=[next((n for n,p in slots.items()if p==o.unpack(h+4,'I')[0]),0)for h in heads]
            row=[index,o.unpack(manager+0x1c972e0,'i')[0],o.unpack(0x4a587c,'i')[0],count,*free,*o.unpack(last+0xc50,'2i'),*o.unpack(last+0xc08,'8f'),*o.unpack(last+0xc28,'iifII'),*o.unpack(last+0xc58,'ifi2i')]
            blue,green,red,alpha=o.unpack(last+0x10+0x520,'4B');row.extend((red,green,blue,alpha));row.extend(events);expected.append(row)
            if step==1:o.call(0x430d90,ecx=result);count-=1
    with tempfile.TemporaryDirectory(prefix='th16-items-spawn-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,cases[n//3],len(got),len(want),got,want)
        for k,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-7),(n//3,n%3,cases[n//3],k,x,y)
    path='mod/GAME/original/16/items.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),states=len(expected),max_absolute_error=maximum,scope='完整430960及430D90回收，16种物品、三组角/速度、X夹取、DDC转换、四档延迟门、LIFO复用和满池计数，FSINCOS未替换；ANM复制/执行/创建与声音为明确边界。不含物品逐帧运动/拾取/绘制或整游戏。',code_sha256=hashlib.sha256((ROOT/path).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-items-spawn.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16物品工厂原EXE通过',len(cases),'组、',len(expected),'状态，最大差',maximum)
if __name__=='__main__':main()
