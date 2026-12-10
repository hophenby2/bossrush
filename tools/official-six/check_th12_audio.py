#!/usr/bin/env python3
"""原始音效入队、停止、聚合和 DirectSound 音量/声像/循环标志对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local A=dofile('mod/GAME/original/12/audio.lua');local ffi=require('ffi');local playing={};local events={}
local a=A.new({is_playing=function(id)return playing[id]==true end,stop=function(id)playing[id]=false;events[#events+1]={0,id}end,
 play=function(id,path,db,pan,flags)playing[id]=true;events[#events+1]={1,id,db,pan,flags}end})
local file=assert(io.open(arg[2],'wb'))
for _,frame in ipairs(dofile(arg[1]))do
 events={}
 for _,action in ipairs(frame.actions)do
  if action.kind=='play'then A.queue(a,action.id,action.x)
  elseif action.kind=='menu'then A.queue(a,action.id)
  else A.stop_sound(a,action.id)end
 end
 A.flush(a,frame.enabled,frame.volume)
 local raw=ffi.new('int32_t[1680]');for i=0,1559 do raw[i]=a.memory[i]end
 for i=0,59 do raw[1560+i*2]=a.runtime[i].enqueue;raw[1561+i*2]=a.runtime[i].was_playing and 1 or 0 end
 file:write(ffi.string(raw,1680*4))
 local out={#events};for _,event in ipairs(events)do for _,n in ipairs(event)do out[#out+1]=n end end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
file:close()
-- 原作 pans[-1] 越界写的修复回归：满12槽时停止后恢复仍各播放一次，声像取新请求。
events={};local edge=A.new(a.host)
for id=0,11 do A.queue(edge,id,0)end;A.stop_sound(edge,0);A.queue(edge,0,192);A.flush(edge,true,100)
assert(#events==12 and events[1][1]==1 and events[1][2]==0 and events[1][4]==1000)
for id=0,11 do assert(edge.memory[12+id]==0)end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    manager=0x4cf4e8;records=manager+0x1988;buffer=o.scratch;vtable=buffer+0x10000
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    o.call(0x454b30);o.pack(manager+0x10,'I',1);o.pack(0x4cee78,'I',0)
    o.write(vtable,bytes(128));playing={};pan={};volume={};events=[];pending=[]
    operations={36:('status',2),48:('play',4),52:('position',2),60:('volume',2),64:('pan',2),72:('stop',1)}
    for offset,(name,count)in operations.items():o.pack(vtable+offset,'I',o.returned+0x100+offset)
    for i in range(60):o.pack(buffer+i*16,'I',vtable);o.pack(records+i*24,'I',buffer+i*16)
    # PlayQueuedSoundEffect 自己先 Stop；输出只记录消费者发出的停止请求和最终 Play。
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address==0x453f10:pending.append('stop')
        if address==0x4544b0:pending.append('play')
        if address in(0x453f10,0x4544b0):return
        operation,count=operations[address-o.returned-0x100];this=o.unpack(sp+4,'I')[0];sid=(this-buffer)//16
        if operation=='status':o.pack(o.unpack(sp+8,'I')[0],'I',int(playing.get(sid,False)));pending.append('stop_queued')
        elif operation=='stop':
            playing[sid]=False
            # 原入队停止的标志由 GetStatus 后的 Stop 识别；普通 Play 的 Stop 不上报。
            if pending and pending[-1]in('stop','stop_queued'):
                events.append([0,sid])
                if pending[-1]=='stop_queued':pending.pop()
        elif operation=='pan':pan[sid]=o.unpack(sp+8,'i')[0]
        elif operation=='volume':volume[sid]=o.unpack(sp+8,'i')[0]
        elif operation=='play':
            playing[sid]=True;flags=o.unpack(sp+16,'I')[0];events.append([1,sid,volume[sid],pan[sid],flags])
            if pending:pending.pop()
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for offset in operations:o.uc.hook_add(UC_HOOK_CODE,service,begin=o.returned+0x100+offset,end=o.returned+0x100+offset)
    for address in(0x453f10,0x4544b0):o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    for i in range(12):o.pack(manager+0x20+i*4,'i',-1)
    frames=[]
    for level in(0,1,25,60,100):
        for sid in range(60):
            frames.append(dict(enabled=True,volume=level,actions=[dict(kind='play',id=sid,x=(sid-30)*8),dict(kind='play',id=sid,x=128)]))
    frames.extend([
        dict(enabled=False,volume=100,actions=[dict(kind='menu',id=i)for i in range(16)]),
        dict(enabled=True,volume=100,actions=[dict(kind='stop',id=0)]),
        dict(enabled=True,volume=100,actions=[dict(kind='play',id=5,x=i*4-256)for i in range(150)]),
        dict(enabled=True,volume=100,actions=[dict(kind='stop',id=-1)]),
        dict(enabled=False,volume=100,actions=[dict(kind='stop',id=3)]),
        dict(enabled=True,volume=60,actions=[]),
        dict(enabled=True,volume=100,actions=[dict(kind='play',id=-1,x=-192)]),
        dict(enabled=True,volume=100,actions=[dict(kind='play',id=22,x=192)]),
        dict(enabled=True,volume=100,actions=[dict(kind='play',id=5,x=0),dict(kind='play',id=-1,x=-96),dict(kind='play',id=22,x=96)]),
    ])
    expected=bytearray();expected_events=[]
    for frame in frames:
        events.clear();pending.clear()
        for action in frame['actions']:
            if action['kind']=='play':o.call(0x453e20,args=struct.unpack('<I',struct.pack('<f',action['x'])),eax=action['id'])
            elif action['kind']=='menu':o.call(0x453d90,edx=action['id'])
            else:o.call(0x453f10,eax=action['id']&0xffffffff);pending.clear()
        o.pack(0x4ceacc,'B',int(frame['enabled']));o.pack(0x4d4780,'i',frame['volume']);o.call(0x453fa0)
        expected.extend(o.read(manager+0x20,1560*4))
        for i in range(60):expected.extend(o.read(records+i*24+4,4));expected.extend(o.read(records+i*24+20,4))
        flat=[len(events)];[flat.extend(e)for e in events];expected_events.append(flat)
    with tempfile.TemporaryDirectory(prefix='th12-audio-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(frames));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua'),str(t/'actual.bin')],cwd=ROOT,text=True).splitlines();data=(t/'actual.bin').read_bytes()
    assert data==expected,next((i for i,(x,y)in enumerate(zip(data,expected))if x!=y),len(data))
    assert len(actual)==len(expected_events)
    for i,(line,wanted)in enumerate(zip(actual,expected_events)):assert list(map(int,line.split()))==wanted,(i,frames[i],line,wanted)
    receipt={'exe_sha256':identity['sha256'],'frames':len(frames),'compared_bytes':len(expected),
        'runtime_sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in(ROOT/'mod/GAME/original/12/audio.lua',ROOT/'mod/GAME/original/12/audio_data.lua')},
        'scope':'453D90/453E20/453F10队列和453FA0消费、4544B0真实音量/声像/循环参数；DirectSound COM为记录服务；原作Stop后再入队越界写另作修复回归，不与未定义行为比较；不含实际声学或整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-audio.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 音频队列/混音参数差分',len(frames),'帧、',len(expected),'字节通过')
if __name__=='__main__':main()
