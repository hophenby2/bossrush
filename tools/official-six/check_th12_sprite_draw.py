#!/usr/bin/env python3
"""实际45C900→459E50提交顶点与Lua绘制调用对照；D3D状态/批次提交为捕获边界。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
dofile('THlib/anm/original.lua')
local draws={};lstg={AndroidRenderSprite=true};Color=function(a,r,g,b)return a*16777216+r*65536+g*256+b end
GetTextureSize=function()return 256,256 end
RenderTexture=function(_,_,...)draws[#draws+1]={...}end
OriginalANM.sprite_resource=function()return{0,10,20,36,15,tex='fixture',uvx=1,uvy=1}end
for _,c in ipairs(dofile(arg[1]))do
 draws={}
 local v={visible=true,sprite=0,data={game=12},drawmode=c.mode,scale=c.scale,rotation={0,0,c.angle},
  position={7.25,-12.5,0},other_position={-.5,3.25,0},anchor_x=c.ax,anchor_y=c.ay,children={},
  sprite_width=c.width,alpha={c.alpha},alpha2={90},color={64,128,192},color2={220,30,50},secondary=c.secondary,scale2=c.uv_scale,
  u=.125,v=-.0625,blend=''}
 if c.parent then v.parent={scale={1.25,-.75},rotation={0,0,.25},position={1.5,3.25,0},other_position={7,8,0}}end
 OriginalANM.draw_vm(v,201.75,-166.5)
 if #draws==0 then assert(c.alpha==0);print('')else
 assert(#draws==1,'没有走原生TR/BL对角线的四角提交')
 local points={draws[1][1],draws[1][2],draws[1][4],draws[1][3]};local out={}
 for _,p in ipairs(points)do for _,n in ipairs(p)do out[#out+1]=string.format('%.17g',n)end end
 print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    renderer=0x2100000;o.uc.mem_map(renderer,0x900000)
    vm=o.scratch;parent=vm+0x1000;sprite=vm+0x2000;camera=vm+0x3000;captured=[]
    o.pack(0x4cee34,'I',camera);o.pack(camera+0xcc,'4I',0,0,640,480);o.pack(renderer+0x4b5642,'B',1)
    def ret(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);target=o.unpack(sp,'I')[0];uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4);uc.reg_write(REGISTERS['eip'],target)
    def append(uc,address,size,user):
        p=uc.reg_read(REGISTERS['edx'])
        for i in range(4):
            x,y,z,rhw,color,u,v=o.unpack(p+i*28,'4fI2f');captured.extend((x+.5,-(y+.5),z,u*256,v*256,color))
        ret(uc,address,size,user)
    o.uc.hook_add(UC_HOOK_CODE,ret,begin=0x459cf0,end=0x459cf0);o.uc.hook_add(UC_HOOK_CODE,append,begin=0x45a4a0,end=0x45a4a0)
    cases=[dict(mode=m,ax=ax,ay=ay,scale=s,angle=t,parent=p,secondary=co,width=w,alpha=alpha,uv_scale=uv)
           for m,ax,ay,s,t,p,co,w,alpha,uv in itertools.product(range(4),range(3),range(3),((1,1),(-.75,1.5)),(0,.7),
               (False,True),(False,True),(36,66),(0,230),((1,1),(2,-.5)))]
    expected=[]
    for c in cases:
        captured.clear();o.write(vm,bytes(0x1000));o.write(parent,bytes(0x500))
        o.pack(vm+0x40,'2f',*c['scale']);o.pack(vm+0x2c,'f',c['angle']);o.pack(vm+0x58,'4f',c['width'],15,.125,-.0625)
        o.pack(vm+0x50,'2f',*c['uv_scale'])
        o.pack(vm+0x424,'9f',7.25,-12.5,0,201.75,166.5,0,-.5,3.25,0)
        o.pack(vm+0x3bc,'2I',(c['alpha']<<24)|0x4080c0,0x5adc1e32);o.pack(vm+0x3f4,'I',sprite)
        o.pack(vm+0x47c,'I',3|(c['mode']<<23)|(c['ax']<<19)|(c['ay']<<21)|(int(c['secondary'])<<16))
        for i,(u,v)in enumerate(((10,20),(46,20),(10,35),(46,35))):o.pack(vm+0x7c+i*8,'2f',u/256,v/256)
        if c['parent']:
            o.pack(vm+0x3c,'I',parent);o.pack(parent+0x40,'2f',1.25,-.75);o.pack(parent+0x2c,'f',.25)
            o.pack(parent+0x424,'9f',1.5,3.25,0,0,0,0,7,8,0)
        for i in range(4):o.pack(0x4d47e8+i*28,'4fI2f',0,0,0,1,0,0,0)
        try:o.call(0x45c900,args=(renderer,),eax=vm)
        except Exception as error:raise AssertionError((c,hex(o.uc.reg_read(REGISTERS['eip']))))from error
        assert len(captured)==(24 if c['alpha']else 0),c;expected.append(captured[:])
    with tempfile.TemporaryDirectory(prefix='th12-sprite-draw-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for c,wanted,line in zip(cases,expected,actual):
        got=list(map(float,line.split()));assert len(got)==len(wanted)
        for i,(x,y)in enumerate(zip(wanted,got)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=3e-7,abs_tol=4e-5),(c,i,x,y)
    paths=['THlib/anm/original.lua','mod/GAME/original/12/anm_sprite.lua','mod/GAME/original/12/anm_quad.lua']
    vertices=sum(len(r)//6 for r in expected)
    receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),vertices=vertices,max_absolute_error=maximum,
        runtime_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths},
        scope='45C900完整二维模式0..3调用459E50，捕获实际提交的XY/Z/UV/ARGB；锚点、负缩放、旋转、父VM、备用色与回调宽度；Lua经正式OriginalANM.draw_vm；D3D状态/批次提交及纹理资源为服务边界，包含D3D到Metal半像素换算，不含像素截图或完整游戏验收。')
    (ROOT/'tools/official-six/verification-th12-sprite-draw.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12二维精灵实际提交',len(cases),'组、',vertices,'顶点通过，最大差',maximum)
if __name__=='__main__':main()
