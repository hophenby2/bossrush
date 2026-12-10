#!/usr/bin/env python3
"""原始矩形、圆扇、圆轮廓和环带的CPU顶点；GPU状态与提交在明确地址截断。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM1,UC_X86_REG_XMM2,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local P=dofile('mod/GAME/original/16/anm_primitives.lua')
for _,c in ipairs(dofile(arg[1]))do
 local vertices
 if c.mode==16 then vertices=P.rectangle(c.x,c.y,c.radius,c.width,c.angle,c.center,c.edge,c.ax,c.ay)
 elseif c.mode==17 then vertices=P.circle(c.x,c.y,c.radius,c.angle,c.count,c.center,c.edge)
 elseif c.mode==18 then vertices=P.outline(c.x,c.y,c.radius,c.angle,c.count,c.center)
 else vertices=P.ring(c.x,c.y,c.radius,c.width,c.angle,c.count,c.center)end
 for _,p in ipairs(vertices)do local color=p[4];print(string.format('%.17g %.17g %.17g %.17g',p[1],p[2],p[3],color[4]*16777216+color[1]*65536+color[2]*256+color[3]))end
end
'''
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def color(a):return a[3]*16777216+a[0]*65536+a[1]*256+a[2]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    manager=0x5000000;vertices=o.scratch;o.uc.mem_map(manager+0x1c6f000,4096)
    def boundary(uc,address,length,user):
        if address==0x465a80:
            sp=uc.reg_read(REGISTERS['esp']);uc.reg_write(REGISTERS['eip'],o.unpack(sp,'I')[0]);uc.reg_write(REGISTERS['esp'],sp+4)
        else:uc.reg_write(REGISTERS['eip'],{0x46977d:0x469882,0x469d40:0x469df3,0x469b12:0x469bc1,0x468ed8:0x468fb1}[address])
    for at in(0x465a80,0x46977d,0x469d40,0x469b12,0x468ed8):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[];owners=[]
    for mode in(16,17,18,19):
      for n in range(128):
        c=dict(mode=mode,x=f((n%11-5)*12.125),y=f(200+(n%17-8)*7.25),radius=f((0,1.25,24,128)[n%4]),width=f((.5,4,16,64)[(n//4)%4]),angle=f((n%23-11)*.751),count=(3,16,48,127)[(n//16)%4],ax=n%3,ay=n//3%3,center=[64,128,255,193],edge=[255,16,64,0]);cases.append(c)
        o.write(vertices,bytes(0x10000));o.pack(manager+0x1c6fc28,'I',vertices)
        for reg,value in((UC_X86_REG_XMM1,c['x']),(UC_X86_REG_XMM2,c['y']),(UC_X86_REG_XMM3,c['radius'])):o.uc.reg_write(reg,bits(value))
        if mode==16:args=(bits(c['width']),bits(c['angle']),color(c['center']),color(c['edge']),c['ax'],c['ay'])
        elif mode==17:args=(bits(c['angle']),c['count'],color(c['center']),color(c['edge']))
        elif mode==18:args=(bits(c['angle']),c['count'],color(c['center']))
        else:args=(bits(c['width']),bits(c['angle']),c['count'],color(c['center']))
        o.call({16:0x468c70,17:0x469640,18:0x469a00,19:0x469bd0}[mode],args=args,ecx=manager,budget=50000)
        count=4 if mode==16 else c['count']+2 if mode==17 else c['count']+1 if mode==18 else(c['count']+1)*2
        for i in range(count):
            x,y,z,w,rgba=o.unpack(vertices+i*20,'4fI');assert w==1;expected.append((x,y,z,rgba));owners.append((len(cases)-1,i))
    with tempfile.TemporaryDirectory(prefix='th16-primitives-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=3e-6),(owners[n],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),vertices=len(expected),max_absolute_error=maximum,
        scope='468C70/469640/469A00/469BD0入口至CPU矩形/圆扇/圆轮廓/环带顶点完成；真实x87 sincos和逐段角回卷、九种矩形锚点、左右/中心/边缘颜色、零半径与不同段数。465A80批次刷新为空边界；468ED8/46977D/469B12/469D40开始的GPU状态/提交跳到原函数退出，不证明GPU、混合或画面。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/anm_primitives.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-anm-primitives.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16矩形/圆扇/圆轮廓/环带通过',len(cases),'组',len(expected),'顶点，最大差',maximum)
if __name__=='__main__':main()
