#!/usr/bin/env python3
"""原MAIN激光生成/手动控制/更新和完整原ASM离散命中，32槽逐帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from check_th05_vm import lua
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def record(l):return bytes((l['flag'],l['color']))+w(l['x'],l['y'],l['start'],l['finish'])+bytes((l['angle'],l['width']))+w(l['speed'],l['age'],l['active_age'],l['shrink_age'])+bytes((l['target_width'],*l['padding']))
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    cases=[]
    for series in range(8):
        rows=[]
        for i in range(32):rows.append(dict(flag=(i+series)%8,color=i%16,x=i*127,y=i*137,start=256,finish=256+i*237,angle=i*19%256,width=(i*17+series)%256,speed=i*3-32,age=i*37,active_age=i*19-1,shrink_age=i*41-1,target_width=i*11%256,padding=[i,i+1,i+2]))
        cases.append(rows)
    m=Machine(a.main);events=[];m.service(0x14ce2,lambda q:events.append(w(q[0])),2);trace=hashlib.sha256();total=0;compared=0
    with tempfile.TemporaryDirectory(prefix='th05-lasers-original-')as folder:
        tmp=Path(folder);request=tmp/'cases.lua';request.write_text('return '+lua(cases)+'\n');process=subprocess.Popen(['luajit','tools/official-six/check_th05_lasers.lua',str(request)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            for series,rows in enumerate(cases):
                m.write(0x578c,b''.join(map(record,rows)))
                for frame in range(2048):
                    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.byte(0x5770,(0,16,32,48,64,255)[frame//37%6]);m.word(0x36d2,frame*29%6144);m.word(0x36d4,frame*37%5888);m.byte(0x36f3,0);m.byte(0x3f97,20 if frame%101<7 else 0);m.byte(0x3f96,int(frame%173==172))
                    template=dict(flag=0,color=frame%16,x=frame*17%6144,y=frame*23%5888,start=0,finish=0,angle=frame*11%256,width=frame*7%256,speed=frame*13%65536-32768,age=0,active_age=frame%97-1,shrink_age=frame%157-1,target_width=0,padding=[0,0,0]);m.write(0x5a8c,record(template))
                    if frame%3==0:m.call(0x1a66e,cs_image_base=0x15270,far=False)
                    if frame%5==0:m.call(0x1a6ef if frame%2 else 0x1a74b,(frame//5%32,),cs_image_base=0x15270,far=False)
                    if frame%7==0:m.call(0x1a7a5,(frame//7%32,),cs_image_base=0x15270,far=False)
                    if frame%11==0:m.call(0x1a7ce,(frame//11%32,),cs_image_base=0x15270,far=False)
                    m.call(0x12bad,cs_image_base=0xae10,far=False,budget=1000000)
                    expected=m.read(0x578c,32*24)+m.read(0x5a8c,24)+m.read(0x36f3,1)+b''.join(events);prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                    if actual!=expected:
                        failure=Path(tempfile.mkdtemp(prefix='th05-lasers-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                        raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                    trace.update(expected);total+=1;compared+=len(expected)
                print('TH05激光',series+1,'/8组，',total,'帧一致',flush=True)
            assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_lasers.lua',ROOT/'tools/official-six/check_th05_vm.py',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_lasers.lua',ROOT/'mod/GAME/original/pc98/th05_bullets.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',a.repo/'src/main/bullet/laser_control.cpp',a.repo/'src/main/bullet/laser_update.cpp',a.repo/'src/main/bullet/laser_render_hit.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=total,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际原MAIN激光生成、固定/手动生长/停止、更新和原离散命中函数；完整32×24字节池、模板及命中/音效请求。覆盖BYTE宽度有符号收缩、WORD年龄与距离、清弹只衰减shootout、先增长后生效、原12像素方框按16像素步进命中。原矢量、速度修正直接执行，音频为明确服务；未含激光多边形绘制或原生游戏验收。')
    (ROOT/'tools/official-six/verification-th05-lasers.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN激光通过',total,'帧')
if __name__=='__main__':main()
