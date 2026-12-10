#!/usr/bin/env python3
"""TH16真实音效入队/停止及DirectSound播放参数；不替换浮点运算。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_XMM2,UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA_QUEUE=r'''
local A=dofile('mod/GAME/original/16/audio.lua')
for _,c in ipairs(dofile(arg[1]))do
 local a=A.new({is_playing=function()return false end,stop=function()end})
 for _,o in ipairs(c.ops)do if o.mode=='stop'then A.stop_sound(a,o.id)else A.queue(a,o.id,o.mode=='position'and o.x or nil)end end
 local out={};for n=0,11 do out[#out+1]=a.ids[n]end;for n=0,11 do out[#out+1]=a.counts[n]end
 for n=0,11 do for j=0,127 do out[#out+1]=a.pans[n][j]end end
 for n=0,77 do out[#out+1]=a.runtime[n].enqueue;out[#out+1]=a.runtime[n].was_playing and 1 or 0 end
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
LUA_PLAY=r'''
local A=dofile('mod/GAME/original/16/audio.lua')
for _,c in ipairs(dofile(arg[1]))do
 local a=A.new({play=function(id,path,db,pan,flags)print(id,db,pan,flags)end})
 A.queue(a,c.id,c.x);A.flush(a,true,c.volume);assert(a.ids[0]==-1 and a.counts[0]==0 and a.played==1)
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);manager=0x4d9e10
    def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
    cases=[];expected=[]
    for n in range(192):
        ops=[];id=n%78
        for step in range(96):
            if step==30 and n%3==0:ops.append(dict(mode='stop',id=id))
            elif step==75 and n%7==0:ops.append(dict(mode='stop',id=-1))
            else:ops.append(dict(mode='position'if step%2 else'center',id=id if step<66 else(-1 if step==80 else(n+step)%78),x=(-192,-.125,0,.125,192,381.75)[step%6]))
        cases.append(dict(ops=ops));o.write(manager,bytes(0x5698));o.pack(manager+0x1c,'12i',*([-1]*12))
        for i in range(78):o.pack(manager+0x1a84+i*24+4,'i',-1)
        for op in ops:
            if op['mode']=='position':o.uc.reg_write(UC_X86_REG_XMM2,bits(op['x']));o.call(0x45e1f0,args=(op['id']&0xffffffff,))
            elif op['mode']=='center':o.call(0x45e150,args=(op['id']&0xffffffff,0))
            else:o.call(0x45e2a0,args=(op['id']&0xffffffff,))
        row=[*o.unpack(manager+0x1c,'12i'),*o.unpack(manager+0x4c,'12i'),*o.unpack(manager+0x7c,'1536i')]
        for i in range(78):row.extend((o.unpack(manager+0x1a84+i*24+4,'i')[0],o.unpack(manager+0x1a84+i*24+20,'i')[0]))
        expected.append(row)
    def run_lua(program,cases):
        with tempfile.TemporaryDirectory(prefix='th16-audio-')as raw:
            p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(program);return subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    actual=run_lua(LUA_QUEUE,cases);assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert got==want,(n,[(k,x,y)for k,(x,y)in enumerate(zip(got,want))if x!=y][:8],len(got),len(want))
    buffer=o.scratch;vt=buffer+0x100;entry=buffer+0x200;events=[];functions={0x30:0,0x34:0,0x3c:0,0x40:0,0x48:0}
    for index in functions:functions[index]=vt+0x100+index;o.pack(vt+index,'I',functions[index])
    o.pack(buffer,'I',vt)
    def direct_sound(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];method=next(k for k,v in functions.items()if v==address);pop={0x30:16,0x34:8,0x3c:8,0x40:8,0x48:4}[method]
        assert o.unpack(sp+4,'I')[0]==buffer
        if method in(0x3c,0x40):events.append((method,o.unpack(sp+8,'i')[0]))
        elif method==0x30:events.append((method,o.unpack(sp+16,'I')[0]))
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in functions.values():o.uc.hook_add(UC_HOOK_CODE,direct_sound,begin=at,end=at)
    audio=json.loads((ROOT/'tools/official-six/th16-audio-manifest.json').read_text());definitions={r['id']:r for r in audio['sound_records']};table=int(audio['sound_table_address'],16);play_cases=[];play_expected=[]
    for id in range(78):
      for volume in(0,1,20,50,99,100):
       for x in(-192,0,192):
        row=definitions[id];pan=int(x*1000/192);o.pack(entry,'3I',buffer,0,table+row['physical_slot']*20);o.pack(manager+0x5690,'i',volume);events.clear();o.call(0x45e8d0,args=(pan&0xffffffff,),ecx=entry)
        mapping=dict(events);assert set(mapping)=={0x3c,0x40,0x30};play_expected.append([id,mapping[0x3c],mapping[0x40],mapping[0x30]]);play_cases.append(dict(id=id,volume=volume,x=x))
    actual=run_lua(LUA_PLAY,play_cases);assert len(actual)==len(play_expected)
    for n,(line,want)in enumerate(zip(actual,play_expected)):assert list(map(int,line.split()))==want,(n,play_cases[n],line,want)
    paths=['mod/GAME/original/16/audio.lua','mod/GAME/original/16/audio_data.lua'];receipt=dict(exe_sha256=identity['sha256'],queue_cases=len(cases),queue_requests=sum(len(c['ops'])for c in cases),play_cases=len(play_cases),max_absolute_error=0,
        scope='完整45E150/45E1F0/45E2A0与45E8D0，12槽/60次声像、满队列、停止后再入队、-1哨兵、78音效/六音量/三声像的实际参数；DirectSound COM为明确记录边界，未模拟线程/BGM命令时序或实际声音。',code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths})
    (ROOT/'tools/official-six/verification-th16-audio.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16音效原EXE通过',len(cases),'队列组、',len(play_cases),'播放参数组，完全一致')
if __name__=='__main__':main()
