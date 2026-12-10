#!/usr/bin/env python3
"""原始TH16 ANM变量/写指针及未知变量回退字节码的逐位对照。"""
import argparse,hashlib,itertools,json,struct,subprocess,tempfile
from pathlib import Path
from lua_data import lua
from pe32_oracle import PE32Oracle
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local X=dofile('mod/GAME/original/16/anm_variables.lua');local R=dofile('mod/GAME/original/16/random.lua');local ffi=require('ffi')
local word=ffi.new('union{float f;int32_t i;uint32_t u;}')
for _,c in ipairs(dofile(arg[1]))do
 local unsafe,safe=R.new(456,123),R.new(123,456)
 local v={vars={},pos={12.125,-24.75,.5},rotation={.25,-.5,3.25},rand_scale_one=.75,rand_scale_pi=3.25,num_cycles=65535,
  host={unsafe_random=unsafe,safe_random=safe,camera_variable=function()return 0 end,total_rotation=function(v)return v.rotation end}}
 for id=10000,10003 do v.vars[id]=id-10001 end;for id=10004,10007 do v.vars[id]=(id-10005)*1.25 end
 v.vars[10008],v.vars[10009]=17,-29;v.vars[10033],v.vars[10034],v.vars[10035]=.125,-.25,13.5
 local row={0,100,{var=c.id}};if c.write then X.write(v,row,3,c.kind=='f'and-1.75 or-37,c.kind)end
 word[c.kind]=X.read(v,row[3],c.kind);local out={tonumber(word.u)}
 for id=10000,10009 do out[#out+1]=v.vars[id]end;for id=10033,10035 do out[#out+1]=v.vars[id]end
 for _,name in ipairs({'pos','rotation'})do for _,x in ipairs(v[name])do out[#out+1]=x end end
 out[#out+1]=v.rand_scale_one;out[#out+1]=v.rand_scale_pi;out[#out+1]=v.num_cycles
 out[#out+1]=unsafe.seed;out[#out+1]=unsafe.calls;out[#out+1]=safe.seed;out[#out+1]=safe.calls
 word[c.kind]=X.raw(row[3],c.kind);out[#out+1]=tonumber(word.u)
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);o.pack(0x4c10b6,'B',0)
    vm=o.scratch;arg=vm+0x1000;wrapper=vm+0x2000;result=vm+0x3000
    code=b'\xf3\x0f\x10\x0d'+struct.pack('<I',arg);code+=b'\xe8'+struct.pack('<i',0x45f2d0-(wrapper+len(code)+5));code+=b'\xf3\x0f\x11\x05'+struct.pack('<I',result)+b'\xc3';o.write(wrapper,code)
    cases=[];expected=[]
    for id,kind,write in itertools.product(range(9998,10039),('i','f'),(False,True)):
        c=dict(id=id,kind=kind,write=write);cases.append(c);o.write(vm,bytes(0x5fc))
        o.pack(vm+0x2c,'6f',12.125,-24.75,.5,.25,-.5,3.25);o.pack(vm+0x4a0,'4i4f',-1,0,1,2,-1.25,0,1.25,2.5)
        o.pack(vm+0x4c0,'3f2i2fi',.125,-.25,13.5,17,-29,.75,3.25,65535)
        o.pack(0x4a6d80,'HHI',456,0,123);o.pack(0x4a6d88,'HHI',123,0,456);o.pack(arg,kind,id)
        if write:
            pointer=o.call(0x45f780 if kind=='f'else 0x45f890,args=(arg,),ecx=vm)
            o.pack(pointer,kind,-1.75 if kind=='f'else-37)
        if kind=='f':o.call(wrapper,ecx=vm);value=o.unpack(result,'I')[0]
        else:value=o.call(0x45f610,args=(o.unpack(arg,'I')[0],),ecx=vm)
        row=[value,*o.unpack(vm+0x4a0,'4i4f'),*o.unpack(vm+0x4cc,'2i'),*o.unpack(vm+0x4c0,'3f'),*o.unpack(vm+0x2c,'6f'),*o.unpack(vm+0x4d4,'2fi')]
        row.extend((o.unpack(0x4a6d80,'H')[0],o.unpack(0x4a6d84,'I')[0],o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0],o.unpack(arg,'I')[0]));expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-anm-variables-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return '+lua(cases));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for c,want,line in zip(cases,expected,actual):
        got=list(map(float,line.split()));assert want==got,(c,[(n,x,y)for n,(x,y)in enumerate(zip(want,got))if x!=y],len(want),len(got))
    files=('mod/GAME/original/16/anm_variables.lua','mod/GAME/original/16/random.lua','mod/GAME/original/11/random.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),comparison='返回word、参数word及状态逐位/精确相等',
        scope='原始45F2D0/45F610/45F780/45F890；9998..10038、int/float读取和写指针、随机状态、未知指针回退与参数修改；相机全零、父链为空，不含整游戏。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-anm-variables.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 ANM变量原EXE逐位对照通过',len(cases),'组')
if __name__=='__main__':main()
