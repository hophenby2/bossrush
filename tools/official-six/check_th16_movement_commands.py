#!/usr/bin/env python3
"""执行原始TH16 ECL运动分发器，比较所有运动状态及随后实际运动。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from lua_data import lua
from th16_actor_oracle import ActorOracle, CURVES
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local M=dofile('mod/GAME/original/16/actor_motion.lua')
local C=dofile('mod/GAME/original/16/movement_commands.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local ffi=require('ffi');local names={'prev_final_pos','final_pos','abs_pos','rel_pos'}
local curves={'abs_pos_i','rel_pos_i','abs_angle_i','abs_speed_i','rel_angle_i','rel_speed_i','abs_radial_dist_i','rel_radial_dist_i','abs_ellipse_i','rel_ellipse_i'}
local function capture(a,r)
 local out={};local function append(v)out[#out+1]=v end
 for _,name in ipairs(names)do local p=a[name];local w=ffi.cast('float*',p);for j=0,15 do append(tonumber(w[j]))end;append(tonumber(p.flags))end
 append(a.flags_low);for _,name in ipairs({'final_sprite_size','move_limit_center','move_limit_size'})do for _,x in ipairs(a[name])do append(x)end end
 for _,name in ipairs(curves)do
  local i=a[name];local fields=i.dimension==3 and{'current','initial','goal','bezier_1','bezier_2'}or{'initial','goal','bezier_1','bezier_2','current'}
  for _,field in ipairs(fields)do for _,x in ipairs(i[field])do append(x)end end
  local t=i.time;append(t.previous);append(t.current);append(t.fraction);append(t.speed_index);append(t.control);append(i.duration)
  if i.dimension==3 then for _,x in ipairs(i.methods_1d)do append(x)end;append(i.mode);append(i.axis_flags)else append(i.mode)end
 end
 append(r.seed);append(r.calls);for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
for _,c in ipairs(dofile(arg[1]))do
 local a=M.new();a.flags_low=c.flags;a.final_sprite_size={32,24};a.move_limit_center=c.limit_center;a.move_limit_size=c.limit_size
 for n,name in ipairs(names)do local p=a[name];local w=ffi.cast('float*',p);for j=1,16 do w[j-1]=c.positions[n][j]end;p.flags=c.positions[n][17]end
 for name,v in pairs(c.curves)do
  local i=a[name];for _,field in ipairs({'current','initial','goal','bezier_1','bezier_2'})do i[field]=v[field]end
  i.time={previous=v.time[1],current=v.time[2],fraction=v.time[3],speed_index=v.time[4],control=v.time[5]};i.duration,i.mode=v.duration,v.mode
  if i.dimension==3 then i.methods_1d,i.axis_flags=v.methods_1d,v.axis_flags end
 end
 local r=R.new(c.seed,0xfffffff0);local target=M.new();target.final_pos.pos.x,target.final_pos.pos.y,target.final_pos.pos.z=-48,144,.25
 local host={random=r,player_position=function()return{x=c.player_x,y=400}end,boss=function()return target end,
  enemy=function(id)assert(id==17 or id==99);return target end,main_vm=function()return nil end}
 assert(C.command(a,{data={game=16}},c.row,c.scale,host));capture(a,r)
 for frame=1,c.frames do M.step(a,c.scale,host);capture(a,r)end
end
'''
def typed(spec,values):return[dict(type=k,value=v)for k,v in zip(spec,values)]
def arguments(op,k):
    sentinel=-1000000.;x=sentinel if k%3==0 else 25.125;y=sentinel if k%4==0 else 175.75
    angle=sentinel if k%3==0 else (-3.1,3.1,7.25,-7.25)[k%4];speed=sentinel if k%4==0 else 1.75
    time=(-5,0,9,17)[k%4];mode=(0,7,8,17,25)[k%5]
    if op in(400,402):return typed('ff',(x,y))
    if op in(416,417):return typed('fff',(x,y,.25))
    if op in(401,403,436,437):return typed('iiff',(time,mode,x,y))
    if op in(434,435,438,439):return typed('iiiff',(time,mode,(mode+4)%32,x,y))
    if op in(425,426):return typed('iffffff',(time,-.5,.25,x,y,.75,-.125))
    if op in(404,406,428,430):return typed('ff',(angle,speed))
    if op in(405,407,429,431):return typed('iiff',(time,mode,angle,speed))
    if op in(440,442):return typed('f',(angle,))
    if op in(441,443):return typed('iif',(time,mode,angle))
    if op in(444,446):return typed('f',(speed,))
    if op in(445,447,412,413):return typed('iif',(time,mode,speed))
    if op in(408,410):return typed('ffff',(angle,speed,x,y))
    if op in(418,419,420,422):return typed('ffffff',(angle,speed,x,y,.375,.625))
    if op in(409,411):return typed('iifff',(time,mode,speed,x,y))
    if op in(421,423):return typed('iifffff',(time,mode,speed,x,y,angle,.625))
    if op==424:return typed('i',((0,1,-1,2,3)[k%5],))
    if op in(432,433):return typed('i',((17,99)[k%2],))
    if op==504:return typed('ffff',(-20,160,96,120))
    assert op in(414,415,427,505);return[]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity)
    cases=[];expected=[];kinds=None
    for op,k in itertools.product((*range(400,448),504,505),range(30)):
        abs_pos=[-24.25,150.125,.25,0,180,.5,-3.1 if k%2 else 3.1,.4,32,.125,.2,.75,.1,.25,180,.75,0xabc0+k%5]
        rel_pos=[12.25,-12.5,.125,0,0,0,.125,-.25,8,.0625,-.5,1.25,.25,0,0,.5,0xabc0+(k+2)%5]
        final=[0.0]*16+[0];final[:3]=[abs_pos[n]+rel_pos[n]for n in range(3)]
        if op in(412,413):final[0]=(-120,0,120)[k%3];final[1]=(80,224,400)[k%3]
        c=dict(scale=(.5,1,1.5)[k%3],flags=0x10000|(0x80000 if k%2 else 0)|(0x20000 if k%3 else 0),
            limit_center=[0,224],limit_size=[160,120],seed=(0,1,65535,0x9630,0x6553)[k%5],player_x=(-100,100)[k%2],
            positions=[[0.0]*16+[0],final,abs_pos,rel_pos],curves={},frames=4,
            row=dict(op=op,args=arguments(op,k)))
        for n,(name,(_,dim)) in enumerate(CURVES.items()):
            c['curves'][name]=dict(current=[.125]*dim,initial=[-.25]*dim,goal=[.5]*dim,bezier_1=[.25]*dim,bezier_2=[-.125]*dim,
                time=[3,4,4.25,0,0x82],duration=13,mode=(0,7,8,17,25)[(k+n)%5],methods_1d=[1,2,3],axis_flags=0x80|(k%2))
        cases.append(c);o.initialize(c);o.command(op,c['row']['args']);values,kinds=o.snapshot();expected.append(values)
        for _ in range(c['frames']):o.call(0x41bb50,ecx=o.data);expected.append(o.snapshot()[0])
    with tempfile.TemporaryDirectory(prefix='th16-movement-commands-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return {\n'+',\n'.join('(function() return '+lua(c)+' end)()'for c in cases)+'\n}');(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y,kind)in enumerate(zip(want,got,kinds)):
            maximum=max(maximum,abs(x-y));assert(x==y if kind!='f'else math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6)),(n//5,cases[n//5]['row'],n%5,field,x,y)
    files=('mod/GAME/original/16/movement_commands.lua','mod/GAME/original/16/actor_motion.lua','mod/GAME/original/16/position.lua',
           'mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/random.lua','mod/GAME/original/11/random.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],commands=len(cases),states=len(actual),opcodes=sorted({c['row']['op']for c in cases}),max_absolute_error=maximum,
        scope='原始41DCB0及参数读取，400..447、504/505；逐项比较完整运动/插值/RNG状态及后续4帧原始41BB50；原作418/419跨分支和412/413不写speed_i.method均保留。主ANM为0，不含整游戏。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-movement-commands.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 原始运动指令通过',len(cases),'条、',len(actual),'份状态，最大差值',maximum)
if __name__=='__main__':main()
