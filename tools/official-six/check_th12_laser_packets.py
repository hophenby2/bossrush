#!/usr/bin/env python3
"""在原EXE对象分发表内执行602/603/611，截取真正传给激光工厂的完整参数。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local G=dofile('mod/GAME/original/12/emitters.lua');local P=dofile('mod/GAME/original/12/laser_packets.lua')
local input=assert(io.open(arg[1],'rb'));local out=assert(io.open(arg[2],'wb'));local header=ffi.typeof('struct{int32_t op,index,id;float world[3],local_pos[3],offset[3];}')
while true do local raw=input:read(ffi.sizeof(header));if not raw then break end;assert(#raw==ffi.sizeof(header));local h=ffi.new(header);ffi.copy(h,raw,#raw)
 local g=G.new({position=function()return{x=h.world[0],y=h.world[1],z=h.world[2]}end});local data=input:read(ffi.sizeof(G.Record));assert(#data==ffi.sizeof(G.Record));ffi.copy(g.records[h.index],data,#data)
 for i=0,2 do local key=({'x','y','z'})[i+1];g.local_pos[h.index][key]=h.local_pos[i];g.offset[h.index][key]=h.offset[i]end
 local before=ffi.string(g.records,8*ffi.sizeof(G.Record));local vm=V.new({game=12,programs={main={}}},'main',{})
 local packet=P.build(g,vm,{op=h.op,args={{value=tonumber(h.index),type='i'},{value=tonumber(h.id),type='i'}}});out:write(ffi.string(packet,ffi.sizeof(packet)));assert(before==ffi.string(g.records,8*ffi.sizeof(G.Record)),'计算激光出生点覆盖了600长度参数')
end
input:close();out:close()
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);o.uc.mem_map(0,4096)
    actor=o.scratch;owner=actor+0x20000;vm=actor+0x30000;instruction=actor+0x40000;captured=[]
    def factory(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,kind=o.unpack(sp,'2I');captured.append(o.read(uc.reg_read(REGISTERS['edi']),(0x1e8,0x208,0x1e0)[kind]))
        uc.reg_write(REGISTERS['eax'],0x10000);uc.reg_write(REGISTERS['esp'],sp+8);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,factory,begin=0x428450,end=0x428450)
    payload=bytearray();cases=[]
    for opcode in(602,603,611):
        for index in range(8):
            for absolute in(0,1):
                for angle in(-100,.125,100):
                    header=(opcode,index,987,12.5,-20,.25,1.25,2.5,.5,71.25,82.5,absolute)
                    raw=bytearray(0x214);struct.pack_into('<hh8f',raw,0,7,6,128,256,512,angle,.0625,3.25,.5,15)
                    for n in range(18):struct.pack_into('<ffiiIi',raw,0x24+n*24,.03125*n,-.125*n,n*3,n*5,1<<n,n%2)
                    struct.pack_into('<f',raw,0x1d4,14);struct.pack_into('<5I',raw,0x1e4,20,30,180,60,8);struct.pack_into('<hhHHIiiiI',raw,0x1f8,3,4,1,0,0x83,22,40,0,0)
                    payload.extend(struct.pack('<3i9f',*header));payload.extend(raw);cases.append((opcode,index,absolute,angle))
                    o.write(actor,bytes(0x1800));o.write(owner,bytes(0x100));o.write(vm,bytes(0x1100));o.write(instruction,bytes(0x30));o.pack(actor+0x174c,'I',owner);o.pack(owner+4,'I',vm);o.pack(vm+4,'I',instruction)
                    o.pack(instruction+4,'H',opcode);o.pack(instruction+16,'2i',index,987);o.pack(actor+0x34,'3f',*header[3:6]);o.pack(actor+0x152c+index*12,'3f',*header[6:9]);o.pack(actor+0x158c+index*12,'3f',*header[9:12]);o.write(actor+0x48c+index*0x214,raw)
                    before=o.read(actor+0x48c+index*0x214,0x214);o.call(0x4154d0,ecx=actor);assert before==o.read(actor+0x48c+index*0x214,0x214)
    expected=b''.join(captured);assert len(captured)==len(cases)
    with tempfile.TemporaryDirectory(prefix='th12-native-laser-packets-')as raw:
        t=Path(raw);(t/'inputs').write_bytes(payload);(t/'r.lua').write_text(LUA);subprocess.check_call(['luajit',str(t/'r.lua'),str(t/'inputs'),str(t/'actual')],cwd=ROOT);actual=(t/'actual').read_bytes()
    if actual!=expected:
        at=next((n for n,(x,y)in enumerate(zip(expected,actual))if x!=y),min(len(actual),len(expected)));raise AssertionError((at,expected[at:at+16].hex(),actual[at:at+16].hex()))
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),bytes=len(actual),sha256=hashlib.sha256(actual).hexdigest(),native_dispatch='0x4154d0',factory_boundary='0x428450仅截取输入并返回ID，不执行工厂',runtime_files={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in('mod/GAME/original/12/laser_packets.lua','mod/GAME/original/12/emitters.lua')},scope='三类激光完整参数、18变换槽、八个发射器、相对/绝对偏移及角度归一化；没有覆盖激光对象更新、绘制、碰撞及整游戏验收')
    (ROOT/'tools/official-six/verification-th12-laser-packets.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12激光原EXE发射参数',len(cases),'组、',len(actual),'字节完全一致')
if __name__=='__main__':main()
