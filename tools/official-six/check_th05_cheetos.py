#!/usr/bin/env python3
"""原MAIN蛇弹完整custom/尾迹跨度及TH05自身IRand/反向填环对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_BX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;expected=bytearray()
    for seed in(0,1,4294967295,2147483647,2147483648,0x12345678,0x4e35015a,0xdeadbeef):
        m.write(0x418,struct.pack('<I',seed))
        for i in range(4096):m.call(0x23c6);expected.extend(w(m.u.reg_read(UC_X86_REG_AX))+m.read(0x418,4))
        for i in range(16):
            m.call(0xc6e8,cs_image_base=0xae10,far=False);expected.extend(m.read(0x418,4)+m.read(0x3526,256)+m.read(0x3626,2))
            for j in range(258):m.call(0x1529c,cs_image_base=0x15270,far=False);expected.extend(w(m.u.reg_read(UC_X86_REG_AX))+m.read(0x3626,2))
    actual=subprocess.check_output(['luajit','tools/official-six/check_th05_cheetos.lua','--random'],cwd=ROOT);assert actual==expected,dict(first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None));trace.update(expected);compared+=len(expected);print('TH05 IRand/反向填环通过',flush=True)
    m.service(0xc204,lambda q:events.append(b'c'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False)
    m.service(0xde72,lambda q:events.append(b'r'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),m.u.reg_read(UC_X86_REG_BX))),0,far=False)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_cheetos.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            for i in range(64):m.write(0xb3f4+i*26,bytes((i%3,i*13%256))+w(i*643%6400-128,i*427%6144-128,i*23,i*29,i-32,32-i,i*123,i*97,i*43,i*67,i*71)+bytes((i*17%128,i*31%256)))
            for i in range(8):m.write(0xc0aa+i*82,bytes((i%3,i*3%16))+b''.join(w((i*733+j*31)%6400-128,(i*503+j*37)%6144-128)for j in range(16))+bytes(j%16 for j in range(16)))
            for frame in range(512):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.write(0x36d2,w(frame*29%6144,frame*37%5888));m.byte(0x5766,frame%2);m.byte(0x36f3,0);m.byte(0xb3f5,(frame*7+series*13)%256);m.write(0xb3f6,w(frame*41%6144,frame*43%5888));m.word(0xb406,frame*31%65536);m.byte(0xb40c,frame%123+5)
                if frame%3==0:m.call(0x1a82e,cs_image_base=0x15270,far=False)
                m.call(0x1a8cd,cs_image_base=0x15270,far=False);m.call(0x12f2b,cs_image_base=0xae10,far=False)
                expected=m.read(0xb3f4,64*26)+m.read(0xc0aa,8*82)+m.read(0x36f3,1)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-cheetos-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);frames+=1;compared+=len(expected)
            print('TH05蛇弹',series+1,'/8组，累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_cheetos.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('cheetos','math','bullets')),a.repo/'src/main/bullet/cheeto.cpp',a.repo/'src/main/bullet/cheeto_render.cpp',a.repo/'src/main/math/randring_fill.cpp']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=frames,irand_calls=65536,ring_refills=128,ring_reads=33024,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN蛇弹生成/追踪/逐点尾迹碰撞/出屏回收/绘制请求，比较64 custom记录与全部8尾迹，保留原7活动蛇弹、不重置头flag/age及BYTE/WORD覆盖；另用八种种子执行原IRand与反向填环及环末游标别名读取。最终32像素蛇弹位图为明确服务边界；不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-cheetos.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN蛇弹通过',frames,'帧')
if __name__=='__main__':main()
