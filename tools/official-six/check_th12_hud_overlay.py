#!/usr/bin/env python3
"""41F040原始血条矩形、UFO/倒计时VM和数字请求与真实HUD绘制分发对照。"""
import argparse,hashlib,itertools,json,math,re,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local requests,rects,vms,color,pass={},{},{},0,0
OriginalANM={draw=function(v)vms[#vms+1]=v.tag end}
screen={width=640,height=480};SetViewMode=function()end;Color=function(c)return c end
SetImageState=function(_,_,c)color=c end
RenderRect=function(_,l,r,b,t)rects[#rects+1]={l,480-t,r,480-b,color}end
local real=dofile
dofile=function(path)
 if path=='mod/GAME/original/12/ui_text.lua'then return{text=function(_,value,x,y,font,co,sx,sy,mode,align)
  requests[#requests+1]={value,x,y,sx,sy,font,mode,align,co,pass}
 end}end
 return real(path)
end
local H=dofile('mod/GAME/original/12/hud.lua');dofile=real
for _,c in ipairs(dofile(arg[1]))do
 requests,rects,vms={},{},{}
 local h={runtime={spell={flags=0,followers={}},controller={player={power=321,power_unit=100,maximum_power=400}},resources={displayed_score=12345,highscore=23456,
  continue_count=1,highscore_continue_count=9,point_value=2345678,graze=4321}},lives={{alpha={255}}},
  auxiliary={},paired={},bar=c.bar,gauges=c.gauges,boss_visible=c.visible==0,seconds=c.seconds,fraction=37}
 for i=1,4 do h.auxiliary[i]={tag=i}end
 for i=1,2 do h.paired[i]={tag=i+4,color={128,64,32},alpha={210}}end
 H.draw_overlay(h);for p=0,1 do pass=p;H.draw_text(h,p)end
 local function out(rows)
  local result={};for _,row in ipairs(rows)do local fields={}
   for i,v in ipairs(row)do fields[#fields+1]=type(v)=='number'and string.format('%.12g',i==(#row==5 and 5 or 9)and v<0 and v+4294967296 or v)or v end
   result[#result+1]=table.concat(fields,',')
  end;return table.concat(result,'|')
 end
 print(out(rects)..';'..table.concat(vms,',')..';'..out(requests))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    h=o.scratch;ascii=h+0x10000;master=h+0x40000;boss=h+0x50000;rects=[];vms=[];requests=[]
    for at,p in((0x4b43b8,ascii),(0x4b43dc,master)):o.pack(at,'I',p)
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);r=o.unpack(sp,'I')[0];argc=0
        if address==0x451f30:rects.append([*o.unpack(uc.reg_read(REGISTERS['edi']),'4f'),uc.reg_read(REGISTERS['ebx'])])
        elif address==0x45c900:
            argc=1;vm=uc.reg_read(REGISTERS['eax'])
            vms.append((vm-h-0x54b8)//0x4b4+1 if vm>=h+0x54b8 else(vm-h-0x4b50)//0x4b4+5)
        elif address==0x461920:argc=1
        else:
            x,y,_=o.unpack(uc.reg_read(REGISTERS['ebx']),'3f');co,sx,sy=o.unpack(ascii+0x18f80,'I2f');font=o.unpack(ascii+0x18f98,'i')[0];mode,align=o.unpack(ascii+0x18fa4,'2i')
            if address==0x401610:
                n=uc.reg_read(REGISTERS['ecx']);n=n if n<2**31 else n-2**32;label=format(n,',')if n>=1000 else str(n)
            else:
                fmt=o.read(o.unpack(sp+4,'I')[0],128).split(b'\0')[0].decode('ascii');count=len(re.findall(r'%(?:[0-9.+-]*)[diu]',fmt));args=o.unpack(sp+8,'i'*count)if count else();label=fmt%args if args else fmt
            requests.append([label,x,y,sx,sy,font,mode,align,co,o.unpack(ascii+0x18f9c,'i')[0]])
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+argc*4);uc.reg_write(REGISTERS['eip'],r)
    for at in(0x451f30,0x45c900,0x461920,0x401610,0x4015c0):o.uc.hook_add(UC_HOOK_CODE,service,begin=at,end=at)
    cases=[dict(bar=bar,gauges={0:[g,0xff8080ff],1:[.4,0xffff4080],2:[0,0xffffffff],3:[.9,0xff80ff40]},seconds=sec,visible=vis)
        for bar,g,sec,vis in itertools.product((0,.025,.33333334,1),(-.2,0,.6),(-1,0,9,10,59,99),(0,1,2))]
    expected=[]
    for c in cases:
        rects.clear();vms.clear();requests.clear();o.write(h,bytes(0x6d50));o.write(ascii,bytes(0x19000));o.write(master,bytes(0x100))
        o.pack(h+0x6ce8,'f',c['bar']);c['bar']=o.unpack(h+0x6ce8,'f')[0]
        for i,row in c['gauges'].items():o.pack(h+0x6cf8+i*8,'fI',*row);row[0]=o.unpack(h+0x6cf8+i*8,'f')[0]
        o.pack(master+0x1c,'I',boss);o.pack(master+0x3c,'I',c['visible']==1);o.pack(h+0x6d30,'I',0x1 if c['visible']==2 else 0)
        o.pack(h+0x6d38,'2i',c['seconds'],37);o.pack(h+0x4f0c,'I',0xd2804020);o.pack(h+0x3cf,'B',255)
        o.pack(h+0x6cdc,'i',12345);o.pack(0x4b0c40,'3i',23456,12345,321);o.pack(0x4b0cc4,'2i',1,9)
        o.pack(0x4b0c78,'i',2345678);o.pack(0x4b0cdc,'i',4321);o.pack(0x4b0cd0,'2i',400,100);o.pack(0x4b0ce0,'I',0);o.pack(0x4b43cc,'I',0)
        o.pack(ascii+0x18f80,'I2f',0xffffffff,1,1);o.call(0x41f040,args=(h,));expected.append(([r[:]for r in rects],vms[:],[r[:]for r in requests]))
    with tempfile.TemporaryDirectory(prefix='th12-hud-overlay-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for c,want,line in zip(cases,expected,actual):
        r,v,t=line.split(';');rectgot=[list(map(float,row.split(',')))for row in r.split('|')]if r else[]
        assert list(map(int,v.split(',')))==want[1],(c,v,want[1])
        # Request text may contain commas; the trailing nine fields are all numeric.
        textgot=[]
        for row in t.split('|'):
            fields=row.rsplit(',',9);textgot.append([fields[0],*map(float,fields[1:])])
        for expectedrows,gotrows in((want[0],rectgot),(want[2],textgot)):
            assert len(expectedrows)==len(gotrows),(c,expectedrows,gotrows)
            for left,right in zip(expectedrows,gotrows):
                for x,y in zip(left,right):
                    if isinstance(x,str):assert x==y,(c,x,y)
                    else:maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=4e-5,rel_tol=1e-10),(c,x,y)
    p=ROOT/'mod/GAME/original/12/hud.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),max_absolute_error=maximum,runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='完整41F040函数的血条矩形、四条颜色覆盖、四张UFO VM、倒计时两张VM和八项常驻/两项计时ASCII请求；绘图与ASCII请求为捕获边界，包含无Boss显示/隐藏/对话和负秒数，不含动画执行、ASCII字形像素或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-hud-overlay.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12 HUD血条/计时绘制',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
