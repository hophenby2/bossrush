#!/usr/bin/env python3
"""原MAIN自机/射击/大玉云/小玉完整绘制及缓存副作用逐帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_MEM_WRITE,UC_HOOK_INSN
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_DX,UC_X86_REG_EFLAGS,UC_X86_INS_OUT
from th05_original_machine import Machine,MAIN_SHA
from check_th05_bullets import pack
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0;writes=0
    for address,tag in ((0xc07c,b't'),(0xbf62,b'T')):m.service(address,lambda q,tag=tag:events.append(tag+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),q[0])),2,far=False)
    m.service(0x2fe0,lambda q:events.append(b'r'+w(*reversed(q))),6);m.service(0xc1f8,lambda q:events.append(b'M'),0,far=False);m.service(0xc204,lambda q:events.append(b'C'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False)
    def white(q):assert q[:2]==(0xffc0,0);events.append(b'w'+w(*reversed(q[2:])))
    m.service(0x2e1a,white,10)
    m.hooks.append(m.u.hook_add(UC_HOOK_MEM_WRITE,lambda u,access,address,size,value,user:events.append(b'v'+w(address-0xa8000,size,value)),None,0xa8000,0xb7fff));m.hooks.append(m.u.hook_add(UC_HOOK_INSN,lambda u,port,size,value,user:events.append(b'X'+w(port,value)),None,1,0,UC_X86_INS_OUT))
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_draw.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            for i in range(400):
                e=dict(flag=(i+series)%3,age=(i*7+series*13)%256,x=(i*37+series*131)%6400-128,y=(i*53+series*197)%6144-128,px=0,py=0,vx=0,vy=0,group=0,unused=0,speed=0,angle=0,phase=4+(i+series)%16 if i<180 else (i+series)%24,movement=0,special=0,final_speed=0,timer_or_turns=0,delta_or_angle=0,pattern=(0,47,48,52,67,68,83,84,115,116,147,148,151,152)[(i+series)%14],origin_x=0,origin_y=0,distance=0);m.write(0x5f2a+i*32,pack(e))
            for i in range(68):m.write(0xba8e+i*18,bytes((1,(i*7+series*17)%256))+w(i*41,i*43,0,0,0,0)+bytes(((i*43+series*29)%256,0,10,0)))
            for i in range(24):m.write(0xbf56+i*14,bytes((i,(i*19+series*23)%256))+w(i*149%6144,i*173%5888,0,0,0,0))
            for frame in range(512):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.write(0x36d2,w((frame*37+series*179)%6144,(frame*53+series*241)%5888,0,0,frame%129-64,0));m.write(0x36e6,w((frame*37+series*179)%6144-24,(frame*53+series*241)%5888-12));m.byte(0x36ee,frame%67);m.byte(0x36f4,frame%41);m.byte(0x36f1,frame%10);m.byte(0x36f7,frame*11);m.word(0x36f8,frame*131+series*997);m.byte(0x5767,frame%4);m.byte(0x351a,frame%2);m.word(0x3516,frame*3%400);m.write(0x36fe,w(700,-900));m.byte(0x3f96,int(frame%13==0));m.byte(0x3f97,int(frame%17==0));m.word(0xc33e,frame%16)
                clouds=frame%181;m.word(0xc4a8,clouds);m.write(0xc340,b''.join(w(0x5f2a+i*32)for i in range(clouds)));count=frame%181;m.word(0x3f9c,count);m.write(0x912a,b''.join(w((i*43+frame*7)%392+16,(frame*71+i*17)%400)for i in range(count)))
                alive=frame%65;m.word(0xc648,alive);m.write(0xc4c8,b''.join(w(-15984 if i%7==0 else i*83%6144,i*107%5888,0xba8e+i*18)for i in range(alive)))
                m.call(0x13573,cs_image_base=0xae10,far=False);m.call(0xcd56,cs_image_base=0xae10,far=False);m.call(0x13185,cs_image_base=0xae10,far=False)
                expected=m.read(0x36fe,4)+m.read(0xc4a8,2)+m.read(0x912a,count*4)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
                if actual!=expected:
                    folder=Path(tempfile.mkdtemp(prefix='th05-draw-mismatch-'));(folder/'expected.bin').write_bytes(expected);(folder/'actual.bin').write_bytes(actual);raise ValueError(dict(series=series,frame=frame,first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),length=(len(actual),len(expected)),failure=str(folder)))
                trace.update(expected);compared+=len(expected);writes+=sum(e[:1]==b'v'for e in events)
            print('TH05普通绘制',series+1,'/8组一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_draw.lua',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('draw','pellets','pellet_masks','math','shots','player','bullets')),a.repo/'src/main/player/render.cpp',a.repo/'src/main/player/shot_render.cpp',a.repo/'src/main/bullet/render.cpp',a.repo/'src/main/bullet/pellet_render.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=4096,vram_mask_writes=writes,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN自机本体/无敌闪烁/options/死亡双圈、射击与24命中衰减、220大玉与蓝红云、180小玉/小玉云/消弹绘制；实际执行上下半ASM并比较每条显存掩码写入。比较共享drawpoint、原后减云计数-1、坐标覆盖缓存及全部精灵/模式/端口请求；精灵位图和GRCG最终彩色像素仍为服务边界，不是完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-draw.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN普通绘制通过4096帧')
if __name__=='__main__':main()
