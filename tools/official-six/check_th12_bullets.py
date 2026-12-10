#!/usr/bin/env python3
"""比较原EXE的子弹整帧调度；动画执行与无碰撞环境为明确的边界提供方。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
dofile('THlib/anm/original.lua');local ffi=require('ffi');local V=dofile('mod/GAME/original/modern_vm.lua');local B=dofile('mod/GAME/original/12/bullets.lua');local G=dofile('mod/GAME/original/12/emitters.lua');local R=dofile('mod/GAME/original/12/random.lua');local f=V.f32
for _,case in ipairs(dofile(arg[1]))do
 local random=R.adapter(R.new(12345));local p=B.new({random=random,random32=function()return random:U32()end,aim=function(o)return f(math.atan2(f(400-o.y),f(-o.x)))end,player=function()return{0,400}end,collision=function()return 0 end,event=function()return true end})
 local r=ffi.new(G.Record);r.columns,r.rows,r.speed,r.angle,r.pattern,r.followupSound=1,1,2,f(.7),1,-1;r.position.x,r.position.y=case.x,case.y
 for n,c in ipairs(case.controls)do local q=r.controls[n-1];q.type,q.concurrent=c[1],c[2];q.values[0].real,q.values[1].real=c[3],c[4];q.values[2].integer,q.values[3].integer=c[5],c[6]end
 B.emit(p,r);local b=assert(p.slots[1]);
 for frame=1,80 do B.update(p,case.scale)
  local out={b.state,b.x,b.y,b.z,b.vx,b.vy,b.vz,b.speed,b.angle,b.flags,b.command_index,b.filter,b.protection,b.age}
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '));if b.state==0 then break end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    exe=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(exe['path'],exe['sha256']);record=o.scratch;ref=record+0x10000;sprite=record+0x20000
    def returning(value,argc):
        def hook(uc,address,size,user):
            sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+argc*4);uc.reg_write(REGISTERS['eip'],ret)
        return hook
    # 仅测试无命中、持续存活的8×8精灵；不拿这个参照证明ANM或碰撞正确。
    for address,argc in ((0x455630,1),(0x437810,0),(0x437980,1)):
        o.uc.hook_add(UC_HOOK_CODE,returning(0,argc),begin=address,end=address)
    o.pack(0x4b4514,'I',ref);o.pack(ref+0x97c,'2f',0,400);o.pack(sprite+0x34,'2f',8,8)
    controls=[[],[[1,0,0,0,0,0],[8,0,.03125,.125,7,0]],[[4,0,.03125,.125,7,0],[8,0,0,-.0625,7,0]],
              [[0x10,0,.125,2,3,2],[4,0,.03125,.125,7,0]],[[4,0,.03125,.125,7,0],[8,1,.03125,.125,13,0]],
              [[0x400,0,0,0,20,0],[8,1,.03125,.125,7,0]],[[0x1000,0,0,0,4,0],[8,0,.03125,.125,7,0]],
              [[0x20000000,0,3,.125,7,0],[8,0,0,-.0625,7,0]]]
    cases=[dict(controls=c,scale=scale,x=x,y=128)for c in controls for scale in(.5,1,1.5)for x in(12.5,190)]
    expected=[];frames=[];theta=struct.unpack('<f',struct.pack('<f',.7))[0]
    for case in cases:
        o.write(record,bytes(0xa00));o.pack(0x4b2ed0,'f',case['scale']);o.pack(record,'Ii',3,0)
        o.pack(record+0x4bc,'8f',case['x'],case['y'],.1,math.cos(theta)*2,math.sin(theta)*2,0,2,theta);o.pack(record+0x4dc,'2f',4,4)
        o.pack(record+0x3fc,'I',sprite);o.pack(record+0x520,'i',10);o.pack(record+0x532,'H',1);o.pack(record+0x544,'i',-1)
        o.pack(record+0x4e4,'iifII',-1,0,0,0x4b2ed0,1)
        for n in range(13):o.pack(record+0x70c+n*52,'I',0x4b2ed0)
        for n,c in enumerate(case['controls']):op,concurrent,x,y,value2,value3=c;o.pack(record+0x550+n*24,'ffiiIi',x,y,value2,value3,op,concurrent)
        o.call(0x40aa60,ecx=record)
        for frame in range(80):
            o.call(0x4099e0,args=(record,));state=o.unpack(record+0x532,'H')[0]
            if state:
                # 40A020在记录更新成功后推进第一计时器。
                o.call(0x464a80,esi=record+0x4e4)
            expected.append([state,*o.unpack(record+0x4bc,'8f'),o.unpack(record+0x528,'I')[0],o.unpack(record+0x548,'i')[0],o.unpack(record+4,'i')[0],o.unpack(record+0x520,'i')[0],o.unpack(record+0x4e8,'i')[0]])
            frames.append((case,frame+1))
            if not state:break
    with tempfile.TemporaryDirectory(prefix='th12-bullets-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for n,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert left[0]==right[0],(frames[n],left,right)
        if not left[0]:continue
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=2e-6,abs_tol=3e-5),(frames[n],k,x,y)
    receipt=dict(exe_sha256=exe['sha256'],cases=len(cases),frames=len(expected),max_absolute_error=maximum,native_functions=['0x4099e0','0x40a020计时器后处理','0x40aa60'],runtime_sha256=hashlib.sha256((ROOT/'mod/GAME/original/12/bullets.lua').read_bytes()).hexdigest(),scope='2000槽中单弹的整帧变换、重入、阻塞、并发、运动和出屏；固定8×8精灵，ExecuteAnimationVm返回存活、碰撞返回无命中；不含动画/碰撞/整游戏验收')
    (ROOT/'tools/official-six/verification-th12-bullets.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12子弹整帧差分',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
