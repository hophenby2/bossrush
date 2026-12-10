#!/usr/bin/env python3
"""TH16完整4370A0/438CB0/4377D0/438750，曲线链/段/EX与真实ANM。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from th16_laser_oracle import LaserOracle
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local C=dofile('mod/GAME/original/16/laser_curve.lua');local P=dofile('mod/GAME/original/16/laser_packets.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua');local X=dofile('mod/GAME/original/16/laser_visuals.lua');local R=dofile('mod/GAME/original/16/random.lua')
local function snapshot(l,result,vertices)
 local out={result,l.state,l.ex_index,l.ex_flags%4294967296,l.invuln,l.segments_frozen and 1 or 0,l.position.x,l.position.y,l.position.z,
  l.tip_offset.x,l.tip_offset.y,l.tip_offset.z,l.angle,l.hit_length,l.width,l.length,l.start_offset,tonumber(l.inner.segment_count)}
 for _,t in ipairs({l.timer,l.graze_timer,l.segment_timer,l.offscreen_grace})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[k]end end
 out[#out+1]=#l.nodes
 for _,n in ipairs(l.nodes)do
  for _,x in ipairs({n.start_time,n.end_time,n.mode,n.velocity.x,n.velocity.y,n.velocity.z,n.start_pos.x,n.start_pos.y,n.start_pos.z,n.angle,n.speed,n.speed_delta,n.angle_delta})do out[#out+1]=x end
 end
 for i=0,tonumber(l.inner.segment_count)-1 do local s=l.segments[i];for _,x in ipairs({s.pos.x,s.pos.y,s.pos.z,s.offset.x,s.offset.y,s.offset.z,s.angle,s.length})do out[#out+1]=x end end
 for _,v in ipairs({l.body,l.origin})do
  for _,n in ipairs({v.id,v.pc,v.flags_lo%4294967296,v.flags_hi%4294967296,v.sprite_id or 0,v.pos[1],v.pos[2],v.pos[3],v.rotation[3],v.scale[1],v.scale[2]})do out[#out+1]=n end
  for _,t in ipairs({v.script_time,v.time_in_script})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[k]end end
 end
 out[#out+1]=#vertices;for _,n in ipairs(vertices)do out[#out+1]=n end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
for _,c in ipairs(dofile(arg[1]))do
 local scale=1;local vertices={};local m=A.new({safe_random=R.new(123),unsafe_random=R.new(456),scale=function()return scale end})
 local visual=X.new(m,function()end,function(_,rows)vertices={};for _,row in ipairs(rows)do for _,x in ipairs(row)do vertices[#vertices+1]=x end end end,{game_origin={224,24},arcade_y=16})
 local l=C.new({visuals=visual,scale=function()return scale end,contact=function()return 0 end,sound=function()error('夹具没有音效')end})
 local p=ffi.new(P.types[2]);p.start_pos.x,p.start_pos.y,p.start_pos.z=12.25,64.5,.125;p.ang_aim,p.laser_new_arg_4,p.speed,p.type,p.color,p.segment_count,p.distance=1.25,12,2.125,c.kind,c.color,24,8
 p.shot_sfx,p.shot_transform_sfx=-1,-1
 for i,e in ipairs(c.ex)do for k,v in pairs(e)do p.ex[i-1][k]=v end end
 C.initialize(l,p,{});snapshot(l,0,vertices);scale=c.scale
 for frame=1,90 do vertices={};local result=C.tick(l,scale);if result==0 then C.draw(l)end;snapshot(l,result,vertices);if result~=0 then break end end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];o=LaserOracle(a.inputs,meta);at,p=o.object,o.packet
    o.pack(0x4d9d48,'4i',224,16,224,16)
    o.pack(0x4d9d3c,'i',16)
    programs=[[],[dict(type=4,a=12,b=5,r=.125,s=-999)],
      [dict(type=4,a=16,b=8,r=-.125,s=1.5)],[dict(type=8,a=30,b=0,r=.03125,s=.02)],
      [dict(type=8,a=-1,b=16,r=.015625,s=-.03125)],
      [dict(type=4,a=8,b=8,r=.125,s=-999),dict(type=8,a=16,b=16,r=-.03125,s=.025)],
      [dict(type=0x80000000,a=3),dict(type=8,a=24,b=0,r=0,s=.02)],
      [dict(type=0x80000000,a=10),dict(type=0x10000000,a=1),dict(type=0x80000000,a=10),dict(type=0x10000000,a=0),dict(type=8,a=-1,b=16,r=0,s=-.02)]]
    cases=[dict(kind=k,color=c,scale=s,ex=ex)for k,c,s,ex in itertools.product((0,1),(0,7),(.5,1,1.5),programs)];expected=[];owners=[]
    def snapshot(result,ci,frame):
        flags=o.unpack(at+0xc,'I')[0];out=[result,o.unpack(at+0x10,'i')[0],*o.unpack(at+0x594,'2I'),o.unpack(at+0x5c8,'i')[0],(flags>>4)&1,*o.unpack(at+0x54,'11f'),o.unpack(at+0x5f4,'i')[0]]
        for off in(0x18,0x2c,0x40,0x5a0):out.extend(o.unpack(at+off,'iifII'))
        nodes=[];node=at+0x152c
        while node:nodes.append(node);node=o.unpack(node,'I')[0];assert len(nodes)<=100
        out.append(len(nodes))
        for node in nodes:out.extend(o.unpack(node+8,'2fi10f'))
        segments=o.unpack(at+0x1524,'I')[0]
        for i in range(o.unpack(at+0x5f4,'i')[0]):out.extend(o.unpack(segments+i*32,'8f'))
        for offset in(0x92c,0xf28):
            vm=at+offset;id=o.unpack(vm+0x24,'i')[0];pc=o.unpack(vm+0x28,'i')[0];offsets=o.scripts[id][1]
            out.extend((id,offsets[pc]if pc>=0 else pc,*o.unpack(vm+0x530,'2I'),o.unpack(vm+0x20,'i')[0],*o.unpack(vm+0x2c,'3f'),o.unpack(vm+0x40,'f')[0],*o.unpack(vm+0x50,'2f')))
            for field in(0x540,0x554):out.extend(o.unpack(vm+field,'iifII'))
        out.append(len(o.vertices));out.extend(o.vertices);expected.append(out);owners.append((ci,frame))
    for ci,c in enumerate(cases):
        o.reset();o.call(0x431900,ecx=at,budget=1000000);o.pack(p,'6f3ifI',12.25,64.5,.125,1.25,12,2.125,c['kind'],c['color'],24,8,0)
        o.pack(p+0x344,'2i',-1,-1)
        for i,e in enumerate(c['ex']):o.pack(p+0x2c+i*0x2c,'4f4iIiI',*(e.get(k,0)for k in('r','s','m','n','a','b','c','d','type','slot','string_id')))
        o.call(0x4370a0,args=(p,),ecx=at,budget=1000000);snapshot(0,ci,0);o.pack(0x4a5788,'f',c['scale'])
        for frame in range(1,91):
            o.vertices=[]
            try:result=o.call(0x4377d0,ecx=at,budget=1000000)
            except Exception as e:raise RuntimeError((ci,c,frame,hex(o.uc.reg_read(__import__('pe32_oracle').REGISTERS['eip'])),hex(o.uc.reg_read(__import__('pe32_oracle').REGISTERS['esp']))))from e
            if result==0:o.call(0x438750,ecx=at,budget=1000000)
            snapshot(result,ci,frame)
            if result:break
    with tempfile.TemporaryDirectory(prefix='th16-curve-')as raw:
        d=Path(raw);(d/'cases.lua').write_text('return '+lua(cases));(d/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(d/'run.lua'),str(d/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[i],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(owners[i],cases[owners[i][0]],field,x,y)
    files=('laser_curve.lua','laser_curve_node.lua','laser_curve_geometry.lua','laser_visuals.lua','timer.lua')
    receipt=dict(exe_sha256=meta['inputs']['exe']['sha256'],source_commit=meta['commit'],anm_sha256=o.anm_sha256,cases=len(cases),frames=len(actual),max_absolute_error=maximum,
      scope='原4370A0/438CB0/4377D0/438750及真实ANM、节点链、24段和条带顶点，八EX序列、两弹型/颜色及三倍率；堆分配、玩家旋转矩形接触和GPU提交为显式边界；不含消除/分割、其他EX和原生画面。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-laser-curve.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16曲线生命周期/真实ANM/条带原EXE通过',len(cases),'组',len(actual),'帧，最大差',maximum)
if __name__=='__main__':main()
