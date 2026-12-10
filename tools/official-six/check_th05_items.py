#!/usr/bin/env python3
"""原MAIN 40道具、奖励、八水花、绘制/失效请求的完整逐帧对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();frames=0;compared=0;init_value=[0]
    m.service(0x23c6,lambda q:m.u.reg_write(UC_X86_REG_AX,init_value[0]),0)
    m.service(0x14ce2,lambda q:events.append(b'e'+w(q[0])),2)
    for addr,tag,field,size in ((0xd1cd,b'h',0x36f6,1),(0xd035,b'l',0x4ad4,1),(0xd0e9,b'b',0x4ad5,1),(0xd1a2,b'i',0x1e7e,2)):
        m.service(addr,lambda q,tag=tag,field=field,size=size:events.append(tag+w(int.from_bytes(m.read(field,size),'little'))),0)
    for addr,yellow in ((0x16e28,1),(0x16e42,0)):
        m.service(addr,lambda q,yellow=yellow:events.append(b'n'+bytes((yellow,m.read(0x18aa,1)[0]))+w(*reversed(q))),6,far=False)
    m.service(0xc204,lambda q:events.append(b'c'+bytes((m.u.reg_read(UC_X86_REG_AX)>>8,))),0,far=False)
    m.service(0xe152,lambda q:events.append(b'd'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX))),0,far=False)
    m.service(0xc07c,lambda q:events.append(b'r'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX),q[0])),2,far=False)
    m.service(0xbad2,lambda q:events.append(b't'+w(*q,*struct.unpack('<HH',m.read(0x3502,4)))),4,far=False)
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_items.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for series in range(8):
            m.byte(0x36f0,(0,127,128,119,6,128,128,128)[series]);m.byte(0x36f1,0);m.word(0x1e78,0);m.byte(0x4ad4,(1,98,99,255)[series%4]);m.byte(0x4ad5,3)
            m.write(0x1e7a,w(65530,65531,99,65530,65529));m.byte(0x36f5,254);m.byte(0x1e02,30);m.byte(0x1372,series%2);m.byte(0x1e84,1);m.byte(0x36f6,series*19);m.write(0x3712,struct.pack('<I',4294901760));m.byte(0x5770,(32,32,44,48,32)[series%5]);m.byte(0x5772,(16,24,44,48,32)[series%5]);m.byte(0x5771,(32,40,54,58,36)[series%5]);m.byte(0x18aa,1);m.word(0xc652,12345);m.byte(0x3f97,0);m.byte(0x4abd,0);m.word(0x4ac0,0x1234);m.write(0x36fe,bytes(4))
            for i in range(40):
                m.write(0xb084+i*20,bytes((0 if series%2==0 else i%3,i*3%256))+w(i*139-128,i*151-128,i*23,i*29,i-20,-48)+bytes((i%7,i*7%256))+w(36+i%7,i%2))
            init_value[0]=series*47;m.call(0x1cc0e,cs_image_base=0x15270);m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,254)
            for frame in range(1024):
                events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);px,py=frame*29%6144,frame*37%5888;m.byte(0x36f4,32 if frame%53<8 else 0);m.byte(0x1e84,int(frame%113<31));m.byte(0x351a,frame//37%2);m.word(0x3516,frame%400)
                if frame%19==0:
                    item=0xb084+frame%40*20
                    if m.read(item,1)==b'\1':px,py=struct.unpack('<hh',m.read(item+2,4))
                m.write(0x36d2,w(px,py));kind=255 if frame%9==7 else frame%7;m.call(0x1cc2b,(frame*67%6400-128,frame*71%6144-128,kind),cs_image_base=0x15270,far=False)
                if frame%127==0:m.call(0x1ccd0,cs_image_base=0x15270)
                if frame%17==0:
                    item=0xb084+39*20;m.byte(item+14,frame//17%7);m.write(item+2,w(frame*23%6144,frame*31%5888));m.byte(0x36f0,(127,118,128,6)[frame//17%4]);m.word(0x1e78,frame//17%43);m.byte(0x36f6,(0,127,128)[frame//17%3]);m.call(0x1cdfb,(item,),cs_image_base=0x15270,far=False)
                m.call(0x1d0ad,cs_image_base=0x15270)
                if frame%4==0:m.call(0x138e4,cs_image_base=0xae10,far=False)
                m.call(0xc1ac,cs_image_base=0xae10,far=False)
                expected=m.read(0xb084,800)+m.read(0x372c,80)+m.read(0x3786,1)+m.read(0xc654,1)+m.read(0x1e02,1)+m.read(0x1372,1)+m.read(0x36f5,2)+m.read(0x36f0,2)+m.read(0x4ad4,2)+m.read(0x5770,1)+m.read(0x1e84,1)+m.read(0x18aa,1)+m.read(0x3f97,1)+m.read(0x4abd,1)+m.read(0x1e78,12)+m.read(0xc650,2)+m.read(0x4ac0,2)+m.read(0x3626,2)+m.read(0x36fe,4)+m.read(0x3502,4)+m.read(0x3712,4)+b''.join(events)
                prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                if actual!=expected:
                    failure=Path(tempfile.mkdtemp(prefix='th05-items-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                    raise ValueError(dict(series=series,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                trace.update(expected);frames+=1;compared+=len(expected)
            print('TH05道具',series+1,'/8组，累计',frames,'帧一致',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_items.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',*(ROOT/('mod/GAME/original/pc98/th05_'+n+'.lua')for n in ('items','math','playperf','shots')),*(a.repo/('src/main/item/'+n)for n in ('family.cpp','initialization.cpp','spawn.cpp','extend.cpp','collect.cpp','update.cpp','splash.cpp','reward_tables.cpp','miss_velocity_data.cpp','enemy_drop_data.cpp','render.cpp','splash_render.cpp','invalidate.cpp'))]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=8,frames=frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN完整40道具、初始化、自动掉落/死亡五道具、七类奖励、梦值/加命/得点计数、8水花及更新。比较所有物理记录、全局计数、随机环游标、实际射击等级/表现值、HUD/声音/点数/绘制/失效请求；保留最后8道具不失效、奖励表相邻读取、拾取使用钳位前Y和BYTE计数回卷。初始化IRand返回值、最终HUD/声音/点数/点/精灵/图块绘制为明确服务边界；不是TH05完整原生关卡验收。')
    (ROOT/'tools/official-six/verification-th05-items.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN道具通过',frames,'帧')
if __name__=='__main__':main()
