#!/usr/bin/env python3
"""原MAIN七关setup与STD停止后的对话/Boss激活逐次对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def boss(series):return w(100+series,200+series,300+series,400+series,500+series,600+series,-1000+series)+bytes((101,102))+w(1234)+bytes((103,104,105,106))+w(-2000+series)
def mid(series):return w(100+series,200+series,300+series,400+series,500+series,600+series,700,800)+bytes((101,102))+w(1234)+bytes((103,104))
def explosion(i):return bytes((1,i*13))+w(i*601,i*811,i*1234,i*1529,i*71-100,i*83-90)+bytes((i*31,i*47))
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];case=[0];trace=hashlib.sha256();compared=0;stages=0;std_frames=0
    def filename(q):return bytes(m.u.mem_read(q[1]*16+q[0],32)).split(b'\0',1)[0]
    def event(tag,name):events.append(tag+bytes((len(name),))+name)
    m.service(0x2d16,lambda q:event(b'f',filename(q)),4);m.service(0x151d6,lambda q:(events.append(b'c'+w(q[2])),event(b'n',filename(q))),6)
    def bb(q):event(b'b',filename(q));m.u.reg_write(UC_X86_REG_AX,0x5000+case[0])
    m.service(0xf930,bb,4,far=False);m.service(0x13e58,lambda q:events.append(b'D'),0)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_setup.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    def compare(expected,where):
        nonlocal compared
        prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
        if actual!=expected:
            folder=Path(tempfile.mkdtemp(prefix='th05-setup-mismatch-'));(folder/'expected.bin').write_bytes(expected);(folder/'actual.bin').write_bytes(actual);raise ValueError(dict(where=where,first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),length=(len(actual),len(expected)),failure=str(folder)))
        trace.update(expected);compared+=len(expected)
    try:
        for series in range(4):
            for rank in range(4):
                m.write(0x5aa4,mid(series));m.write(0x5aba,boss(series));m.write(0x5ad2,boss(series+1));m.write(0x43fc,b''.join(explosion(i)for i in range(3)));m.write(0x371a,w(1,2,3));m.word(0x4446,0x1234);m.write(0x4a86,w(0x2345,0x3456));m.write(0xc4b4,w(0x4567,0x5678,0x6789));m.write(0xc672,bytes(34));m.write(0xc682,bytes((i*13+series*17)%256 for i in range(16)));m.word(0xc692,0x4567);m.write(0xc694,w(400,500));m.byte(0x1fc8,0);m.byte(0x576f,rank)
                for stage,entry in enumerate((0x1453c,0x1460b,0x146c8,0x14797,0x14871,0x1496e,0x149fe)):
                    events.clear();case[0]+=1;m.u.reg_write(UC_X86_REG_EFLAGS,2);m.call(entry,cs_image_base=0xae10,far=False)
                    expected=m.read(0x5aa4,22)+m.read(0x5aba,48)+m.read(0x43fc,48)+m.read(0x371a,6)+m.read(0x4446,2)+m.read(0x4a86,4)+m.read(0xc4b4,6)+m.read(0xc672,38)+m.read(0x1fc8,1)+b''.join(events);compare(expected,(series,rank,stage,'setup'));stages+=1
                    m.word(0xc656,0x8bec);m.word(0x1eca,65528);m.word(0x3506,0x1111);m.word(0x4abe,0x2222)
                    for frame in range(32):
                        events.clear();m.byte(0x3515,3 if frame<10 else 0);m.byte(0x4ad6,frame%2);offset=int.from_bytes(m.read(0xc656,2),'little');m.call(offset+0xae10,cs_image_base=0xae10,far=False)
                        expected=m.read(0xc656,2)+m.read(0x1eca,2)+m.read(0x3506,2)+m.read(0xc672,4)+m.read(0xc676,2)+m.read(0x4abe,2)+bytes((m.u.reg_read(UC_X86_REG_AX)&255,))+b''.join(events);compare(expected,(series,rank,stage,frame));std_frames+=1
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_setup.lua',ROOT/'mod/GAME/original/pc98/th05_setup.lua',ROOT/'mod/GAME/original/pc98/th05_explosions.lua',a.repo/'src/main/stage/setup.cpp',a.repo/'src/main/dialog/boss_transition_body.inl']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,stage_setups=stages,std_frames=std_frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN七关setup、四难度与四组保留字段，比较Midboss/Boss/Boss2、爆炸、原近/远回调、资源加载顺序和文件名；保留Extra未写速度、六面未装BMT、Extra沿用st03.bb、仅指定关卡写移动精灵等行为。实际执行STD停止/页1门、16位统计回卷、对话返回后回调切换，最终资源解码和对话内部为明确服务边界；不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-setup.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN关卡setup通过',stages,'次；STD激活',std_frames,'帧')
if __name__=='__main__':main()
