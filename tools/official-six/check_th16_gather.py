#!/usr/bin/env python3
"""TH16聚光405670/405700/405F20/405ED0；子VM工厂、ID查询和D3DX为显式边界。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
def f(x):return struct.unpack('<f',struct.pack('<f',x))[0]
LUA=r'''
local E=dofile('mod/GAME/original/16/effects.lua');local VM=dofile('mod/GAME/original/16/anm_vm.lua');local R=dofile('mod/GAME/original/16/random.lua')
local function dump(out)for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))end
for _,c in ipairs(dofile(arg[1]))do
 local manager={ids={}};local random=R.new(c.seed);local effect=E.new(manager,random);local children={}
 effect.create_child=function(script)
  local id=#children+1;local v=VM.new({scripts={[0]={{-1,-1}}}},0,{});v.manager_id=id;v.created_script=script
  children[id]=v;manager.ids[id]=v;return v
 end
 local v=VM.new({scripts={[0]={{-1,-1}}}},0,{});v.entity_pos={12.25,128,-2};v.rotation[3]=dofile('mod/GAME/original/modern_vm.lua').f32(.7);v.vars[10035]=.25;v.vars[10000]=c.time;v.color_1={64,128,255,193};v.slowdown=.25
 E.init(effect,v,1)
 for frame=1,100 do
  v.entity_pos[1]=12.25+frame*.125
  if c.interrupt and frame==20 then E.interrupt(effect,v,1,c.scale)end
  local result=E.tick(effect,v,c.scale)
  if frame%5==0 then
   local d=v.effect;local out={result,#children,random.seed,random.calls,d.timer.previous,d.timer.current,d.timer.fraction}
   for _,p in ipairs({d.mid_center,d.start_center,d.end_center})do for _,n in ipairs(p)do out[#out+1]=n end end
   for i=0,199 do out[#out+1]=d.ids[i];out[#out+1]=d.states[i]end;dump(out)
   for i,child in ipairs(children)do
    local out={child.created_script,child.slowdown,child.time_in_script.current};for _,n in ipairs(child.color_1)do out[#out+1]=n end
    out[#out+1]=child.vars[10000];local q=child.pos_i
    for _,p in ipairs({q.initial,q.goal,q.bezier_1,q.bezier_2,q.current})do for _,n in ipairs(p)do out[#out+1]=n end end
    for _,n in ipairs({q.time.previous,q.time.current,q.time.fraction,q.time.speed_index,q.time.control,q.duration,q.mode})do out[#out+1]=n end
    for _,p in ipairs({d.mids[i-1],d.tangents[i-1]})do for _,n in ipairs(p)do out[#out+1]=n end end;dump(out)
   end
  end
  for _,child in ipairs(children)do child.time_in_script.current=child.time_in_script.current+1 end
 end
 E.destroy(effect,v)
 for _,child in ipairs(children)do assert(child.pc==-1 and require('bit').band(child.flags_lo,1)==0)end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    vm=o.scratch;data=vm+0x10000;childbase=vm+0x20000;normalize_address=o.returned+0x100;o.pack(0x48b264,'I',normalize_address)
    records=[]
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];value=0;count=0
        if address==normalize_address:
            out,source=o.unpack(sp+4,'2I');x,y,z=o.unpack(source,'3f');length=f(math.sqrt(f(f(f(x*x)+f(y*y))+f(z*z))))
            o.pack(out,'3f',*(f(n/length)if length else 0 for n in(x,y,z)));value=out;count=2
        elif address==0x477fa7:assert o.unpack(sp+4,'I')[0]==0x193c;value=data
        elif address==0x406380:
            out,script,layer,ptr=o.unpack(sp+4,'4I');assert layer==0xffffffff and ptr==0
            at=childbase+len(records)*0x600;records.append((at,script));o.write(at,bytes(0x5fc));o.pack(out,'I',len(records));value=out;count=4
        elif address==0x46efa0:
            id=o.unpack(sp+4,'I')[0];value=records[id-1][0]if id else 0;count=1
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for at in(normalize_address,0x477fa7,0x406380,0x46efa0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    o.pack(0x4a6db8,'I',vm+0x90000)
    cases=[dict(seed=seed,scale=scale,time=time,interrupt=interrupt)for seed,scale,time,interrupt in itertools.product((0,12345),(.5,.995,1.5),(7,23),(False,True))]
    expected=[];owners=[]
    for ci,c in enumerate(cases):
        records.clear();o.write(vm,bytes(0x5fc));o.pack(vm+0x5e0,'3f',12.25,128,-2);o.pack(vm+0x40,'f',.7);o.pack(vm+0x4c8,'f',.25);o.pack(vm+0x4a0,'i',c['time']);o.pack(vm+0x520,'4B',255,128,64,193);o.pack(vm+0x5b4,'f',.25)
        o.pack(0x4a6d88,'HHI',c['seed'],0,0);o.pack(0x4a5788,'f',c['scale']);o.call(0x405670,ecx=vm)
        for frame in range(1,101):
            o.pack(vm+0x5e0,'f',12.25+frame*.125)
            if c['interrupt']and frame==20:o.call(0x405f20,ecx=vm,edx=1)
            result=o.call(0x405700,ecx=vm,budget=1000000);result=result-2**32 if result>=2**31 else result
            if frame%5==0:
                row=[result,len(records),o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0],*o.unpack(data+0x1928,'iif'),*o.unpack(data+0x1900,'9f')]
                for i in range(200):row.extend((o.unpack(data+i*4,'I')[0],o.unpack(data+0x15e0+i*4,'i')[0]))
                expected.append(row);owners.append((ci,frame,'state'))
                for i,(at,script)in enumerate(records):
                    b,g,r,alpha=o.unpack(at+0x520,'4B');row=[script,o.unpack(at+0x5b4,'f')[0],o.unpack(at+0x558,'i')[0],r,g,b,alpha,o.unpack(at+0x4a0,'i')[0]]
                    row.extend(o.unpack(at+0x8c,'15f'));row.extend(o.unpack(at+0xc8,'iifIIii'));row.extend(o.unpack(data+0x320+i*12,'3f'));row.extend(o.unpack(data+0xc80+i*12,'3f'))
                    expected.append(row);owners.append((ci,frame,i))
            for at,_ in records:o.pack(at+0x558,'i',o.unpack(at+0x558,'i')[0]+1)
        o.call(0x405ed0,ecx=vm)
        for at,_ in records:assert o.unpack(at+0x28,'i')[0]==-1 and o.unpack(at+0x530,'I')[0]&1==0
    with tempfile.TemporaryDirectory(prefix='th16-gather-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[n],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-3,rel_tol=5e-6),(owners[n],field,x,y,cases[owners[n][0]])
    files=('effects.lua','anm_vm.lua','anm_manager.lua','random.lua','timer.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(cases)*100,samples=len(actual),max_absolute_error=maximum,
        scope='真实405670初始化、405700两段Bezier/RNG/颜色/时钟、405F20中断及405ED0析构；子VM创建、ID查询和明确float32 D3DX归一化为外部边界，子VM脚本时间用相同夹具输入，不含绘制、回放快照和整游戏。',
        code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-gather.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16 聚光动画原EXE对照通过',len(cases),'组、',len(actual),'份采样，最大差',maximum)
if __name__=='__main__':main()
