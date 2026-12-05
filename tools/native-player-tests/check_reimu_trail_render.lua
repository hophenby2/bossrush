-- 两类子机弹共用原作ANM绘制；强化、负缩放、朝向保持一致，删除旧残影后不改逻辑字段。
local noop=function()end
for _,key in ipairs({'LoadTexture','LoadImage','LoadImageGroup','LoadAnimation','LoadPS',
    'SetImageCenter','SetAnimationState','CopyImage','SetImageState'})do _G[key]=noop end
function Class(base)return {base=base}end
player_class={};player_bullet_straight={};player_bullet_trail={};object={}
local calls={}
OriginalANM={draw=function(...)calls[#calls+1]={...}end}
dofile('THlib/player/reimu/reimu.lua')
local checks=0
for _,kind in ipairs({'needle','trail'})do
    for _,factor in ipairs({.01,1,1.98,5})do for _,scale in ipairs({-.5,1,2})do
        local vm={follow=true}
        local o={x=3,y=-5,rot=37,hscale=scale,vscale=.75,reimu_vm=vm,dmg=kind=='needle' and .75 or .40625}
        GameDrops={bulletScale=function()return factor end}
        calls={};reimu_player.bullets[kind].render(o)
        assert(#calls==1,'不应重复绘制旧圆弹或残影')
        local c=calls[1]
        assert(c[1]==vm and c[2]==3 and c[3]==-5 and c[4]==0 and c[5]==scale*factor
            and c[6]==.75*factor and c[7]==1 and c[10]==37,'ANM位置、缩放或跟随朝向错误')
        assert(o.hscale==scale and o.vscale==.75 and o.dmg==(kind=='needle' and .75 or .40625),'绘制改写逻辑字段')
        checks=checks+1
    end end
end
print('两类灵梦诱导札ANM绘制、缩放、朝向及伤害字段检查通过：'..checks..'组')
