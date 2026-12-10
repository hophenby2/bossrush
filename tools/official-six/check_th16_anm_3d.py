#!/usr/bin/env python3
"""真实TH16广告牌及三维ANM矩阵前缀，执行真实D3DX数学。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from d3dx_oracle import D3DXLibrary
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local D=dofile('mod/GAME/original/16/anm_3d.lua')
for _,c in ipairs(dofile(arg[1]))do
 local v=c.vm;if c.parent then v.parent=c.parent;v.root=c.parent end
 local out={}
 if c.billboard then local points=D.billboard(v,c.camera);out={points and 0 or -1};if points then for _,p in ipairs(points)do for _,x in ipairs(p)do out[#out+1]=x end end end
 else out=c.strip and D.strip_world(v,c.context)or D.world(v,c.context);out[#out+1]=v.flags_lo end
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--d3dx',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);library=D3DXLibrary(o,a.d3dx);library.bind_game()
    vm=o.scratch;parent=vm+0x1000;camera=parent+0x1000;device=camera+0x1000;vtable=device+0x100;gpu=vtable+0x1000;state_gpu=gpu+16;mgr=0x5000000;o.uc.mem_map(mgr,0x1d00000)
    o.pack(device,'I',vtable);o.pack(vtable+0xb0,'I',gpu);o.pack(vtable+0xe4,'I',state_gpu);o.pack(0x4c10d8,'I',device);o.pack(0x4c0f48,'I',0);o.pack(0x4c17b8,'I',camera)
    submitted=[]
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address==gpu:
            this,state,matrix=o.unpack(sp+4,'3I');assert this==device and state in(2,3,256)
            if state==256:
                submitted.append(list(o.unpack(matrix,'16f')));uc.reg_write(REGISTERS['eip'],o.returned);return
        pop=12 if address in(gpu,state_gpu)else 4 if address==0x464f10 else 0
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for address in(gpu,state_gpu,0x43c530,0x43c570,0x465a80,0x464f10):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=address,end=address)
    cases=[];expected=[]
    for n in range(768):
        strip=n>=576;billboard=not strip and n%2==0;inherited=n%3==0
        v=dict(flags_lo=15|(4<<25)|(n%3<<21)|((n//3)%3<<23)|(65536 if n%11==0 else 0),flags_hi=((n//9)%3<<20)|((n//27)%6<<2)|(1<<18)|(0x10000 if n%7==0 else 0),entity_pos=[f((n%19-9)*13.125),f((n%17-8)*11.25),f((n%23-11)*90.5)],pos=[.125,-.25,.5],pos_2=[1.5,-2.25,3.125],rotation=[f((n%5-2)*.25),f((n%7-3)*.125),f((n%11-5)*.375)],scale=[-.75,1.25],scale_2=[.5,1.5],sprite_size=[48,24],anchor_offset=[2.25,-1.75])
        v['sprite_matrix']=[48/256,0,0,0,0,24/256,0,0,0,0,1,0,0,0,0,1];v['world_matrix']=[.25,0,0,0,0,.75,0,0,0,0,1,0,3,4,5,1]
        p=dict(flags_lo=0,flags_hi=0,entity_pos=[12,24,.5],pos=[1,2,.25],pos_2=[0,0,0],rotation=[.125,-.25,.25],scale=[1.25,.75],scale_2=[1,1])if inherited else None
        context=dict(screen_scale=f((1,1.5,2)[n%3]),game_origin=[320,16],hud_origin=[300,24]);o.pack(0x4d9d34,'f',context['screen_scale']);o.pack(0x4d9d48,'4i',300,24,320,16)
        for address,data in((vm,v),(parent,p)):
            o.write(address,bytes(0x5fc))
            if not data:continue
            o.pack(address+0x530,'2I',data['flags_lo'],data['flags_hi']);o.pack(address+0x5e0,'3f',*data['entity_pos']);o.pack(address+0x2c,'6f',*data['pos'],*data['rotation']);o.pack(address+0x4e0,'3f',*data['pos_2']);o.pack(address+0x50,'4f',*data['scale'],*data['scale_2'])
        if p:o.pack(vm+0x5ac,'2I',parent,parent)
        o.pack(vm+0x70,'2f',*v['sprite_size']);o.pack(vm+0x80,'2f',*v['anchor_offset']);o.pack(vm+0x3d0,'16f',*v['sprite_matrix']);o.pack(vm+0x410,'16f',*v['world_matrix']);o.pack(vm+0x520,'I',0xffffffff)
        c=dict(vm=v,parent=p,context=context,billboard=billboard,strip=strip)
        if billboard:
            o.write(camera,bytes(0x130));o.pack(camera,'3f',0,0,-600);o.pack(camera+0x18,'3f',0,1,0);o.pack(camera+0x24,'3f',0,f(.4472136),f(.8944272));o.pack(camera+0x54,'f',f(.52359879));o.pack(camera+0xe0,'4I2f',32,16,384,448,0,1);o.call(0x43c940,args=(camera,))
            c['camera']=dict(view=list(o.unpack(camera+0x60,'16f')),projection=list(o.unpack(camera+0xa0,'16f')),right=list(o.unpack(camera+0x30,'3f')),viewport=[32,16,384,448,0,1])
            result=o.call(0x466390,args=(vm,));row=[-1 if result==0xffffffff else result]
            if result==0:
                for point in range(4):row.extend(o.unpack(0x4df830+point*28,'3f'))
        else:
            submitted.clear();o.call(0x467d00 if strip else 0x467410,args=(vm,0,0)if strip else(vm,),ecx=mgr,budget=1000000);assert len(submitted)==1;row=submitted[0]+[o.unpack(vm+0x530,'I')[0]]
        cases.append(c);expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-anm3d-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=[0,0,0]
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            kind=2 if cases[n]['strip']else 0 if cases[n]['billboard']else 1
            maximum[kind]=max(maximum[kind],abs(x-y));assert math.isclose(x,y,abs_tol=.003 if kind==0 else 2e-5,rel_tol=2e-6),(n,field,x,y,cases[n])
    files=('mod/GAME/original/16/anm_3d.lua','mod/GAME/original/16/matrix.lua','mod/GAME/original/16/anm_geometry.lua')
    receipt=dict(exe_sha256=identity['sha256'],d3dx_sha256=library.sha256,cases=len(cases),max_absolute_error_billboard_world_strip=maximum,windows_calls=library.calls,
        scope='466390广告牌四角及467410/467D00至D3DTS_WORLD提交的CPU前缀，真实D3DX；覆盖六种旋转顺序、父链、保留矩阵、缩放/分辨率/锚点和条带特有的原点/矩阵重置。明确跳过GPU状态、批次刷新、纹理及提交后的代码，不含GPU像素或整游戏。',code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-anm-3d.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16三维ANM原EXE对照通过',len(cases),'组，广告牌/世界矩阵/条带矩阵最大差',maximum)
if __name__=='__main__':main()
