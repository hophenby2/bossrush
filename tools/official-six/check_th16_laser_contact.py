#!/usr/bin/env python3
"""原TH16三类激光接触：缩边、擦弹间隔、擦弹位置及命中矩形取消。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM2,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local impls={dofile('mod/GAME/original/16/laser_line.lua'),dofile('mod/GAME/original/16/laser_infinite.lua'),dofile('mod/GAME/original/16/laser_curve.lua')}
local P=dofile('mod/GAME/original/16/laser_packets.lua');local T=dofile('mod/GAME/original/16/timer.lua');local G=dofile('mod/GAME/original/16/collision_geometry.lua')
local responses={0,2,2,2,1,2,0,2};local active
for _,impl in ipairs(impls)do impl.cancel_rectangle=function(_,pos,size,angle,mode,skip)
 active.cancels[#active.cancels+1]={pos.x,pos.y,pos.z,size.x,size.y,size.z,angle,mode,skip};return 0
end end
for _,c in ipairs(dofile(arg[1]))do
 active={queries={},grazes={},cancels={},index=0};local impl=impls[c.kind+1]
 local l=impl.new({scale=function()return c.scale end,player_position=function()return{x=-48,y=300,z=.25}end,line_intersection=G.line,
  graze=function(p)active.grazes[#active.grazes+1]={p.x,p.y,p.z}end,
  contact=function(p,a,w,len,only)
   active.index=active.index+1;local result=responses[(active.index-1)%#responses+1];active.queries[#active.queries+1]={p.x,p.y,p.z,a,w,len,only,result};return result
  end})
 l.inner=ffi.new(P.types[c.kind]);if c.kind==0 then l.inner.flags=c.flags end
 l.position={x=12.25,y=128.5,z=1.25};l.angle=dofile('mod/GAME/original/modern_vm.lua').f32(.7);l.hit_length,l.width,l.state=c.length,c.width,c.state
 T.set(l.graze_timer,c.timer);l.segments={}
 if c.kind==2 then l.inner.segment_count=12;for i=0,11 do l.segments[i]={pos={x=i*2,y=128+i,z=1.25},angle=l.angle,length=4.25}end end
 for frame=1,8 do impl.contact(l,frame%2,c.scale)end
 local out={#active.queries,#active.grazes,#active.cancels}
 for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=l.graze_timer[k]end
 for group,rows in ipairs({active.queries,active.grazes,active.cancels})do for _,row in ipairs(rows)do for field,n in ipairs(row)do
  if c.kind~=2 or group==3 or field~=3 then out[#out+1]=n end
 end end end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def xmm(uc,register):return struct.unpack('<f',struct.pack('<I',uc.reg_read(register)&0xffffffff))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);at=o.scratch;player=at+0x10000;segments=at+0x20000
    o.pack(0x4a6ef8,'I',player);o.pack(player+0x610,'3f',-48,300,.25);responses=(0,2,2,2,1,2,0,2);active={}
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];value=0
        if address==0x443af0:
            pos=o.unpack(sp+4,'I')[0];length=o.unpack(sp+8,'f')[0];only=o.unpack(sp+12,'i')[0];value=responses[active['index']%len(responses)];active['index']+=1
            active['queries'].append([*o.unpack(pos,'3f'),xmm(uc,UC_X86_REG_XMM2),xmm(uc,UC_X86_REG_XMM3),length,only,value]);pop=12
        elif address==0x444cf0:pos=o.unpack(sp+4,'I')[0];active['grazes'].append(list(o.unpack(pos,'3f')));pop=4
        else:
            pos,size=o.unpack(sp+4,'2I');angle=o.unpack(sp+12,'f')[0];mode,skip=o.unpack(sp+16,'2i');active['cancels'].append([*o.unpack(pos,'3f'),*o.unpack(size,'3f'),angle,mode,skip]);pop=20
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for addr in(0x443af0,0x444cf0,0x433860,0x435880,0x4397d0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=addr,end=addr)
    cases=[];expected=[]
    for kind,width,length,state,scale,flags,timer in itertools.product(range(3),(0,3,3.125,16,32,64),(16,16.25,64),(2,3,4),(.5,.995,1.5),(0,2),(0,2)):
        if kind!=0 and flags==2:continue
        c=dict(kind=kind,width=width,length=length,state=state,scale=scale,flags=flags,timer=timer);cases.append(c);o.write(at,bytes(0x1b20));o.pack(at,'I',(0x492424,0x4923b8,0x4922e0)[kind]);o.pack(at+0x10,'i',state);o.pack(at+0x54,'3f',12.25,128.5,1.25);o.pack(at+0x6c,'3f',.7,length,width);o.pack(at+0x2c,'iifII',timer-1,timer,timer,0,1)
        if kind==0:o.pack(at+0x5d4+0x34,'I',flags)
        if kind==2:
            o.pack(at+0x5f4,'i',12);o.pack(at+0x1524,'I',segments)
            for i in range(12):o.pack(segments+i*32,'8f',i*2,128+i,1.25,0,0,0,.7,4.25)
        o.pack(0x4a5788,'f',scale);active={'queries':[],'grazes':[],'cancels':[],'index':0}
        for frame in range(1,9):
            # 未初始化的临时向量Z以明确的零栈夹具固定；不把未定义栈内容当成游戏规则。
            o.write(o.stack+0x78000,bytes(0x8000));assert o.call((0x433510,0x435610,0x437cf0)[kind],args=(frame%2,),ecx=at)==0
        out=[len(active['queries']),len(active['grazes']),len(active['cancels']),*o.unpack(at+0x2c,'iifII')]
        for key in('queries','grazes','cancels'):
            for row in active[key]:out.extend(n for field,n in enumerate(row)if kind!=2 or key=='cancels'or field!=2)
        expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-laser-contact-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(i,cases[i],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(i,cases[i],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
      scope='完整433510/435610/437CF0；缩边/门限、三倍率时钟、逐三帧擦弹、曲线单次擦弹、404220投影及命中取消参数。玩家矩形接触返回序列、do_graze和矩形取消为显式边界。曲线临时mid.z未初始化且在循环内累积，查询和擦弹的该未定义字段排除比较；其余XY及直线/无限Z均比较。不含玩家判定/资源或实际命中画面。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in('laser_line.lua','laser_infinite.lua','laser_curve.lua','collision_geometry.lua','timer.lua')})
    (ROOT/'tools/official-six/verification-th16-laser-contact.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16三类激光接触原EXE通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
