#!/usr/bin/env python3
"""七面原始STD驱动40B3B0；镜头、插值、振荡、叠层和ECL标签跳转对照。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local B=dofile('mod/GAME/original/16/stage_script.lua')
for _,c in ipairs(dofile(arg[1]))do
 local events={};local s=B.state(dofile(string.format('mod/GAME/original/16/std/st%02d.lua',c.chapter)),{
  new_vm=function(slot,id)return{id=id,pc=0,flags_lo=1}end,mesh_create=function()end,
  interrupt_all=function(id)events[#events+1]=id end})
 for frame=0,c.frames-1 do
  if c.signals[frame]then B.signal(s,c.signals[frame])end
  B.script(s,c.scale)
  if frame%4==0 then
   local out={s.pc,s.time.previous,s.time.current,s.time.fraction,s.rocking_mode,s.rocking_time.current,s.rocking_time.fraction}
   for _,name in ipairs({'position','direction','up','rocking_1','rocking_2','position_delta'})do for _,v in ipairs(s[name])do out[#out+1]=v end end
   out[#out+1]=s.fov;for _,v in ipairs(s.sky)do out[#out+1]=v end
   for n=3,6 do local v=s.sky[n];out[#out+1]=(v<0 and math.ceil(v)or math.floor(v))%256 end
   out[#out+1]=s.clear_word;out[#out+1]=s.draw_distance_sq;out[#out+1]=s.fog_kind;out[#out+1]=s.distortion_min_radius;out[#out+1]=s.distortion_radius
   out[#out+1]=s.mesh and s.mesh.rows or 0;out[#out+1]=s.mesh and s.mesh.columns or 0
   for n=1,8 do local v=s.overlays[n];out[#out+1]=v.flags_lo%2==1 and v.id or -1;out[#out+1]=s.overlay_layers[n]end
   out[#out+1]=#events;out[#out+1]=events[#events]or 0
   for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
  end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);ap.add_argument('--frames',type=int,default=12000);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.mem_map(0,4096)
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    stage=o.scratch;inner=stage+0xc;script=stage+0x10000;loaded=stage+0x20000;mesh=stage+0x30000
    bound={};events=[]
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];value=0;count=0
        if address==0x407b20:
            vm,id=o.unpack(sp+4,'2I');bound[vm]=id;o.pack(vm+0x530,'I',1);count=2
        elif address==0x45f980:pass
        elif address==0x4749ac:value=mesh
        elif address==0x418c70:
            points=o.unpack(sp+8,'i')[0];o.pack(mesh,'2i',17,points);value=mesh;count=3
        elif address in(0x409550,0x4749df):pass
        elif address==0x40b2f0:events.append(o.unpack(sp+4,'i')[0]);count=1
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x407b20,0x45f980,0x4749ac,0x418c70,0x409550,0x4749df,0x40b2f0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[];owners=[]
    for chapter in range(1,8):
        raw=(args.inputs/'th16'/f'st{chapter:02}.std').read_bytes();offset=struct.unpack_from('<I',raw,8)[0];blob=raw[offset:];addresses={};labels=[];cursor=0
        while cursor+8<=len(blob):
            time,op,size=struct.unpack_from('<ihH',blob,cursor)
            if size==65535:break
            addresses[cursor]=len(addresses)+1
            if op==16:labels.append(struct.unpack_from('<i',blob,cursor+8)[0])
            cursor+=size
        for scale in(.5,.995,1,1.5):
            signals={(n+1)*600:label for n,label in enumerate(labels)};case=dict(chapter=chapter,scale=scale,frames=args.frames,signals=signals);cases.append(case)
            o.write(stage,bytes(0x66e0));o.write(script,blob);o.write(mesh,bytes(64));bound.clear();events.clear()
            o.pack(stage+0x66b0,'2I',script,loaded);o.pack(inner+0x30c,'I',stage);o.pack(0x4a6da0,'I',stage);o.pack(0x4a5788,'f',scale)
            o.pack(inner,'iifII',-1,0,0,0,1);o.pack(inner+0x1e0,'9f',0,0,-600,0,300,600,0,1,0);o.pack(inner+0x234,'f',.5235987901687622)
            o.pack(inner+0x3310,'f',9610000);o.pack(0x4c1b0c,'i',0)
            for frame in range(args.frames):
                if frame in signals:o.call(0x40c040,args=(signals[frame]&0xffffffff,))
                o.call(0x40b3b0,ecx=inner,budget=1000000)
                if frame%4:continue
                out=[addresses[o.unpack(inner+0x14,'I')[0]],*o.unpack(inner,'iif'),o.unpack(inner+0x18,'B')[0],*o.unpack(inner+0x20,'if')]
                out.extend(o.unpack(inner+0x1e0,'9f'));out.extend(o.unpack(inner+0x21c,'6f'));out.extend(o.unpack(inner+0x2e4,'3f'))
                out.append(o.unpack(inner+0x234,'f')[0]);out.extend(o.unpack(inner+0x2f0,'6f'));out.extend(o.unpack(inner+0x308,'4B'))
                out.extend((o.unpack(0x4c1b0c,'i')[0],o.unpack(inner+0x3310,'f')[0],o.unpack(inner+0x3340,'i')[0],*o.unpack(inner+0x3318,'2f')))
                ptr=o.unpack(inner+0x3314,'I')[0];out.extend(o.unpack(ptr,'2i')if ptr else(0,0))
                for n in range(8):
                    vm=inner+0x310+n*0x5fc;out.extend((bound.get(vm,-1)if o.unpack(vm+0x530,'I')[0]&1 else -1,o.unpack(inner+0x32f0+n*4,'i')[0]))
                out.extend((len(events),events[-1]if events else 0));expected.append(out);owners.append((chapter,scale,frame))
    with tempfile.TemporaryDirectory(prefix='th16-stage-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[n],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=8e-4,rel_tol=3e-6),(owners[n],field,x,y)
    files=('stage_script.lua','interpolation.lua','timer.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(cases)*args.frames,samples=len(actual),max_absolute_error=maximum,
                 scope='七面原始STD、四倍率、40B3B0完整脚本/镜头/插值/振荡及40C040真实ECL标签跳转；叠层ANM复制/更新、网格构造/析构/分配与全体ANM中断为显式外部边界，不含背景绘制、网格逐帧变形或整游戏。',
                 code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-stage.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 七面STD原EXE对照通过',receipt['frames'],'帧、',len(actual),'采样，最大差值',maximum)
if __name__=='__main__':main()
