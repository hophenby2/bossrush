#!/usr/bin/env python3
"""原EXE 41B740/41BD20的拆分/散射请求与随机状态；后续发弹是捕获边界。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
FLOATS=set(range(4,36,4))|{0x1d4}|{36+n*24+k for n in range(18)for k in(0,4)}
LUA=r'''
dofile('THlib/anm/original.lua');local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local G=dofile('mod/GAME/original/12/emitters.lua');local B=dofile('mod/GAME/original/12/bullets.lua');local H=dofile('mod/GAME/original/12/callbacks.lua');local R=dofile('mod/GAME/original/12/random.lua');local f=V.f32
local floats={};for n=4,32,4 do floats[n]=true end;floats[0x1d4]=true;for i=0,17 do floats[36+i*24]=true;floats[40+i*24]=true end
for _,c in ipairs(dofile(arg[1]))do
 local state=R.new(c.seed);local random=R.adapter(state);local records={};local s={text_random=random,host={event=function()error('unexpected event')end}}
 s.bullets=B.new({random=random,random32=function()error('unexpected bullet RNG')end,aim=function()return 0 end,player=function()return{0,400}end,event=function(name,b)if name=='spawn'then local copy=ffi.new(G.Record);ffi.copy(copy,b.record,ffi.sizeof(copy));records[#records+1]=copy end end})
 local a={guns=G.new({}),world={position={0,128,0}},integers=ffi.new('int32_t[4]'),reals=ffi.new('float[8]')};a.integers[0]=c.limit;a.reals[0],a.reals[1]=14,1.25
 local l={params={position={[0]=0,[1]=128,[2]=0}},x=f(12.5),y=140,z=0,angle=f(c.angle),length=f(c.length),speed=2,third_timer={current=c.age},state=2}
 s.lasers={head=l,host={transition=function(o)o.state=1 end}};H.update(s,a,c.id)
 local out={#records,state.seed,state.calls,l.state};print(table.concat(out,' '))
 for _,r in ipairs(records)do local bytes=ffi.cast('uint8_t*',r);local out={};for at=0,0x210,4 do out[#out+1]=string.format('%.9g',tonumber(floats[at]and ffi.cast('float*',bytes+at)[0]or ffi.cast('int32_t*',bytes+at)[0]))end;print(table.concat(out,' '))end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);actor=o.scratch;owner=actor+0x10000;obj=actor+0x20000;captured=[]
    def ret(value,argc=0):
        sp=o.uc.reg_read(REGISTERS['esp']);address=o.unpack(sp,'I')[0];o.uc.reg_write(REGISTERS['eax'],value);o.uc.reg_write(REGISTERS['esp'],sp+4+argc*4);o.uc.reg_write(REGISTERS['eip'],address)
    def emit(uc,address,length,user):captured.append(o.read(uc.reg_read(REGISTERS['esi']),0x214));ret(0)
    def transition(uc,address,length,user):o.pack(uc.reg_read(REGISTERS['ecx'])+0xc,'i',1);ret(0,2)
    o.uc.hook_add(UC_HOOK_CODE,emit,begin=0x40b5e0,end=0x40b5e0);o.uc.hook_add(UC_HOOK_CODE,transition,begin=0x42a800,end=0x42a800)
    o.pack(0x4b44f4,'I',owner);o.pack(0x4cee78,'I',0)
    cases=[dict(id=id,angle=angle,length=length,seed=seed,limit=10,age=age)for id in(3,5)for angle in(-3.1,0,.7,3.1)for length in(0,14,128)for seed in(0,12345)for age in(9,10)]
    expected=[];owners=[]
    for c in cases:
        captured.clear();o.write(actor,bytes(0x1800));o.write(owner,bytes(0x500));o.write(obj,bytes(0x1000));o.write(o.stack+0x70000,bytes(0x10000))
        o.pack(owner+0x18,'I',obj);o.pack(obj,'I',0x4a0654);o.pack(obj+0xc,'i',2);o.pack(obj+0x50,'3f',12.5,140,0);o.pack(obj+0x68,'f',c['angle']);o.pack(obj+0x6c,'f',c['length']);o.pack(obj+0x74,'f',2);o.pack(obj+0x40,'i',c['age']);o.pack(obj+0x454,'3f',0,128,0)
        o.pack(actor+0x23c,'i',c['limit']);o.pack(actor+0x24c,'2f',14,1.25);o.pack(0x4ce568,'HHI',c['seed'],0,0)
        o.call(0x41b740 if c['id']==3 else 0x41bd20,ecx=actor,budget=1000000)
        seed,_,calls=o.unpack(0x4ce568,'HHI');expected.append([len(captured),seed,calls,o.unpack(obj+0xc,'i')[0]]);owners.append(c)
        for record in captured:expected.append([struct.unpack_from('<f'if at in FLOATS else'<i',record,at)[0]for at in range(0,0x214,4)]);owners.append(c)
    with tempfile.TemporaryDirectory(prefix='th12-laser-callbacks-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(owners[i],len(left),len(right))
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=2e-6,abs_tol=3e-5),(owners[i],k,x,y)
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),requests=len(expected)-len(cases),max_absolute_error=maximum,runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/callbacks.lua').read_bytes()).hexdigest(),scope='原始回调3/5发出的完整532字节请求与RNG调用状态；40B5E0捕获请求，Transition只记录删除。不含发弹后的整帧、得分回调、绘制或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-laser-callbacks.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12拆分/散射激光回调',len(cases),'组、',receipt['requests'],'请求通过，最大差',maximum)
if __name__=='__main__':main()
