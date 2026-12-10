#!/usr/bin/env python3
"""TH16敌机全局变量读取/写指针，执行原始函数和Boss查找，无函数桩。"""
import argparse, hashlib, itertools, json, math, struct, subprocess, tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from lua_data import lua

ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local X=dofile('mod/GAME/original/16/enemy_variables.lua')
local C=dofile('mod/GAME/original/16/enemy_commands.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local function init(boss)
 local a=C.new();a.id=boss and 17 or 0xf0000011;a.parent_enemy_id=0xf0000021;a.flags_low=0x1080000
 a.time_in_ecl.current,a.time_in_ecl.fraction=123,123.75;a.life.current=789
 for n,name in ipairs({'final_pos','abs_pos','rel_pos'})do
  local p=a[name];p.pos.x,p.pos.y,p.pos.z=n*12.25,n*-24.5,.25;p.speed=1.75+n;p.angle=.25*n;p.radial.distance=16+n
  p.velocity.x,p.velocity.y=-.5,.75
 end
 for i=0,3 do a.ecl_int_vars[i]=(boss and 100 or 10)+i end
 for i=0,7 do a.ecl_float_vars[i]=(boss and 200 or 20)+i+.25 end
 return a
end
for _,c in ipairs(dofile(arg[1]))do
 local a,b=init(false),init(true);local rng=R.new(0x1234,0)
 local w={player={pos={x=55.125,y=333.75}},rank=-600,difficulty=c.difficulty,power=345,character=2,subshot=3,
  replay_mode=c.replay,new_game_started=c.started,spell_id=91,chapter=41,subseason=4,miss_count=6,
  manager={miss_count=2,bomb_count=3,can_still_capture_spell=1,enemy_count_real=1,last_enemy_id=0xf0000041,ecl_int_vars={},ecl_float_vars={}}}
 for i=0,3 do w.manager.ecl_int_vars[i]=300+i end;for i=0,7 do w.manager.ecl_float_vars[i]=400+i+.25 end
 local h={safe_random=rng,boss=function()return c.boss and b or nil end,enemy_count=function()return 1 end}
 local valid=c.write and X.write(a,c.id,c.kind=='i'and -77 or -55.125,c.kind,w,h)or false
 local value=X.read(a,c.id,c.kind,w,h)
 local out={value,rng.seed,rng.calls,valid and 1 or 0}
 for _,actor in ipairs({a,b})do
  for _,name in ipairs({'final_pos','abs_pos','rel_pos'})do local p=actor[name].pos;out[#out+1]=p.x;out[#out+1]=p.y end
  for i=0,3 do out[#out+1]=tonumber(actor.ecl_int_vars[i])end
  for i=0,7 do out[#out+1]=tonumber(actor.ecl_float_vars[i])end
 end
 for i=0,3 do out[#out+1]=w.manager.ecl_int_vars[i]end;for i=0,7 do out[#out+1]=w.manager.ecl_float_vars[i]end
 for _,key in ipairs({'miss_count','bomb_count','can_still_capture_spell'})do out[#out+1]=w.manager[key]end
 for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity)
    full=o.scratch;data=full+0x120c;boss=full+0x90000;manager=full+0x80000;player=full+0x70000;thread=full+0xc0000
    o.pack(0x4a6dd4,'I',thread)
    wrapper=full+0xf0000;output=full+0xf1000
    code=b'\x50\xb9'+struct.pack('<I',full)+b'\xe8'+struct.pack('<i',0x424110-(wrapper+11))+b'\xd9\x1d'+struct.pack('<I',output)+b'\xc3'
    o.write(wrapper,code)
    cases=[];expected=[]
    for id,kind,has_boss,write,k in itertools.product(range(-10002,-9898),('i','f'),(False,True),(False,True),range(5)):
        if id==-9961 or kind=='i'and id in(-9963,-9962)and not has_boss:continue
        c=dict(id=id,kind=kind,boss=has_boss,write=write,difficulty=k,replay=k%2,started=k%3)
        cases.append(c)
        for inf,is_boss in((full,False),(boss,True)):
            a=inf+0x120c;o.write(a,bytes(0x4530));o.pack(inf+0x5740,'2I',17 if is_boss else 0xf0000011,0xf0000021)
            o.pack(a+0x4060,'I',0x1080000);o.pack(a+0x2c0,'if',123,123.75);o.pack(a+0x3f74,'i',789)
            for n,offset in enumerate((0x44,0x88,0xcc),1):
                o.pack(a+offset,'3f',n*12.25,n*-24.5,.25);o.pack(a+offset+24,'3f',1.75+n,.25*n,16+n);o.pack(a+offset+52,'3f',-.5,.75,0)
            o.pack(a+0x28c,'4i',*((100 if is_boss else 10)+i for i in range(4)))
            o.pack(a+0x29c,'8f',*((200 if is_boss else 20)+i+.25 for i in range(8)))
        o.pack(manager+0x48,'i',17 if has_boss else 0);o.pack(manager+0xc,'4i',*range(300,304));o.pack(manager+0x1c,'8f',*(400+i+.25 for i in range(8)))
        o.pack(manager+0x3c,'3i',2,3,1);o.pack(manager+0x18c,'i',1);o.pack(manager+0x94,'I',0xf0000041)
        o.pack(player+0x610,'3f',55.125,333.75,.25)
        for offset,value in((0x14,2),(0x18,3),(0x1c,4),(0x24,k),(0x2c,-600),(0x38,91),(0x3c,6),(0x54,345),(8,41)):
            o.pack(0x4a5790+offset,'i',value)
        o.pack(thread+0xac,'i',c['replay']);o.pack(0x4c17d0,'i',c['started']);o.pack(0x4a6d88,'HHI',0x1234,0,0)
        pointer=0
        if write:
            pointer=o.call(0x423f80 if kind=='i'else 0x424c10,ecx=full,args=(id&0xffffffff,))
            if pointer:o.pack(pointer,kind,-77 if kind=='i'else -55.125)
        if kind=='i':
            value=o.call(0x423810,ecx=full,args=(id&0xffffffff,));value=value if value<0x80000000 else value-0x100000000
        else:
            o.call(wrapper,eax=id&0xffffffff);value=o.unpack(output,'f')[0]
        out=[value,o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0],int(bool(pointer))]
        for a in(data,boss+0x120c):
            for offset in(0x44,0x88,0xcc):out.extend(o.unpack(a+offset,'2f'))
            out.extend(o.unpack(a+0x28c,'4i'));out.extend(o.unpack(a+0x29c,'8f'))
        out.extend(o.unpack(manager+0xc,'4i'));out.extend(o.unpack(manager+0x1c,'8f'));out.extend(o.unpack(manager+0x3c,'3i'))
        expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-enemy-vars-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-5,rel_tol=1e-6),(n,field,cases[n],got,want)
    paths=('enemy_variables.lua','enemy_commands.lua','random.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
                 scope='完整423810/424110/423F80/424C10及原始Boss查找，无函数桩；五难度、有/无Boss、整数/浮点、可写/只读、RNG状态、位置与变量别名、符号/无符号ID与回放标志。排除必须存在主ANM的-9961及无Boss时会解引用空指针的整数Boss坐标；不含整游戏。',
                 code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in paths})
    (ROOT/'tools/official-six/verification-th16-enemy-variables.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机全局变量原EXE对照通过',len(cases),'组，最大差值',maximum)

if __name__=='__main__':main()
