#!/usr/bin/env python3
"""TH16完整434730/433860/434CD0：直线激光取消点、切分、派生记录。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local L=dofile('mod/GAME/original/16/laser_line.lua');local P=dofile('mod/GAME/original/16/laser_packets.lua')
local Infinite=dofile('mod/GAME/original/16/laser_infinite.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
for _,c in ipairs(dofile(arg[1]))do
 local clones,items,effects={},{},{}
 local impl=c.laser_kind==1 and Infinite or L
 local l=impl.new({spawn=function(_,p)clones[#clones+1]={tonumber(p.start_pos.x),tonumber(p.start_pos.y),tonumber(p.start_pos.z),tonumber(p.ang_aim),
  tonumber(p.laser_new_arg_1),tonumber(p.laser_new_arg_2),tonumber(p.laser_new_arg_3),tonumber(p.speed),tonumber(p.distance),
  tonumber(p.laser_new_arg_4),tonumber(p.flags),tonumber(p.shot_sfx),tonumber(p.shot_transform_sfx),tonumber(p.start_transform)}end,
  cancel_items=function(p,m)items[#items+1]={p.x,p.y,p.z,m}end,cancel_effect=function(id,p,tracked)effects[#effects+1]={id,p.x,p.y,p.z,tracked and 1 or 0}end})
 l.inner=ffi.new(P.types[c.laser_kind]);l.inner.laser_new_arg_1,l.inner.laser_new_arg_2,l.inner.laser_new_arg_4,l.inner.speed,l.inner.distance=12,c.length,12,3.125,8
 if c.laser_kind==0 then l.inner.laser_new_arg_3,l.inner.bullet_color,l.inner.bullet_type=2048,2,c.kind else l.inner.color,l.inner.type=2,c.kind end
 l.inner.ang_aim=c.angle;l.strings={};l.position={x=12.25,y=128.5,z=2};l.angle=c.angle;l.hit_length=c.length;l.width=12;l.start_offset=0;l.state=2;l.bullet_type=c.kind;l.invuln=c.invuln
 local center={x=c.cx,y=c.cy,z=0};local result
 if c.mode==0 then result=impl.cancel_circle(l,center,c.radius,3,c.skip)
 elseif c.mode==1 then result=impl.cancel_rectangle(l,center,{x=c.radius*2,y=48,z=0},c.rect_angle,3,c.skip)
 else result=impl.cancel(l,3,c.skip)end
 local out={result,l.state,l.pending_delete,l.position.x,l.position.y,l.position.z,l.hit_length,l.start_offset,tonumber(l.inner.laser_new_arg_2),#clones,#items,#effects}
 for _,rows in ipairs({clones,items,effects})do for _,row in ipairs(rows)do for _,v in ipairs(row)do out[#out+1]=v end end end
 for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
end
'''
def f(v):return struct.unpack('<f',struct.pack('<f',v))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--kind',choices=('line','infinite'),default='line');a=ap.parse_args();laser_kind=int(a.kind=='infinite')
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    at=o.scratch;manager=at+0x10000;field=at+0x20000;effects_manager=at+0x23000;heap=at+0x30000;center=at+0x9000;size=center+0x100
    o.pack(0x4a6dac,'I',field-0x1403b24);o.pack(field,'I',field+0x100);o.pack(0x4a6ee0,'I',manager);o.pack(0x4a6db8,'I',effects_manager)
    state={}
    def boundary(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];count=0;value=0
        if address==0x416a00:
            pos=uc.reg_read(REGISTERS['ecx']);mode=uc.reg_read(REGISTERS['edx']);state['items'].append([*o.unpack(pos,'3f'),mode])
        elif address==0x40e5c0:
            out,script,pos,angle,layer,unused=o.unpack(sp+4,'6I');assert angle==0 and layer==0xffffffff
            id=len(state['effects'])+1;state['effects'].append([script,*o.unpack(pos,'3f'),0]);o.pack(out,'I',id);value=out;count=6
        elif address==0x4749ac:
            assert o.unpack(sp+4,'I')[0]==0x1b20;value=heap+len(state['clones'])*0x2000
        elif address==0x431130:
            value=uc.reg_read(REGISTERS['ecx']);o.write(value,bytes(0x1b20));o.pack(value,'I',0x492424)
        elif address==0x431b30:
            p=o.unpack(sp+4,'I')[0];state['clones'].append([*o.unpack(p,'4f'),o.unpack(p+0x14,'f')[0],o.unpack(p+0x10,'f')[0],*o.unpack(p+0x18,'f'),o.unpack(p+0x20,'f')[0],o.unpack(p+0x2c,'f')[0],o.unpack(p+0x1c,'f')[0],o.unpack(p+0x34,'I')[0],*o.unpack(p+0x350,'2i'),o.unpack(p+0x30,'i')[0]]);count=1
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for addr in (0x416a00,0x40e5c0,0x4749ac,0x431130,0x431b30):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=addr,end=addr)
    cases=[];expected=[]
    for mode,kind,angle,length,offset,protection in itertools.product(range(3),(8,18,30,31,32,34,35,38),(0,.7,2.5),(16,96,256),(0,40,96),range(3)):
        if not laser_kind and mode==2 and(kind<=17 or kind in(34,38)):continue # 这些类型的全消效果被LTCG内联，另由原生显示验收覆盖。
        angle=f(angle);radius=32;cx=f(12.25+f(math.cos(angle)*offset));cy=f(128.5+f(math.sin(angle)*offset))
        c=dict(mode=mode,kind=kind,angle=angle,length=length,cx=cx,cy=cy,radius=radius,rect_angle=f(-.25),invuln=5 if protection else 0,skip=1 if protection==1 else 0,laser_kind=laser_kind);cases.append(c)
        o.write(at,bytes(0x1b20));o.pack(at,'I',0x492424);o.pack(at+0x10,'i',2);o.pack(at+0x54,'3f',12.25,128.5,2);o.pack(at+0x6c,'2f',angle,length)
        o.pack(at+0x74,'f',12);o.pack(at+0x5c8,'3i',c['invuln'],kind,2);p=at+0x5d4
        if laser_kind:o.pack(p+0x18,'6f',angle,0,length,12,12,3.125);o.pack(p+0x4c,'f',8);o.pack(p+0x54,'2i',kind,2)
        else:o.pack(p+0xc,'6f',angle,length,12,2048,12,3.125);o.pack(p+0x28,'if',2,8)
        o.write(manager,bytes(0x610));o.pack(manager+0x5e0,'3I',manager+0xc,0,0x10000);o.write(effects_manager,bytes(0x2100));o.pack(center,'3f',cx,cy,0);o.pack(size,'3f',radius*2,48,0)
        state={'clones':[],'items':[],'effects':[]}
        if mode==0:result=o.call(0x436670 if laser_kind else 0x434730,args=(center,struct.unpack('<I',struct.pack('<f',radius))[0],3,c['skip']),ecx=at,budget=1000000)
        elif mode==1:result=o.call(0x435880 if laser_kind else 0x433860,args=(center,size,struct.unpack('<I',struct.pack('<f',c['rect_angle']))[0],3,c['skip']),ecx=at,budget=1000000)
        else:result=o.call(0x436c70 if laser_kind else 0x434cd0,args=(3,c['skip']),ecx=at,budget=1000000)
        tracked=o.unpack(effects_manager+0x1c,'1024I')
        for id in tracked:
            if id:state['effects'][id-1][-1]=1
        out=[result,o.unpack(at+0x10,'i')[0],(o.unpack(at+0xc,'I')[0]>>1)&3,*o.unpack(at+0x54,'3f'),o.unpack(at+0x70,'f')[0],o.unpack(at+0x7c,'f')[0],o.unpack(p+(0x20 if laser_kind else 0x10),'f')[0],len(state['clones']),len(state['items']),len(state['effects'])]
        for key in ('clones','items','effects'):
            for row in state[key]:out.extend(row)
        expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-line-cancel-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(i,cases[i],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(i,cases[i],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
      scope=('无限类436670/435880/436C70'if laser_kind else'直线类434730/433860/434CD0')+'圆形/旋转矩形/全消，端点包含差异、保护、效果脚本/跟踪、16单位取消点和切分创建参数；ANM工厂、物品工厂、分配/构造/初始化为显式边界。直线全消不含被内联的低弹型效果分支；不含画面。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in('laser_line.lua','laser_infinite.lua')})
    target='verification-th16-laser-infinite-cancel.json'if laser_kind else'verification-th16-laser-cancel.json'
    (ROOT/'tools/official-six'/target).write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16激光消除原EXE通过',a.kind,len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
