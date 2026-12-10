#!/usr/bin/env python3
"""执行固定TH05 MAIN的原敌机VM、极坐标、IATAN2及随机环，不重写其机器码。"""
import argparse,hashlib,json,random,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UcError,UC_ERR_EXCEPTION
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
FIELDS=[('flag','B'),('age','B'),*[(k,'h')for k in('x','y','px','py','vx','vy','hp','score','script','ip')],*[(k,'B')for k in('speed','pattern','instruction_frame','loop','angle','angle_delta','animation_cels','frames_per_cel','animation_cel','clip','item','damaged','can_be_damaged','autofire','player_collision','left_half','autofire_frame','autofire_interval')]]
BULLET=[('spawn_type','B'),('pattern','B'),('x','h'),('y','h'),*[(k,'B')for k in('group','special_motion','spread','spread_delta','stack','stack_delta','angle','speed')]]
def encode(fields,values):return b''.join(struct.pack('<'+kind,((values[k]+32768)%65536-32768)if kind=='h'else values[k]%256)for k,kind in fields)
def lua(x):
    if isinstance(x,bool):return'true'if x else'false'
    if isinstance(x,dict):return'{'+','.join('['+lua(k)+']='+lua(v)for k,v in x.items())+'}'
    if isinstance(x,list):return'{'+','.join(map(lua,x))+'}'
    if isinstance(x,str):return json.dumps(x,ensure_ascii=False)
    return str(x)
def initial(q,script):
    e=dict(flag=3,age=0,x=q['x'],y=q['y'],px=0,py=0,vx=0,vy=0,hp=0,score=0,script=script,ip=0,speed=0,pattern=0,instruction_frame=0,loop=0,angle=0,angle_delta=0,animation_cels=1,frames_per_cel=4,animation_cel=0,clip=0,item=0,damaged=0,can_be_damaged=0,autofire=0,player_collision=0,left_half=int(q['x']<3072),autofire_frame=0,autofire_interval=128)
    e.update(q['entity']);b=dict(spawn_type=0,pattern=0,x=0,y=0,group=15,special_motion=0,spread=0,spread_delta=0,stack=0,stack_delta=0,angle=0,speed=42);b.update(q['bullet'])
    return encode(FIELDS,e)+encode(BULLET,b)+struct.pack('<BBHB5B',q['entity'].get('subtype',0),0,0,0,0,0,0,0,0)
def math_check(main,tmp):
    m=Machine(main);pairs=[(x,y)for x in(-32768,-32767,-4096,-256,-1,0,1,255,256,4096,32767)for y in(-32768,-32767,-4096,-256,-1,0,1,255,256,4096,32767)]
    rng=random.Random(20261210);pairs +=[(rng.randrange(-32768,32768),rng.randrange(-32768,32768))for _ in range(8192)]
    requests=[];expected=bytearray();faults=0
    for x,y in pairs:
        requests.append(f'angle {x} {y}')
        try:m.call(0x1f3a,(y,x));n=m.u.reg_read(UC_X86_REG_AX);assert n<256;expected.extend((1,n))
        except UcError as error:assert error.errno==UC_ERR_EXCEPTION;expected.extend((0,0));faults+=1;m=Machine(main)
    radii=(-32768,-32767,-4096,-256,-1,0,1,255,256,4096,32767)
    for angle in range(256):
        for length in radii:
            requests.append(f'polar {angle} {length}');m.call(0x152da,(0x8000,angle,length),cs_image_base=0x15270,far=False);expected.extend(m.read(0x8000,4))
    for cursor in range(256):
        requests.append(f'random {cursor} 512');m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,cursor)
        for i in range(512):m.call(0x1529c,cs_image_base=0x15270,far=False);expected.extend(struct.pack('<H',m.u.reg_read(UC_X86_REG_AX))+m.read(0x3626,2))
    request=tmp/'math.txt';request.write_text('\n'.join(requests)+'\n')
    code="local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi');local function w(n)local q=ffi.new('uint16_t[1]',n%65536);io.write(ffi.string(q,2))end;for line in io.lines(arg[1])do local k,a,b=line:match('^(%a+) (%-?%d+) (%-?%d+)$');a,b=tonumber(a),tonumber(b);if k=='angle'then local ok,n=pcall(M.angle,0,0,a,b);io.write(string.char(ok and 1 or 0,ok and n or 0))elseif k=='polar'then local x,y=M.polar(a,b);w(x);w(y)else local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local r=M.random(bytes,a);for i=1,b do w(r:next16());w(r.cursor)end end end"
    probe=tmp/'math.lua';probe.write_text(code);actual=subprocess.check_output(['luajit',str(probe),str(request)],cwd=ROOT)
    assert actual==expected,('TH05原数学不符',next((i for i,(a,b)in enumerate(zip(actual,expected))if a!=b),None))
    tables="local d=dofile('mod/GAME/original/2/motion_tables.lua');local ffi=require('ffi');for _,n in ipairs(d.sine)do local q=ffi.new('int16_t[1]',n);io.write(ffi.string(q,2))end;for _,n in ipairs(d.atan)do io.write(string.char(n))end"
    table_bytes=subprocess.check_output(['luajit','-e',tables],cwd=ROOT);assert table_bytes==m.read(0x41c,640)+m.read(0x25e,256)
    print('TH05原MAIN数学通过',len(pairs),'角度、',256*len(radii),'矢量、',256*512,'随机读',flush=True)
    return dict(angles=len(pairs),divide_faults=faults,vectors=256*len(radii),random_reads=256*512,compared_bytes=len(expected)+len(table_bytes),trace_sha256=hashlib.sha256(expected+table_bytes).hexdigest())
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);p.add_argument('--frames',type=int,default=600);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    cases=[]
    def case(code,variant):
        return dict(code=code,frames=16,x=(128 if variant%2==0 else 6200),y=1024,player_x=3072,player_y=5120,rank=variant%5,perf=(0,16,32,48,64,128,255,33)[variant%8],scroll=variant*7-16,cursor=(254+variant)%256,gone=65534,entity=dict(speed=(0,32,128,255)[variant%4],angle=variant*37%256,angle_delta=variant*53%256,subtype=variant%3,clip=variant%2*17),bullet=dict(x=-123,y=321,angle=253,speed=255))
    lengths={1:[29,0xe1,0xff,0x12,0x80],2:[32,51,3],3:[3],4:[61,3],5:[23,63,245,3],6:[23,63,245,255,128,3],7:[255,128,3],8:[255,128,3],9:[3],10:[3],11:[213,91,128,3],12:[213,91,128,3],13:[61,98],14:[255],15:[255],18:[6,129,250,100,31],19:[7],20:[255,128,254,127],21:[255],22:[255],24:[37],25:[255],26:[2],27:[143],28:[255],31:[255],32:[11,243],33:[21,254],37:[11,19],38:[3],39:[90],44:[255,127,0,128],45:[255,127,0,128],46:[250],47:[37,255],48:[37,255],49:[255],52:[2,2],56:[37],58:[37]}
    for op in range(59):
        for variant in range(8):
            code=[op,*lengths.get(op,[]),9,0,0]
            if op in(50,51):code=[9,0,op,2,3,0]
            elif op==53:code=[9,0,53,2]
            q=case(code,variant)
            if op==52:q['code']=[52,2,2,9,0,9,0,0]
            cases.append(q)
    with tempfile.TemporaryDirectory(prefix='th05-vm-original-')as raw:
        tmp=Path(raw);math_result=math_check(a.main,tmp)
        subprocess.run(['luajit','tools/official-six/check_th05_stage.lua','--export',str(tmp)],cwd=ROOT,check=True)
        stages={}
        for stage in range(7):
            data=(tmp/f'ST{stage:02}.STD').read_bytes()[2:];at=0
            for _ in range(3):at=data.index(b'\0',at)+1
            for _ in range(2):at+=data[at]+1
            count=data[at];at+=1;pointers=[]
            for script in range(count):length=data[at];at+=1;pointers.append(at);at+=length
            stages[stage]=(data,pointers);at+=1;subtypes={i:set()for i in range(count)}
            while struct.unpack_from('<H',data,at)[0]:
                spawn_count=data[at+2];at+=3
                for _ in range(spawn_count):subtypes[data[at]].add(data[at+6]);at+=8
            for script in range(count):
                for rank in range(5):
                    for side in range(2):
                        q=case([],rank*2+side);q.update(stage=stage+1,script=script,rank=rank,x=1024 if side==0 else 5120,y=1024,frames=a.frames,perf=16 if side==0 else 48)
                        for subtype in sorted(subtypes[script]):
                            actual=dict(q);actual['entity']=dict(q['entity']);actual['entity'].update(clip=0,speed=0,angle=0,angle_delta=0,subtype=subtype);cases.append(actual)
        requests=tmp/'cases.lua';requests.write_text('return '+lua(cases)+'\n');m=Machine(a.main);events=[]
        m.service(0x14ce2,lambda q:events.append('s'+format(q[0],'04x')),2)
        # 私有近回调哨兵只替代明确的难度修正和三种发射服务；原VM/运动/瞄准/随机函数照常执行。
        for slot in range(3):m.service(0x15270+0xe100+slot*16,lambda q,slot=slot:events.append('b'+str(slot)+m.read(0x577e,14).hex()),0,far=False)
        m.service(0x15270+0xe000,lambda q:None,0,far=False)
        m.word(0x41de,0xe000)
        for slot in range(3):m.word(0xf4c+slot*2,0xe100+slot*16)
        trace=hashlib.sha256();frames=0;compared=0
        process=subprocess.Popen(['luajit','tools/official-six/check_th05_vm.lua',str(requests)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
        try:
            for id,q in enumerate(cases,1):
                data,pointers=stages[q['stage']-1]if'stage'in q else(bytes(q['code']),[0]);script=pointers[q['script']]if'stage'in q else 0
                entity=initial(q,script);assert len(entity)==64;m.write(0x8000,entity);m.word(0x3f92,0x8000);m.word(0xf52,0x5000);m.u.mem_write(0x50000,data)
                m.word(0x36d2,q['player_x']);m.word(0x36d4,q['player_y']);m.word(0x3518,q['scroll']);m.word(0x14a4,q['gone']);m.byte(0x576f,q['rank']);m.byte(0x5770,q['perf'])
                m.write(0x3526,bytes((i*73+19)%256 for i in range(256)));m.word(0x3626,q['cursor']);m.word(0x3524,0);m.write(0x577e,entity[40:54])
                for frame in range(q['frames']):
                    if m.read(0x8000,1)==b'\2':break
                    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2)
                    try:m.call(0x153f4,cs_image_base=0x15270,far=False,budget=100000)
                    except Exception as error:raise RuntimeError(dict(case=id,request=q,frame=frame,entity=m.read(0x8000,64).hex()))from error
                    removed=m.u.reg_read(UC_X86_REG_AX)&255
                    state=m.read(0x8000,64)+m.read(0x14a4,2)+m.read(0x3626,2)+m.read(0x3524,2)+m.read(0x577e,14)+bytes((removed,))
                    expected=f'{id} {frame} {state.hex()} '+','.join(events);actual=process.stdout.readline().rstrip('\n')
                    assert actual==expected,dict(case=id,request=q,frame=frame,expected=expected,actual=actual)
                    trace.update((expected+'\n').encode());frames+=1;compared+=len(state)+sum(len(e)//2 for e in events)
                if id%100==0:print('TH05 VM',id,'/',len(cases),'组，',frames,'帧一致',flush=True)
            assert not process.stdout.readline();assert process.wait()==0,process.stderr.read()
        finally:
            if process.poll()is None:process.terminate();process.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_vm.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_vm.lua',ROOT/'mod/GAME/original/pc98/th05_math.lua',ROOT/'mod/GAME/original/2/motion_tables.lua',a.repo/'src/main/enemy/script.asm',a.repo/'probes/units/enemy_vm_bindings.asm']
    report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=len(cases),frames=frames,compared_bytes=compared,math=math_result,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际日文MAIN敌机VM59项分派，完整64字节实体、共享模板、游标、移除返回值及有序音效/三槽发射。覆盖每项8组定向输入及七关全部脚本×五难度×两出生位置，每条实际脚本至多'+str(a.frames)+'帧。原运动/矢量/IATAN2/随机环直接执行；难度调节为显式空服务，发弹/音频仅记录请求。数学另对照原MAIN含除法异常及完整三角/反正切表。不代表TH05完整游戏或原生验收。')
    (ROOT/'tools/official-six/verification-th05-vm.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN VM通过',len(cases),'组、',frames,'帧',flush=True)
if __name__=='__main__':main()
