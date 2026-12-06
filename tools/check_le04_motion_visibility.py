#!/usr/bin/env python3
"""移动/遮罩的Lua实现对照Le04原程序逐帧轨迹；仅使用隔离的内存夹具。"""
import json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
r=json.loads((ROOT/'tools/le04_effects/motion_visibility.json').read_text())
code="local L=dofile('mod/rogue_le04_effects.lua');local s={x=0,y=0};local px,py=0,0\n"
for pressed in r['slide_inputs']:
    dx=(int(3 in pressed)-int(5 in pressed))*4
    dy=(int(1 in pressed)-int(6 in pressed))*4
    cap=4
    if dx and dy: dx/=2**.5;dy/=2**.5;cap/=2**.5
    if 4 in pressed:dx*=.5;dy*=.5
    code+=f"do local x,y=L.slideStep(s,{dx},{dy},{cap},{cap});px,py=px+x,py+y;print(('slide %.8f %.8f %.8f %.8f'):format(px,py,s.x,s.y))end\n"
cases=[{'barrier':False,'inputs':r['slide_inputs'],'frames':r['slide']}]+r['slide_cases']
bridge_expected=[]
code+="lstg={world={l=0,r=400,b=0,t=460},var={}};local A=dofile('mod/rogue_affixes.lua')\n"
for index,case in enumerate(cases):
    code+="A.reset();A.slippery=true;local p={x=0,y=0,death=0,hspeed=4,lspeed=2}\n"
    if case['barrier']:code+="A.barrier={l=-10000,r=10000,b=-10000,t=10000}\n"
    direct_x=direct_y=0
    expected=[];bridge_expected.append(expected)
    for frame,pressed in enumerate(case['inputs']):
        dx=(int(3 in pressed)-int(5 in pressed))*4
        dy=(int(1 in pressed)-int(6 in pressed))*4
        if dx and dy:dx/=2**.5;dy/=2**.5
        if 4 in pressed:dx*=.5;dy*=.5
        rate=.5 if case['barrier'] else 1
        direct_x+=dx*rate;direct_y+=dy*rate
        original=case['frames'][frame]
        expected.append([(original[0]+direct_x)*.5,(original[1]+direct_y)*.5,original[2],original[3]])
        code+=f"do local x,y=A.playerMotion(p,{dx},{-dy});p.x,p.y=p.x+x,p.y+y;print(('bridge {index} {frame} %.8f %.8f %.8f %.8f'):format(p.x,-p.y,p._affix_slide.x,p._affix_slide.y))end\n"
code+="""
for level=1,3 do for age=0,150 do print('visibility',level,age,L.visibilityScale(level,age))end end
for age=0,10 do print('alpha',age,L.visibilityAlpha(age))end
local w={l=-192,r=192,b=-224,t=224}
print('gravity',L.gravity(w,false),L.gravity(w,true))
"""
out=subprocess.check_output(['luajit','-'],input=code,cwd=ROOT,text=True,encoding='utf-8')
i=count=0
for row in map(str.split,out.splitlines()):
    if row[0]=='slide':
        for got,want in zip(map(float,row[1:]),r['slide'][i]):
            assert abs(got-want)<.001,(i,got,want)
            count+=1
        i+=1
    elif row[0]=='bridge':
        case,frame=int(row[1]),int(row[2])
        for got,want in zip(map(float,row[3:]),bridge_expected[case][frame]):
            assert abs(got-want)<.001,('bridge',case,frame,got,want)
            count+=1
    elif row[0]=='visibility':
        level,age=int(row[1]),int(row[2]);got=float(row[3]);want=r['visibility'][str(18+level)][age][0]
        assert abs(got-want)<.00001;count+=1
    elif row[0]=='alpha':
        age=int(row[1]);assert abs(float(row[2])-r['mask_alphas'][age])<.001;count+=1
    elif row[0]=='gravity':
        down,up=map(float,row[1:]);assert abs(down+448/460)<1e-9 and abs(up-.3*448/460)<1e-9;count+=2
assert i==len(r['slide'])
print(f'Le04惯性核/视野原程序与项目半强度打滑逐帧对照通过：{count}项，含重力、松键/反向/斜向/低速和遮罩')
