#!/usr/bin/env python3
"""直接执行固定日文MAIN的std_load，核对七关STD和跨关脚本指针尾部。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_INTR
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_BX,UC_X86_REG_CX,UC_X86_REG_DX,UC_X86_REG_DS,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();m=Machine(a.main);u=m.u
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
    for i in range(32):m.word(0x362a+i*2,(0x1234+i*901)%65536)
    active={};calls={'open':0,'read':0,'close':0,'alloc':0,'free':0}
    def free(q):m.word(0xf52,0);calls['free']+=1
    def allocate(q):assert q[0]==active['size'];u.reg_write(UC_X86_REG_AX,0x5000);calls['alloc']+=1
    m.service(0xc7fa,free,0,far=False);m.service(0x281a,allocate,2)
    def interrupt(uc,number,user):
        assert number==0x21;ax=uc.reg_read(UC_X86_REG_AX);ah=ax>>8;address=uc.reg_read(UC_X86_REG_DS)*16+uc.reg_read(UC_X86_REG_DX)
        if ax==0x3d00:
            raw=bytes(uc.mem_read(address,9));assert raw==active['filename'].encode()+b'\0';uc.reg_write(UC_X86_REG_AX,11);active['cursor']=0;calls['open']+=1
        elif ah==0x3f:
            assert uc.reg_read(UC_X86_REG_BX)==11;length=uc.reg_read(UC_X86_REG_CX);data=active['raw'][active['cursor']:active['cursor']+length];assert len(data)==length
            uc.mem_write(address,data);active['cursor']+=length;uc.reg_write(UC_X86_REG_AX,length);calls['read']+=1
        elif ah==0x3e:assert active['cursor']==len(active['raw']);uc.reg_write(UC_X86_REG_AX,0);calls['close']+=1
        else:raise ValueError(('原DOS服务未实现',hex(ax)))
        uc.reg_write(UC_X86_REG_EFLAGS,uc.reg_read(UC_X86_REG_EFLAGS)&~1)
    u.hook_add(UC_HOOK_INTR,interrupt);expected=bytearray();waves=0
    with tempfile.TemporaryDirectory(prefix='th05-stage-')as folder:
        tmp=Path(folder);subprocess.run(['luajit','tools/official-six/check_th05_stage.lua','--export',str(tmp)],cwd=ROOT,check=True)
        assets={id:(tmp/f'ST{id:02}.STD').read_bytes()for id in range(7)}
        for test in range(112):
            id=test*3%7;raw=assets[id];size=struct.unpack_from('<H',raw)[0];assert len(raw)==size+2
            active.update(raw=raw,size=size,filename=f'ST{id:02}.STD');m.byte(0x576e,id);u.reg_write(UC_X86_REG_EFLAGS,2)
            m.call(0xc742,cs_image_base=0xae10,far=False,budget=100000)
            fields=[struct.unpack('<H',m.read(0x3628,2))[0]]
            for at in(0x4ac8,0x4acc,0x4ad0):fields.extend(struct.unpack('<HH',m.read(at,4)))
            fields.extend([struct.unpack('<H',m.read(0x575a,2))[0],m.read(0x575c,1)[0],struct.unpack('<H',m.read(0x575e,2))[0],m.read(0x3515,1)[0]])
            fields.extend(struct.unpack('<HH',m.read(0x366a,4)));fields.extend(struct.unpack('<HH',m.read(0x3f8e,4)));fields.extend(struct.unpack('<32H',m.read(0x362a,64)))
            payload=bytes(u.mem_read(0x50000,size));assert payload==raw[2:]
            expected.extend(struct.pack('<47H',*fields));expected.extend(payload)
        got=subprocess.check_output(['luajit','tools/official-six/check_th05_stage.lua'],cwd=ROOT)
        assert bytes(expected)==got,('TH05原装载字段或完整STD数据不符',len(expected),len(got),next((i for i,(x,y)in enumerate(zip(expected,got))if x!=y),None))
        assert calls=={'open':112,'read':224,'close':112,'alloc':112,'free':112}
        asset_sha={f'ST{id:02}.STD':hashlib.sha256(raw).hexdigest()for id,raw in assets.items()}
    files=[Path(__file__),ROOT/'tools/official-six/check_th05_stage.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'tools/official-six/th02_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_stage.lua',a.repo/'src/main/formats/std_load.cpp',a.repo/'probes/units/std_load_bindings.asm']
    report=dict(passed=True,upstream_commit=head,main_sha256=MAIN_SHA,cases=112,compared_bytes=len(expected),services=calls,assets=asset_sha,trace_sha256=hashlib.sha256(expected).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际日文MAIN std_load完整16位函数，七关循环112次。对照三个CP932标题远指针、原预乘地图下标/滚动指针、初始速度、时间表/代码远指针、32槽跨关脚本指针尾部及全部原STD负载；DOS文件/内存分配为明确服务边界。不是TH05敌机VM、Boss或原生游戏验收。')
    (ROOT/'tools/official-six/verification-th05-stage.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原STD装载通过112组，',len(expected),'字节')
if __name__=='__main__':main()
