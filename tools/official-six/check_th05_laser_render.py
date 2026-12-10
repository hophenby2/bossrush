#!/usr/bin/env python3
"""直接执行原MAIN激光多边形裁切与完整绘制函数，验证绘制拥有的回收。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0;polygons=0
    def poly(q):
        nonlocal polygons
        count,offset,segment=q;assert 0<count<=8;events.append(b'p'+w(count)+bytes(m.u.mem_read(segment*16+offset,count*4)));polygons+=1
    m.service(0x18b4,poly,6);m.service(0xc204,lambda q:events.append(b'c'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False);m.service(0x100e,lambda q:events.append(b'f'+w(*reversed(q))),6);m.service(0x1716,lambda q:events.append(b'l'+w(*reversed(q))),8)
    def clip(left,right,top,bottom):
        for at,value in((0x36c,left),(0x370,right),(0x372,top),(0x376,bottom)):m.word(at,value)
    def compare(process,expected,kind,test):
        nonlocal compared
        prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
        if actual!=expected:
            failure=Path(tempfile.mkdtemp(prefix='th05-laser-render-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
            raise ValueError(dict(kind=kind,test=test,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
        trace.update(expected);compared+=len(expected)
    for kind,total in(('--rays',4096),('--render',2048)):
        process=subprocess.Popen(['luajit','tools/official-six/check_th05_laser_render.lua',kind],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
        try:
            m.write(0x36fe,bytes(4));m.write(0xc0a6,bytes(4));clip(32,415,16,383)
            for test in range(total):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2)
                if kind=='--rays':
                    m.write(0x5a8e,w(test*337-32768,test*419-32768,(-256,0,256,8800)[test//8%4],(-128,32,256,8800,13000)[test//32%5])+bytes((test%256,(0,1,2,3,6,8,31,255)[test%8])))
                    m.call(0xd626,(0x5a8e,),cs_image_base=0xae10,far=False);expected=bytes((m.u.reg_read(UC_X86_REG_AX),))+b''.join(events)
                else:
                    clip(*( (32,415,16,383)if test%2==0 else(0,639,0,399)))
                    for i in range(32):m.write(0x578c+i*24,bytes(((test+i)%8,i%16))+w(test*137+i*719-1024,test*173+i*997-1024,(-256,0,256,8800)[(test+i)%4],(-128,32,256,8800,13000)[(test//7+i)%5])+bytes(((test*13+i*31)%256,(0,1,2,3,4,5,6,8,15,27,255)[(test+i)%11]))+w(i*7,i*17,i*23,i*29)+bytes((i*11%256,i*3%256,i*5%256,i*7%256)))
                    m.call(0x12ce5,cs_image_base=0xae10,far=False,budget=1000000);expected=m.read(0x578c,32*24)+m.read(0x36fe,4)+m.read(0xc0a6,4)+b''.join(events)
                compare(process,expected,kind,test)
            assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode();print('TH05激光绘制',kind,total,'组通过',flush=True)
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_laser_render.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('lasers','polygon','math')),a.repo/'src/main/bullet/laser_render.cpp',a.repo/'src/main/bullet/laser_render_hit.asm',Path('/Users/happyelements/origin/workspace/tools/ReC98-native-six/libs/master.lib/grc_clip_polygon_n.asm')]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,ray_cases=4096,render_cases=2048,polygon_requests=polygons,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN实际私有激光四角构造、master.lib原上下反向/左右正向裁切与完整32槽绘制函数。比较内外射线、离屏回收flag、宽度恢复、BYTE半径、退散双线、共享绘制点/线终点以及颜色/填圆/线/裁切后多边形有序请求。含完整WORD坐标、原带符号IDIV和两种裁切矩形；最终GRCG像素写入为明确服务边界，不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-laser-render.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN激光绘制通过')
if __name__=='__main__':main()
