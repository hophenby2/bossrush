#!/usr/bin/env python3
"""原始大小P、F与蓝点结算；保留原作重复计分/满价值统计。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_XMM2
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/16/item_collect.lua');local G=dofile('mod/GAME/original/16/resources.lua')
for _,c in ipairs(dofile(arg[1]))do
 local w={player={character=c.character,pos={x=12.25,y=c.y,z=.5}},power=c.power,max_power=400,power_per_level=100,piv=c.piv,max_piv=50000000,
  full_value_item_count=7,full_value_item_score=123,score=499999,next_score_extend_index=0,difficulty=3,lives=7,life_fragments=2,num_point_items_collected=9,last_collect_pos={x=1,y=2,z=3}}
 local events={};local function log(...)for _,x in ipairs({...})do events[#events+1]=x end end
 local h={popup=function(pos,value,color)log(1,pos.x,pos.y,pos.z,value,color%4294967296)end,
  sound=function(id,x)log(2,id,x)end,centered_sound=function(id)log(3,id)end,
  repopulate_options=function()log(4)end,notice=function(value,kind)log(5,value,kind)end,
  resource=function(kind)assert(kind=='lives');log(6,w.lives,w.life_fragments)end}
 C.collect({world=w,host=h,resources=G.new(w,h)},{kind=c.kind,state=c.state,position={x=17.5,y=128.25,z=.125}})
 local out={w.power,w.piv,w.score,w.next_score_extend_index,w.lives,w.num_point_items_collected,w.full_value_item_count,w.full_value_item_score,w.last_collect_pos.x,w.last_collect_pos.y,w.last_collect_pos.z}
 for _,x in ipairs(events)do out[#out+1]=x end;for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);base=0x4a5790;item=o.scratch;player=item+0x10000;events=[];o.pack(0x4a6ef8,'I',player)
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];pop=0
        if address==0x44a460:
            pos,value,color=o.unpack(sp+4,'IiI');events.extend((1,*o.unpack(pos,'3f'),value,color));pop=12
        elif address==0x45e1f0:
            x=struct.unpack('<f',struct.pack('<I',uc.reg_read(UC_X86_REG_XMM2)&0xffffffff))[0];events.extend((2,o.unpack(sp+4,'i')[0],x));pop=4
        elif address==0x45e150:events.extend((3,o.unpack(sp+4,'i')[0]));pop=8
        elif address==0x4440e0:events.append(4)
        elif address==0x42bcf0:events.extend((5,*o.unpack(sp+4,'2i')));pop=8
        else:assert address==0x42c280;events.extend((6,*o.unpack(sp+4,'2i')));pop=8
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x44a460,0x45e1f0,0x45e150,0x4440e0,0x42bcf0,0x42c280):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[]
    for kind,power,y,piv,character,state in itertools.product((1,2,3,8),(0,99,100,399,400),(127.875,128,128.125,148,148.125,400),(0,1000000,50000000),(0,3),(1,4)):
        c=dict(kind=kind,power=power,y=y,piv=piv,character=character,state=state);cases.append(c);o.write(base,bytes(0x100));o.pack(base+0x14,'i',character);o.pack(base+0x20,'Ii',499999,3);o.pack(base+0x44,'2i',9,piv);o.pack(base+0x50,'4i',50000000,power,400,100);o.pack(base+0x64,'3i',7,2,0);o.pack(base+0xd0,'3i',123,0,7);o.pack(base+0xe0,'3f',1,2,3);o.pack(player+0x610,'3f',12.25,y,.5);o.pack(item+0xc08,'3f',17.5,128.25,.125);o.pack(item+0xc50,'i',state);events.clear()
        o.call({1:0x430100,2:0x430620,3:0x4304a0,8:0x4303a0}[kind],ecx=item)
        expected.append([o.unpack(base+0x54,'i')[0],o.unpack(base+0x48,'i')[0],o.unpack(base+0x20,'I')[0],o.unpack(base+0x6c,'i')[0],o.unpack(base+0x64,'i')[0],o.unpack(base+0x44,'i')[0],o.unpack(base+0xd8,'i')[0],o.unpack(base+0xd0,'i')[0],*o.unpack(base+0xe0,'3f'),*events])
    with tempfile.TemporaryDirectory(prefix='th16-items-collect-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert got==want,(n,cases[n],got,want)
    paths=['mod/GAME/original/16/item_collect.lua','mod/GAME/original/16/resources.lua'];receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),max_absolute_error=0,scope='完整430100/4303A0/4304A0/430620以及实际Globals计分/火力/残机，涵盖机体回收线、自动收集、满火、取整及重复计分/满价值统计；弹出文字、声音、HUD和子机重建是记录边界。不含其他物品拾取分支或整游戏。',code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths})
    (ROOT/'tools/official-six/verification-th16-items-collect.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16大小P/F/蓝点拾取原EXE通过',len(cases),'组，完全一致')
if __name__=='__main__':main()
