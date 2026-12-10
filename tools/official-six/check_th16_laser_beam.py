#!/usr/bin/env python3
"""TH16原始光束类：初始化、512项缓存、714低位和全部空虚方法。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local B=dofile('mod/GAME/original/16/laser_beam.lua');local P=dofile('mod/GAME/original/16/laser_packets.lua')
for _,c in ipairs(dofile(arg[1]))do
 local l=B.new({});local p=ffi.new(P.types[3]);p.start_pos.x,p.start_pos.y,p.start_pos.z=12.25,128.5,.125;p.ang_aim,p.length,p.laser_new_arg_4,p.id,p.color,p.distance,p.flags=c.angle,c.length,12,123,7,32,0xa4
 B.initialize(l,p);B.set_beam_flag(l,c.flag)
 local out={B.tick(l),B.draw(l),B.destroy(l),B.contact(l),B.sum_rect_damage(l,1,2,3,4,5,6),B.touches_circle(l,{x=0,y=0,z=0},32),B.cancel_circle(l,{x=0,y=0,z=0},32,1,0),B.cancel_rectangle(l,{x=0,y=0,z=0},{x=32,y=32,z=0},0,1,0)}
 out[#out+1]=B.cancel(l,3,c.skip)
 for _,n in ipairs({l.state,l.kind,l.pending_delete,l.position.x,l.position.y,l.position.z,l.angle,l.hit_length,l.width,l.id,l.bullet_color,tonumber(l.inner.flags),l.unknown_f24,l.vm_flags_lo,l.vm_flags_hi})do out[#out+1]=n end
 for i=0,511 do out[#out+1]=l.length_history[i]end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);at=o.scratch;p=at+0x10000;pos=p+0x1000
    o.pack(pos,'3f',0,0,0);cases=[dict(angle=angle,length=length,flag=flag,skip=skip)for angle,length,flag,skip in itertools.product((-.7,0,7.4),(0,12.25,640),(-2,-1,0,1,2,3),(0,1))];expected=[]
    for c in cases:
        o.write(at,bytes(0x1f28));o.call(0x4318c0,ecx=at);o.write(p,bytes(0x354));o.pack(p,'3f',12.25,128.5,.125);o.pack(p+0x18,'f',c['angle']);o.pack(p+0x20,'2f2if',c['length'],12,123,7,32);o.pack(p+0x38,'I',0xa4)
        o.call(0x43a860,args=(p,),ecx=at);o.call(0x431310,args=(c['flag']&0xffffffff,),ecx=at)
        row=[o.call(x,ecx=at)for x in(0x43ac00,0x43ac10,0x43ac20)];row.append(o.call(0x430ef0,args=(0,),ecx=at))
        row.append(o.call(0x43ac30,args=(1,2,3,4,5,6),ecx=at));row.append(o.call(0x43ac60,args=(pos,bits(32)),ecx=at))
        row.append(o.call(0x430eb0,args=(pos,bits(32),1,0),ecx=at));row.append(o.call(0x430ea0,args=(pos,pos,bits(0),1,0),ecx=at));row.append(o.call(0x43ac40,args=(3,c['skip']),ecx=at))
        row.extend((*o.unpack(at+0x10,'2i'),(o.unpack(at+0xc,'I')[0]>>1)&3,*o.unpack(at+0x54,'3f'),o.unpack(at+0x6c,'f')[0],o.unpack(at+0x70,'f')[0],o.unpack(at+0x74,'f')[0],o.unpack(at+0x80,'i')[0],o.unpack(at+0x5d0,'i')[0],o.unpack(at+0x5d4+0x38,'I')[0],o.unpack(at+0xf24,'i')[0],*o.unpack(at+0x928+0x530,'2I'),*o.unpack(at+0xf28,'512f')));expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-beam-')as raw:
        d=Path(raw);(d/'cases.lua').write_text('return '+lua(cases));(d/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(d/'run.lua'),str(d/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-6),(i,cases[i],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,scope='原43A860/431310/43AC00至43AC70及继承的接触/圆形/矩形空方法，无外部桩；512缓存、参数不平移、714低位与强制取消；原EXE此类无绘制，不编造光束画面。',code_sha256={'laser_beam.lua':hashlib.sha256((ROOT/'mod/GAME/original/16/laser_beam.lua').read_bytes()).hexdigest()})
    (ROOT/'tools/official-six/verification-th16-laser-beam.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16光束类原EXE通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
