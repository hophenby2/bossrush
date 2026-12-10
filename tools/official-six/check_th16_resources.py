#!/usr/bin/env python3
"""真实TH16资源规则：火力、季节、残机、Bomb、计分与PIV。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_XMM0,UC_X86_REG_XMM1
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local G=dofile('mod/GAME/original/16/resources.lua');local B=dofile('mod/GAME/original/16/bomb.lua')
for _,c in ipairs(dofile(arg[1]))do
 local w={power=c.power,max_power=400,power_per_level=100,lives=c.lives,life_fragments=2,bombs=c.bombs,bomb_fragments=c.fragments,
  season_power=c.season,piv=c.piv,max_piv=50000000,score=c.score,next_score_extend_index=0,difficulty=c.difficulty};B.init_season(w)
 local events={};local function log(...)for _,x in ipairs({...})do events[#events+1]=x end end
 local g=G.new(w,{resource=function(kind)log(kind=='lives'and 1 or 2,kind=='lives'and w.lives or w.bombs,kind=='lives'and w.life_fragments or w.bomb_fragments)end,
  centered_sound=function(id)log(3,id)end,notice=function(value,kind)log(4,value,kind)end})
 local result=G[c.mode](g,c.amount);result=type(result)=='boolean'and(result and 1 or 0)or result or 0
 local out={result,w.power,w.season_power,w.lives,w.bombs,w.bomb_fragments,w.piv,w.score,w.next_score_extend_index}
 for _,x in ipairs(events)do out[#out+1]=x end;for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
-- 原作10亿哨兵之后没有合法配额；封顶路径不得越表或无限循环。
local w={difficulty=3,score=999999990,next_score_extend_index=10,lives=8};G.score(G.new(w,{}),1000);assert(w.score==999999999 and w.next_score_extend_index==10)
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);base=0x4a5790;events=[]
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address in(0x42c280,0x42c390):events.extend((1 if address==0x42c280 else 2,*o.unpack(sp+4,'2i')))
        elif address==0x45e150:events.extend((3,o.unpack(sp+4,'i')[0]))
        else:assert address==0x42bcf0;events.extend((4,*o.unpack(sp+4,'2i')))
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+12);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x42c280,0x42c390,0x45e150,0x42bcf0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
    modes=dict(add_power=0x43ddf0,season_item=0x43de50,season_fill=0x43df20,extend=0x43df70,bomb=0x43dfb0,bomb_fragment=0x43dff0,score=0x43e080,piv=0x430dc0);cases=[];expected=[]
    for mode,n in itertools.product(modes,range(160)):
        c=dict(mode=mode,power=(0,99,100,399,400)[n%5],lives=(0,7,8)[n%3],bombs=(0,7,8)[n%3],fragments=(0,3,4)[(n//3)%3],
            season=(-1,0,99,100,229,230,589,590,839,840,1139,1140,1200)[n%13],piv=(0,499999,50000000)[n%3],score=(0,499999,999999,9999999,10000000,899999999)[n%6],difficulty=4 if n%2 else 3,amount=(1,2,100,10000,999999)[n%5]);cases.append(c)
        o.write(base,bytes(0x100));o.pack(base+0x20,'Ii',c['score'],c['difficulty']);o.pack(base+0x48,'3i',c['piv'],0,50000000);o.pack(base+0x54,'3i',c['power'],400,100);o.pack(base+0x64,'7i',c['lives'],2,0,c['bombs'],c['fragments'],c['season'],1140);o.pack(base+0x80,'8i',0,100,130,160,200,250,300,0);o.pack(base+0xa8,'8i',0,100,230,390,590,840,1140,1140);events.clear()
        if mode=='piv':o.uc.reg_write(UC_X86_REG_XMM1,bits(c['amount']));result=o.call(modes[mode])
        else:result=o.call(modes[mode],args=()if mode=='season_fill'else(c['amount'],),ecx=base)
        if mode=='season_fill':result=struct.unpack('<f',struct.pack('<I',o.uc.reg_read(UC_X86_REG_XMM0)&0xffffffff))[0]
        elif mode not in('add_power','season_item','extend'):result=0
        row=[result,o.unpack(base+0x54,'i')[0],o.unpack(base+0x78,'i')[0],o.unpack(base+0x64,'i')[0],*o.unpack(base+0x70,'2i'),o.unpack(base+0x48,'i')[0],o.unpack(base+0x20,'I')[0],o.unpack(base+0x6c,'i')[0],*events];expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-resources-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,cases[n],got,want)
        for k,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=1e-7,rel_tol=1e-7),(n,cases[n],k,x,y)
    path='mod/GAME/original/16/resources.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),max_absolute_error=maximum,scope='真实43DDF0/43DE50/43DF20/43DF70/43DFB0/43DFF0/43E080/430DC0，HUD/声音/通知为记录边界；正常配额范围逐项对照。额外Lua回归验证修复的封顶哨兵越表门，不声称该修复与原作越界内存行为相同。',code_sha256=hashlib.sha256((ROOT/path).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-resources.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16资源规则原EXE通过',len(cases),'组，最大差',maximum)
if __name__=='__main__':main()
