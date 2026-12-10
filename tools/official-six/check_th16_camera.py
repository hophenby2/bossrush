#!/usr/bin/env python3
"""原始43C780/43C940及40A7D0，真实D3DX矩阵和16点投影裁剪。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from d3dx_oracle import D3DXLibrary
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM2
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/camera.lua')
for _,c in ipairs(dofile(arg[1]))do
 local camera=c.camera;if c.flat then C.update_2d(camera)else C.apply_3d(camera)end
 local out={};for _,v in ipairs({camera.view,camera.projection,camera.right or{}})do for _,x in ipairs(v)do out[#out+1]=x end end
 out[#out+1]=C.culled(c.object,c.pos,c.distance,camera,c.arcade)and 1 or 0
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--d3dx',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);library=D3DXLibrary(o,a.d3dx);library.bind_game()
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    camera=o.scratch;obj=camera+0x1000;pos=obj+0x100;device=pos+0x100;vtable=device+0x100;gpu=vtable+0x1000
    o.pack(device,'I',vtable);o.pack(vtable+0xb0,'I',gpu);o.pack(0x4c10d8,'I',device);o.pack(0x4c0f48,'I',0)
    submitted=[]
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,this,state,matrix=o.unpack(sp,'4I');assert this==device and state in(2,3)
        submitted.append((state,list(o.unpack(matrix,'16f'))));uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+16);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,boundary,begin=gpu,end=gpu)
    cases=[];expected=[];culls={0:0,1:0}
    for n in range(768):
        flat=n%4==0
        c=dict(camera=dict(position=[f((n%13-6)*8.125),f((n%11-5)*9.375),f(-600+(n%17-8)*17.5)],rocking_1=[f((n%7-3)*.25),f((n%5-2)*.5),f((n%3-1)*.75)],facing=[f((n%7-3)*.03125),f(.25+(n%9)*.0625),f(.75+(n%5)*.0625)],up=[f((n%3-1)*.125),1,0],fov=f((.25,.52359879,1,1.5)[n%4]),viewport=([32,16,384,448,0,1],[116,4,408,472,0,1],[0,0,640,480,0,1])[(n//4)%3]),flat=flat,
            object=dict(center=[f((n%17-8)*20.125),f((n%13-6)*13.5),f((n%7-3)*32.25)],size=[f((n%5+1)*80.5),f((n%11+1)*64.125),f((n%3)*128.5)]),pos=[f((n%19-9)*77.5),f((n%23-11)*82.25),f((n%29-14)*125.5)],distance=f((9610000,250000,1e9)[(n//3)%3]),arcade=[32,16]);cases.append(c);v=c['camera']
        o.write(camera,bytes(0x130));o.pack(camera,'3f',*v['position']);o.pack(camera+0x18,'3f',*v['up']);o.pack(camera+0x24,'3f',*v['facing']);o.pack(camera+0x3c,'3f',*v['rocking_1']);o.pack(camera+0x54,'f',v['fov']);o.pack(camera+0xe0,'4I2f',*v['viewport']);submitted.clear()
        o.call(0x43c780 if flat else 0x43c940,args=(camera,),budget=1000000)
        if not flat:assert submitted==[(2,list(o.unpack(camera+0x60,'16f'))),(3,list(o.unpack(camera+0xa0,'16f')))]
        row=[*o.unpack(camera+0x60,'16f'),*o.unpack(camera+0xa0,'16f')]
        if not flat:row.extend(o.unpack(camera+0x30,'3f'))
        o.pack(obj+4,'6f',*c['object']['center'],*c['object']['size']);o.pack(pos,'3f',*c['pos']);o.pack(0x4d9d38,'2i',*c['arcade']);o.uc.reg_write(UC_X86_REG_XMM2,bits(c['distance']))
        culled=o.call(0x40a7d0,args=(pos,camera),ecx=obj,budget=1000000);assert culled in(0,1);culls[culled]+=1;row.append(culled);expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-camera-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert x==y if field==len(want)-1 else math.isclose(x,y,abs_tol=3e-4,rel_tol=2e-6),(n,field,x,y,cases[n])
    files=('mod/GAME/original/16/camera.lua','mod/GAME/original/16/matrix.lua')
    receipt=dict(exe_sha256=identity['sha256'],d3dx_sha256=library.sha256,cases=len(cases),culling_results=culls,max_absolute_error=maximum,windows_calls=library.calls,
        scope='原始43C780平面相机、43C940三维相机及40A7D0距离/16点投影裁剪；真实D3DX，GPU SetTransform为仅记录矩阵的明确边界，ANM管理器为空，不含GPU像素/完整游戏。',code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-camera.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16相机和STD裁剪原EXE对照通过',len(cases),'组，裁剪结果',culls,'最大差',maximum)
if __name__=='__main__':main()
