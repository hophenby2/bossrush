#!/usr/bin/env python3
"""TH16完整4397D0/43A2F0/43A620，曲线分段取消与节点引用。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local C=dofile('mod/GAME/original/16/laser_curve.lua');local P=dofile('mod/GAME/original/16/laser_packets.lua');local T=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local clones,items,effects={},{},{};local l
 l=C.new({scale=function()return c.scale end,spawn=function(kind,p,refs)
  assert(kind==2 and refs.source_nodes==l.nodes);local bytes=ffi.string(p,ffi.sizeof(p));local hex={};for i=1,#bytes do hex[i]=string.format('%02x',bytes:byte(i))end;clones[#clones+1]='h'..table.concat(hex)
 end,cancel_items=function(p,m)items[#items+1]={p.x,p.y,p.z,m}end,cancel_effect=function(id,p,tracked)effects[#effects+1]={id,p.x,p.y,p.z,tracked and 1 or 0}end})
 l.inner=ffi.new(P.types[2]);local p=l.inner;p.start_pos.x,p.start_pos.y,p.start_pos.z=12.25,128.5,.125;p.ang_aim,p.laser_new_arg_4,p.speed,p.type,p.color,p.segment_count,p.creation_flags=1.25,12,2.125,0,2,c.count,1;p.shot_sfx,p.shot_transform_sfx=-1,-1
 l.nodes={{}};l.strings={};l.segments={};for i,s in ipairs(c.segments)do l.segments[i-1]={pos={x=s[1],y=s[2],z=s[3]},offset={x=s[4],y=s[5],z=s[6]},angle=s[7],length=s[8]}end
 l.state=2;l.invuln=c.invuln;T.set_f(l.segment_timer,c.time)
 local center={x=0,y=128,z=0};local result
 if c.mode==0 then result=C.cancel_circle(l,center,48,3,c.skip)
 elseif c.mode==1 then result=C.cancel_rectangle(l,center,{x=96,y=64,z=0},c.angle,3,c.skip)
 else result=C.cancel(l,3,c.skip)end
 local out={result,l.state,l.pending_delete,tonumber(l.inner.segment_count)}
 for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=l.segment_timer[k]end
 out[#out+1]=#clones;out[#out+1]=#items;out[#out+1]=#effects
 for _,h in ipairs(clones)do out[#out+1]=h end
 for _,rows in ipairs({items,effects})do for _,row in ipairs(rows)do for _,n in ipairs(row)do out[#out+1]=n end end end
 for i=0,tonumber(l.inner.segment_count)-1 do local s=l.segments[i];for _,n in ipairs({s.pos.x,s.pos.y,s.pos.z,s.offset.x,s.offset.y,s.offset.z,s.angle,s.length})do out[#out+1]=n end end
 for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.17g',n)end end;print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    at=o.scratch;segments=at+0x5000;manager=at+0x10000;field=at+0x20000;emgr=at+0x23000;heap=at+0x30000;center=at+0x9000;size=center+0x100;anm_manager=at+0x70000;vmheap=at+0x80000
    for addr,value in((0x4a6dac,field-0x1403b24),(field,field+0x100),(0x4a6ee0,manager),(0x4a6db8,emgr),(0x4c0f48,anm_manager)):o.pack(addr,'I',value)
    stub=o.returned+0x300;o.write(stub,bytes.fromhex('c20400'));o.pack(0x48b070,'I',stub);o.pack(0x48b074,'I',stub)
    o.pack(center,'3f',0,128,0);o.pack(size,'3f',96,64,0);state={}
    def boundary(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];pop=0;value=0
        if address==0x416a00:state['items'].append([*o.unpack(uc.reg_read(REGISTERS['ecx']),'3f'),uc.reg_read(REGISTERS['edx'])])
        elif address==0x40e5c0:
            out,script,pos,angle,layer,unused=o.unpack(sp+4,'6I');assert angle==0 and layer==0xffffffff;id=len(state['effects'])+1;state['effects'].append([script,*o.unpack(pos,'3f'),0]);o.pack(out,'I',id);value=out;pop=24
        elif address in(0x477fa7,0x4749ac):
            count=o.unpack(sp+4,'I')[0];value=state['heap'];state['heap']+=(count+15)&~15;o.write(value,bytes(count));assert state['heap']<at+0x60000
        elif address==0x477fb2:pass
        elif address==0x4370a0:
            p=o.unpack(sp+4,'I')[0];raw=bytearray(o.read(p,0x358));assert struct.unpack_from('<I',raw,0x350)[0]==at+0x152c;struct.pack_into('<I',raw,0x350,1);state['clones'].append('h'+raw.hex());pop=4
        elif address==0x46f600:
            value=state['vm'];state['vm']+=0x600;o.write(value,bytes(0x5fc))
        elif address==0x407b20:
            vm,script=o.unpack(sp+4,'2I');state['scripts'][vm]=script;pop=8
        elif address==0x45f980:pass
        elif address==0x46e7d0:
            out,vm=o.unpack(sp+4,'2I');id=len(state['effects'])+1;state['effects'].append([state['scripts'][vm],*o.unpack(vm+0x5e0,'3f'),0]);o.pack(out,'I',id);value=out;pop=8
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for addr in(0x416a00,0x40e5c0,0x477fa7,0x4749ac,0x477fb2,0x4370a0,0x46f600,0x407b20,0x45f980,0x46e7d0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=addr,end=addr)
    cases=[];expected=[]
    for mode,count,shape,scale,protection,angle in itertools.product(range(3),(3,4,16,64),range(2),(.5,1,1.5),range(3),(0,.7)):
        rows=[[f(i*8-128)if shape==0 else f(math.sin(i*.3)*80),128 if shape==0 else f(96+i*2),.125,.25,.5,0,f(.7),2.125]for i in range(count)]
        c=dict(mode=mode,count=count,scale=scale,invuln=5 if protection else 0,skip=1 if protection==1 else 0,angle=f(angle),segments=rows,time=count+2.75);cases.append(c)
        o.write(at,bytes(0x1b20));o.pack(at,'I',0x4922e0);o.pack(at+0x10,'i',2);o.pack(at+0x5c8,'i',c['invuln']);o.pack(at+0x1524,'I',segments);o.pack(at+0x40,'iifII',int(c['time'])-1,int(c['time']),c['time'],0,1)
        p=at+0x5d4;o.pack(p,'6f3ifI',12.25,128.5,.125,1.25,12,2.125,0,2,count,0,1);o.pack(p+0x344,'2i',-1,-1)
        for i,row in enumerate(rows):o.pack(segments+i*32,'8f',*row)
        o.write(manager,bytes(0x610));o.pack(manager+0x5e0,'3I',manager+0xc,0,0x10000);o.write(emgr,bytes(0x2100));o.pack(0x4a5788,'f',scale);state={'clones':[],'items':[],'effects':[],'heap':heap,'vm':vmheap,'scripts':{}}
        if mode==0:result=o.call(0x43a2f0,args=(center,bits(48),3,c['skip']),ecx=at,budget=1000000)
        elif mode==1:result=o.call(0x4397d0,args=(center,size,bits(c['angle']),3,c['skip']),ecx=at,budget=1000000)
        else:result=o.call(0x43a620,args=(3,c['skip']),ecx=at,budget=1000000)
        for id in o.unpack(emgr+0x1c,'1024I'):
            if id:state['effects'][id-1][-1]=1
        n=o.unpack(at+0x5f4,'i')[0];out=[result,o.unpack(at+0x10,'i')[0],(o.unpack(at+0xc,'I')[0]>>1)&3,n,*o.unpack(at+0x40,'iifII'),len(state['clones']),len(state['items']),len(state['effects']),*state['clones']]
        for key in('items','effects'):
            for row in state[key]:out.extend(row)
        for i in range(n):out.extend(o.unpack(segments+i*32,'8f'))
        expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-curve-cancel-')as raw:
        d=Path(raw);(d/'cases.lua').write_text('return '+lua(cases));(d/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(d/'run.lua'),str(d/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=line.split();assert len(got)==len(want),(i,cases[i],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            if isinstance(y,str):assert x==y,(i,field,x,y)
            else:maximum=max(maximum,abs(float(x)-y));assert math.isclose(float(x),y,abs_tol=1e-6,rel_tol=1e-6),(i,cases[i],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
      scope='原4397D0/43A2F0/43A620完整取消、首/中/尾段切分与三倍率时间，分割创建记录逐字节（源节点指针改为可移植标记1）；ANM工厂、物品工厂、堆分配/释放、克隆初始化及Win32单线程锁为显式边界，不含其内部和绘制。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in('laser_curve.lua','timer.lua')})
    (ROOT/'tools/official-six/verification-th16-laser-curve-cancel.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16曲线消除/切分原EXE通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
