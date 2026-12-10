#!/usr/bin/env python3
"""原始StartSessionDistortion前缀及EndSessionDistortion计数块；不使用函数桩。"""
import argparse,hashlib,itertools,json,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local R=dofile('mod/GAME/original/12/records.lua')
for _,c in ipairs(dofile(arg[1]))do
 local store=R.new();local s={name='old',clears=c.selected+3,attempts=c.selected};local b={name='old',clears=c.combined+3,attempts=c.combined}
 store.players[c.selection][c.id],store.combined[c.id]=s,b
 if not c.replay then R.attempt(store,c.selection,c.id,'霊夢');if c.captured then R.clear(store,c.selection,c.id)end end
 print(table.concat({s.name,s.clears,s.attempts,b.name,b.clears,b.attempts},' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;records=owner+0x10000;replay=owner+0x50000;name=owner+0x60000
    o.pack(0x4b43cc,'I',owner);o.pack(0x4b451c,'I',records);o.pack(0x4b4518,'I',replay);o.write(name,'霊夢'.encode()+b'\0')
    cases=[dict(selection=s,id=i,selected=n,combined=b,replay=r,captured=c)for s,i,n,b,r,c in itertools.product(
        range(6),(4,51),(0,99998,99999,120000),(0,99998,99999,120000),(False,True),(False,True))];expected=[]
    for c in cases:
        o.write(owner,bytes(0xc0));o.pack(replay+0x10,'i',int(c['replay']));o.pack(0x4b0c90,'2i',c['selection']//2,c['selection']%2)
        selected=records+c['selection']*0x45f4+c['id']*0x90+0x66c;combined=records+c['id']*0x90+0x1aa24
        for p,n in((selected,c['selected']),(combined,c['combined'])):o.write(p,bytes(0x90));o.write(p,b'old\0');o.pack(p+0x80,'2i',n+3,n)
        o.uc.reg_write(REGISTERS['esp'],o.stack+0x80000);o.uc.reg_write(REGISTERS['eax'],name);o.uc.reg_write(REGISTERS['ecx'],c['id'])
        o.uc.emu_start(0x40e060,0x40e170,count=10000);assert o.uc.reg_read(REGISTERS['eip'])==0x40e170
        if c['captured']and not c['replay']:
            o.uc.reg_write(REGISTERS['edi'],owner);o.uc.emu_start(0x40e69b,0x40e702,count=10000);assert o.uc.reg_read(REGISTERS['eip'])==0x40e702
        row=[]
        for p in(selected,combined):row.extend([o.read(p,128).split(b'\0')[0].decode(),*map(str,o.unpack(p+0x80,'2i'))])
        expected.append(' '.join(row))
    with tempfile.TemporaryDirectory(prefix='th12-records-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for c,want,got in zip(cases,expected,actual):assert want==got,(c,want,got)
    p=ROOT/'mod/GAME/original/12/records.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='40E060至40E170原始前缀含真实录像模式判断、名称复制与尝试计数；取得计数执行40E69B至40E702原块，录像/取得前置由夹具选择；六机体、独立机体/合计页、99999边界及超界保持，无函数桩；不含其余符卡流程、文件存档或游戏内验收。')
    (ROOT/'tools/official-six/verification-th12-records.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH12符卡记录',len(cases),'组通过')
if __name__=='__main__':main()
