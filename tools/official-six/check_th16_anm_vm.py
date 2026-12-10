#!/usr/bin/env python3
"""用真实TH16 bullet.anm字节码比较原始完整VM时间轴、中断和插值。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local A=dofile('mod/GAME/original/16/anm_vm.lua');local R=dofile('mod/GAME/original/16/random.lua')
local function u(n)return n<0 and n+4294967296 or n end
for _,c in ipairs(dofile(arg[1]))do
 local data=dofile('mod/GAME/original/16/bullet.lua')
 local host={safe_random=R.new(123),unsafe_random=R.new(456),bind_sprite=function(v,id)
  v.sprite_id=id;local s=assert(data.sprites[id]);v.sprite_size={s[4],s[5]}
 end}
 local v=A.new(data,c.id,host)
 local function dump(result)
  local out={result and 1 or 0,v.pc,v.return_pc,u(v.flags_lo),u(v.flags_hi),v.layer,v.pending_interrupt,v.last_sprite_time,v.sprite_id or 0}
  for _,key in ipairs({'pos','rotation','angular_velocity','scale','scale_2','scale_growth','uv_scale','sprite_size','uv_scroll_pos','anchor_offset','uv_scroll_vel','color_1','color_2','pos_2'})do for _,x in ipairs(v[key])do out[#out+1]=x end end
  for id=10000,10009 do out[#out+1]=v.vars[id]end;for id=10033,10035 do out[#out+1]=v.vars[id]end
  for _,t in ipairs({v.script_time,v.time_in_script,v.return_time})do for _,x in ipairs({t.previous,t.current,t.fraction,t.speed_index,t.control})do out[#out+1]=x end end
  for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
 dump(false);dump(A.start(v,1))
 for _,events in ipairs(c.steps)do for _,id in ipairs(events)do A.signal(v,id)end;dump(A.run(v,c.scale,false))end
end
'''
def read_anm(raw):
    sprites={};scripts={};entry=0
    while True:
        version,=struct.unpack_from('<I',raw,entry);assert version==8
        ns,nc=struct.unpack_from('<HH',raw,entry+4)
        for i in range(ns):
            offset,=struct.unpack_from('<I',raw,entry+64+i*4);id,x,y,w,h=struct.unpack_from('<I4f',raw,entry+offset)
            sprites[id]=(x,y,w,h)
        for i in range(nc):
            id,offset=struct.unpack_from('<iI',raw,entry+64+ns*4+i*8);pc=entry+offset;start=pc;offsets={}
            for index in range(1,65537):
                opcode,size,time,mask=struct.unpack_from('<hHhH',raw,pc);offsets[pc-start]=index
                assert size>=8 or opcode==-1,(id,pc,opcode,size)
                pc+=size if size else 8
                if opcode==-1:break
            else:raise AssertionError('ANM无结束标记')
            scripts[id]=(raw[start:pc],offsets)
        next,=struct.unpack_from('<I',raw,entry+36)
        if not next:break
        entry+=next
    return sprites,scripts
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];path=a.inputs/'th16/bullet.anm';raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==meta['inputs']['files']['bullet.anm']['sha256'];sprites,scripts=read_anm(raw)
    o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    vm=o.scratch;loaded=vm+0x10000;scriptptrs=vm+0x20000;code=vm+0x30000;spriteptr=vm+0x50000
    o.pack(0x4c0f48,'I',0x5000000);o.uc.mem_map(0x684f000,4096);o.pack(0x684f4f0,'I',loaded)
    o.pack(loaded+0x108,'I',1);o.pack(loaded+0x11c,'2I',spriteptr,scriptptrs)
    for id,(x,y,w,h)in sprites.items():
        at=spriteptr+id*0x44;o.pack(at+0x1c,'2f',512,512);o.pack(at+0x24,'4f',x/512,y/512,(x+w)/512,(y+h)/512);o.pack(at+0x34,'4f',h,w,1,1)
    cases=[];expected=[]
    def snapshot(result,offsets):
        pc,=o.unpack(vm+0x28,'i');ret,=o.unpack(vm+0x14,'i');pc=offsets[pc]if pc>=0 else pc;ret=offsets.get(ret,0)
        row=[result,pc,ret,*o.unpack(vm+0x530,'2I'),o.unpack(vm+0x18,'i')[0],*o.unpack(vm+0x490,'2i'),o.unpack(vm+0x20,'i')[0]]
        row.extend(o.unpack(vm+0x2c,'23f'));row.extend(o.unpack(vm+0x3c8,'2f'))
        for at in(0x520,0x524):
            b,g,r,alpha=o.unpack(vm+at,'4B');row.extend((r,g,b,alpha))
        row.extend(o.unpack(vm+0x4e0,'3f'));row.extend(o.unpack(vm+0x4a0,'4i4f'));row.extend(o.unpack(vm+0x4cc,'2i'));row.extend(o.unpack(vm+0x4c0,'3f'))
        for at in(0x540,0x554,0):row.extend(o.unpack(vm+at,'iifII'))
        expected.append(row)
    for id,scale,pattern in itertools.product((35,40,100,250,321),(.5,.995,1,1.5),([2],[3,2],[2,3],[8],[777])):
        script,offsets=scripts[id];steps=[pattern if frame%3==0 else[]for frame in range(60)]+[[1]]+[[]for _ in range(20)]
        c=dict(id=id,scale=scale,steps=steps);cases.append(c);o.write(vm,bytes(0x5fc));o.write(code,script);o.pack(scriptptrs+id*4,'I',code)
        o.pack(0x4a6d80,'HHI',456,0,0);o.pack(0x4a6d88,'HHI',123,0,0);o.pack(0x4c10b6,'B',0)
        o.call(0x45f020,args=(vm,id),ecx=loaded);snapshot(0,offsets);o.pack(0x4a5788,'f',1)
        result=o.call(0x45f980,ecx=vm);flags=o.unpack(vm+0x534,'I')[0]
        if flags&0xc000==0x8000:o.pack(vm+0x534,'I',flags&~0x8000|0x4000)
        snapshot(result,offsets);o.pack(0x4a5788,'f',scale)
        for events in steps:
            for value in events:o.pack(vm+0x490,'i',value)
            snapshot(o.call(0x45f980,ecx=vm),offsets)
    with tempfile.TemporaryDirectory(prefix='th16-anm-vm-')as rawdir:
        t=Path(rawdir);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    count=83;assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want),(len(got),len(want))
        for field,(x,y)in enumerate(zip(want,got)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(cases[n//count]['id'],cases[n//count]['scale'],n%count,field,x,y)
    files=('mod/GAME/original/16/anm_vm.lua','mod/GAME/original/16/anm_variables.lua','mod/GAME/original/16/interpolation_typed.lua','mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/16/bullet.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],anm_sha256=hashlib.sha256(raw).hexdigest(),cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='真实bullet.anm五条脚本，原始45F020初始化、45F980完整时间轴/停止/事件/返回/插值及45EDB0精灵绑定；四倍率、多事件覆写；没有替换游戏函数；不含托管子VM、像素、3D和整游戏。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-anm-vm.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 真实ANM完整VM原EXE对照通过',len(cases),'组、',len(actual),'帧，最大差值',maximum)
if __name__=='__main__':main()
