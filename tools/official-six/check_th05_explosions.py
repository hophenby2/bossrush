#!/usr/bin/env python3
"""原MAIN Boss大小爆炸创建、完整绘制与调色板副作用逐帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_BX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from unicorn import UC_HOOK_INSN
from unicorn.x86_const import UC_X86_INS_OUT
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;expected=bytearray()
    m.service(0xc1f8,lambda q:events.append(b'M'),0,far=False);m.service(0xc07c,lambda q:events.append(b't'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),q[0])),2,far=False);m.service(0x33f0,lambda q:events.append(b's'+w(*reversed(q))),6);m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2)
    m.hooks.append(m.u.hook_add(UC_HOOK_INSN,lambda u,port,size,value,user:events.append(b'X'+w(port,value)),None,1,0,UC_X86_INS_OUT))
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_explosions.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            for i in range(3):m.write(0x43fc+i*16,bytes((i%2,i*13))+w(i*601,i*811,i*1234,i*1529,i*71-100,i*83-90)+bytes((i*31,i*47)))
            m.word(0x18e4,series*19);m.word(0x3da,83);m.byte(0x576d,0)
            for frame in range(1024):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.write(0x5aba,w((frame*41+series*113)%6400-128,(frame*43+series*197)%6144-128));m.write(0x5ad2,w(frame*59%6400-128,frame*61%6144-128))
                if frame%128==127:m.call(0x176ce,cs_image_base=0x15270)
                if frame%7==0:m.call(0x176dd if frame%2==0 else 0x1775d,((frame//7)%7-1,),cs_image_base=0x15270,far=False)
                if frame%47==0:m.call(0x1778b if frame%2==0 else 0x177c7,cs_image_base=0x15270,far=False)
                m.call(0x1060e,cs_image_base=0xae10,far=False);m.call(0x106d8,cs_image_base=0xae10,far=False)
                expected=m.read(0x43fc,48)+m.read(0x18e4,2)+m.read(0x3da,2)+m.read(0x576d,1)+m.read(0x5aba,4)+m.read(0x5ad2,4)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-explosions-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);frames+=1;compared+=len(expected)
            print('TH05爆炸',series+1,'/8组，累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_explosions.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('explosions','math')),*(a.repo/('src/main/boss/'+n)for n in ('explosion.cpp','explosion_spawn.cpp','explosion.hpp'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN两个小爆炸与一个大爆炸、原16字节实体、二号Boss临时换位生成、第二槽覆盖、64/16点极坐标绘制与大小爆炸各自原裁切、32帧生命周期、大爆炸48/64像素定位偏差及完整调色板时钟。比较每次图形/模式/端口与声音请求；最终精灵像素为明确服务边界，不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-explosions.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN爆炸通过',frames,'帧')
if __name__=='__main__':main()
