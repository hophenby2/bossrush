#!/usr/bin/env python3
"""四机体10火力等级完整原MAIN武器函数和运动：160组、180帧实际周期。"""
import argparse,hashlib,json,re,struct,subprocess,tempfile
from pathlib import Path
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*n):return struct.pack('<'+'H'*len(n),*[v%65536 for v in n])
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    bindings=a.repo/'probes/units/shot_tables_bindings.asm';symbols={name:int(offset,16)+0xae10 for offset,name in re.findall(r'org\s+0?([0-9a-f]+)h\s*\n([^\s]+) label near',bindings.read_text(),re.I)}
    entries=[]
    for name in('REIMU','MARISA','MIMA','YUUKA'):entries.append([symbols['@SHOT_L0$QV'],symbols['@SHOT_L1$QV'],*[symbols[f'SHOT_{name}_L{level}']for level in range(2,10)]])
    m=Machine(a.main);events=[];m.service(0x14ce2,lambda q:events.append(w(q[0])),2);assert m.read(0x18ac,18)==w(6,12,16,24,32,48,72,96,128)
    trace=hashlib.sha256();frames=0;compared=0
    process=subprocess.Popen(['luajit','tools/official-six/check_th05_weapons.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    try:
        for character in range(4):
            for level,entry in enumerate(entries[character]):
                for variant in range(4):
                    pool=b''
                    for i in range(68):pool+=bytes((0 if variant==0 else i%3,i*7%256))+w(i*53,i*71,i*13,i*17,i-32,32-i)+bytes((i*3%256,i%5,i*19%256,i*13%256))
                    m.write(0xba8e,pool);m.write(0xbf56,bytes(24*14));m.word(0x4200,0xba8e+63*18);m.byte(0x4202,17);m.write(0x3526,bytes((i*73+variant*29+19)%256 for i in range(256)));m.word(0x3626,variant*79%256)
                    for frame in range(180):
                        events.clear();px,py=(frame*29+variant*919)%6400-128,(frame*37+variant*1301)%6144-128;m.word(0x36d2,px);m.word(0x36d4,py);m.byte(0x36f2,18-frame%18)
                        m.call(entry,cs_image_base=0xae10,far=False,budget=100000);m.word(0x3f8a,-15984 if variant%2==0 else px);m.word(0x3f8c,py);m.call(0x133db,cs_image_base=0xae10,far=False)
                        count=struct.unpack('<H',m.read(0xc648,2))[0];assert count<=64
                        expected=m.read(0xba8e,68*18)+m.read(0x4200,3)+m.read(0x3626,2)+w(count)+m.read(0xc4c8,count*6)+b''.join(events)
                        prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();length=struct.unpack('<I',prefix)[0];actual=process.stdout.read(length)
                        if actual!=expected:
                            failure=Path(tempfile.mkdtemp(prefix='th05-weapons-mismatch-'));(failure/'expected.bin').write_bytes(expected);(failure/'actual.bin').write_bytes(actual)
                            raise ValueError(dict(character=character,level=level,variant=variant,frame=frame,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),failure=str(failure)))
                        trace.update(expected);frames+=1;compared+=len(expected)
                print('TH05武器',character,level,'通过，累计',frames,'帧',flush=True)
        assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
    finally:
        if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_weapons.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_weapons.lua',ROOT/'mod/GAME/original/pc98/th05_shots.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',bindings,*[a.repo/f'src/main/player/{name}.cpp'for name in('common','reimu','marisa','mima','yuuka','shot_update')]]
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,series=160,frames=frames,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际原MAIN四机体0..9级全部武器函数、原分配器/随机环/矢量数据和运动函数。每组合四种空/占用/旧记录及有无追踪目标，180帧即十轮原18帧周期。比较64射击槽及其后72字节、活弹缓存拥有前缀、游标与全部射击音效请求。包含魔理沙原L9迭代器不能访问的两项残留分支、魅魔被后续赋值覆盖的纵速度、幽香仅副武器周期和灵梦追踪弹；音频仅为请求。不含四种Bomb/图形或原生整关验收。')
    (ROOT/'tools/official-six/verification-th05-weapons.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN四机体武器通过',frames,'帧')
if __name__=='__main__':main()
