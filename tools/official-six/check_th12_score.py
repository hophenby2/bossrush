#!/usr/bin/env python3
"""420E70原始逐帧显示分数与最高分更新；不替换内部调用。"""
import argparse,hashlib,itertools,json,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local R=dofile('mod/GAME/original/12/resources.lua')
for _,c in ipairs(dofile(arg[1]))do
 local r={score=c.score,displayed_score=c.displayed,score_step=c.step,highscore=c.high,continue_count=c.continues,
  highscore_continue_count=7,source_flags=c.flags,host_flags=0,difficulty=c.difficulty,extend_index=0}
 for i=1,64 do
  R.update_score(r)
  print(table.concat({r.displayed_score,r.score_step,r.highscore,r.highscore_continue_count,r.source_flags,r.extend_index},' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);host=o.scratch
    o.pack(0x4b43e4,'I',host)
    cases=[dict(zip(('score','displayed','step','high','continues','flags','difficulty'),v))for v in itertools.product(
        (0,1,31,32,12345678,999999999),(0,1,5000,999999999),(0,1,999999),(0,10000000),(0,9),(0,4),(0,4))]
    expected=[]
    for c in cases:
        o.write(host,bytes(0x6d50));o.pack(host+0x6cdc,'2i',c['displayed'],c['step'])
        o.pack(0x4b0c40,'2i',c['high'],c['score']);o.pack(0x4b0cc4,'2i',c['continues'],7)
        o.pack(0x4b0cd8,'i',0);o.pack(0x4b0ce0,'I',c['flags']);o.pack(0x4b0ca8,'i',c['difficulty'])
        for _ in range(64):
            o.call(0x420e70)
            expected.append([*o.unpack(host+0x6cdc,'2i'),o.unpack(0x4b0c40,'i')[0],o.unpack(0x4b0cc8,'i')[0],
                o.unpack(0x4b0ce0,'I')[0],o.unpack(0x4b0cd8,'i')[0]])
    with tempfile.TemporaryDirectory(prefix='th12-score-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for index,(want,line)in enumerate(zip(expected,actual)):assert list(map(int,line.split()))==want,(cases[index//64],index%64,line,want)
    p=ROOT/'mod/GAME/original/12/resources.lua'
    receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),frames=len(expected),runtime_sha256=hashlib.sha256(p.read_bytes()).hexdigest(),
        scope='420E70完整原始函数逐帧执行64次，正/负分差、加速与封顶、最高分、续关位和脏标记；未禁用奖残分支，所测有效分数均低于两张原表首项10亿；不含得分来源或游戏验收。')
    (ROOT/'tools/official-six/verification-th12-score.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12计分更新',len(cases),'组、',len(expected),'帧通过')
if __name__=='__main__':main()
