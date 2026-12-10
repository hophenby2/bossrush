#!/usr/bin/env python3
"""原PMD.COM两音高入口的完整四位索引、八度、休止和保持标志对照。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from unicorn import Uc,UC_ARCH_X86,UC_MODE_16
from unicorn.x86_const import *
ROOT=Path(__file__).resolve().parents[2]
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--driver',type=Path,required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args();binary=a.driver.read_bytes();digest=hashlib.sha256(binary).hexdigest();assert digest=='cbbe9bd610aedda586d8bd7f6dd13d21f037a089458a21ddda0b11a53b4b29e4';out=a.out.resolve();assert not out.exists();out.mkdir(parents=True)
 manifest=json.loads((ROOT/'tools/official-six/pc98-pmd-source.json').read_text());sources=[ROOT/n for n in manifest['files']if n.endswith('.cpp')];probe=out/'note-probe';subprocess.run(['c++','-std=c++17','-O2','-I'+str(ROOT/'android/native'),str(ROOT/'tools/official-six/pc98_pmd_note_probe.cpp'),*map(str,sources),'-o',str(probe)],check=True);actual=subprocess.check_output([str(probe)]);assert len(actual.splitlines())==2048
 for load in(0x1000,0x2000):
  u=Uc(UC_ARCH_X86,UC_MODE_16);u.mem_map(0,0x110000);base=load*16;u.mem_write(base+256,binary);expected=[]
  for reg in(UC_X86_REG_CS,UC_X86_REG_DS,UC_X86_REG_SS):u.reg_write(reg,load)
  for entry in(0x17b9,0x17f0):
   for flags in(0,1,16,17):
    for note in range(256):
     u.mem_write(base+0xe000,bytes(128));u.mem_write(base+0xe006,struct.pack('<H',0x6391));u.mem_write(base+0xe01c,bytes([flags]));u.mem_write(base+0xe055,b'\x2a');u.mem_write(base+0xfe00,struct.pack('<H',0xf000));u.reg_write(UC_X86_REG_SP,0xfe00);u.reg_write(UC_X86_REG_DI,0xe000);u.reg_write(UC_X86_REG_AX,note);u.reg_write(UC_X86_REG_EFLAGS,2);u.emu_start(base+entry,base+0xf000,count=256);assert u.reg_read(UC_X86_REG_IP)==0xf000
     expected.append(f'{struct.unpack("<H",u.mem_read(base+0xe006,2))[0]} {u.mem_read(base+0xe055,1)[0]}\n')
  want=''.join(expected).encode();(out/f'original-{load:04x}.txt').write_bytes(want);assert actual==want,'原音高入口不同';assert bytes(u.mem_read(base+256,len(binary)))==binary
 (out/'native.txt').write_bytes(actual);files=[Path(__file__),ROOT/'tools/official-six/pc98_pmd_note_probe.cpp',*map(lambda n:ROOT/n,manifest['files'])];report=dict(passed=True,driver_sha256=digest,cases=4096,native_cases=2048,entry_offsets=[0x17b9,0x17f0],trace_sha256=hashlib.sha256(actual).hexdigest(),sha256={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in files},run=str(out),scope='不改原COM，在两个PSP上执行FM/SSG音高转换；覆盖全部256音符字节与四种保持标志。实际低四位索引读取12项表后邻接字，因此TH05 ST04.M的0E必须保留，不能截断、跳过或更改原曲。仅音高入口，不代替全曲/实际设备。');(ROOT/'tools/official-six/verification-pc98-pmd-notes.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('原PMD完整音高索引通过4096组')
if __name__=='__main__':main()
