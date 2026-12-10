#!/usr/bin/env python3
"""TH16完整437EE0/438370曲线节点，直线/矢量加速/角加速。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local N=dofile('mod/GAME/original/16/laser_curve_node.lua')
for _,c in ipairs(dofile(arg[1]))do
 local pos,speed,angle=N.state(c.node,c.time);local out={pos.x,pos.y,pos.z,speed,angle}
 pos,speed,angle=N.back(c.node,{x=-24.25,y=320.5,z=.125},2.75,c.node.angle,c.time)
 for _,n in ipairs({pos.x,pos.y,pos.z,speed,angle})do out[#out+1]=n end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);node=o.scratch;pos=node+0x1000;speed=pos+0x100;angle=speed+4;previous=pos+0x200
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    o.pack(previous,'3f',-24.25,320.5,.125);cases=[];expected=[]
    for mode,ang,ds,da,time,start in itertools.product(range(3),(0,.7,7.2),(.05,-.125),(-999,-.25,.35),(-2,.5,1,8.75,63.25),(0,3.25)):
        n=dict(mode=mode,angle=f(ang),speed=2.125,speed_delta=f(ds),angle_delta=f(da),start_time=start,end_time=999999,velocity=dict(x=.75,y=-.25,z=.125),start_pos=dict(x=12.25,y=128.5,z=.5));cases.append(dict(node=n,time=time))
        o.write(node,bytes(0x3c));o.pack(node+8,'2fi10f',start,999999,mode,.75,-.25,.125,12.25,128.5,.5,n['angle'],n['speed'],n['speed_delta'],n['angle_delta'])
        try:o.call(0x437ee0,args=(pos,speed,angle,bits(time)),ecx=node,budget=1000000)
        except Exception as e:raise RuntimeError((cases[-1],hex(o.uc.reg_read(__import__('pe32_oracle').REGISTERS['eip']))))from e
        row=[*o.unpack(pos,'3f'),o.unpack(speed,'f')[0],o.unpack(angle,'f')[0]]
        o.call(0x438370,args=(pos,speed,angle,previous,bits(2.75),bits(n['angle']),bits(time)),ecx=node,budget=1000000);row.extend((*o.unpack(pos,'3f'),o.unpack(speed,'f')[0],o.unpack(angle,'f')[0]));expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-curve-node-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(i,cases[i],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),states=2*len(cases),max_absolute_error=maximum,scope='原437EE0/438370完整节点函数，无外部桩；三模式、负时间/小数时间、两开始时间、加速度/角度分支及Z；不含节点链、激光生命周期和绘制。',code_sha256={'laser_curve_node.lua':hashlib.sha256((ROOT/'mod/GAME/original/16/laser_curve_node.lua').read_bytes()).hexdigest()})
    (ROOT/'tools/official-six/verification-th16-laser-curve-node.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16曲线节点原EXE通过',len(cases),'组',receipt['states'],'状态，最大差',maximum)
if __name__=='__main__':main()
