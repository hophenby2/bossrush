#!/usr/bin/env python3
"""执行原始40DE30，核对释放奖励冻结位置、七级文字、缩放倒计时及整数边界。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local B=dofile('mod/GAME/original/16/bomb.lua');local f=dofile('mod/GAME/original/modern_vm.lua').f32
for _,c in ipairs(dofile(arg[1]))do
 local w={player={pos={x=0,y=0,z=0}}};local b=B.new(w,true,{})
 b.release_bonus,b.release_bonus_shown,b.release_bonus_level,b.release_bonus_pos,b.release_bonus_timer=c.bonus,c.shown,c.level,{17.5,23.25,.125},c.timer
 for frame=1,c.steps do
  w.player.pos={x=f(12.25+frame*.25),y=f(389.125-frame*.125),z=.5};B.prepare_render(b,c.scale)
  local out={b.release_bonus_shown,unpack(b.release_bonus_pos)};for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=b.release_bonus_timer[k]end
  local q=b.release_text;out[#out+1]=q and 1 or 0
  if q then out[#out+1]=q.color;for _,k in ipairs({'font','group','align_h','align_v'})do out[#out+1]=q[k]end;for _,v in ipairs(q.pos)do out[#out+1]=v end;out[#out+1]=tonumber(q.value:sub(2))end
  for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
 end
end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    bomb=o.scratch;ascii=bomb+0x20000;player=bomb+0x50000;o.pack(0x4a6d98,'I',ascii);o.pack(0x4a6ef8,'I',player);events=[]
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,owner,pos,fmt,value=o.unpack(sp,'4Ii');assert owner==ascii and o.read(fmt,4)==b'+%d\0'
        events.extend((o.unpack(ascii+0x1920c,'I')[0],*o.unpack(ascii+0x19224,'2i'),*o.unpack(ascii+0x19230,'2i'),*o.unpack(pos,'3f'),value))
        uc.reg_write(REGISTERS['esp'],sp+4);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,boundary,begin=0x408260,end=0x408260)
    def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
    cases=[]
    for scale,level,current,shown in itertools.product((.5,.995,1,1.5),range(7),(-1,0,1,59,60,61,180),(-1,-.25,0,123.25,2147483648.0)):
        cases.append(dict(scale=f(scale),level=level,bonus=12345.75,shown=f(shown),steps=3,timer=dict(previous=11,current=current,fraction=f(current+.25),speed_index=7,control=1)))
    for scale,level in itertools.product((.5,.995,1,1.5),range(7)):
        cases.append(dict(scale=f(scale),level=level,bonus=12345.75,shown=-1,steps=400,timer=dict(previous=179,current=180,fraction=180,speed_index=0,control=1)))
    expected=[];owners=[]
    for ci,c in enumerate(cases):
        o.write(bomb,bytes(0x200));o.pack(bomb+0xdc,'2f',c['bonus'],c['shown']);o.pack(bomb+0xf8,'i',c['level']);o.pack(bomb+0xfc,'3f',17.5,23.25,.125);t=c['timer'];o.pack(bomb+0xe4,'iifII',t['previous'],t['current'],t['fraction'],t['speed_index'],t['control']);o.pack(0x4a5788,'f',c['scale'])
        for frame in range(1,c['steps']+1):
            o.pack(player+0x610,'3f',f(12.25+frame*.25),f(389.125-frame*.125),.5);events.clear();o.call(0x40de30,ecx=bomb)
            row=[o.unpack(bomb+0xe0,'f')[0],*o.unpack(bomb+0xfc,'3f'),*o.unpack(bomb+0xe4,'iifII'),int(bool(events)),*events];expected.append(row);owners.append((ci,frame))
    with tempfile.TemporaryDirectory(prefix='th16-release-text-')as raw:
        tmp=Path(raw);fixture=tmp/'cases.lua';fixture.write_text('return '+lua(cases));runner=tmp/'candidate.lua';runner.write_text(LUA);actual=subprocess.check_output(['luajit',str(runner),str(fixture)],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[i],got,want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=0,abs_tol=1e-6),(owners[i],cases[owners[i][0]],field,x,y)
    files=[ROOT/'mod/GAME/original/16'/name for name in('bomb.lua','runtime.lua','engine.lua','timer.lua','ui_ascii.lua')]+[Path(__file__)]
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,scope='完整原始40DE30，冻结位置/数值、七级ARGB、原始ASCII文字属性与截断金额、四倍率倒计时和180帧以上连续生命周期；408260文字提交为显式记录边界。宿主重绘消费原作帧缓存，原生UI仍需单独验收。',sha256={str(x):hashlib.sha256(x.read_bytes()).hexdigest()for x in files})
    (ROOT/'tools/official-six/verification-th16-bomb-release-text.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16释放奖励原EXE对照通过',len(cases),'组',len(actual),'帧')
if __name__=='__main__':main()
