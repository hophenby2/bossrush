#!/usr/bin/env python3
"""TH16四种激光ECL创建记录；运行真实41DCB0，仅分配器431760捕获字节。"""
import argparse,hashlib,itertools,json,struct,subprocess,tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from pe32_oracle import REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
SIZES={0:0x358,1:0x378,2:0x358,3:0x354}
OPS={0:702,1:703,2:711,3:713}
LUA=r'''
local ffi=require('ffi');local P=dofile('mod/GAME/original/16/laser_packets.lua');local G=dofile('mod/GAME/original/16/emitters.lua');local V=dofile('mod/GAME/original/modern_vm.lua')
for _,c in ipairs(dofile(arg[1]))do
 local a={guns=G.new({}),final_pos={pos={x=-24.25,y=128.5,z=2.125}}};local g=a.guns;local r=g.records[c.slot]
 local raw=ffi.cast('uint8_t*',r);for i=0,18*0x2c-1 do raw[0x28+i]=(i*37+19)%256 end
 r.type,r.color,r.ang_aim,r.flags,r.spd1=14,8,c.angle,0x104,3.125;r.pos.x,r.pos.y,r.pos.z=12.25,256.5,32.75
 r.laser_new_arg_4,r.distance,r.shot_sfx,r.shot_transform_sfx=4.25,16.5,18,-1
 r.laser_timing.start_time,r.laser_timing.expand_time,r.laser_timing.duration,r.laser_timing.shrink_time=32,48,180,64
 local o=g.offsets[c.slot];o.x,o.y,o.z=4.125,-8.25,.5;local origin=g.origins[c.slot];origin.x,origin.y,origin.z=31.5,64.25,c.origin
 g.strings[c.slot]={[0]='子程序'}
 local v=V.new({game=16,programs={main={}}},'main',{});v.memory[0].i=c.slot;v.memory[1].i=0x03000017
 assert(P.command(a,v,c.row,{}, {laser_spawn=function(kind,p,strings)
  assert(kind==c.kind and strings[0]=='子程序');g.strings[c.slot][0]='已改变';assert(strings[0]=='子程序')
  local bytes=ffi.string(p,ffi.sizeof(p));local out={};for i=1,#bytes do out[i]=string.format('%02x',bytes:byte(i))end
  print(table.concat(out))
 end}))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity);captured=[]
    def allocate(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,kind,packet=o.unpack(sp,'3I');captured.append((kind,o.read(packet,SIZES[kind])))
        uc.reg_write(REGISTERS['eax'],123);uc.reg_write(REGISTERS['esp'],sp+12);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,allocate,begin=0x431760,end=0x431760)
    cases=[];expected=[]
    for kind,slot,origin,angle,variable in itertools.product(range(4),(0,15),(0,.9,1.1),(-7.4,0,7.4),(False,True)):
        args=[{'type':'i','var'if variable else'value':0 if variable else slot}]
        if kind in(1,3):args.append({'type':'i','var'if variable else'value':4 if variable else 0x03000017})
        row=dict(op=OPS[kind],args=args);c=dict(kind=kind,slot=slot,origin=origin,angle=angle,row=row);cases.append(c)
        data=o.data;o.write(data,bytes(0x4530));o.pack(data+0x44b8,'I',o.full);o.pack(data+0x44,'3f',-24.25,128.5,2.125)
        r=data+0x598+slot*0x380;o.write(r+0x28,bytes((i*37+19)%256 for i in range(18*0x2c)))
        o.pack(r,'iI3f',14,8,12.25,256.5,32.75);o.pack(r+0x14,'f',angle);o.pack(r+0x1c,'f',3.125);o.pack(r+0x24,'f',16.5)
        o.pack(r+0x340,'f',4.25);o.pack(r+0x350,'4iI',32,48,180,64,0x104);o.pack(r+0x370,'2i',18,-1)
        o.pack(data+0x3dd8+slot*12,'3f',4.125,-8.25,.5);o.pack(data+0x3e98+slot*12,'3f',31.5,64.25,origin)
        o.pack(o.context+12,'2i',slot,0x03000017);o.pack(o.context+0x1010,'i',0)
        mask=(1<<len(args))-1 if variable else 0;o.pack(o.code,'iHHHBBI',0,OPS[kind],16+4*len(args),mask,255,len(args),0)
        for i,arg in enumerate(args):o.pack(o.code+16+i*4,'i',arg.get('var',arg.get('value')))
        captured.clear();result=o.call(0x41dcb0,ecx=data);assert result==0 and len(captured)==1 and captured[0][0]==kind,(c,result,[(k,len(b))for k,b in captured])
        expected.append(captured[0][1].hex())
    with tempfile.TemporaryDirectory(prefix='th16-laser-packets-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);total=0
    for ci,(left,right)in enumerate(zip(expected,actual)):
        if left!=right:
            l,r=bytes.fromhex(left),bytes.fromhex(right);diff=[i for i,(x,y)in enumerate(zip(l,r))if x!=y]
            raise AssertionError((ci,cases[ci],len(l),len(r),[(hex(i),l[i],r[i])for i in diff[:20]]))
        total+=len(left)//2
    files=('laser_packets.lua','emitters.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],commands=len(cases),bytes_compared=total,byte_exact=True,
        scope='真实41DCB0/四类构造/参数读取/原点及18条变换复制；702/703/711/713四种布局、首尾槽、原点开关、角度归一化和变量参数。仅431760分配器捕获记录，不含激光生命周期/判定/绘制；变换string word使用同一明确夹具，运行时字符串另独立复制。',
        code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-laser-packets.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 四类激光创建记录原EXE逐字节通过',len(cases),'条、',total,'字节')
if __name__=='__main__':main()
