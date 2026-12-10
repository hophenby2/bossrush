#!/usr/bin/env python3
"""原4273F0掉落工厂的三段容量、边界、计时、延迟和ANM请求对照。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local I=dofile('mod/GAME/original/12/items.lua')
for _,v in ipairs(dofile(arg[1]))do
 local animations={};local nextId=1
 local pool=I.new({event=function()end,animation=function(a,script,embedded,origin)
   local vm={color={0,0,0},alpha={0}};if not embedded then vm.native_id=nextId;nextId=nextId+1 end
   return vm
  end})
 pool.ring_index=v.ring_index;pool.ring_issues=v.ring_issues;pool.special_cursor=v.cursor
 if v.full then for i=0,615 do pool.slots[i].state=1 end end
 if v.occupied then pool.slots[616+v.ring_index].state=2 end
 local a=I.spawn(pool,v.kind,{v.x,200,0},v.angle,v.speed)
 local out={a.index,a.state,a.type,unpack(a.position)};for _,n in ipairs(a.velocity)do out[#out+1]=n end
 for _,n in ipairs({a.scalar,a.first_time.previous,a.first_time.current,a.first_time.fraction,a.second_time.previous,a.second_time.current,a.second_time.fraction,
  a.attracted,a.selection,a.variant,a.phase,a.primary_color,pool.ring_index,pool.ring_issues,pool.special_cursor,a.animation_id and a.animation_id.native_id or 0})do out[#out+1]=n end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    pool=0x10000000;o.uc.mem_map(pool,0x670000);point=o.scratch;file=point+0x1000;host=point+0x2000;vm=point+0x4000
    o.pack(0x4b44f0,'I',pool);o.pack(0x4b43c8,'I',host);o.pack(host+0x4,'I',file)
    # 工厂读取的是同一 actor-files owner 的 +4DEBDC 槽。
    o.uc.mem_map(0x20000000,0x4e0000);o.pack(0x4b43c8,'I',0x20000000);o.pack(0x20000000+0x4debdc,'I',file)
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    next_id=[1]
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];count=0;result=0
        if address==0x454d10:count=2
        elif address==0x4621c0:result=vm
        elif address==0x461250:
            destination=uc.reg_read(REGISTERS['eax']);o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination
        elif address==0x4615a0:
            destination=o.unpack(sp+8,'I')[0];o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination;count=4
        elif address==0x453e20:count=1
        elif address==0x453d90:pass
        else:raise AssertionError(hex(address))
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x454d10,0x4621c0,0x461250,0x4615a0,0x453e20,0x453d90):o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    cases=[dict(kind=kind,x=x,angle=angle,speed=speed,full=full,occupied=False,ring_index=0,ring_issues=0,cursor=cursor)
        for kind,x,angle,speed,full,cursor in itertools.product(range(19),(-256,-192,32,192,256),(-1.5,.75),(0,3),(False,True),(0,1))]
    cases.extend(dict(kind=9,x=32,angle=.75,speed=3,full=False,occupied=occupied,ring_index=index,ring_issues=issues,cursor=0)
        for index,issues,occupied in itertools.product((0,17,1023,2047),(254,255,510,511,1022,1023),(False,True)))
    expected=[]
    for ci,c in enumerate(cases):
        o.write(pool,bytes(0x666fe4));next_id[0]=1
        if c['full']:
            for i in range(616):o.pack(pool+0x14+i*0x9d8+0x9b0,'I',1)
        if c['occupied']:o.pack(pool+0x14+(616+c['ring_index'])*0x9d8+0x9b0,'I',2)
        o.pack(pool+0x666fd8,'3I',c['ring_index'],c['ring_issues'],c['cursor']);o.pack(point,'3f',c['x'],200,0)
        args=(c['kind'],point,*struct.unpack('<2I',struct.pack('<2f',c['angle'],c['speed'])))
        try:record=o.call(0x4273f0,args=args)
        except Exception as error:raise AssertionError((ci,c,hex(o.uc.reg_read(REGISTERS['eip']))))from error
        index=(record-pool-0x14)//0x9d8
        expected.append([index,o.unpack(record+0x9b0,'i')[0],o.unpack(record+0x9b4,'i')[0],*o.unpack(record+0x96c,'6f'),o.unpack(record+0x984,'f')[0],
            *o.unpack(record+0x988,'iif'),*o.unpack(record+0x99c,'iif'),*o.unpack(record+0x9b8,'4i'),o.unpack(record+0x3bc,'I')[0],*o.unpack(pool+0x666fd8,'3I'),o.unpack(record+0x968,'I')[0]])
    with tempfile.TemporaryDirectory(prefix='th12-items-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(i,left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(i,cases[i],k,x,y,left,right)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/items.lua').read_bytes()).hexdigest(),
        'scope':'4273F0完整原始掉落工厂，普通/特殊满池、2048槽回绕和256/512/1024延迟边界；动画分配/绑定和声音为服务边界，不含掉落物更新、收取、UFO生命周期或原生游戏验收'}
    (ROOT/'tools/official-six/verification-th12-items.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 掉落工厂差分',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
