#!/usr/bin/env python3
"""TH02原hittest.asm在16位CPU内执行，核对伤害、38槽、副作用和火花调用。"""
import argparse,hashlib,json,random,re,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_SP
from check_th02_math import assemble,machine,begin
ROOT=Path(__file__).resolve().parents[2]
SHOTS=0x1000;GLOBALS=0x2100
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);a=p.parse_args()
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head.startswith('b54e333')
    source=a.repo/'src/main/hittest.asm';body=source.read_text();body=body[body.index('@SHOTS_HITTEST$QIIII\tproc near'):body.index('@SHOTS_HITTEST$QIIII\tendp')]
    body=body[body.index('\n')+1:];body='\n'.join(line.split(';')[0]for line in body.splitlines());body=body.replace('@@left','local_left')
    body=re.sub(r'\b([0-9][0-9a-f]*)h\b',r'0x\1',body,flags=re.I)
    sizes={}
    def local(m):sizes[m[1]]=m[2];return '.equ '+m[1]+','+m[3]
    body=re.sub(r'(?m)^\s*(\w+)\s*=\s*(word|byte) ptr\s+([^\n]+)',local,body)
    for name,size in sizes.items():body=body.replace('[bp+'+name+']',size+' ptr [bp+'+name+']')
    labels={'_shots':SHOTS,'_SHOT_DAMAGE':0x2000,'_OPTION_SHOT_DAMAGE':0x2014,'_SHOT_DAMAGE_BIG':0x2028,
        '_shot_level':GLOBALS,'_page_back':GLOBALS+1,'_bombing':GLOBALS+2,'_stage_frame':GLOBALS+4,'_score_delta':GLOBALS+8,'_byte_1EB88':GLOBALS+12}
    # LLVM对无类型call选择32位，须显式编码16位近调用，和下面的16位RET配套。
    body=re.sub(r'call\s+@SPARKS_ADD\$QIUIIII','.byte 232\n.word spark_stub - . - 2',body)
    body=body.replace('offset _shots','_shots');body=re.sub(r'\bshort\s+','',body)
    for name in('_SHOT_DAMAGE','_OPTION_SHOT_DAMAGE','_SHOT_DAMAGE_BIG'):body=re.sub(r'\b'+name+r'\[bx\]','word ptr [bx+'+name+']',body)
    for name in('_shot_level','_page_back','_bombing','_byte_1EB88'):
        body=re.sub(r'(?<![\w\[])'+re.escape(name)+r'\b','byte ptr ['+name+']',body)
    body=body.replace('byte ptr byte ptr','byte ptr').replace('word ptr _score_delta','word ptr [_score_delta]')
    body=body.replace('byte ptr _stage_frame','byte ptr [_stage_frame]')
    body=re.sub(r'(?m)^\s*retn\s+8\s*$','.byte 194,8,0',body)
    prefix='\n'.join('.equ '+name+','+str(n)for name,n in labels.items())+'\n'
    rng=random.Random(20261210);requests=[];want=bytearray();seen=set();sparks=[]
    with tempfile.TemporaryDirectory(prefix='th02-hittest-oracle-')as raw:
        tmp=Path(raw);code=assemble(tmp,'hittest',prefix+body+'\n.org 0x1000\nspark_stub:\n.byte 194,10,0\n')
        u=machine(code,0x3000)
        def spark_hook(cpu,address,size,user):
            if address==0x11000:
                args=struct.unpack('<5H',cpu.mem_read(0x20000+cpu.reg_read(UC_X86_REG_SP)+2,10));sparks.append(tuple(reversed(args)))
        u.hook_add(UC_HOOK_CODE,spark_hook,begin=0x11000,end=0x11000)
        u.mem_write(0x32000,struct.pack('<30H',5,5,4,4,3,3,3,2,2,1,2,2,2,2,2,1,1,1,1,1,0,0,8,8,7,7,6,5,4,3))
        for level in range(10):
            for page in range(2):
                for case in range(512):
                    left,top=rng.randrange(-32,420),rng.randrange(-32,400);width,height=rng.choice((0,16,32,64,384)),rng.choice((0,16,32,96,368))
                    frame=case*31;bombing=case%3==0;mask=(0,1,3,7,255)[case%5];score=rng.choice((0,65530,65535,65536,4294967295))
                    pool=bytearray()
                    for slot in range(38):
                        flag,age=rng.randrange(3),rng.randrange(7);patnum=rng.choice((48,49,50,52,119,120,124,125));option=rng.randrange(2)
                        if case%8==0:flag,age=1,option
                        points=[rng.randrange(-32768,32768)for _ in range(4)]
                        points[page*2],points[page*2+1]=(left+rng.randrange(-8,width+9))*16,(top+rng.randrange(-8,height+9))*16
                        points=[(n+32768)%65536-32768 for n in points]
                        pool.extend(struct.pack('<BB6hBB',flag,age,*points,rng.randrange(-32768,32768),rng.randrange(-32768,32768),patnum,option))
                    globals=struct.pack('<BBBBIIB',level,page,bombing,0,frame,score,mask);parameters=struct.pack('<4h',left,top,width,height)
                    requests.append(parameters+globals+pool);u.mem_write(0x30000+SHOTS,bytes(pool));u.mem_write(0x30000+GLOBALS,globals);sparks.clear()
                    damage=begin(u,(height,width,top,left),10000);seen.add(damage)
                    want.extend(struct.pack('<HIH',damage,struct.unpack('<I',u.mem_read(0x30000+GLOBALS+8,4))[0],len(sparks)))
                    want.extend(u.mem_read(0x30000+SHOTS,len(pool)))
                    for spark in sparks:want.extend(struct.pack('<5H',*spark))
        request_file=tmp/'request.bin';request_file.write_bytes(b''.join(requests));actual_file=tmp/'actual.bin'
        subprocess.run(['luajit','tools/official-six/check_th02_hittest.lua',str(request_file),str(actual_file)],cwd=ROOT,check=True)
        actual=actual_file.read_bytes()
        if actual!=want:
            at=next((i for i,(x,y)in enumerate(zip(actual,want))if x!=y),min(len(actual),len(want)))
            directory=Path(tempfile.mkdtemp(prefix='th02-hittest-mismatch-'));(directory/'actual.bin').write_bytes(actual);(directory/'expected.bin').write_bytes(want);(directory/'request.bin').write_bytes(request_file.read_bytes())
            raise ValueError(dict(offset=at,actual=actual[at:at+16].hex(),expected=want[at:at+16].hex(),lengths=(len(actual),len(want)),directory=str(directory)))
    files=[source,Path(__file__),ROOT/'tools/official-six/check_th02_hittest.lua',ROOT/'mod/GAME/original/pc98/th02_shots.lua']
    report=dict(passed=True,upstream_commit=head,cases=len(requests),compared_bytes=len(want),distinct_damage=len(seen),trace_sha256=hashlib.sha256(want).hexdigest(),assembled_code_sha256=hashlib.sha256(code).hexdigest(),
        sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原hittest.asm重装为16位近调用测试框架并由Unicorn实际执行。仅将原far火花服务替换为近调用记录边界；原35槽扫描、主弹与选项弹不同的右边界、算术移位、年龄/位置修改、Bomb掩码和score_delta低WORD加法均直接执行。覆盖十等级、双页、随机全部38槽状态及边界；不代表完整MAIN或火花实体执行。')
    (ROOT/'tools/official-six/verification-th02-hittest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原ASM命中通过',len(requests),'组',len(want),'字节')
if __name__=='__main__':main()
