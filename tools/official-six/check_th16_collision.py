#!/usr/bin/env python3
"""执行TH16原始自机三种接触函数，比较判定、擦弹与中弹入口。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local K=dofile('mod/GAME/original/16/collision.lua');local V=dofile('mod/GAME/original/modern_vm.lua')
for _,c in ipairs(dofile(arg[1]))do
 local hits=0;local p={pos={x=c.x,y=c.y},flags=c.flags,player_scale=c.scale,hitbox_radius=c.hitbox,state=c.state,
  hurtbox_halfsize={x=c.half,y=c.half},iframes={current=c.iframes},host={dialogue=function()return c.dialogue end,contact=function()hits=hits+1 end}}
 K.refresh(p);local at={x=c.tx,y=c.ty};local size={x=c.width,y=c.length}
 local a=K.rectangle(p,at,size,c.only);local b=K.circle(p,at,c.radius,c.only);local d=K.rotated(p,at,c.angle,c.width,c.length,c.only)
 print(a,b,d,hits)
end
'''
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    owner=o.scratch;sht=owner+0x40000;gui=owner+0x50000;pos=owner+0x60000;size=pos+16
    o.pack(0x4a6ef8,'I',owner);o.pack(owner+0x2c788,'I',sht)
    count=[0]
    def hit(uc,address,length,user):
        count[0]+=1;sp=uc.reg_read(REGISTERS['esp']);uc.reg_write(REGISTERS['eip'],o.unpack(sp,'I')[0]);uc.reg_write(REGISTERS['esp'],sp+4)
    o.uc.hook_add(UC_HOOK_CODE,hit,begin=0x443f10,end=0x443f10)
    # LTCG圆形：半径XMM2；有向矩形：角度XMM2、宽XMM3，位置/长/only在栈。
    circle=o.returned+0x100;code=bytes.fromhex('f30f10542408 ff74240c ff742408');code+=b'\xe8'+struct.pack('<i',0x4439e0-(circle+len(code)+5))+bytes.fromhex('c20c00');o.write(circle,code)
    rotated=o.returned+0x180;code=bytes.fromhex('f30f10542408 f30f105c240c ff742414 ff742414 ff74240c');code+=b'\xe8'+struct.pack('<i',0x443af0-(rotated+len(code)+5))+bytes.fromhex('c21400');o.write(rotated,code)
    cases=[];expected=[]
    for n in range(6144):
        c=dict(x=f((n%17-8)*.125),y=f(224+(n%11)*.25),tx=f((n%41-20)*2.125),ty=f(224+(n%47-23)*1.75),
          radius=(0,.5,2,8,32,128)[n%6],angle=f((n%23-11)*.197),width=(0,2,8,32,80)[n%5],length=(0,8,64,192)[n%4],
          half=(1,1.4,1.75,2)[n%4],hitbox=(2,2.8,3.5,4)[n%4],flags=16 if n%3==0 else 0,scale=f((.5,1,1.5,2)[n%4]),
          state=n%5,iframes=(-1,0,1,60)[n%4],dialogue=n%7==0,only=n%2)
        cases.append(c);o.pack(owner+0x610,'3f',c['x'],c['y'],0);o.pack(owner+0x165a8,'i',c['state']);o.pack(owner+0x1663c,'i',c['iframes']);o.pack(owner+0x1664c,'I',c['flags']);o.pack(owner+0x2c7c8,'f',c['scale']);o.pack(sht+4,'f',c['hitbox'])
        half=f(c['half']*(c['scale']if c['flags']else 1));o.pack(owner+0x2c730,'6f',f(c['x']-half),f(c['y']-half),-5,f(c['x']+half),f(c['y']+half),5);o.pack(owner+0x2c748,'3f',c['half'],c['half'],5)
        o.pack(0x4a6dcc,'I',gui if n%3 else 0);o.pack(gui+0x1c8,'I',int(c['dialogue']))
        if n%3==0:c['dialogue']=False
        o.pack(pos,'3f',c['tx'],c['ty'],0);o.pack(size,'3f',c['width'],c['length'],0);count[0]=0
        expected.append([o.call(0x4438c0,args=(pos,size,c['only'])),o.call(circle,args=(pos,bits(c['radius']),c['only'])),o.call(rotated,args=(pos,bits(c['angle']),bits(c['width']),bits(c['length']),c['only'])),count[0]])
    with tempfile.TemporaryDirectory(prefix='th16-contact-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(int,line.split()));assert got==want,(n,cases[n],got,want)
    paths=('mod/GAME/original/16/collision.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),calls=len(cases)*3,max_absolute_error=0,
      scope='完整4438C0/4439E0/443AF0；圆形的半径平方相加、缩放标志、矩形独立24像素擦弹、激光16倍半宽、对话/状态/无敌/only门控。443F10中弹入口为计数边界，不执行其动画/符卡/死亡状态变化；不证明原生画面。',
      code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths})
    (ROOT/'tools/official-six/verification-th16-collision.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16自机三类接触通过',len(cases),'组、',len(cases)*3,'次，最大差0')
if __name__=='__main__':main()
