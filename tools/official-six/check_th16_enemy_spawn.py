#!/usr/bin/env python3
"""TH16九种创建指令：真实分发、Boss门和完整创建参数；分配器为外部边界。"""
import argparse, hashlib, itertools, json, math, struct, subprocess, tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from pe32_oracle import REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE

ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/object_commands.lua')
local State=dofile('mod/GAME/original/16/enemy_commands.lua')
local R=dofile('mod/GAME/original/16/random.lua')
for _,c in ipairs(dofile(arg[1]))do
 local a=State.new();a.id=0x81234567;a.flags_low=c.mirror and 0x80000 or 0;a.final_pos.pos.x,a.final_pos.pos.y=32,128
 for i=0,3 do a.ecl_int_vars[i]=10+i end;for i=0,7 do a.ecl_float_vars[i]=20+i+.25 end
 local rng=R.new(0x1234,0);local captured
 local h={boss=function()return c.boss and{}or nil end,spawn=function(name,p)assert(name=='Child');captured=p end}
 local v={data={game=16},host={read_global=function(_,id,kind)
  if id==-9999 then return R.float01(rng)end;assert(id==-9985);return tonumber(a.ecl_int_vars[0])
 end}}
 assert(C.command(a,v,c.row,{manager={enemy_count_real=c.count,enemy_limit=c.limit}},h))
 local out={captured and 1 or 0,rng.seed,rng.calls}
 if captured then
  local p=captured;out[#out+1]=p.pos.x;out[#out+1]=p.pos.y;out[#out+1]=p.pos.z
  for _,key in ipairs({'score_reward','item_drop','life'})do out[#out+1]=p[key]end
  out[#out+1]=p.mirrored and 1 or 0;out[#out+1]=0
  for i=0,3 do out[#out+1]=p.ecl_int_vars[i]end;for i=0,7 do out[#out+1]=p.ecl_float_vars[i]end
  out[#out+1]=p.parent_enemy_id
 end
 for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''

def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);args=ap.parse_args()
    meta=json.loads((args.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity)
    full=o.scratch;a=full+0x120c;o.pack(full,'I',0x4921a8);o.pack(full+0xc,'I',o.context);o.pack(full+0x11f8,'I',o.scratch+0x30000);o.pack(o.context+0x1018,'I',full)
    captured=[]
    def allocate(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,name,p,unused=o.unpack(sp,'4I');assert o.read(name,6)==b'Child\0'and unused==0
        captured.extend(o.unpack(p,'3f5i4i8fI'));uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+16);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,allocate,begin=0x41aa70,end=0x41aa70)
    cases=[];expected=[]
    for op,mirror,boss,count,variable in itertools.product((300,301,304,305,309,310,311,312,321),(False,True),(False,True),(0,100),(False,True)):
        row=dict(op=op,args=[dict(type='s',value='Child'),dict(type='f',value=12.25),dict(type='f',value=-24.5),dict(type='i',value=900),dict(type='i',value=12345),dict(type='i',value=7)])
        if variable:
            for n in(1,2):row['args'][n]={'type':'f','var':-9999}
            row['args'][3]={'type':'i','var':-9985}
        c=dict(row=row,mirror=mirror,boss=boss,count=count,limit=100);cases.append(c);captured.clear()
        o.write(a,bytes(0x4530));o.pack(a+0x44b8,'I',full);o.pack(a+0x44,'3f',32,128,0);o.pack(a+0x4060,'I',0x80000 if mirror else 0)
        o.pack(a+0x28c,'4i',10,11,12,13);o.pack(a+0x29c,'8f',*(20+i+.25 for i in range(8)));o.pack(full+0x5740,'I',0x81234567)
        manager=o.scratch+0x80000;o.pack(manager+0x48,'i',17 if boss else 0);o.pack(manager+0x18c,'i',count);o.pack(manager+0x8c,'i',100)
        payload=bytearray();mask=0
        for n,arg in enumerate(row['args']):
            if arg['type']=='s':payload.extend(struct.pack('<I',8)+b'Child\0\0\0')
            else:
                if 'var'in arg:mask|=1<<n
                payload.extend(struct.pack('<'+arg['type'],arg.get('value',arg.get('var'))))
        o.pack(o.code,'iHHHBBI',0,op,16+len(payload),mask,31,len(row['args']),0);o.write(o.code+16,payload);o.pack(0x4a6d88,'HHI',0x1234,0,0)
        result=o.call(0x41dcb0,ecx=a);assert result==0
        expected.append([int(bool(captured)),o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0],*captured])
    with tempfile.TemporaryDirectory(prefix='th16-enemy-spawn-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,got,want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-6),(n,field,cases[n],got,want)
    files=('object_commands.lua','enemy_commands.lua','random.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],commands=len(cases),opcodes=sorted({c['row']['op']for c in cases}),max_absolute_error=maximum,
                 scope='完整41DCB0/423050及真实参数读取、全局/RNG与Boss查询；仅41AA70分配器为外部边界。九种创建、F门、数量上限、绝对/相对与父镜像顺序、完整变量继承和父ID；不含新敌机首帧与整游戏。',
                 code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-enemy-spawn.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机创建指令原EXE对照通过',len(cases),'条，最大差值',maximum)

if __name__=='__main__':main()
