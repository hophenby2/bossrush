#!/usr/bin/env python3
"""原41ABA0环形采样/折算和41B4D0定向体术/擦弹回调对照。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local H=dofile('mod/GAME/original/12/actor_contact.lua');local ffi=require('ffi')
for _,v in ipairs(dofile(arg[1]))do
 local vm={rotation={0,0,v.angle},scale={1,v.radius}};local a={damage_hook=1,contact_hook=1,life=v.life,total_life=1000,
  world={position={32,128,0}},animations={[0]=vm},flags=v.flags or 0,frame=v.frame or 0,reals=ffi.new('float[8]')}
 a.reals[0],a.reals[1]=v.w or 0,v.h or 0;local samples={};local graze=0;local result=0
 if v.contact then
  H.contact(a,function(p,r)samples[#samples+1]={1,p[1],p[2],r};return v.first end,
   function(p,theta,w,h)samples[#samples+1]={2,p[1],p[2],theta,w,h};return v.second end,function()graze=graze+1 end)
 else result=H.damage(a,function(x,y,w,h)samples[#samples+1]={x,y,w,h};return v.damage end)end
 local out={result,vm.rotation[1],graze,#samples}
 for _,row in ipairs(samples)do for _,n in ipairs(row)do out[#out+1]=n end end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    actor=o.scratch;vm=actor+0x10000;player=actor+0x20000
    o.pack(0x4b4514,'I',player);o.pack(player+0x97c,'3f',0,400,0)
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    samples=[];graze=[0];current={}
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0;count=0
        if address==0x461920:result=vm;count=1
        elif address==0x439ed0:
            p,sz=o.unpack(sp+4,'2I');samples.append([*o.unpack(p,'2f'),*o.unpack(sz,'2f')]);result=current['damage']&0xffffffff;count=2
        elif address==0x437980:
            p=uc.reg_read(REGISTERS['eax']);samples.append([1,*o.unpack(p,'2f'),o.unpack(sp+4,'f')[0]]);result=current['first'];count=1
        elif address==0x437a80:
            p=uc.reg_read(REGISTERS['eax']);samples.append([2,*o.unpack(p,'2f'),*o.unpack(sp+4,'3f')]);result=current['second'];count=3
        elif address==0x4391c0:graze[0]+=1;count=1
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x461920,0x439ed0,0x437980,0x437a80,0x4391c0):o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    cases=[dict(life=life,radius=radius,angle=angle,damage=damage)for life,radius,angle,damage in itertools.product((1,100,500,1000),(16,80,128),(-3,-.75,0,1.5),(0,1,3,8,80,100000000,-100000000))]
    cases.extend(dict(contact=True,life=1000,radius=0,angle=angle,w=w,h=h,flags=flags,frame=frame,first=first,second=second)
        for angle,w,h,flags,frame,first,second in itertools.product((-3,-.75,0,1.5),(16,48),(24,160),(0,0x200),(0,1,3),(0,1,2),(0,1,2)))
    expected=[]
    for c in cases:
        current=c;samples.clear();graze[0]=0;o.write(actor,bytes(0x1800));o.write(vm,bytes(0x4b4));o.pack(actor+0x34,'3f',32,128,0)
        o.pack(actor+0xe0,'I',1);o.pack(actor+0x1608,'2i',c['life'],1000);o.pack(vm+0x2c,'f',c['angle']);o.pack(vm+0x44,'f',c['radius'])
        if c.get('contact'):
            o.pack(actor+0x24c,'2f',c['w'],c['h']);o.pack(actor+0x16b8,'I',c['flags']);o.pack(actor+0x270,'i',c['frame']);result=o.call(0x41b4d0,ecx=actor)
        else:result=o.call(0x41aba0,ecx=actor)
        if result>=0x80000000:result-=0x100000000
        out=[result,o.unpack(vm+0x24,'f')[0],graze[0],len(samples)]
        for row in samples:out.extend(row)
        expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th12-actor-contact-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(i,left,right)
        assert left[:1]+left[2:4]==right[:1]+right[2:4],(i,cases[i],left[:4],right[:4])
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=4e-5,rel_tol=2e-6),(i,cases[i],k,x,y)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/actor_contact.lua').read_bytes()).hexdigest(),
        'scope':'41ABA0完整31点环形采样、弧长和整数溢出/伤害折算；41B4D0圆形/旋转接触参数与擦弹节流；伤害/接触分类为固定输入边界，不含完整StateUpdate、真实击中或原生整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-actor-contact.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 敌机伤害/体术回调差分',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
