#!/usr/bin/env python3
"""TH16对象修改ANM的13种指令：真实参数、RNG取参次序与插值状态。"""
import argparse, hashlib, itertools, json, math, struct, subprocess, tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from pe32_oracle import REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE

ROOT=Path(__file__).resolve().parents[2]
CURVES={'pos_i':(0x8c,3,'f'),'rgb1_i':(0xe4,3,'i'),'alpha1_i':(0x13c,1,'i'),'scale_i':(0x1f4,2,'f'),'alpha2_i':(0x318,1,'i')}
LUA=r'''
local C=dofile('mod/GAME/original/16/object_commands.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local State=dofile('mod/GAME/original/16/enemy_commands.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local V=dofile('mod/GAME/original/modern_vm.lua')
for _,c in ipairs(dofile(arg[1]))do
 local visual=VM.new({scripts={[0]={{99999,1}}}},0,{})
 visual.flags_lo,visual.flags_hi,visual.layer=0x60000,0x8000,8;visual.pos={1.25,2.5,.125};visual.entity_pos={32,128,.25}
 visual.rotation={.5,-.25,.75};visual.color_1={11,22,33,44};visual.color_2={55,66,77,88}
 local names={'pos_i','rgb1_i','alpha1_i','scale_i','alpha2_i'}
 for _,name in ipairs(names)do local i=visual[name];i.duration=9;i.mode=17
  i.time={previous=2,current=3,fraction=3.25,speed_index=3,control=c.initialized}
  for k,field in ipairs({'initial','goal','bezier_1','bezier_2','current'})do for n=1,i.dimension do i[field][n]=k*10+n end end
 end
 local rng=R.new(0x1234,0);local a=State.new();a.anm_ids={};for i=0,15 do a.anm_ids[i]=c.missing and 0 or 1 end
 local m={ids={[1]=visual}};local v={data={game=16},host={read_global=function(_,id,kind)
  if id==-10000 then return require('bit').band(R.next32(rng),0x7fffffff)end
  assert(id==-9999);return R.float01(rng)
 end}}
 assert(C.command(a,v,c.row,{animations=m},{})==true)
 local out={visual.flags_lo,visual.flags_hi,visual.layer}
 for _,name in ipairs({'pos','entity_pos','rotation','scale','scale_2','color_1','color_2'})do for _,x in ipairs(visual[name])do out[#out+1]=x end end
 for _,name in ipairs(names)do local i=visual[name]
  for _,field in ipairs({'initial','goal','bezier_1','bezier_2','current'})do for _,x in ipairs(i[field])do out[#out+1]=x end end
  for _,key in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=i.time[key]end
  out[#out+1]=i.duration;out[#out+1]=i.mode
 end
 out[#out+1]=rng.seed;out[#out+1]=rng.calls
 for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity)
    vm=o.scratch+0xd0000;o.pack(o.full,'I',0x4921a8)
    def lookup(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,id=o.unpack(sp,'2I');uc.reg_write(REGISTERS['eax'],vm if id else 0)
        uc.reg_write(REGISTERS['esp'],sp+8);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,lookup,begin=0x46efa0,end=0x46efa0)
    cases=[];expected=[]
    for op,k in itertools.product((319,325,326,327,328,329,330,331,332,333,335,336,337),range(40)):
        slot=(-1,0,15,16)[k%4];time=(-5,0,17,99)[k%4];mode=(0,8,17,31)[(k//4)%4]
        if op==319:spec,values='if',(slot,7.25)
        elif op==325:spec,values='iiii',(slot,257,-1,319)
        elif op==326:spec,values='iiiiii',(slot,time,mode,257,-1,319)
        elif op in(327,331):spec,values='ii',(slot,319)
        elif op in(328,332):spec,values='iiii',(slot,time,mode,319)
        elif op in(329,335):spec,values='iff',(slot,1.25,-.5)
        elif op in(330,333):spec,values='iiiff',(slot,time,mode,1.25,-.5)
        else:spec,values='ii',(slot,(-1,0,3,8,20,24,36,42,99,0x100)[k//4])
        row=dict(op=op,args=[dict(type=t,value=value)for t,value in zip(spec,values)])
        if k>=20:
            first=3 if op in(326,328,332,330,333)else 1
            for n in range(first,len(row['args'])):
                item=row['args'][n];item['var']=-9999 if item['type']=='f'else -10000;del item['value']
        c=dict(row=row,missing=k%7==0,initialized=k%2);cases.append(c)
        o.write(o.data,bytes(0x4530));o.pack(o.data+0x44b8,'I',o.full)
        for i in range(16):o.pack(o.data+0x124+i*4,'I',0 if c['missing']else 1)
        o.write(vm,bytes(0x5fc));o.pack(vm+0x530,'2I',0x60000,0x8000);o.pack(vm+0x18,'i',8)
        o.pack(vm+0x2c,'6f',1.25,2.5,.125,.5,-.25,.75);o.pack(vm+0x5e0,'3f',32,128,.25);o.pack(vm+0x50,'4f',1,1,1,1)
        o.pack(vm+0x520,'8B',33,22,11,44,77,66,55,88)
        for offset,dim,kind in CURVES.values():
            o.pack(vm+offset,kind*(dim*5),*(k*10+n for k in range(1,6)for n in range(1,dim+1)))
            o.pack(vm+offset+dim*20,'iifIIii',2,3,3.25,3,c['initialized'],9,17)
        payload=bytearray();mask=0
        for n,arg in enumerate(row['args']):
            if 'var'in arg:mask|=1<<n
            payload.extend(struct.pack('<'+arg['type'],arg.get('value',arg.get('var'))))
        o.pack(o.code,'iHHHBBI',0,op,16+len(payload),mask,31,len(row['args']),0);o.write(o.code+16,payload)
        o.pack(0x4a6d88,'HHI',0x1234,0,0);result=o.call(0x41dcb0,ecx=o.data);assert result==0
        out=[*o.unpack(vm+0x530,'2I'),o.unpack(vm+0x18,'i')[0],*o.unpack(vm+0x2c,'3f'),*o.unpack(vm+0x5e0,'3f'),*o.unpack(vm+0x38,'3f'),*o.unpack(vm+0x50,'4f')]
        for offset in(0x520,0x524):b,g,r,alpha=o.unpack(vm+offset,'4B');out.extend((r,g,b,alpha))
        for offset,dim,kind in CURVES.values():
            out.extend(o.unpack(vm+offset,kind*(dim*5)));out.extend(o.unpack(vm+offset+dim*20,'iifIIii'))
        out.extend((o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0]));expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-object-anm-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-6),(n,field,cases[n],got,want)
    files=('object_commands.lua','anm_vm.lua','anm_manager.lua','interpolation.lua','interpolation_typed.lua','timer.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],commands=len(cases),opcodes=sorted({c['row']['op']for c in cases}),max_absolute_error=maximum,
                 scope='41DCB0/4233A0及实际参数、写指针、RNG和ANM插值辅助函数；VM ID查询为显式外部边界，覆盖槽号越界/缺失VM、颜色字节、layer/blend、参数求值顺序及插值所有状态；不含ANM创建/绘制或整游戏。',
                 code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-object-anm.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 对象ANM指令原EXE对照通过',len(receipt['opcodes']),'种、',len(cases),'条，最大差值',maximum)

if __name__=='__main__':main()
