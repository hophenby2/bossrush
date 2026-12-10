#!/usr/bin/env python3
"""425C20收取分支和422E80三色队列，与原始x86逐项对照。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
OriginalANM={signal=function()end}
local R=dofile('mod/GAME/original/12/resources.lua')
for _,v in ipairs(dofile(arg[1]))do
 local popups,sounds,refresh={},{},0
 local c={rank=0,lives=v.lives,bombs=v.bombs,player={power=v.power,power_unit=100,maximum_power=400,y=v.y}}
 local r=R.new(c,1,{refresh=function()refresh=refresh+1 end,animation=function()return{interps={}}end,
  event=function(name,a,b,color)
   if name=='popup'then popups[#popups+1]={a,color}elseif name=='sound'then sounds[#sounds+1]=a end
  end})
 r.score=v.score;r.point_value=v.point;r.life_fragments=v.life_frag;r.bomb_fragments=v.bomb_frag
 if v.queue then for i=1,3 do r.queue[i]=v.queue[i]end;r.queue.count=v.count end
 local item={type=v.kind,state=v.state,position={0,v.y,0},vm={position={224,v.y+16,0}},secondary_vm={},
  reward_kind=v.mode,power_count=v.first,point_count=v.second,reward_factor=v.factor}
 R.pickup(r,item)
 local q=r.queue;local out={r.score,c.player.power,r.point_value,c.lives,r.life_fragments,c.bombs,r.bomb_fragments,c.rank,
  q[1],q[2],q[3],q.count,q.phase,q.reset,q.result,refresh,#popups}
 for _,p in ipairs(popups)do out[#out+1]=p[1];out[#out+1]=p[2]end
 out[#out+1]=#sounds;for _,id in ipairs(sounds)do out[#out+1]=id end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
QUEUE_LUA=r'''
local R=dofile('mod/GAME/original/12/resources.lua')
for _,values in ipairs(dofile(arg[1]))do
 local r=R.new({player={}},1,{event=function()end})
 for _,n in ipairs(values)do R.push(r,n)end
 local q=r.queue;print(table.concat({q[1],q[2],q[3],q.count,q.phase,q.reset,q.result},' '))
end
'''
def run_lua(code,cases):
    with tempfile.TemporaryDirectory(prefix='th12-resources-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(code)
        return [list(map(float,line.split()))for line in subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    pool=0x10000000;o.uc.mem_map(pool,0x670000);record=pool+0x14;player=o.scratch;settings=player+0x10000;dialogue=settings+0x1000;ufo=dialogue+0x8000;vm=ufo+0x1000
    files=0x20000000;o.uc.mem_map(files,0x4e0000);o.pack(0x4b43c8,'I',files);o.pack(0x4b44f0,'I',pool);o.pack(0x4b4514,'I',player)
    o.pack(0x4b43e4,'I',dialogue);o.pack(0x4b4534,'I',ufo);o.pack(player+0xa2c,'I',settings);o.pack(settings+8,'f',6)
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    popups=[];sounds=[];refresh=[0]
    def service(uc,address,size,user):
        if address==0x425c47:
            if uc.reg_read(REGISTERS['edi'])!=record:uc.reg_write(REGISTERS['eip'],0x426f6d)
            return
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];count=0;result=0
        if address==0x43e250:count=2;popups.append([(uc.reg_read(REGISTERS['eax'])+2**31)%2**32-2**31,o.unpack(sp+8,'I')[0]])
        elif address==0x453e20:count=1;sounds.append(uc.reg_read(REGISTERS['eax']))
        elif address==0x453d90:sounds.append(uc.reg_read(REGISTERS['edx']))
        elif address==0x4385b0:count=1;refresh[0]+=1
        elif address==0x420f90:count=1
        elif address in(0x41ce60,0x41cf40):count=3
        elif address==0x4615a0:
            count=4;destination=o.unpack(sp+8,'I')[0];o.pack(destination,'I',1);result=destination
        elif address==0x461920:count=1;result=vm
        elif address==0x461970:count=1
        elif address==0x4214b0:count=2
        elif address==0x421a60:pass
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x425c47,0x43e250,0x453e20,0x453d90,0x4385b0,0x420f90,0x41ce60,0x41cf40,0x4615a0,0x461920,0x461970,0x4214b0,0x421a60):
        o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    cases=[]
    def add(**kw):
        c=dict(kind=1,state=1,power=100,y=400,score=0,point=1000000,lives=2,bombs=2,life_frag=0,bomb_frag=0,
            mode=0,first=3,second=5,factor=1,queue=[0,0,0],count=0);c.update(kw);cases.append(c)
    for kind,power,y in itertools.product(range(1,19),(99,100,199,399,400),(96,128,224,400)):
        add(kind=kind,power=power,y=y)
    for kind,stock,frag in itertools.product((4,5,6,7),(7,8,9),(0,3,4)):
        add(kind=kind,lives=stock,bombs=stock,life_frag=frag,bomb_frag=frag)
    for kind,mode,factor,power in itertools.product((16,17,18),(-1,0,1,2,3),(1,2,3.2,8),(99,399,400)):
        add(kind=kind,mode=mode,factor=factor,power=power)
    for kind,values in itertools.product(range(10,16),([1,1,0],[1,2,0],[1,2,3])):add(kind=kind,queue=values,count=2 if values[2]==0 else 3)
    for y,state in itertools.product((128,128.1,200.9,447,471),(1,3)):add(kind=2,y=y,state=state)
    expected=[]
    for ci,c in enumerate(cases):
        o.write(record,bytes(0x9d8));o.write(0x4b0c40,bytes(0xb8));popups.clear();sounds.clear();refresh[0]=0
        o.pack(0x4b0c44,'2i',c['score'],c['power']);o.pack(0x4b0c78,'i',c['point']);o.pack(0x4b0cf4,'i',20000000)
        o.pack(0x4b0c98,'4i',c['lives'],c['life_frag'],c['bombs'],c['bomb_frag']);o.pack(0x4b0cd0,'2i',400,100)
        o.pack(0x4b0c4c,'4i',*c['queue'],c['count'])
        o.pack(0x4b2ed0,'f',0);o.pack(player+0xa28,'i',1);o.pack(player+0x97c,'2f',0,c['y'])
        o.pack(player+0xc444,'6f',-1,c['y']-1,0,1,c['y']+1,0)
        o.pack(record+0x9b0,'2i',c['state'],c['kind']);o.pack(record+0x96c,'3f',0,c['y'],0)
        o.pack(record+0x9c8,'iiif',c['mode'],c['first'],c['second'],c['factor'])
        try:o.call(0x425c20,args=(pool,))
        except Exception as error:raise AssertionError((ci,c,hex(o.uc.reg_read(REGISTERS['eip']))))from error
        expected.append([*o.unpack(0x4b0c44,'2i'),o.unpack(0x4b0c78,'i')[0],*o.unpack(0x4b0c98,'4i'),o.unpack(0x4b0ccc,'i')[0],
            *o.unpack(0x4b0c4c,'7i'),refresh[0],len(popups),*[v for p in popups for v in p],len(sounds)-1,*sounds[:-1]])
    actual=run_lua(LUA,cases)
    assert len(expected)==len(actual)
    for i,(left,right)in enumerate(zip(expected,actual)):assert left==right,(i,cases[i],left,right)
    queue_cases=[list(v)for n in range(1,6)for v in itertools.product((0,1,2,3),repeat=n)];qexpected=[]
    for values in queue_cases:
        o.write(0x4b0c4c,bytes(28))
        for n in values:o.call(0x422e80,esi=0x4b0c4c,edi=n)
        qexpected.append(list(o.unpack(0x4b0c4c,'7i')))
    qactual=run_lua(QUEUE_LUA,queue_cases);assert qexpected==qactual
    receipt={'exe_sha256':identity['sha256'],'pickup_cases':len(cases),'queue_cases':len(queue_cases),
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/resources.lua').read_bytes()).hexdigest(),
        'scope':'425C20全部18类收取奖励、422CE0/422D30/422D70/422DD0/422E10/426FF0/421880原始辅助和422E80三色队列；音频、弹出文字、HUD和ANM分配为捕获服务边界；不含原生游戏验收'}
    (ROOT/'tools/official-six/verification-th12-resources.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 收取奖励',len(cases),'组、三色队列',len(queue_cases),'组通过')
if __name__=='__main__':main()
