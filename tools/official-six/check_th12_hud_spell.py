#!/usr/bin/env python3
"""40DEF0原始符卡奖金和取得履历的ASCII请求。"""
import argparse,hashlib,itertools,json,math,re,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
OriginalANM={};local H=dofile('mod/GAME/original/12/hud.lua');local R=dofile('mod/GAME/original/12/records.lua')
for _,c in ipairs(dofile(arg[1]))do
 local records=R.new();records.players[c.selection][c.id]={clears=c.clears,attempts=c.attempts}
 local d={frame=c.id,flags=c.flags,raw_score=c.score,followers={}};if c.vm then d.followers[3]={alpha={c.alpha}}end
 local rows=H.spell_rows({runtime={spell=d,records=records,selection=c.selection}});local out={}
 for _,r in ipairs(rows)do local co=r.color<0 and r.color+4294967296 or r.color
  out[#out+1]=r.value..'|'..table.concat({r.x,r.y,1,1,r.font,1,1,co,1},',')
 end;print(table.concat(out,';'))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    d=o.scratch;ascii=d+0x10000;vm=d+0x30000;records=d+0x40000;events=[];present=[True]
    o.pack(0x4b43b8,'I',ascii);o.pack(0x4b451c,'I',records)
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);r=o.unpack(sp,'I')[0];argc=0;value=0
        if address==0x461920:argc=1;value=vm if present[0]else 0
        else:
            fmt=o.read(o.unpack(sp+4,'I')[0],64).split(b'\0')[0].decode('ascii');count=len(re.findall(r'%(?:[0-9.+-]*)[diu]',fmt))
            args=o.unpack(sp+8,'i'*count)if count else();label=fmt%args if args else fmt
            x,y,_=o.unpack(uc.reg_read(REGISTERS['ebx']),'3f');co,sx,sy=o.unpack(ascii+0x18f80,'I2f');font,passid=o.unpack(ascii+0x18f98,'2i');mode,align=o.unpack(ascii+0x18fa4,'2i')
            events.append((label,[x,y,sx,sy,font,mode,align,co,passid]))
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+argc*4);uc.reg_write(REGISTERS['eip'],r)
    for at in(0x461920,0x4015c0):o.uc.hook_add(UC_HOOK_CODE,service,begin=at,end=at)
    cases=[dict(flags=flags,vm=exists,alpha=alpha,score=score,clears=counts[0],attempts=counts[1],selection=selection,id=id)
        for flags,exists,alpha,score,counts,selection,id in itertools.product((0,1,3,9,11),(False,True),(0,77,255),(0,1000000,99999999),((0,0),(12,34),(99999,99999)),(0,3,5),(4,51))];expected=[]
    for c in cases:
        events.clear();present[0]=c['vm'];o.write(d,bytes(0xc0));o.write(ascii,bytes(0x19000));o.pack(d+0x78,'iIi',c['id'],c['flags'],c['score'])
        o.pack(vm+0x3bf,'B',c['alpha']);o.pack(0x4b0c90,'2i',c['selection']//2,c['selection']%2)
        o.pack(records+c['selection']*0x45f4+c['id']*0x90+0x6ec,'2i',c['clears'],c['attempts'])
        o.pack(ascii+0x18f80,'I2f',0xffffffff,1,1);o.pack(ascii+0x18fa4,'2i',1,1);o.call(0x40def0,edi=d);expected.append(events[:])
    with tempfile.TemporaryDirectory(prefix='th12-hud-spell-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for c,want,line in zip(cases,expected,actual):
        got=line.split(';')if line else[];assert len(want)==len(got),(c,want,got)
        for (label,values),row in zip(want,got):
            text,fields=row.split('|');assert text==label,(c,label,text)
            assert list(map(float,fields.split(',')))==values,(c,values,fields)
    p=ROOT/'mod/GAME/original/12/hud.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='完整40DEF0奖金/失败字形与履历显示，活动/失效/生存标志、VM不存在、透明度、不同机体/符卡记录；ANM查找与ASCII队列为记录边界，检查pass1，不含字形像素、记录存档或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-hud-spell.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12符卡奖金/履历',len(cases),'组通过')
if __name__=='__main__':main()
