#!/usr/bin/env python3
"""实际MAIN MAP装载、预填充、滚动及改图块，全七关至终止后64帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_INTR
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_BX,UC_X86_REG_CX,UC_X86_REG_DX,UC_X86_REG_DS,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);u=m.u;events=[];active={};services=dict(open=0,read=0,close=0,allocate=0,free=0)
    def free(q):services['free']+=1
    def allocate(q):assert q[0]==active['size'];u.reg_write(UC_X86_REG_AX,active['segment']);services['allocate']+=1
    m.service(0xe606,free,0,far=False);m.service(0xc7fa,free,0,far=False);m.service(0x281a,allocate,2)
    def interrupt(uc,number,user):
        assert number==0x21;ax=uc.reg_read(UC_X86_REG_AX);ah=ax>>8;address=uc.reg_read(UC_X86_REG_DS)*16+uc.reg_read(UC_X86_REG_DX)
        if ax==0x3d00:
            filename=bytes(uc.mem_read(address,9));assert filename.upper()==active['name'].encode()+b'\0',(filename,active['name']);active['cursor']=0;uc.reg_write(UC_X86_REG_AX,11);services['open']+=1
        elif ah==0x3f:
            assert uc.reg_read(UC_X86_REG_BX)==11;length=uc.reg_read(UC_X86_REG_CX);data=active['raw'][active['cursor']:active['cursor']+length];assert len(data)==length;uc.mem_write(address,data);active['cursor']+=length;uc.reg_write(UC_X86_REG_AX,length);services['read']+=1
        elif ah==0x3e:assert active['cursor']==len(active['raw']);uc.reg_write(UC_X86_REG_AX,0);services['close']+=1
        else:raise ValueError(hex(ax))
        uc.reg_write(UC_X86_REG_EFLAGS,uc.reg_read(UC_X86_REG_EFLAGS)&~1)
    u.hook_add(UC_HOOK_INTR,interrupt)
    m.service(0x1ee2,lambda q:events.append(b'g'+w(q[0])),2)
    m.service(0xbc2e,lambda q:events.append(b's'),0,far=False)
    m.service(0xbc6e,lambda q:events.append(b't'+m.read(0x3516,2)+w(m.read(0x34f6,1)[0])),0,far=False)
    m.service(0x85e,lambda q:events.append(b'e'),0)
    assert m.read(0xf0a,64)==w(*[i*320 for i in range(32)])
    def state():return m.read(0x511a,1600)+m.read(0x34f6,1)+m.read(0x34fe,4)+m.read(0x3510,1)+m.read(0x3512,9)+m.read(0x575a,3)+m.read(0x575e,2)
    trace=hashlib.sha256();frames=0;compared=0;cases=[]
    with tempfile.TemporaryDirectory(prefix='th05-background-original-')as folder:
        tmp=Path(folder);subprocess.run(['luajit','tools/official-six/check_th05_background.lua','--export',str(tmp)],cwd=ROOT,check=True)
        process=subprocess.Popen(['luajit','tools/official-six/check_th05_background.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        def compare(expected,id,frame):
            nonlocal compared
            prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
            if actual!=expected:
                failure=Path(tempfile.mkdtemp(prefix='th05-background-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                raise ValueError(dict(stage=id,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
            trace.update(expected);compared+=len(expected)
        try:
            for id in range(7):
                m.byte(0x576e,id)
                for kind,segment,entry in [('MAP',0x6000,0xe5c2),('STD',0x5000,0xc742)]:
                    raw=(tmp/f'ST{id:02}.{kind}').read_bytes();size=struct.unpack_from('<H',raw)[0];active.update(raw=raw,size=size,segment=segment,name=f'ST{id:02}.{kind}');m.call(entry,cs_image_base=0xae10,far=False)
                m.write(0x511a,w(*[(row*221+col*73+id*19)%65536 for row in range(25)for col in range(32)]));m.byte(0x34f6,0);m.write(0x34fe,bytes(4));m.write(0x3510,bytes(5));m.word(0x3516,0);m.word(0x3518,0);m.byte(0x351a,1)
                m.call(0xbb9e,cs_image_base=0xae10,far=False);size=struct.unpack('<H',m.read(0x41ea,2))[0];payload=m.read(0x41ea,8)+bytes(u.mem_read(0x60000,size));compare(payload+state(),id,-1);finished=None;count=0
                for frame in range(50000):
                    events.clear();m.byte(0x351a,0 if frame%997<17 else 1);m.byte(0x4ad6,frame%2)
                    if frame%41==0:m.call(0xbea4,(frame*17%8192,frame*29%5888,frame*177%65536),cs_image_base=0xae10)
                    m.call(0xc506,cs_image_base=0xae10,far=False);compare(state()+b''.join(events),id,frame);frames+=1;count+=1
                    if m.read(0x3515,1)==b'\0':
                        if finished is None:finished=frame
                        if frame-finished>=64:break
                assert finished is not None;cases.append(dict(stage=id,frames=count,stop_frame=finished,map_sha256=hashlib.sha256((tmp/f'ST{id:02}.MAP').read_bytes()).hexdigest(),std_sha256=hashlib.sha256((tmp/f'ST{id:02}.STD').read_bytes()).hexdigest()));print('TH05地图/滚动',id,'通过',count,'帧',flush=True)
            assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    assert services==dict(open=14,read=28,close=14,allocate=14,free=14)
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_background.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_background.lua',ROOT/'mod/GAME/original/pc98/th05_stage.lua',a.repo/'src/main/formats/map_load.cpp',a.repo/'src/main/scroll/driver.cpp',a.repo/'src/main/scroll/ring_update.cpp',a.repo/'src/main/scroll/ring_set.cpp',a.repo/'src/main/tile/fill_initial.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=cases,frames=frames,compared_bytes=compared,services=services,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际MAIN MAP/STD装载、25×32 WORD预填充、地图写入、完整scroll_driver与ring_update，七关至速度零后64帧。保留未更新8列、原预乘地图ID、初始速度计数字节、两页滚动来源和六面关闭显示但继续原内部滚动；逐帧比较全缓存/状态与有序滚动/EGC条带请求。DOS/内存分配及硬件绘制为明确服务边界，不代表TH05原生关卡画面。')
    (ROOT/'tools/official-six/verification-th05-background.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN地图/滚动通过',frames,'帧')
if __name__=='__main__':main()
