#!/usr/bin/env python3
"""41F040实际常驻数字请求与HUD分发对照；字体绘制和其它叠层为边界。"""
import argparse,hashlib,itertools,json,math,re,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
OriginalANM={};local H=dofile('mod/GAME/original/12/hud.lua')
for _,c in ipairs(dofile(arg[1]))do
 local h={runtime={controller={player={power=c.power,power_unit=100,maximum_power=400}},resources={displayed_score=c.score,highscore=c.high,continue_count=c.continues,highscore_continue_count=c.high_continues,point_value=c.point,graze=c.graze}},lives={{alpha={c.alpha}}}}
 for _,r in ipairs(H.stat_rows(h))do
  local co=r.color<0 and r.color+4294967296 or r.color
  print(r.kind..':'..tostring(r.value)..'|'..string.format('%.9g %.9g %.9g %.9g %d %d %d %.0f',r.x,r.y,r.scale,r.scale,r.font,r.mode,r.alignment,co))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    host=o.scratch;ascii=host+0x10000;renderer=host+0x30000;master=host+0x40000;replay=host+0x60000;events=[]
    for at,p in((0x4b43b8,ascii),(0x4ce8cc,renderer),(0x4b43dc,master),(0x4b451c,replay)):o.pack(at,'I',p)
    def ret(argc=0):
        sp=o.uc.reg_read(REGISTERS['esp']);r=o.unpack(sp,'I')[0];o.uc.reg_write(REGISTERS['eax'],0);o.uc.reg_write(REGISTERS['esp'],sp+4+argc*4);o.uc.reg_write(REGISTERS['eip'],r)
    def capture(uc,address,size,user):
        if address in(0x461920,0x45c900):ret(1);return
        x,y,z=o.unpack(uc.reg_read(REGISTERS['ebx']),'3f');co,sx,sy=o.unpack(ascii+0x18f80,'I2f');font=o.unpack(ascii+0x18f98,'i')[0];mode,align=o.unpack(ascii+0x18fa4,'2i')
        if address==0x401610:
            value=struct.unpack('<i',struct.pack('<I',uc.reg_read(REGISTERS['ecx'])))[0];label='integer:'+str(value)
        else:
            sp=uc.reg_read(REGISTERS['esp']);ptr=o.unpack(sp+4,'I')[0];fmt=o.read(ptr,128).split(b'\0')[0].decode('ascii');count=len(re.findall(r'%(?:[0-9.+-]*)[diu]',fmt))
            args=o.unpack(sp+8,'i'*count)if count else();label='text:'+(fmt%args if args else fmt)
        events.append((label,[x,y,sx,sy,font,mode,align,co]));ret()
    for at in(0x401610,0x4015c0,0x461920,0x45c900):o.uc.hook_add(UC_HOOK_CODE,capture,begin=at,end=at)
    cases=[dict(power=p,score=s,high=h,point=point,graze=graze,alpha=alpha)
        for p,s,h,point,graze,alpha in itertools.product((1,99,100,321,400),(0,12345678,999999999),(0,98765432),(0,2345678),(0,4321),(0,255))]
    expected=[]
    for index,c in enumerate(cases):
        c['continues']=(0,1,9)[index%3];c['high_continues']=(9,0,1)[index%3]
        events.clear();o.write(host,bytes(0x6d50));o.write(ascii,bytes(0x19000));o.write(0x4b0c40,bytes(0xb8));o.pack(0x4b43cc,'I',0)
        o.pack(host+0x3cf,'B',c['alpha']);o.pack(host+0x6cdc,'i',c['score']);o.pack(0x4b0c40,'3i',c['high'],c['score'],c['power'])
        o.pack(0x4b0c78,'i',c['point']);o.pack(0x4b0cdc,'i',c['graze']);o.pack(0x4b0cd0,'2i',400,100);o.pack(0x4b0cb0,'i',1)
        o.pack(0x4b0cc4,'2i',c['continues'],c['high_continues'])
        o.pack(ascii+0x18f80,'I2f',0xffffffff,1,1);o.call(0x41f040,args=(host,));assert len(events)==8,(c,events);expected.extend(events)
    with tempfile.TemporaryDirectory(prefix='th12-hud-stats-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,((label,values),line)in enumerate(zip(expected,actual)):
        name,fields=line.split('|');assert name==label,(cases[i//8],i%8,label,name)
        got=list(map(float,fields.split()));assert len(got)==len(values)
        for x,y in zip(values,got):maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-8,rel_tol=1e-8),(i,x,y)
    p=ROOT/'mod/GAME/original/12/hud.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),requests=len(expected),max_absolute_error=maximum,runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),scope='41F040真实常驻分数/火力/最大得点/擦弹八项请求，位置/字体/缩放/对齐/生命图标alpha，含原始32位分数显示溢出；ASCII格式化/数字分组、VM查找/绘制为捕获边界；不证明字体像素、其它HUD分支或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-hud-stats.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12 HUD常驻数字',len(cases),'组、',len(expected),'请求通过，最大差',maximum)
if __name__=='__main__':main()
