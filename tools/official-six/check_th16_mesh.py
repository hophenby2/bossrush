#!/usr/bin/env python3
"""TH16原始网格418DF0/418F40、场景40C4A0及敌机41CBD0的长流程对照。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM1,UC_X86_REG_XMM2,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
def f(x):return struct.unpack('<f',struct.pack('<f',x))[0]
LUA=r'''
local M=dofile('mod/GAME/original/16/mesh.lua');local R=dofile('mod/GAME/original/16/random.lua');local T=dofile('mod/GAME/original/16/timer.lua')
local function dump(out)for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))end
for _,c in ipairs(dofile(arg[1]))do
 local m=M.new(17,c.columns,{origin={c.origin,16},width=640,height=480,arcade_x=c.origin-192})
 local random=R.new(12345);local s={mesh=m,fog_kind=c.mode,fog_timer=T.new(),distortion_radius=192,distortion_min_radius=112,wave_angle_a=0,wave_angle_b=0}
 T.set(s.fog_timer,0);M.reset(m,-192,0,384,128)
 local a={final_pos={pos={x=c.x,y=c.y,z=-2}},fog={mesh=m,radius=96,current_radius=16,color=c.color,wave_angle_x=0,wave_angle_y=0}}
 for frame=1,c.frames do
  if c.mode==3 then M.enemy(a,c.scale)else M.stage(s,c.scale,random,c.gate and frame%2==0)end
  if frame%10==0 then
   if c.mode==3 then dump({a.fog.current_radius,a.fog.wave_angle_x,a.fog.wave_angle_y,random.seed,random.calls})
   else dump({s.distortion_radius,s.wave_angle_a,s.wave_angle_b,s.fog_timer.previous,s.fog_timer.current,s.fog_timer.fraction,random.seed,random.calls})end
   for _,v in ipairs(m.vertices)do dump(v)end
   for i,strip in ipairs(M.strips(m))do
    for j,v in ipairs(strip)do local column=math.floor((j-1)/2)+i-1;local row=math.floor((j-1)/2)%c.columns
     local source=m.vertices[(i-1+(j%2==0 and 1 or 0))*c.columns+row+1]
     for n=1,6 do assert(v[n]==source[n])end
    end
   end
  end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);ap.add_argument('--frames',type=int,default=120);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    obj=o.scratch;mesh=obj+0x10000;vertices=obj+0x20000;points=obj+0x30000;pointers=obj+0x40000;vms=obj+0x50000;strips=obj+0x70000;spell=obj+0x90000
    normalize_address=o.returned+0x100;o.pack(0x48b264,'I',normalize_address)
    def normalize(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,out,source=o.unpack(sp,'3I');x,y,z=o.unpack(source,'3f');length=f(math.sqrt(f(f(f(x*x)+f(y*y))+f(z*z))))
        o.pack(out,'3f',*(f(n/length)if length else 0 for n in(x,y,z)));uc.reg_write(REGISTERS['eax'],out);uc.reg_write(REGISTERS['esp'],sp+12);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,normalize,begin=normalize_address,end=normalize_address)
    o.pack(0x4a6db0,'I',spell);o.pack(0x4d9d2c,'2i',640,480)
    for i in range(16):o.pack(pointers+i*4,'I',vms+i*0x600);o.pack(vms+i*0x600+0x5b8,'I',strips+i*0x1000)
    cases=[dict(mode=mode,columns=cols,origin=origin,scale=scale,gate=gate,x=0,y=128,color=0xff1248ab,frames=args.frames)
           for(mode,cols),origin,scale,gate in itertools.product(((1,7),(1,17),(2,17)),(224,320),(.5,1.5),(False,True))]
    cases.extend(dict(mode=3,columns=17,origin=origin,scale=scale,gate=False,x=x,y=y,color=color,frames=args.frames)
           for origin,scale,(x,y),color in itertools.product((224,320),(.5,1.5),((0,128),(-175,435)),(0x201248ab,0xffffffff)))
    expected=[];owners=[];published=0
    for ci,c in enumerate(cases):
        o.write(obj,bytes(0x5000));o.write(vertices,bytes(0x10000));o.write(points,bytes(0x10000));o.pack(mesh,'7I',17,c['columns'],0,0,pointers,vertices,points)
        o.pack(0x4d9d50,'2i',c['origin'],16);o.pack(0x4d9d38,'i',c['origin']-192);o.pack(0x4a5788,'f',c['scale']);o.pack(0x4a6d80,'HHI',12345,0,0)
        for reg,n in((UC_X86_REG_XMM1,-192),(UC_X86_REG_XMM2,0),(UC_X86_REG_XMM3,384)):o.uc.reg_write(reg,struct.unpack('<I',struct.pack('<f',n))[0])
        o.call(0x418df0,ecx=mesh,args=(struct.unpack('<I',struct.pack('<f',128))[0],))
        if c['mode']==3:
            o.pack(obj+0x44bc,'IIffIff',mesh,0,96,16,c['color'],0,0);o.pack(obj+0x44,'3f',c['x'],c['y'],-2)
        else:
            o.pack(obj+0x3314,'I',mesh);o.pack(obj+0x3318,'2f',112,192);o.pack(obj+0x3324,'iifII',-1,0,0,0,1);o.pack(obj+0x3340,'i',c['mode'])
        for frame in range(1,args.frames+1):
            o.pack(spell+0x78,'I',int(c['gate']and frame%2==0));o.call(0x41cbd0 if c['mode']==3 else 0x40c4a0,ecx=obj,budget=1000000)
            if frame%10:continue
            seed,calls=o.unpack(0x4a6d80,'H')[0],o.unpack(0x4a6d84,'I')[0]
            state=[*o.unpack(obj+0x44c8,'f'),*o.unpack(obj+0x44d0,'2f'),seed,calls]if c['mode']==3 else[o.unpack(obj+0x331c,'f')[0],*o.unpack(obj+0x3338,'2f'),*o.unpack(obj+0x3324,'iif'),seed,calls]
            expected.append(state);owners.append((ci,frame,'state'))
            for i in range(17*c['columns']):
                x,y,z,rhw,color,u,v=o.unpack(vertices+i*28,'4fI2f');assert rhw==1
                expected.append([x,y,z,u,v,color]);owners.append((ci,frame,i))
            o.call(0x418f40,ecx=mesh)
            for i in range(16):
                for j in range(c['columns']):
                    for k in range(2):
                        assert o.read(strips+i*0x1000+(j*2+k)*28,28)==o.read(vertices+((i+k)*c['columns']+j)*28,28);published+=1
    with tempfile.TemporaryDirectory(prefix='th16-mesh-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[n],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=6e-4,rel_tol=4e-6),(owners[n],cases[owners[n][0]],field,x,y)
    files=('mesh.lua','random.lua','timer.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(cases)*args.frames,samples=len(actual),published_vertices=published,max_absolute_error=maximum,
                 scope='完整418DF0/418F40、40C4A0场景两模式及41CBD0敌机网格：时钟、波相、RNG、颜色、UV、裁边和条带发布；D3DXVec3Normalize由明确float32边界提供，不代表原DLL逐位、屏幕采样绘制或游戏内验收。',
                 code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-mesh.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 场景和敌机网格原EXE对照通过',len(cases),'组、',len(actual),'采样，最大差',maximum)
if __name__=='__main__':main()
