#!/usr/bin/env python3
"""TH16完整431510与41AA40：激光链、冻结、两位删除标记和时钟。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local M=dofile('mod/GAME/original/16/laser_manager.lua');local T=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local frame=0;local calls={tick=0,destroy=0,contact=0};local methods={
  tick=function(l)calls.tick=calls.tick+1;return frame==l.id%6+3 and 1 or 0 end,
  destroy=function()calls.destroy=calls.destroy+1 end,contact=function(_,g)assert(g==1);calls.contact=calls.contact+1 end}
 local m=M.new({types={[0]=methods}})
 for i=1,7 do local l={id=i,state=c.cancelled and i==3 and 1 or 2,kind=0,ticked=false,pending_delete=(i+c.shift)%4,frozen=i%3==0 and 1 or 0,timer=T.new(),methods=methods}
  T.set(l.timer,0);l.previous=m.last;if m.last then m.last.next=l else m.first=l end;m.last=l;m.count=m.count+1
 end
 for n=1,12 do
  frame=n;M.update(m,c.scale);local out={m.count,m.last and m.last.id or 0,calls.tick,calls.destroy,calls.contact}
  local l=m.first
  while l do
   for _,v in ipairs({l.id,l.pending_delete,l.ticked and 1 or 0,l.frozen,l.timer.previous,l.timer.current,l.timer.fraction,l.timer.speed_index,l.timer.control})do out[#out+1]=v end
   l=l.next
  end
  for _,id in ipairs({0,1,3,7,99,-1})do local found=M.find(m,id);out[#out+1]=found and found.id or 0 end
  for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    manager=o.scratch;nodes=manager+0x10000;vtable=manager+0x20000;callbacks=o.returned+0x100
    o.pack(0x4a6ee0,'I',manager);o.pack(vtable+0x10,'3I',callbacks,callbacks+16,callbacks+32);o.pack(vtable+0x34,'I',callbacks+48)
    calls={};state={}
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];value=0;count=0
        if address==callbacks:
            calls['tick']+=1;id=o.unpack(uc.reg_read(REGISTERS['ecx'])+0x80,'i')[0];value=int(state['frame']==id%6+3)
        elif address==callbacks+32:calls['destroy']+=1
        elif address==callbacks+48:assert o.unpack(sp+4,'i')[0]==1;calls['contact']+=1;count=1
        elif address==0x4749df:pass
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for at in(callbacks,callbacks+32,callbacks+48,0x4749df):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[dict(scale=scale,shift=shift,cancelled=cancelled)for scale,shift,cancelled in itertools.product((0,.5,.995,1,1.5),range(4),(False,True))];expected=[];owners=[]
    for ci,c in enumerate(cases):
        o.write(manager,bytes(0x610));o.pack(manager+0x14,'I',nodes);o.pack(manager+0x5e0,'2I',nodes+6*0x600,7);calls={'tick':0,'destroy':0,'contact':0}
        for i in range(7):
            at=nodes+i*0x600;o.write(at,bytes(0x5d4));previous=nodes+(i-1)*0x600 if i else manager+0xc;next=nodes+(i+1)*0x600 if i<6 else 0
            flags=(((i+1+c['shift'])%4)<<1)|(8 if(i+1)%3==0 else 0);o.pack(at,'4I',vtable,previous,next,flags)
            o.pack(at+0x10,'i',1 if c['cancelled']and i==2 else 2);o.pack(at+0x18,'iifII',-1,0,0,0,1);o.pack(at+0x80,'i',i+1)
        o.pack(0x4a5788,'f',c['scale'])
        for frame in range(1,13):
            state['frame']=frame;o.call(0x431510,ecx=manager);tail=o.unpack(manager+0x5e0,'I')[0]
            row=[o.unpack(manager+0x5e4,'i')[0],0 if tail==manager+0xc else o.unpack(tail+0x80,'i')[0],calls['tick'],calls['destroy'],calls['contact']]
            at=o.unpack(manager+0x14,'I')[0]
            while at:
                flags=o.unpack(at+0xc,'I')[0];row.extend((o.unpack(at+0x80,'i')[0],(flags>>1)&3,flags&1,(flags>>3)&1,*o.unpack(at+0x18,'iifII')));at=o.unpack(at+8,'I')[0]
            for id in(0,1,3,7,99,-1):
                at=o.call(0x41aa40,args=(id&0xffffffff,0));row.append(o.unpack(at+0x80,'i')[0]if at else 0)
            expected.append(row);owners.append((ci,frame))
    with tempfile.TemporaryDirectory(prefix='th16-laser-manager-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[n],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-6),(owners[n],field,x,y)
    files=('laser_manager.lua','timer.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),states=len(actual),max_absolute_error=maximum,
        scope='完整431510/41AA40，活动链/头尾/查询、两位pending_delete含3到0回卷、取消/冻结/完成和五倍率时钟；虚方法tick/contact/destroy及sized-delete为显式边界，不含分配器、具体激光内部和绘制。',
        code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-laser-manager.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16 激光管理原EXE对照通过',len(cases),'组、',len(actual),'状态，最大差',maximum)
if __name__=='__main__':main()
