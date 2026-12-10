#!/usr/bin/env python3
"""TH16完整431B30/432F40/433720及三个真实ANM；GPU提交为显式边界。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from check_th16_anm_vm import read_anm
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local L=dofile('mod/GAME/original/16/laser_line.lua');local P=dofile('mod/GAME/original/16/laser_packets.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua');local X=dofile('mod/GAME/original/16/laser_visuals.lua');local R=dofile('mod/GAME/original/16/random.lua')
local I=dofile('mod/GAME/original/16/laser_infinite.lua');local T=dofile('mod/GAME/original/16/timer.lua')
local function snapshot(l,result)
 local out={result,l.state,l.position.x,l.position.y,l.position.z,l.angle,l.hit_length,l.width,l.length,l.start_offset}
 for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=l.timer[k]end
 local vms={l.body,l.origin};if l.tip then vms[#vms+1]=l.tip end
 for _,v in ipairs(vms)do
  for _,n in ipairs({v.id,v.pc,v.return_pc,v.flags_lo%4294967296,v.flags_hi%4294967296,v.layer,v.pending_interrupt,v.last_sprite_time,v.sprite_id or 0})do out[#out+1]=n end
  for _,k in ipairs({'pos','rotation','scale','scale_2','sprite_size','color_1','color_2','entity_pos'})do for _,n in ipairs(v[k])do out[#out+1]=n end end
  for _,t in ipairs({v.script_time,v.time_in_script,v.return_time})do for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=t[k]end end
 end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
for _,c in ipairs(dofile(arg[1]))do
 local scale=1;local m=A.new({safe_random=R.new(123),unsafe_random=R.new(456),scale=function()return scale end})
 local impl=c.laser_kind==1 and I or L
 local l=impl.new({visuals=X.new(m,function()end),contact=function()return 0 end});local p=ffi.new(P.types[c.laser_kind])
 p.start_pos.x,p.start_pos.y,p.start_pos.z,p.ang_aim,p.laser_new_arg_1,p.laser_new_arg_2,p.laser_new_arg_4,p.speed=12.25,64.5,.125,c.angle,48,128,12,1.25
 p.shot_sfx,p.shot_transform_sfx=-1,-1
 if c.laser_kind==0 then p.bullet_type,p.bullet_color=c.kind,c.color
 else p.type,p.color=c.kind,c.color;p.start_time,p.expand_time,p.duration,p.shrink_time=4,5,12,5;p.laser_st_rotation=.125;p.velocity.x,p.velocity.y,p.velocity.z=.125,-.25,.5 end
 impl.initialize(l,p,{});snapshot(l,0);scale=c.scale
 for frame=1,80 do
  local result=impl.tick(l,scale);if result==0 then impl.draw(l);if c.laser_kind==1 then T.tick(l.timer,scale)end end
  snapshot(l,result);if result~=0 then break end
 end
end
'''
def bits(v):return struct.unpack('<I',struct.pack('<f',v))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);ap.add_argument('--kind',choices=('line','infinite'),default='line');a=ap.parse_args();laser_kind=int(a.kind=='infinite')
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];raw=(a.inputs/'th16/bullet.anm').read_bytes();assert hashlib.sha256(raw).hexdigest()==meta['inputs']['files']['bullet.anm']['sha256']
    sprites,scripts=read_anm(raw);o=PE32Oracle(identity['path'],identity['sha256'])
    at=o.scratch;manager=at+0x10000;loaded=at+0x20000;ptrs=at+0x21000;code=at+0x30000;spriteptr=at+0x50000;prototypes=at+0x60000;packet=at+0xe0000
    o.pack(0x4c0f48,'I',0x5000000);o.uc.mem_map(0x5000000,4096);o.uc.mem_map(0x684f000,4096);o.pack(0x684f4f0,'I',loaded)
    o.pack(0x4a6ee0,'I',manager);o.pack(manager+0x604,'I',loaded);o.pack(loaded+0x108,'2I',1,prototypes);o.pack(loaded+0x11c,'2I',spriteptr,ptrs)
    for id,(x,y,w,h)in sprites.items():
        p=spriteptr+id*0x44;o.pack(p+0x1c,'2f',512,512);o.pack(p+0x24,'4f',x/512,y/512,(x+w)/512,(y+h)/512);o.pack(p+0x34,'4f',h,w,1,1)
    for id,(blob,offsets)in scripts.items():o.write(code,blob);o.pack(ptrs+id*4,'I',code);code+=len(blob)
    assert code<spriteptr
    # 负精灵指令从AsciiManager取得258；保留原始绑定路径，不拦截游戏函数。
    ascii=0x7000000;o.uc.mem_map(ascii,0x100000);ascii_loaded=ascii+0x20000;ascii_sprites=ascii+0x30000
    o.pack(0x4a6d98,'I',ascii);o.pack(ascii+0x19240,'I',ascii_loaded);o.pack(ascii_loaded+0x108,'I',1);o.pack(ascii_loaded+0x11c,'I',ascii_sprites)
    ascii_data,_=read_anm((a.inputs/'th16/ascii.anm').read_bytes())
    for id,(x,y,w,h)in ascii_data.items():
        p=ascii_sprites+id*0x44;o.pack(p+0x1c,'2f',512,512);o.pack(p+0x24,'4f',x/512,y/512,(x+w)/512,(y+h)/512);o.pack(p+0x34,'4f',h,w,1,1)
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];count=1
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    contact=o.unpack(0x4923b8+0x34,'I')[0]
    for addr in (0x433510,contact,0x468490):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=addr,end=addr)
    cases=[dict(kind=kind,color=color,scale=scale,angle=struct.unpack('<f',struct.pack('<f',1.25))[0],laser_kind=laser_kind)for kind,color,scale in itertools.product(range(44),(0,1),(.5,1))]
    expected=[];owners=[]
    def snapshot(result,ci,frame):
        out=[result,o.unpack(at+0x10,'i')[0],*o.unpack(at+0x54,'3f'),*o.unpack(at+0x6c,'5f'),*o.unpack(at+0x18,'iifII')]
        for offset in((0x950,0xf4c)if laser_kind else(0x92c,0xf28,0x1524)):
            vm=at+offset;id=o.unpack(vm+0x24,'i')[0];offsets=scripts[id][1];pc=o.unpack(vm+0x28,'i')[0];ret=o.unpack(vm+0x14,'i')[0]
            out.extend((id,offsets[pc]if pc>=0 else pc,offsets.get(ret,1),*o.unpack(vm+0x530,'2I'),o.unpack(vm+0x18,'i')[0],*o.unpack(vm+0x490,'2i'),o.unpack(vm+0x20,'i')[0]))
            out.extend(o.unpack(vm+0x2c,'6f'));out.extend(o.unpack(vm+0x50,'4f'));out.extend(o.unpack(vm+0x70,'2f'))
            for field in(0x520,0x524):b,g,r,alpha=o.unpack(vm+field,'4B');out.extend((r,g,b,alpha))
            out.extend(o.unpack(vm+0x5e0,'3f'))
            for field in(0x540,0x554,0):out.extend(o.unpack(vm+field,'iifII'))
        expected.append(out);owners.append((ci,frame))
    for ci,c in enumerate(cases):
        o.pack(0x4a6d80,'HHI',456,0,0);o.pack(0x4a6d88,'HHI',123,0,0);o.pack(0x4a5788,'f',1)
        for id in sorted(scripts):
            vm=prototypes+id*0x5fc;o.write(vm,bytes(0x5fc));o.call(0x45f020,args=(vm,id),ecx=loaded)
            for off in(0x540,0x554):o.pack(vm+off,'iifII',-2,-1,-1,0,1)
            try:o.call(0x45f980,ecx=vm)
            except Exception as e:raise RuntimeError(('ANM原型',id,hex(o.uc.reg_read(REGISTERS['eip']))))from e
        o.write(at,bytes(0x1b20));o.call(0x431860 if laser_kind else 0x431130,ecx=at,budget=1000000)
        o.write(packet,bytes(0x378))
        if laser_kind:
            o.pack(packet,'12f',12.25,64.5,.125,.125,-.25,.5,c['angle'],.125,128,48,12,1.25)
            o.pack(packet+0x30,'6i',4,5,12,5,-1,-1);o.pack(packet+0x54,'2i',c['kind'],c['color'])
        else:o.pack(packet,'9f',12.25,64.5,.125,c['angle'],128,48,0,12,1.25);o.pack(packet+0x24,'2i',c['kind'],c['color']);o.pack(packet+0x350,'2i',-1,-1)
        try:o.call(0x435050 if laser_kind else 0x431b30,args=(packet,),ecx=at,budget=1000000)
        except Exception as e:raise RuntimeError((c,'激光创建',hex(o.uc.reg_read(REGISTERS['eip'])),hex(o.uc.reg_read(REGISTERS['ecx']))))from e
        snapshot(0,ci,0);o.pack(0x4a5788,'f',c['scale'])
        for frame in range(1,81):
            result=o.call(0x4352f0 if laser_kind else 0x432f40,ecx=at)
            if result==0:
                o.call(0x4357a0 if laser_kind else 0x433720,ecx=at)
                if laser_kind:o.call(0x406190,args=(0,),ecx=at+0x18)
            snapshot(result,ci,frame)
            if result:break
    with tempfile.TemporaryDirectory(prefix='th16-laser-visuals-')as rawdir:
        p=Path(rawdir);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(cases[owners[n][0]],owners[n][1],field,x,y)
    files=('laser_line.lua','laser_infinite.lua','laser_visuals.lua','anm_manager.lua','anm_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],anm_sha256=hashlib.sha256(raw).hexdigest(),cases=len(cases),frames=len(actual),max_absolute_error=maximum,
      scope=('无限类435050/4352F0/4357A0及406190主时钟，预警/展开/维持/消失、旋转/速度和两个真实ANM'if laser_kind else'直线类431B30/432F40/433720及三个真实ANM')+'；44弹型、两颜色/倍率、原型负帧及起点/尖端条件、映射、时间轴、旋转、锚点/缩放。只在玩家接触及GPU draw_vm提交处设显式边界；不含像素。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    target='verification-th16-laser-infinite.json'if laser_kind else'verification-th16-laser-visuals.json'
    (ROOT/'tools/official-six'/target).write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16激光创建/真实ANM原EXE通过',a.kind,len(cases),'组',len(actual),'帧，最大差',maximum)
if __name__=='__main__':main()
