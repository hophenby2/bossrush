#!/usr/bin/env python3
"""TH16完整472030：上下文变量插值91/92、结束帧写回、阻塞及随机环93。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from pe32_oracle import REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_XMM1
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local Actor=dofile('mod/GAME/original/16/actor.lua')
local V=dofile('mod/GAME/original/modern_vm.lua');local R=dofile('mod/GAME/original/16/random.lua')
for _,c in ipairs(dofile(arg[1]))do
 local random=R.new(12345);local frame=0;local host={scale=function()return c.scale end,read_global=function(_,id)
  if id==-9998 then return R.signed_angle(random)end;assert(id==-9987);return R.signed(random)
 end,command=function(v,row)if row.op==902 then return Actor.command({},v,row)end;return frame<8 and'yield'or true end}
 local v=V.new({game=16,programs={main=c.rows}},'main',host)
 for n=1,80 do frame=n;assert(V.tick(v,1));local out={v.pc,v.time,v.top,v.frame,random.seed,random.calls}
  for i=0,3 do out[#out+1]=V.read(v,{var=i*4},'f')end
  for _,slot in ipairs({0,7})do local q=v.float_curves[slot]
   for _,key in ipairs({'initial','goal','bezier_1','bezier_2','current'})do out[#out+1]=q[key][1]end
   for _,key in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=q.time[key]end
   out[#out+1]=q.duration;out[#out+1]=q.mode
  end
  for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def arg(value,kind='i',variable=False):return {'type':kind,'var'if variable else'value':value}
def row(time,op,*args):return dict(time=time,op=op,args=list(args),mask=255)
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity)
    full,ctx=o.full,o.context;o.pack(full,'I',0x4921a8);o.pack(full+0x120c+0x44b8,'I',full)
    def blocked(uc,address,size,user):
        op=o.unpack(o.code+o.unpack(ctx+8,'i')[0]+4,'H')[0]
        if op==902:return
        assert op==900,op
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        uc.reg_write(REGISTERS['eax'],0xffffffff if state['frame']<8 else 0);uc.reg_write(REGISTERS['esp'],sp+4);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,blocked,begin=0x41dcb0,end=0x41dcb0)
    cases=[];expected=[];owners=[];state={}
    for op,mode,scale in itertools.product((91,92),range(32),(.5,.995,1.5)):
        args=[arg(0),arg(0,'f',True),arg(17),arg(mode),arg(-1.25,'f'),arg(8.5,'f')]
        if op==92:args.extend((arg(.75,'f'),arg(-.5,'f')))
        rows=[row(0,40,arg(16)),row(0,22),row(0,30),row(0,31),row(0,902),row(0,op,*args),row(0,91,arg(7),arg(4,'f',True),arg(40),arg(17),arg(1.25,'f'),arg(-.5,'f')),
              row(4,900),row(9,op,*args),row(23,93,arg(8,'f',True),arg(12,'f',True),arg(12.5,'f'),arg(36.75,'f')),row(10000,1)]
        c=dict(op=op,mode=mode,scale=scale,rows=rows);cases.append(c);offsets={};blob=bytearray()
        for index,r in enumerate(rows,1):
            offsets[len(blob)]=index;mask=0;payload=bytearray()
            for n,v in enumerate(r['args']):
                if 'var'in v:mask|=1<<n
                payload.extend(struct.pack('<'+v['type'],v.get('var',v.get('value'))))
            blob.extend(struct.pack('<iHHHBBI',r['time'],r['op'],16+len(payload),mask,255,len(r['args']),0)+payload)
        o.write(o.code,blob);o.write(ctx,bytes(0x1200));o.pack(ctx+0x1018,'I',full);o.pack(ctx+0x1020,'B',8);o.pack(ctx+0x100c,'i',20);o.pack(full+0xc,'I',ctx)
        o.pack(0x4a5788,'f',scale);o.pack(0x4a6d88,'HHI',12345,0,0)
        for frame in range(1,81):
            state['frame']=frame;o.uc.reg_write(UC_X86_REG_XMM1,0x3f800000);result=o.call(0x472030,ecx=ctx,budget=1000000);assert result==0
            top,base=o.unpack(ctx+0x100c,'2i');out=[offsets[o.unpack(ctx+8,'i')[0]],o.unpack(ctx,'f')[0],top/4,base/4,o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0],*o.unpack(ctx+12+base,'4f')]
            for slot in(0,7):out.extend(o.unpack(ctx+0x1024+slot*0x30,'5fiifIIii'))
            expected.append(out);owners.append((len(cases)-1,frame))
    with tempfile.TemporaryDirectory(prefix='th16-ecl-float-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(owners[n],len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=3e-6),(owners[n],cases[owners[n][0]]['op'],cases[owners[n][0]]['mode'],field,x,y)
    files=('mod/GAME/original/modern_vm.lua','mod/GAME/original/16/interpolation.lua','mod/GAME/original/16/timer.lua','mod/GAME/original/16/actor.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='完整472030、发布版22/30/31和原始41DCB0的902空分支、91/92八槽中的首尾槽/重启/32曲线/当前局部帧写回/阻塞帧、独立ECL时钟与全局倍率、93随机环和RNG；仅900对象阻塞由明确返回值边界提供，不含完整关卡/自机/绘制。',
        code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-ecl-float.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16 ECL变量插值与随机环原EXE对照通过',len(cases),'组、',len(actual),'帧，最大差',maximum)
if __name__=='__main__':main()
