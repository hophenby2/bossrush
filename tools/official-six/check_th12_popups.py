#!/usr/bin/env python3
"""43E250/43DE10/43DEC0得分弹出字，包含尚未更新的零帧。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local rows={};screen={width=640,height=480}
OriginalANM={new=function()return{alpha={255}}end,sprite=function(v,id)v.sprite=id end,
 draw_vm=function(v)
  local c=v.color;rows[#rows+1]={v.sprite,v.position[1],v.position[2],v.alpha[1]*16777216+c[1]*65536+c[2]*256+c[3]}
 end}
local T=dofile('mod/GAME/original/12/ui_text.lua')
for _,c in ipairs(dofile(arg[1]))do
 rows={};local t=T.new({});T.popup(t,c.value,{17,128,0},0xffabcdef)
 for i=1,c.frames do T.update(t,c.scale)end
 T.draw_popups(t,{x=c.x,y=c.y})
 local out={};for _,r in ipairs(rows)do for _,n in ipairs(r)do out[#out+1]=string.format('%.12g',n)end end
 print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;file=owner+0x10000;sprites=owner+0x20000;player=owner+0x30000;position=owner+0x40000;rows=[]
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.pack(0x4b4524,'I',owner);o.pack(0x4b4514,'I',player);o.pack(file+0x118,'I',sprites)
    def service(uc,at,size,user):
        sp=uc.reg_read(REGISTERS['esp']);r=o.unpack(sp,'I')[0]
        if at==0x459e50:
            vm=uc.reg_read(REGISTERS['eax']);sprite=(o.unpack(vm+0x3f4,'I')[0]-sprites)//0x48
            rows.extend([sprite,*o.unpack(vm+0x430,'2f'),o.unpack(vm+0x3bc,'I')[0]]);argc=1
        else:argc=2
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+argc*4);uc.reg_write(REGISTERS['eip'],r)
    for at in(0x45a570,0x459e50):o.uc.hook_add(UC_HOOK_CODE,service,begin=at,end=at)
    cases=[dict(value=v,frames=n,scale=s,x=x,y=y)for v,n,s,(x,y)in itertools.product((-1,0,100,123456789),(0,1,7,8,51,52,55,56,60,61),(.25,1,2),((17,128),(81,128),(145,128),(17,300)))];expected=[]
    for c in cases:
        rows.clear();o.write(owner,bytes(0x80c));o.pack(owner+0x10,'I',file);o.pack(position,'3f',17,128,0);o.pack(0x4b2ed0,'f',c['scale']);o.pack(player+0x97c,'2f',c['x'],c['y'])
        o.call(0x43e250,args=(position,0xffabcdef),eax=c['value']&0xffffffff)
        for _ in range(c['frames']):o.call(0x43de10,eax=owner)
        o.call(0x43dec0,args=(owner,));expected.append(rows[:])
    with tempfile.TemporaryDirectory(prefix='th12-popups-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for c,want,line in zip(cases,expected,actual):
        got=list(map(float,line.split()));assert len(want)==len(got),(c,want,got)
        for x,y in zip(want,got):
            if math.isnan(x):assert math.isnan(y),(c,x,y)
            elif math.isinf(x):assert x==y,(c,x,y)
            else:maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=4e-5,rel_tol=1e-10),(c,x,y)
    p=ROOT/'mod/GAME/original/12/ui_text.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),max_absolute_error=maximum,runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='原始发布/更新/绘制三函数，负值/零/多位分数、0至61次更新、三倍率、距离透明度和52/56变色字形；BuildQuad/DrawAnimationVm为调用捕获边界，零帧的Inf/NaN位置也逐项比较，不覆盖GPU栅格化或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-popups.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12得分弹出字',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
