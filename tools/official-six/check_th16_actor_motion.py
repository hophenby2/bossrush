#!/usr/bin/env python3
"""运行原始TH16敌机运动主链，核对插值顺序、相机位移、限位与出屏门。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
POSITIONS=('prev_final_pos','final_pos','abs_pos','rel_pos')
CURVES={'abs_angle_i':(0x3c8,1),'abs_speed_i':(0x3f8,1),'rel_angle_i':(0x428,1),'rel_speed_i':(0x458,1),
        'abs_radial_dist_i':(0x488,2),'rel_radial_dist_i':(0x4cc,2),'abs_pos_i':(0x2f8,3),'rel_pos_i':(0x360,3),
        'abs_ellipse_i':(0x510,2),'rel_ellipse_i':(0x554,2)}
LUA=r'''
local M=dofile('mod/GAME/original/16/actor_motion.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local ffi=require('ffi')
local names={'prev_final_pos','final_pos','abs_pos','rel_pos'}
local curves={'abs_angle_i','abs_speed_i','rel_angle_i','rel_speed_i','abs_radial_dist_i','rel_radial_dist_i','abs_pos_i','rel_pos_i','abs_ellipse_i','rel_ellipse_i'}
local host={main_vm=function()return nil end,camera_delta=function()return{.25,-1.5,.75}end}
for _,c in ipairs(dofile(arg[1]))do
 local a=M.new();a.flags_low=c.flags;a.final_sprite_size={32,24};a.move_limit_center={0,224};a.move_limit_size={160,120}
 for n,name in ipairs(names)do local p=a[name];local words=ffi.cast('float*',p)
  for j=1,16 do words[j-1]=c.positions[n][j]end;p.flags=c.positions[n][17]
 end
 for name,v in pairs(c.curves)do
  local i=a[name];I.start(i,v.duration,v.mode,v.initial,v.goal)
  for n=1,i.dimension do i.bezier_1[n]=v.bezier_1[n];i.bezier_2[n]=v.bezier_2[n]end
 end
 for frame=1,16 do
  local result=M.step(a,c.scale,host);local out={}
  for _,name in ipairs(names)do local p=a[name];local words=ffi.cast('float*',p)
   for n=0,15 do out[#out+1]=tonumber(words[n])end;out[#out+1]=tonumber(p.flags)
  end
  out[#out+1]=a.flags_low;out[#out+1]=a.anm_direction
  for _,x in ipairs(a.final_sprite_size)do out[#out+1]=x end
  for _,name in ipairs(curves)do out[#out+1]=a[name].duration end
  out[#out+1]=result;for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe']
    o=PE32Oracle(identity['path'],identity['sha256']);state=o.scratch
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    o.pack(0x4c0f48,'I',state+0x50000);o.pack(0x4c10b6,'B',0);o.pack(0x4c140c,'3f',.25,-1.5,.75)
    cases=[];expected=[]
    for absolute,relative,mask,flags,scale in itertools.product(range(5),(0,3,4),(0,0x55,0xaa,0xff),(0,0x10000,0x20000,0x4000000,0x4020000),(.5,1,1.5)):
        abs_pos=[-180.25,200.125,.25,0,180,.5,.25,.4,32,.125,.2,.75,.1,.25,180,.75,0xabc0+absolute]
        rel_pos=[12.25,-12.5,.125,0,0,0,.125,-.25,8,.0625,-.5,1.25,.25,0,0,.5,0xabc0+relative]
        final=[0.0]*16+[0];final[:3]=[abs_pos[n]+rel_pos[n]for n in range(3)]
        c=dict(scale=scale,flags=flags,positions=[[0.0]*16+[0],final,abs_pos,rel_pos],curves={})
        method=(0,7,8,17,25)[(absolute+relative)%5]
        for n,(name,(offset,dim))in enumerate(CURVES.items()):
            if n>=8 or mask&(1<<n):
                if 'radial' in name:initial,goal=[16,.125],[32,.25]
                elif name.endswith('pos_i'):initial,goal=[-24,150,.25],[24,200,.5]
                elif 'angle' in name:initial,goal=[-.25],[.75]
                else:initial,goal=[.125],[.5]
                if 'ellipse' in name:initial,goal=[0,1],[1,.5]
                c['curves'][name]=dict(mode=method,duration=-5 if mask&1 else 9,initial=initial,goal=goal,bezier_1=[-.25]*dim,bezier_2=[.5]*dim)
        cases.append(c);o.write(state,bytes(0x4530))
        for n,values in enumerate(c['positions']):o.pack(state+n*0x44,'16fI',*values)
        o.pack(state+0x4060,'I',flags);o.pack(state+0x3f58,'6f',32,24,0,224,160,120)
        for name,v in c['curves'].items():
            offset,dim=CURVES[name];fields=('current','initial','goal','bezier_1','bezier_2')if name.endswith('pos_i')else('initial','goal','bezier_1','bezier_2','current')
            values=[x for field in fields for x in v.get(field,[0]*dim)]
            o.pack(state+offset,'f'*len(values),*values)
            timer=state+offset+dim*20
            if name.endswith('pos_i'):o.pack(timer,'iifIIi3iiI',-1,0,0,0,1,v['duration'],0,0,0,v['mode'],0)
            else:o.pack(timer,'iifIIii',-1,0,0,0,1,v['duration'],v['mode'])
        o.pack(0x4a5788,'f',scale)
        for frame in range(16):
            result=o.call(0x41bb50,ecx=state);result=result if result<0x80000000 else result-0x100000000
            row=[]
            for n in range(4):row.extend(o.unpack(state+n*0x44,'16fI'))
            row.extend([o.unpack(state+0x4060,'I')[0],o.unpack(state+0x274,'i')[0],*o.unpack(state+0x3f58,'2f')])
            row.extend(o.unpack(state+off+dim*20+20,'i')[0]for off,dim in CURVES.values());row.append(result);expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-actor-motion-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(want,got)):
            integer=field in(16,33,50,67,68,69)or field>=72
            maximum=max(maximum,abs(x-y));assert(x==y if integer else math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6)),(n//16,n%16,field,want,got)
    files=('mod/GAME/original/16/actor_motion.lua','mod/GAME/original/16/position.lua','mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='原始41BB50/41C1F0，绝对/相对五种运动与混合插值、相机delta、限位、前帧状态和出屏门；主ANM ID=0，方向动画分支未覆盖；不含ECL/伤害/整游戏。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-actor-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机运动主链通过',len(cases),'组、',len(actual),'帧，最大差值',maximum)
if __name__=='__main__':main()
