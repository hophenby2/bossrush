#!/usr/bin/env python3
"""执行TH16原始shoot_one，到ANM初始化边界读取真实出生几何。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local G=dofile('mod/GAME/original/16/emitters.lua')
local R=dofile('mod/GAME/original/16/random.lua')
for _,c in ipairs(dofile(arg[1]))do
 local p=G.Record();p.count,p.layers,p.aim_type=c.count,c.layers,c.pattern
 p.ang_aim,p.ang_bullet_dist,p.spd1,p.spd2,p.distance=c.aim,c.spread,c.speed,c.last,c.distance
 p.pos.x,p.pos.y=31.25,123.5
 local r=R.new(c.seed,0xfffffff0);local b=G.geometry(p,c.column,c.row,c.reference,r)
 print(string.format('%.17g %.17g %.17g %.17g %.17g %.17g %.17g %.17g %u %u',
  b.x,b.y,b.z,b.vx,b.vy,b.vz,b.speed,b.angle,r.seed,r.calls))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe']
    o=PE32Oracle(identity['path'],identity['sha256']);manager,bullet,props=o.scratch,o.scratch+0x1000,o.scratch+0x4000
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    o.pack(0x4c10b6,'B',0);o.pack(0x4a6dac,'I',manager)
    def stop(uc,at,size,user):o.did_return=True;uc.emu_stop()
    o.uc.hook_add(UC_HOOK_CODE,stop,begin=0x4134f7,end=0x4134f7)
    cases=[]
    for pattern,count,layers,variant in itertools.product(range(13),(1,2,3,6),(1,2,3,4),range(3)):
        for row in range(layers):
            for column in range(count):
                cases.append(dict(pattern=pattern,count=count,layers=layers,column=column,row=row,
                    reference=(-2.25,.125,2.75)[variant],seed=(0,65535,0x9630)[variant],
                    aim=(-7.25,.25,7.25)[variant],spread=(.125,.75,2.5)[variant],
                    speed=(1.25,4.5,-2)[variant],last=(.25,2.25,.75)[variant],distance=(0,16,-3.25)[variant]))
    expected=[]
    for c in cases:
        o.write(manager,bytes(0x100));o.write(bullet,bytes(0x1500));o.write(props,bytes(0x380))
        o.pack(manager+0x60,'I',bullet);o.pack(bullet+8,'I',manager+0x5c)
        o.pack(props+8,'8f',31.25,123.5,0,c['aim'],c['spread'],c['speed'],c['last'],c['distance'])
        o.pack(props+0x364,'hhH',c['count'],c['layers'],c['pattern'])
        o.pack(0x4a6d88,'HHI',c['seed'],0,0xfffffff0)
        reference=struct.unpack('<I',struct.pack('<f',c['reference']))[0]
        o.call(0x412cb0,[props,c['column'],c['row'],reference],ecx=manager)
        expected.append([*o.unpack(bullet+0xc20,'8f'),o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0]])
    with tempfile.TemporaryDirectory(prefix='th16-geometry-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        lines=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(lines)==len(cases);maximum=0
    for i,(want,line)in enumerate(zip(expected,lines)):
        got=list(map(float,line.split()));assert len(got)==10
        for j,(x,y)in enumerate(zip(want,got)):
            maximum=max(maximum,abs(x-y))
            assert (x==y if j>=8 else math.isclose(x,y,rel_tol=2e-6,abs_tol=3e-6)),(i,j,cases[i],want,got)
    files=('mod/GAME/original/16/emitters.lua','mod/GAME/original/16/random.lua','mod/GAME/original/11/random.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),patterns=13,max_absolute_error=maximum,
        scope='原始412CB0的13种发射几何、完整列/行、两种随机接口、位移/速度/角度及RNG状态；单个可用弹槽，到ANM初始化边界停止；不含弹池满、绘制、变换和生命周期。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-emitters.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 原始EXE发射几何通过',len(cases),'组，最大差值',maximum)
if __name__=='__main__':main()
