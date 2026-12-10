#!/usr/bin/env python3
"""执行TH16原始四角及465280，核对像素中心、UV、裁剪及最终顶点色。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_EAX,UC_X86_REG_ESP,UC_X86_REG_EIP,UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local S=dofile('mod/GAME/original/16/anm_sprite.lua')
for _,c in ipairs(dofile(arg[1]))do
 local v=c.vm;if c.parent then v.parent=c.parent;v.root=c.parent end
 local quad=S.quad(v,c.context);local out={quad and 1 or 0}
 for _,p in ipairs(v.last_rendered_quad)do for _,x in ipairs(p)do out[#out+1]=x end end
 for _,x in ipairs(v.mixed_inherited_color)do out[#out+1]=x end
 if quad then for _,p in ipairs(quad)do for n=1,5 do out[#out+1]=p[n]end;for _,x in ipairs(p[6])do out[#out+1]=x end end end
 for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '))
end
'''
def color(o,address,values):r,g,b,a=values;o.pack(address,'4B',b,g,r,a)
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    vm=o.scratch;parent=vm+0x1000;loaded=vm+0x2000;sprite=vm+0x3000;camera=vm+0x4000;corners=vm+0x5000;mgr=0x5000000
    o.uc.mem_map(mgr,0x1d00000);o.pack(0x4c0f48,'I',mgr);o.pack(mgr+0x184f4f0,'I',loaded);o.pack(loaded+0x11c,'I',sprite);o.pack(0x4c17b8,'I',camera)
    o.pack(camera+0xe0,'4I',0,0,640,480);o.pack(mgr+0x184fbb6,'B',1);o.pack(mgr+0xd0,'2f',.25,-.5)
    written=[False]
    def gpu_boundary(uc,address,size,user):
        if address==0x465b50:written[0]=True
        sp=uc.reg_read(UC_X86_REG_ESP);pc=o.unpack(sp,'I')[0];uc.reg_write(UC_X86_REG_EAX,0);uc.reg_write(UC_X86_REG_ESP,sp+8);uc.reg_write(UC_X86_REG_EIP,pc)
    for at in(0x464f10,0x465b50):o.uc.hook_add(UC_HOOK_CODE,gpu_boundary,begin=at,end=at)
    cases=[];expected=[]
    for mode,cmode,tinted,inherited,(x,y),uvmode in itertools.product(range(4),range(4),(False,True),(False,True),((12.5,128),(800,800),(-320.25,16.5)),range(3)):
        v=dict(flags_lo=3|(mode<<25)|(cmode<<17),flags_hi=(1<<18)|(0x2000000 if inherited else 0),
            entity_pos=[x,y,.25],pos=[.125,-.25,.125],pos_2=[0,0,0],rotation=[0,0,.7],scale=[-.75,1.25],scale_2=[.5,1.5],
            sprite_size=[48,24],anchor_offset=[2.25,-1.75],color_1=[80,160,240,128],color_2=[240,90,20,200],mixed_inherited_color=[0,0,0,0],
            uv_quad=[[.125,.25],[.375,.25],[.125,.75],[.375,.75]],uv_scroll_pos=[.75,-.25],uv_scale=([.5,1.25],[-1,1],[0,2])[uvmode])
        p=dict(flags_lo=0,flags_hi=0,entity_pos=[12,24,.5],pos=[1,2,.25],pos_2=[0,0,0],rotation=[0,0,.25],scale=[1.25,.75],scale_2=[1,1],mixed_inherited_color=[120,200,40,160])if inherited else None
        context=dict(screen_scale=1,game_origin=[320,16],hud_origin=[300,24],camera_offset=[.25,-.5],viewport=[0,0,640,480],tint=[80,160,255,40]if tinted else None)
        c=dict(vm=v,parent=p,context=context);cases.append(c);o.write(vm,bytes(0x5fc));o.write(parent,bytes(0x5fc))
        for address,data in((vm,v),(parent,p)):
            if not data:continue
            o.pack(address+0x530,'2I',data['flags_lo'],data['flags_hi']);o.pack(address+0x5e0,'3f',*data['entity_pos']);o.pack(address+0x2c,'6f',*data['pos'],*data['rotation'])
            o.pack(address+0x4e0,'3f',*data['pos_2']);o.pack(address+0x50,'4f',*data['scale'],*data['scale_2']);color(o,address+0x528,data['mixed_inherited_color'])
        if p:o.pack(vm+0x5ac,'2I',parent,parent)
        o.pack(vm+0x70,'2f',*v['sprite_size']);o.pack(vm+0x80,'2f',*v['anchor_offset']);o.pack(vm+0x78,'2f',*v['uv_scroll_pos']);o.pack(vm+0x68,'2f',*v['uv_scale'])
        color(o,vm+0x520,v['color_1']);color(o,vm+0x524,v['color_2']);o.pack(vm+0x3a8,'8f',*(x for point in v['uv_quad']for x in point))
        o.pack(mgr+0x1c7fd8c,'i',int(tinted));color(o,mgr+0x1c7fd88,context['tint']or[128]*4)
        o.pack(0x4d9d34,'f',1);o.pack(0x4d9d48,'4i',300,24,320,16)
        o.call(0x4660b0 if mode in(1,3)else 0x465c40,args=(vm,corners,corners+12,corners+24,corners+36))
        for n in range(4):o.pack(0x4df830+n*28,'4f',*o.unpack(corners+n*12,'3f'),1)
        written[0]=False;o.call(0x465280,args=(vm,int(mode==0)),ecx=mgr)
        row=[int(written[0]),*o.unpack(vm+0x4ec,'12f')];b,g,r,alpha=o.unpack(vm+0x528,'4B');row.extend((r,g,b,alpha))
        if written[0]:
            for n in range(4):
                at=0x4df830+n*28;row.extend(o.unpack(at,'3f'));row.extend(o.unpack(at+20,'2f'));b,g,r,alpha=o.unpack(at+16,'4B');row.extend((r,g,b,alpha))
        expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-anm-sprite-')as raw:
        t=Path(raw);(t/'cases.lua').write_text('return {\n'+',\n'.join('(function()return '+lua(c)+' end)()'for c in cases)+'\n}');(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want),(n,len(got),len(want))
        for field,(x,y)in enumerate(zip(want,got)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n,field,x,y,cases[n])
    files=('mod/GAME/original/16/anm_sprite.lua','mod/GAME/original/16/anm_geometry.lua','mod/GAME/original/modern_vm.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),max_absolute_error=maximum,
        scope='原始465C40/4660B0及465280二维顶点生成；四模式、四色模式、父色/全局色、UV缩放、相机偏移、像素中心与视口裁剪。仅GPU状态提交464F10和批次写入465B50为边界夹具；不验证实际采样/混合/像素或整游戏。',
        code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-anm-sprite.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 ANM二维顶点原EXE对照通过',len(cases),'组，最大差值',maximum)
if __name__=='__main__':main()
