#!/usr/bin/env python3
"""TH16伤害源256槽分配、回卷、满池返回及复用字段的逐字节对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM2,UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local bit=require('bit');local D=dofile('mod/GAME/original/16/player_damage.lua')
local function bytes(hex)return(hex:gsub('..',function(s)return string.char(tonumber(s,16))end))end
local function hex(value)return(ffi.string(value,ffi.sizeof(D.Type)):gsub('.',function(c)return string.format('%02x',c:byte())end))end
for _,c in ipairs(dofile(arg[1]))do
 local p=D.new({});p.last=c.last;local raw=bytes(c.initial);ffi.copy(p.records,raw,#raw)
 for n=0,31 do
  if n%5==4 then local r=p.records[n*17%256];r.flags=bit.band(r.flags,bit.bnot(1))end
  local pos={x=n*.25-48,y=128-n*.5,z=.25};local id
  if n%2==0 then id=D.circle(p,pos,16+n,0.125,10+n,37+n)
  else id=D.rectangle(p,pos,32+n,16+n,n*.37-4,10+n,37+n)end
  print(id,p.last,hex(p.records[id-1]))
 end
end
'''
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);owner=o.scratch;at=owner+0xd114;position=owner+0x30000;o.pack(0x4a6ef8,'I',owner);cases=[];expected=[]
    for occupied in(0,8,128,255,256):
      for last in(0,17,255):
        initial=b''
        for i in range(256):
            flags=16|4|int(i<occupied);motion=[f((i+k)*.03)for k in range(16)];timer=(7,9,9.25,3,2 if i%2 else 5)
            initial+=struct.pack('<I22fIiifII8i',flags,2.5,-.1,3.25,-.3,32,16,*motion,0x30,*timer,17+i,-100,71,4,123,i,4,2)
        assert len(initial)==256*0x94;cases.append(dict(last=last,initial=initial.hex()));o.write(at,initial);o.pack(owner+0xd110,'i',last)
        for n in range(32):
            if n%5==4:
                p=at+(n*17%256)*0x94;o.pack(p,'I',o.unpack(p,'I')[0]&~1)
            o.pack(position,'3f',n*.25-48,128-n*.5,.25);o.uc.reg_write(UC_X86_REG_XMM2,bits(16+n if n%2==0 else 32+n));o.uc.reg_write(UC_X86_REG_XMM3,bits(.125 if n%2==0 else 16+n))
            if n%2==0:id=o.call(0x4449b0,args=(position,10+n,37+n),ecx=owner)
            else:id=o.call(0x444b20,args=(position,bits(f(n*.37-4)),10+n,37+n))
            assert 1<=id<=256;expected.append((id,o.unpack(owner+0xd110,'i')[0],o.read(at+(id-1)*0x94,0x94).hex()))
    with tempfile.TemporaryDirectory(prefix='th16-damage-pool-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        a,b,data=line.split();assert (int(a),int(b),data)==want,(n,n//32,n%32,line,want)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),allocations=len(expected),record_bytes=0x94,max_absolute_error=0,
      scope='完整4449B0/444B20，无外部桩；五种池占用、三起点、轮转/满池/释放后复用、圆/矩形交替，返回值及整个148字节记录逐位相同。不含逐帧区域更新、伤害采样和画面。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/player_damage.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-player-damage-pool.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16伤害源分配通过',len(expected),'次、',len(expected)*0x94,'字节完全相同')
if __name__=='__main__':main()
