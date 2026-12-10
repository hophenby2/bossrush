#!/usr/bin/env python3
"""七面原始STD驱动原EXE 4049A0，比较Lua镜头、第三插值、雾和时钟。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local B=dofile('mod/GAME/original/12/stage_script.lua')
for _,c in ipairs(dofile(arg[1]))do
 local data=dofile(string.format('mod/GAME/original/12/std/stage%02d.lua',c.chapter))
 local s=B.state(data,{new_vm=function(id)return{id=id,visible=true}end,mesh_create=function()end})
 for frame=0,11999 do
  B.script(s,c.scale)
  if frame%4==0 then
   local out={s.pc,s.time.current,s.time.fraction}
   for _,v in ipairs({s.position,s.direction,s.up,s.eyeOffset})do for _,n in ipairs(v)do out[#out+1]=n end end
   out[#out+1]=s.fov[1];local q=s.raw_fog;for _,i in ipairs({5,6,1,2,3,4})do out[#out+1]=q[i]end
   out[#out+1]=s.oscillator;out[#out+1]=s.oscillator_time.current;out[#out+1]=s.oscillator_time.fraction
   for _,n in ipairs({s.mesh and s.mesh.mode or 0,s.mesh and s.mesh.radius or 0,s.mesh and s.mesh.rows or 0,s.mesh and s.mesh.columns or 0})do out[#out+1]=n end
   for i=1,8 do local vm=s.overlays[i];out[#out+1]=vm and vm.visible and vm.id or -1 end
   for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
  end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);o.uc.mem_map(0,4096);obj=o.scratch;script=obj+0x10000;mesh=obj+0x50000;bound={}
    def ret(value,argc=0):
        sp=o.uc.reg_read(REGISTERS['esp']);address=o.unpack(sp,'I')[0];o.uc.reg_write(REGISTERS['eax'],value);o.uc.reg_write(REGISTERS['esp'],sp+4+argc*4);o.uc.reg_write(REGISTERS['eip'],address)
    def bind(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);vm,scriptid=o.unpack(sp+4,'2I');bound[vm]=scriptid;o.pack(vm+0x47c,'I',1);ret(0,2)
    def create(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ptr=uc.reg_read(REGISTERS['esi']);o.pack(ptr,'2i',uc.reg_read(REGISTERS['eax']),o.unpack(sp+4,'i')[0]);ret(ptr,1)
    for address,hook in((0x454d10,bind),(0x46c9ea,lambda *args:ret(mesh)),(0x40ff10,create),(0x402870,lambda *args:ret(0)),(0x46ca4f,lambda *args:ret(0))):o.uc.hook_add(UC_HOOK_CODE,hook,begin=address,end=address)
    cases=[dict(chapter=n,scale=s)for n in range(1,8)for s in(.5,.995,1,1.5)];expected=[];owners=[]
    for case in cases:
        raw=(a.inputs/'th12'/f'stage{case["chapter"]:02}.std').read_bytes();offset=struct.unpack_from('<I',raw,8)[0];blob=raw[offset:];o.write(script,blob);addresses={};cursor=0
        while cursor+8<=len(blob):
            size=struct.unpack_from('<H',blob,cursor+6)[0]
            if size==65535:break
            addresses[cursor]=len(addresses)+1;cursor+=size
        o.write(obj,bytes(0x4000));o.write(mesh,bytes(0x100));bound.clear();o.pack(0x4b2ed0,'f',case['scale']);o.pack(obj+0x1c,'I',script);o.pack(obj+0x4c,'I',script)
        o.pack(obj+0x360c,'9f',0,0,-600,0,300,600,0,1,0);o.pack(obj+0x3654,'f',.5235987901687622)
        for timer in(0x24,0x38):o.pack(obj+timer,'iifII',-1,0,0,0x4b2ed0,1)
        for frame in range(12000):
            o.call(0x4049a0,args=(obj,),budget=1000000)
            if frame%4:continue
            pc=addresses[o.unpack(obj+0x4c,'I')[0]-script];values=[pc,*o.unpack(obj+0x3c,'if')]
            values.extend(o.unpack(obj+0x360c,'9f'));values.extend(o.unpack(obj+0x3648,'3f'));values.extend(o.unpack(obj+0x3654,'f'));values.extend(o.unpack(obj+0x3708,'6f'))
            values.extend((o.unpack(obj+0x20,'B')[0],*o.unpack(obj+0x28,'if')))
            ptr=o.unpack(obj+0x35dc,'I')[0];values.extend((o.unpack(obj+0x35f4,'i')[0],o.unpack(obj+0x35e4,'f')[0],*(o.unpack(ptr,'2i')if ptr else(0,0))))
            for slot in range(8):
                vm=obj+0x1cc+0x4b4*slot;values.append(bound.get(vm,-1)if o.unpack(vm+0x47c,'I')[0]&1 else -1)
            expected.append(values);owners.append((case,frame))
    with tempfile.TemporaryDirectory(prefix='th12-stage-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(owners[i],len(left),len(right))
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=3e-6,abs_tol=8e-4),(owners[i],k,x,y)
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),frames=len(cases)*12000,samples=len(expected),max_absolute_error=maximum,runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/stage_script.lua').read_bytes()).hexdigest(),scope='七面原始STD、四种时间倍率、每条运行12000帧；原EXE 4049A0的镜头/位置/方向/up/雾/振荡器/叠层和mesh配置。ANM绑定和mesh构造/析构/分配是捕获边界，不含绘制或游戏验收。')
    (ROOT/'tools/official-six/verification-th12-stage.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12七面STD',receipt['frames'],'帧、',len(expected),'采样通过，最大差',maximum)
if __name__=='__main__':main()
