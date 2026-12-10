#!/usr/bin/env python3
"""原MAIN小玉上下半ASM：比较被覆盖缓存与每条实际显存掩码写入。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_MEM_WRITE
from unicorn.x86_const import UC_X86_REG_ES,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0;writes=0
    def write(u,access,address,size,value,user):events.append(w(address-0xa8000,size,value))
    m.hooks.append(m.u.hook_add(UC_HOOK_MEM_WRITE,write,None,0xa8000,0xb7fff))
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_pellets.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for case in range(3712):
            count=1 if case<3200 else (case-3200)%181
            rows=[(case%8+(case*23//8)%50*8,case//8%400)]if case<3200 else [((i*43+case*7)%392+16,(case*71+i*17)%400)for i in range(count)]
            events.clear();m.word(0x3f9c,count);m.write(0x912a,b''.join(w(*r)for r in rows));m.u.reg_write(UC_X86_REG_ES,0xa800);m.u.reg_write(UC_X86_REG_EFLAGS,2)
            m.call(0xc322,cs_image_base=0xae10,far=False);first=m.read(0x912a,count*4);m.call(0xc3b4,cs_image_base=0xae10,far=False);expected=first+m.read(0x912a,count*4)+b''.join(events)
            prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
            if actual!=expected:
                folder=Path(tempfile.mkdtemp(prefix='th05-pellets-mismatch-'));(folder/'expected.bin').write_bytes(expected);(folder/'actual.bin').write_bytes(actual);raise ValueError(dict(case=case,count=count,first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),length=(len(actual),len(expected)),failure=str(folder)))
            trace.update(expected);compared+=len(expected);writes+=len(events)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_pellets.lua',ROOT/'tools/official-six/export_th05_pellets.py',ROOT/'mod/GAME/original/pc98/th05_pellets.lua',ROOT/'mod/GAME/original/pc98/th05_pellet_masks.lua',a.repo/'src/main/bullet/pellet_render.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=3712,kernel_calls=7424,vram_mask_writes=writes,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN上下半完整ASM，覆盖8种像素移位×400行、两次跨页卷回、0至180槽与左右掩码空字节分支，比较原坐标被覆盖为显存/掩码地址的全部缓存及有序byte/word显存写入。保留底部首行重复的五次写入；此为GRCG掩码输入对照，尚非原生最终彩色像素验收。')
    (ROOT/'tools/official-six/verification-th05-pellets.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN小玉通过',3712,'组',writes,'次显存写入')
if __name__=='__main__':main()
