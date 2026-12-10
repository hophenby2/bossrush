#!/usr/bin/env python3
"""原始416A00：消弹物品、屏外门、计数器及安全随机消耗。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/cancel_items.lua');local R=dofile('mod/GAME/original/16/random.lua')
for _,c in ipairs(dofile(arg[1]))do
 local p={cancel_count=c.count,bullet_count_canceled_by_bombs=c.count};local r=R.new(c.seed)
 local w={spell={flags=c.spell},subseason_bomb={in_use=c.active,season_level=4}}
 for step=1,9 do
  local out={};C.emit(p,w,c.pos,c.mode,r,function(kind,pos,angle,speed,delay)
   for _,n in ipairs({kind,pos[1],pos[2],pos[3],angle,speed,delay})do out[#out+1]=n end
  end)
  for _,n in ipairs({p.cancel_count,p.bullet_count_canceled_by_bombs,r.seed,r.calls})do out[#out+1]=n end
  for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    manager=o.scratch;pos=manager+0x1000;spell=manager+0x2000;bomb=manager+0x3000;o.uc.mem_map(manager+0x1403000,0x2000)
    for addr,ptr in((0x4a6dac,manager),(0x4a6db0,spell),(0x4a6da4,bomb)):o.pack(addr,'I',ptr)
    emissions=[]
    def spawn(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,kind,at=o.unpack(sp,'3I');angle,speed=o.unpack(sp+16,'2f');delay=o.unpack(sp+28,'i')[0]
        emissions.extend((kind,*o.unpack(at,'3f'),angle,speed,delay));uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+32);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,spawn,begin=0x430960,end=0x430960)
    positions=((0,128,0),(-224,128,0),(-223.875,128,0),(224,128,0),(223.875,128,0),(0,-32,0),(0,480,0),(0,479.875,0))
    cases=[dict(seed=seed,mode=mode,pos=list(pos),spell=spell,active=active,count=count)for seed,mode,pos,spell,active,count in itertools.product((0,12345),range(7),positions,(0,1),(0,1),(0,4))]
    expected=[];owners=[]
    for ci,c in enumerate(cases):
        o.pack(pos,'3f',*c['pos']);o.pack(manager+0x1403b14,'i',c['count']);o.pack(manager+0x58,'i',c['count']);o.pack(spell+0x78,'I',c['spell'])
        o.pack(bomb+0x30,'i',c['active']);o.pack(bomb+0xd8,'i',4);o.pack(0x4a6d88,'HHI',c['seed'],0,0)
        for step in range(9):
            emissions.clear();o.call(0x416a00,ecx=pos,edx=c['mode'])
            expected.append([*emissions,o.unpack(manager+0x1403b14,'i')[0],o.unpack(manager+0x58,'i')[0],o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0]]);owners.append((ci,step))
    with tempfile.TemporaryDirectory(prefix='th16-cancel-items-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[n],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-6,rel_tol=1e-6),(owners[n],field,x,y)
    files=('cancel_items.lua','random.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),states=len(actual),max_absolute_error=maximum,
        scope='完整416A00，七模式、边界内外、主符卡/季节释放状态、连续取消计数与RNG；物品工厂430960为显式外部边界，不含物品运动、拾取和游戏内验收。',
        code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-cancel-items.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 消弹掉落原EXE对照通过',len(cases),'组、',len(actual),'份状态，最大差',maximum)
if __name__=='__main__':main()
