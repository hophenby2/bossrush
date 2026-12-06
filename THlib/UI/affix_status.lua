-- 词条的HUD状态标记；沿用Le04原版笼子透明图，不推进任何战斗或动画时钟。
local S={CLOSE_FRAMES=30}
local texture='rogue_le04_bomb_cage'
local function state()
    local run=lstg.var.rogue_run
    if not run or run.mode~='affixed' or run.finished or run.preparing then return end
    local s=run.affixes
    if s and s.active then return RogueAffixes,s end
end
function S.prepare()
    if CheckRes('tex',texture) then return end
    local pool=GetResourceStatus();SetResourceStatus('global')
    LoadTexture(texture,'Resources/UI/le04_effects/bom_seal.png')
    SetResourceStatus(pool)
end
function S.progress()
    local a,s=state()
    if not a or not a.bomb_seal or a.bomb_unseal then return 0 end
    -- combatAge包含词条预告；必须从正式开战计时，否则首次绘制时笼子已经完全盖合。
    local t=math.max(0,math.min(1,(s.activeAge or 0)/S.CLOSE_FRAMES))
    return 1-(1-t)^3
end
function S.speedLocked()
    local a=state()
    return a and a.focus~=nil or false
end
local function tint(alpha)
    -- 原图是黑色透明笼子；加色混合使原轮廓在项目深色界面上仍然清楚。
    return Color(alpha or 255,215,225,235)
end
function S.inventory(x1,x2,y,size,alpha)
    local t=S.progress();if t<=0 then return false end
    S.prepare()
    local edge=x1+(x2-x1)*t
    local half=(size+6)/2;local c=tint(alpha)
    -- 横向库存将长笼转90度并沿长边滑入，裁切在本行内，不遮住相邻残机显示。
    local v=16+304*t
    RenderTexture(texture,'add+alpha',
        {x1,y+half,.5,0,v,c},{edge,y+half,.5,0,16,c},
        {edge,y-half,.5,50,16,c},{x1,y-half,.5,50,v,c})
    return true
end
local function slash(x,y,dx,dy,width)
    local scale=width/(2*math.sqrt(dx*dx+dy*dy))
    local nx,ny=-dy*scale,dx*scale
    Render4V('white',x-dx+nx,y-dy+ny,.5,x+dx+nx,y+dy+ny,.5,
        x+dx-nx,y+dy-ny,.5,x-dx-nx,y-dy-ny,.5)
end
local function cross(x,y,radius,alpha)
    local r=radius*.62;alpha=alpha or 255
    SetImageState('white','',Color(alpha*.9,0,0,0))
    slash(x,y,r,r,9);slash(x,y,r,-r,9)
    SetImageState('white','',Color(alpha,255,55,65))
    slash(x,y,r,r,5);slash(x,y,r,-r,5)
    return true
end
function S.slowButton(x,y,radius,alpha)
    if not S.speedLocked() then return false end
    return cross(x,y,radius,alpha)
end
function S.bombButton(x,y,radius,alpha)
    local a=state()
    if not a or not a.bomb_seal or a.bomb_unseal then return false end
    return cross(x,y,radius,alpha)
end
AffixStatus=S
return S
