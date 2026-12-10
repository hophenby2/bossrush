#!/usr/bin/env python3
"""master.lib原IATAN2/随机环ASM的16位执行对照，及原整数polar公式。"""
import argparse,hashlib,json,random,re,struct,subprocess,tempfile
from pathlib import Path
from unicorn import Uc,UcError,UC_ARCH_X86,UC_MODE_16,UC_ERR_EXCEPTION
from unicorn.x86_const import UC_X86_REG_CS,UC_X86_REG_DS,UC_X86_REG_SS,UC_X86_REG_SP,UC_X86_REG_AX,UC_X86_REG_IP
ROOT=Path(__file__).resolve().parents[2]
def section(path,name):
    b=path.read_bytes();assert b[:6]==b'\x7fELF\x01\x01';offset=struct.unpack_from('<I',b,32)[0];n,strings=struct.unpack_from('<HH',b,48)
    rows=[struct.unpack_from('<10I',b,offset+i*40)for i in range(n)];r=rows[strings];names=b[r[4]:r[4]+r[5]]
    r=next(r for r in rows if names[r[0]:].split(b'\0')[0].decode()==name);return b[r[4]:r[4]+r[5]]
def assemble(tmp,name,text):
    source=tmp/(name+'.s');source.write_text('.code16\n.intel_syntax noprefix\n'+text+'\n');obj=tmp/(name+'.o')
    subprocess.run(['clang','-target','i386-unknown-linux-gnu','-c',str(source),'-o',str(obj)],check=True)
    return section(obj,'.text')
def machine(code,ds):
    u=Uc(UC_ARCH_X86,UC_MODE_16)
    for address in(0x10000,0x20000,0x30000):u.mem_map(address,0x10000)
    u.mem_write(0x10000,code)
    for r,n in((UC_X86_REG_CS,0x1000),(UC_X86_REG_DS,ds),(UC_X86_REG_SS,0x2000)):u.reg_write(r,n)
    return u
def begin(u,words=(),budget=200):
    u.reg_write(UC_X86_REG_SP,0x8000);u.reg_write(UC_X86_REG_AX,0)
    u.mem_write(0x28000,struct.pack('<'+'H'*(len(words)+1),0x3000,*[n%65536 for n in words]))
    u.emu_start(0x10000,0x13000,count=budget)
    assert u.reg_read(UC_X86_REG_IP)==0x3000 and u.reg_read(UC_X86_REG_SP)==0x8002+len(words)*2,'16位探针未正常返回'
    return u.reg_read(UC_X86_REG_AX)
def asm_values(path,op):
    values=[]
    for line in path.read_text().splitlines():
        m=re.search(r'\b'+op+r'\s+([-\d,\s]+)',line)
        if m:values.extend(int(n)for n in m.group(1).split(','))
    return values
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--rec98',type=Path,required=True);a=p.parse_args()
    commit=subprocess.check_output(['git','-C',str(a.rec98),'rev-parse','HEAD'],text=True).strip();assert commit=='b6ba5b0a529edbb31efdf8c0e939263804f8ee47'
    lib=a.rec98/'libs/master.lib';atan_path=lib/'iatan2.asm';table_path=lib/'atan8[data].asm';sine_path=lib/'sin8[data].asm';ring_path=a.rec98/'th02/math/randring.inc'
    atan=atan_path.read_text();atan=atan[atan.index('func IATAN2'):atan.index('endfunc')]
    # 此框架使用近调用栈；明确写出16位CWD/RET，防止LLVM为旧MASM助记符选择32位返回。
    atan=atan.replace('func IATAN2','start:').replace('@@','.L').replace('MRETURN','pop BP\n.byte 194,4,0\n.balign 2').replace('EVEN','.balign 2')
    atan='\n'.join(line.split(';')[0]for line in atan.splitlines());atan=re.sub(r'(?im)^\s*cwd\s*$','.byte 153',atan)
    atan='.equ RETSIZE,1\n'+atan+'\nAtanTable8:\n.byte '+','.join(map(str,asm_values(table_path,'db')))
    ring=ring_path.read_text();bodies={}
    for kind,ret in(('next8','mov al, byte ptr [_randring+bx]'),('next16','mov ax, word ptr [_randring+bx]')):
        start=ring.index('@randring&instance&_'+kind+'$qv proc near');body=ring[start:ring.index('endp',start)]
        body=body[body.index('\n')+1:body.rfind('@randring')]
        body=re.sub(r'mov\s+bl,\s*_randring_p','mov bl, byte ptr [_randring_p]',body,flags=re.I)
        body=re.sub(r'inc\s+_randring_p','inc byte ptr [_randring_p]',body,flags=re.I)
        body=re.sub(r'mov\s+(?:al,\s*_randring|ax,\s*word ptr _randring)\[bx\]',ret,body,flags=re.I)
        body=re.sub(r'(?im)^\s*ret\s*$','.byte 195',body)
        bodies[kind]='.equ _randring,0\n.equ _randring_p,256\n'+body
    sine=asm_values(sine_path,'dw');assert len(sine)==320
    rng=random.Random(20261210);pairs=[(x,y)for x in(-32768,-32767,-4096,-256,-1,0,1,255,256,4096,32767)for y in(-32768,-32767,-4096,-256,-1,0,1,255,256,4096,32767)]
    pairs +=[(x,y)for x in range(-256,257)for y in(-256,-1,0,1,256)]
    pairs +=[(rng.randrange(-32768,32768),rng.randrange(-32768,32768))for _ in range(8192)]
    requests=[];want=bytearray();faults=0;code_hashes={}
    with tempfile.TemporaryDirectory(prefix='th02-math-oracle-')as raw:
        tmp=Path(raw);code=assemble(tmp,'atan',atan);code_hashes['iatan2']=hashlib.sha256(code).hexdigest();u=machine(code,0x1000)
        for x,y in pairs:
            requests.append(f'angle {x} {y}')
            try:n=begin(u,(x,y));assert n<256;want.extend((1,n))
            except UcError as error:
                assert error.errno==UC_ERR_EXCEPTION,error
                want.extend((0,0));faults+=1
                u=machine(code,0x1000) # 重建异常后的CPU，避免未处理#DE连成双重/三重异常。
        radii=[-32768,-32767,-4096,-256,-1,0,1,255,256,4096,32767]
        for angle in range(256):
            for radius in radii:
                requests.append(f'polar {angle} {radius}')
                values=[(sine[angle+64]*radius//256+32768)%65536-32768,(sine[angle]*radius//256+32768)%65536-32768]
                want.extend(struct.pack('<hh',*values))
        machines={k:machine(assemble(tmp,k,body),0x3000)for k,body in bodies.items()}
        for seed in(0,17,255):
            for cursor in range(256):
                requests.append(f'random {seed} {cursor}');memory=bytes((i*31+seed)%256 for i in range(256))+bytes([cursor])
                for m in machines.values():m.mem_write(0x30000,memory)
                for i in range(1,513):
                    key='next8'if i%3==0 else'next16';m=machines[key];m.mem_write(0x30000,memory);n=begin(m);memory=bytes(m.mem_read(0x30000,257))
                    if key=='next8':n&=255
                    want.extend(struct.pack('<HB',n,memory[256]))
        irand_path=lib/'random.asm';irand=irand_path.read_text();irand=irand[irand.index('func IRAND'):irand.index('endfunc')]
        irand=irand[irand.index('\n')+1:];irand='\n'.join(line.split(';')[0]for line in irand.splitlines())
        irand=re.sub(r'word ptr random_seed(\+2)?',lambda m:'word ptr [random_seed'+(m[1]or'')+']',irand,flags=re.I)
        irand=re.sub(r'\b([0-9][0-9a-f]*)h\b',r'0x\1',irand,flags=re.I)
        irand=re.sub(r'(?im)^\s*ret\s*$','.byte 195',irand)
        irand_code=assemble(tmp,'irand','.equ HI_MUL,0x015a\n.equ LO_MUL,0x4e35\n.equ random_seed,0\n'+irand)
        code_hashes['irand']=hashlib.sha256(irand_code).hexdigest();irand_machine=machine(irand_code,0x3000)
        irand_offset=len(want);irand_requests=len(requests)
        for seed in(0,1,32767,65535,65536,2147483647,2147483648,4294967295):
            requests.append(f'irand {seed} 4096');irand_machine.mem_write(0x30000,struct.pack('<I',seed))
            for _ in range(4096):want.extend(struct.pack('<H',begin(irand_machine))+irand_machine.mem_read(0x30000,4))
        source=tmp/'requests.txt';source.write_text('\n'.join(requests)+'\n');got=tmp/'lua.bin'
        subprocess.run(['luajit','tools/official-six/check_th02_math.lua',str(source),str(got)],cwd=ROOT,check=True)
        actual=got.read_bytes()
        if actual!=want:
            at=next(i for i,(x,y)in enumerate(zip(actual,want))if x!=y)
            if at>=irand_offset:request=requests[irand_requests+(at-irand_offset)//(4096*6)]
            elif at<len(pairs)*2:request=requests[at//2]
            elif at<len(pairs)*2+256*len(radii)*4:request=requests[len(pairs)+(at-len(pairs)*2)//4]
            else:request=requests[len(pairs)+256*len(radii)+(at-len(pairs)*2-256*len(radii)*4)//1536]
            directory=Path(tempfile.mkdtemp(prefix='th02-math-mismatch-'));(directory/'actual.bin').write_bytes(actual);(directory/'expected.bin').write_bytes(want)
            raise ValueError(dict(offset=at,request=request,actual=actual[at:at+16].hex(),expected=want[at:at+16].hex(),directory=str(directory)))
    files=[atan_path,table_path,sine_path,ring_path,irand_path,Path(__file__),ROOT/'tools/official-six/check_th02_math.lua',ROOT/'mod/GAME/original/pc98/th02_math.lua',ROOT/'mod/GAME/original/2/motion_tables.lua']
    report=dict(passed=True,upstream_commit=commit,angles=len(pairs),original_divide_faults=faults,polar_vectors=256*len(radii),random_reads=3*256*512,compared_bytes=len(want),assembled_code_sha256=code_hashes,
        irand_reads=8*4096,sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原IATAN2、IRand与两个随机环读函数由固定master.lib/TH02 ASM重装进16位近调用框架，用Unicorn实际执行；包含符号极值、原除法异常、255号WORD读取和游标别名，以及8种32位种子的IRand返回值与完整种子。polar与原整数乘法/算术右移公式核对；不代表原MAIN镜像或完整游戏执行。')
    (ROOT/'tools/official-six/verification-th02-math.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原ASM数学通过',report['angles'],report['polar_vectors'],report['random_reads'],report['compared_bytes'])
if __name__=='__main__':main()
