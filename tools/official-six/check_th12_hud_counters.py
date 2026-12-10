#!/usr/bin/env python3
"""41CE60/41CF40存量图标通知与Lua HUD分发对照；动画执行另行验证。"""
import argparse,hashlib,itertools,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
OriginalANM={signal=function(v,id)v.pending_event=id end}
local H=dofile('mod/GAME/original/12/hud.lua')
for _,c in ipairs(dofile(arg[1]))do
 local h={runtime={controller={lives=c.life,bombs=c.bomb},resources={life_fragments=c.life_frag,bomb_fragments=c.bomb_frag}},lives={},bombs={},paired={{pending_event=-301}}}
 for i=1,8 do h.lives[i]={pending_event=-301};h.bombs[i]={pending_event=-301}end
 H.refresh(h);local out={}
 for _,rows in ipairs({h.lives,h.bombs,h.paired})do for _,vm in ipairs(rows)do out[#out+1]=vm.pending_event end end
 print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);host=o.scratch
    cases=[dict(zip(('life','bomb','life_frag','bomb_frag'),c))for c in itertools.product(range(9),range(10),range(5),range(5))];expected=[]
    offsets=[0x10+i*0x4b4 for i in range(8)]+[0x25b0+i*0x4b4 for i in range(8)]+[0x4b50]
    for c in cases:
        o.write(host,bytes(0x6d50))
        for offset in offsets:o.pack(host+offset+0x3c4,'h',-301)
        o.call(0x41ce60,args=(host,c['life'],c['life_frag']));o.call(0x41cf40,args=(host,c['bomb'],c['bomb_frag']))
        expected.append([o.unpack(host+offset+0x3c4,'h')[0]for offset in offsets])
    with tempfile.TemporaryDirectory(prefix='th12-hud-counters-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for c,wanted,line in zip(cases,expected,actual):assert list(map(int,line.split()))==wanted,(c,line,wanted)
    p=ROOT/'mod/GAME/original/12/hud.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),native_functions=['0x41ce60','0x41cf40'],runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),scope='生命/Bomb各八槽与第九Bomb对paired[0]的原始通知、碎片事件、其余槽隐藏；Native回调为空，Lua通知为记录边界，不含ANM执行、HUD绘制或整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-hud-counters.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 HUD存量通知',len(cases),'组通过')
if __name__=='__main__':main()
