#!/usr/bin/env python3
"""原始444E10执行真实SHT各射击记录，包含原生初始化回调和伤害源分配。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from export_modern_players import parse
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR,UC_X86_REG_XMM2
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local real=dofile;local ffi=require('ffi');local bit=require('bit');local fake={};local vms={};local animations={}
fake.create=function(_,archive,id)animations[#animations+1]={archive,id};local v={manager_id=1,flags_hi=0x40080,flags_lo=3,rotation={0,0,0},entity_pos={0,0,0}};vms[1]=v;return v end
fake.get=function(_,id)return vms[id]end
dofile=function(path)if path=='mod/GAME/original/16/anm_manager.lua'then return fake end;return real(path)end
local C=real('mod/GAME/original/16/player_shots.lua');dofile=real
local M=dofile('mod/GAME/original/16/player_motion.lua');local D=dofile('mod/GAME/original/16/player_damage.lua');local R=dofile('mod/GAME/original/16/random.lua');local T=dofile('mod/GAME/original/16/timer.lua')
local f32=dofile('mod/GAME/original/modern_vm.lua').f32
for _,c in ipairs(dofile(arg[1]))do
 animations={};local sounds={};local p=M.new(c.character,c.season,c.power,6,{},true);p.focused=c.focused;p.pos={x=-4.25,y=400,z=.25};p.animations={host={safe_random=R.new(12345),unsafe_random=R.new(456)}}
 for _,list in ipairs({p.main_options,p.season_options})do for i,o in ipairs(list)do o.current={x=(i*20-32)*128+17,y=(400-i*8)*128-19};o.angle=f32(-1.2+i*.05)end end
 C.init(p,{scale=function()return c.scale end,sound=function(id,x)sounds[#sounds+1]={id,x}end});local b=p.shots[0]
 b.flags,b.target_id,b.laser_hitting,b.laser_hit_anim=0x30,17,3,4;b.age.control=2
 local data=c.season_shot and p.season_data or p.data;local row=data.groups[c.group+1].shots[c.index+1]
 local result=C.create(p,c.ref,7,row);local m=b.motion;local a=D.get(p.areas,b.area);local out={result,b.flags,b.state,b.ref,b.area,b.damage,b.width,b.height,b.target_id,b.laser_hitting,b.laser_hit_anim}
 for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=b.age[k]end
 local floats=ffi.cast('float*',m);for i=0,15 do out[#out+1]=tonumber(floats[i])end;out[#out+1]=tonumber(m.flags)
 for i=0,15 do out[#out+1]=p.option_lasers[i]end
 out[#out+1]=p.animations.host.safe_random.seed;out[#out+1]=p.animations.host.safe_random.calls
 out[#out+1]=b.vm.rotation[3];out[#out+1]=b.vm.flags_lo
 for i=1,3 do out[#out+1]=b.vm.entity_pos[i]end
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end
 local bytes=ffi.string(a,ffi.sizeof(D.Type));local hex=(bytes:gsub('.',function(s)return string.format('%02x',s:byte())end))
 local suffix={hex,#animations};for _,r in ipairs(animations)do suffix[#suffix+1]=r[1];suffix[#suffix+1]=r[2]end;suffix[#suffix+1]=#sounds;for _,r in ipairs(sounds)do suffix[#suffix+1]=r[1];suffix[#suffix+1]=string.format('%.17g',r[2])end
 print(table.concat(out,' ')..' | '..table.concat(suffix,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def load_sht(o,address,raw):
    o.write(address,raw);count=struct.unpack_from('<H',raw,2)[0];base=0x190+count*4
    for i in range(count):
        offset=base+struct.unpack_from('<I',raw,0x190+i*4)[0];o.pack(address+0x190+i*4,'I',address+offset)
        while raw[offset]<128:
            for j,table in enumerate((0x4919c0,0x4919a0,0x4a6f04,0x491980)):
                callback=struct.unpack_from('<I',raw,offset+0x28+j*4)[0];o.pack(address+offset+0x28+j*4,'I',o.unpack(table+callback*4,'I')[0])
            offset+=0x58
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    owner=o.scratch;main=owner+0x40000;season=owner+0x50000;main_anm=owner+0x60000;season_anm=main_anm+0x1000;vm=main_anm+0x2000;b=owner+0x1110;o.pack(0x4a6ef8,'I',owner);o.pack(0x4c0f48,'I',main_anm+0x3000);animations=[];sounds=[];c={}
    def hook(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0
        if address==0x406380:
            out,script=o.unpack(sp+4,'2I');archive=c['season_file']if uc.reg_read(REGISTERS['ecx'])==season_anm else c['main_file'];animations.append([archive,script]);o.write(vm,bytes(0x5fc));o.pack(vm+0x530,'II',3,0x40080);o.pack(out,'I',1);result=out;pop=16
        elif address==0x46efa0:result=vm if o.unpack(sp+4,'I')[0]else 0;pop=4
        else:
            pan=struct.unpack('<f',struct.pack('<I',uc.reg_read(UC_X86_REG_XMM2)&0xffffffff))[0];sounds.append([o.unpack(sp+4,'i')[0],pan]);pop=4
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x406380,0x46efa0,0x45e1f0):o.uc.hook_add(UC_HOOK_CODE,hook,begin=at,end=at)
    cases=[];expected=[];suffixes=[];main_names=('pl00','pl02','pl03','pl01');season_names=('pl00sub','pl02sub','pl03sub','pl01sub','pl04sub')
    for seasonal in(False,True):
      for selection,name in enumerate(season_names if seasonal else main_names):
        data=parse((a.inputs/'th16'/(name+'.sht')).read_bytes(),16)
        for group,g in enumerate(data['groups']):
          for index,row in enumerate(g['shots']):
            character=0 if seasonal else selection;subseason=selection if seasonal else 0;cases.append(dict(character=character,season=subseason,power=400 if seasonal else group%5*100,focused=not seasonal and group>=5,season_shot=seasonal,group=group,index=index,ref=(0x10000 if seasonal else 0)|(group<<8)|index,scale=(.5,1,1.5)[index%3],main_file=main_names[character],season_file=season_names[subseason]))
    for c in cases:
        o.write(owner,bytes(0x2c900));o.pack(owner+12,'2I',main_anm,season_anm);o.pack(owner+0x2c788,'2I',main,season);o.pack(owner+0x610,'3f',-4.25,400,.25);o.pack(owner+0x165c8,'i',int(c['focused']));o.pack(0x4a57e4,'3i',c['power'],400,100);o.pack(0x4a5788,'f',c['scale']);o.pack(0x4a6d88,'HHI',12345,0,0)
        for address,name in((main,c['main_file']),(season,c['season_file'])):
            load_sht(o,address,(a.inputs/'th16'/(name+'.sht')).read_bytes())
        for start,count in((0x660,4),(0x9f0,8)):
            for i in range(1,count+1):
                at=owner+start+(i-1)*0xe4;o.pack(at+0x5c,'2i',(i*20-32)*128+17,(400-i*8)*128-19);o.pack(at+0xa8,'f',f(-1.2+i*.05))
        o.pack(b,'II',0x30,0);o.pack(b+0xc+16,'I',2);o.pack(b+0x90,'3i',17,3,4);animations.clear();sounds.clear();result=o.call(0x444e10,args=(c['ref'],7,owner+0x610),ecx=b)
        id=o.unpack(b+0xb0,'i')[0];out=[result,o.unpack(b,'I')[0],o.unpack(b+0x8c,'i')[0],o.unpack(b+0xac,'I')[0],id,*o.unpack(b+0x9c,'i2f'),*o.unpack(b+0x90,'3i'),*o.unpack(b+0xc,'iifII'),*o.unpack(b+0x48,'16fI'),*o.unpack(owner+0x165f8,'16i'),o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0],o.unpack(vm+0x40,'f')[0],o.unpack(vm+0x530,'I')[0],*o.unpack(vm+0x5e0,'3f')]
        expected.append(out);suffixes.append((o.read(owner+0xd114+(id-1)*0x94,0x94).hex(),[list(x)for x in animations],[list(x)for x in sounds]))
    with tempfile.TemporaryDirectory(prefix='th16-shot-create-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        left,right=line.split(' | ');got=list(map(float,left.split()));assert len(got)==len(want),(n,len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert abs(x-y)<=1e-6,(n,cases[n],field,x,y)
        words=right.split();hex,anims,sound=suffixes[n];assert words[0]==hex,(n,'伤害记录不同');at=1;count=int(words[at]);at+=1;assert count==len(anims)
        for archive,script in anims:assert words[at:at+2]==[archive,str(script)],(n,words[at:at+2],[archive,str(script)]);at+=2
        count=int(words[at]);at+=1;assert count==len(sound)
        for id,pan in sound:assert int(words[at])==id and abs(float(words[at+1])-pan)<=1e-6;(at:=at+2)
        assert at==len(words)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,scope='完整444E10及实际SHT创建回调、402FF0、444B20；全部九份SHT记录，主/季节、子机、随机角速、三个倍率、持久字段和原始伤害源。ANM创建/ID查询及声音为显式内存/记录边界；不包含动画、逐帧子弹或画面验收。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/player_shots.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-player-shot-create.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16自机子弹创建通过',len(cases),'记录，最大差',maximum)
if __name__=='__main__':main()
