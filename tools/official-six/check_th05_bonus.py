#!/usr/bin/env python3
"""原MAIN关卡/全通结算、原HUD请求与整数倍率逐项对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0
    def text(tag,q):
        attribute,offset,segment,y,x=q;raw=bytearray();ptr=segment*16+offset
        while(v:=m.u.mem_read(ptr,1)[0])!=0:raw.append(v);ptr+=1;assert len(raw)<128
        events.append(tag+w(x,y,attribute,len(raw))+raw)
    m.service(0x1dbe,lambda q:text(b'g',q),10);m.service(0x2598,lambda q:text(b'j',q),10);m.service(0x2158,lambda q:events.append(b'p'+m.read(0x3da,2)),0)
    m.write(0x41fc,w(0,0x6000));m.u.mem_write(0x60000,bytes(128))
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_bonus.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for i in range(8192):
            events.clear();rank=i%5
            for offset,value in((0x576e,i//5%7),(0x576f,rank),(0x3702,i//280%5),(0x5acf,i//1400%3),(0x1a62,(i*7+i//7%2)%256),(0x1a63,(i*13+i//11%2)%256),(0x36f6,i*17%256),(0x4ad4,i//3%256),(0x36f5,i*23%256),(0x1372,i%256),(0x5770,i*19%256),(0x5772,(16,24,44,48,32)[rank]),(0x5771,(32,40,54,58,36)[rank])):m.byte(offset,value)
            m.u.mem_write(0x6000d,bytes((i//35%8,)));m.u.mem_write(0x6001b,bytes((i*7%256,i*13%256)))
            m.word(0x3f98,i*997);m.word(0x1e7e,i*787);m.word(0x3da,100);m.write(0x3712,struct.pack('<I',i*19393939%4294967296));m.write(0x142c,bytes((i+j)%256 for j in range(9)))
            m.call(0x1c9cb if i%2 else 0x1c79a,cs_image_base=0x15270,far=False,budget=1000000)
            expected=m.read(0x1a62,2)+m.read(0x1372,1)+m.read(0x5770,1)+m.read(0x3da,2)+m.read(0x3712,4)+m.read(0x142c,9)+b''.join(events)
            prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
            if actual!=expected:
                failure=Path(tempfile.mkdtemp(prefix='th05-bonus-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual);raise ValueError(dict(case=i,length=(len(actual),len(expected)),first_difference=next((j for j,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
            trace.update(expected);compared+=len(expected)
            if i%1024==1023:print('TH05结算',i+1,'/8192次一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_bonus.lua',ROOT/'tools/official-six/export_th05_bonus_text.py',ROOT/'tools/official-six/th05_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in('bonus','bonus_text','hud','score','playperf')),*(a.repo/('src/main/stage/'+n)for n in('bonus_full.cpp','bonus_helpers.cpp','bonus_strings.cpp','bonus_glyph_text.cpp','bonus_pointers.cpp'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=8192,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN关卡/全通结算完整函数，运行原HUD整数输出与表现值函数，比较结算统计、前关计数、扩展上限、共享数字缓冲与有序CP932/外字/调色板请求。覆盖全部难度、初始人数/续关倍率、超时归零、No Bomb与No Miss耦合、BYTE/WORD/DWORD溢出；字体像素、最终关卡转场与原生游戏不在此证明。')
    (ROOT/'tools/official-six/verification-th05-bonus.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN结算通过8192次')
if __name__=='__main__':main()
