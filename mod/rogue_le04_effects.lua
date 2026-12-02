-- Le04 1.20f CN：数值由原程序逐帧执行核对，见tools/le04_effects/native_reference.json。
local L={TAU=6.283185307178,FIELD_WIDTH=400,FIELD_HEIGHT=460}
local difficulties={easy=0,normal=1,hard=2,lunatic=3,extra=4,phantasm=4,unreal=5}
function L.supportDue(age,difficulty)
    -- 0x64266c：至少等100帧，再按难度取整点发射；挑战模式2沿用Lunatic/Extra口径。
    local d=difficulties[difficulty or 'lunatic']
    local period=d==4 and 60 or d==5 and 10 or (5-d)*20
    return age>=100 and age%period==0
end
function L.supportFrame(age)
    -- 0x59f9b0：100..109帧每帧加宽2并开启碰撞；110..119帧收束且无碰撞。
    if age>=120 then return 2,false,false end
    if age>=110 then return 22-2*(age-109),false,true end
    if age>=100 then return 2+2*(age-99),true,true end
    return 2,false,true
end
function L.supportGeometry(w,u,v,a)
    local sx,sy=(w.r-w.l)/L.FIELD_WIDTH,(w.t-w.b)/L.FIELD_HEIGHT
    local angle=(a*2-1)*L.TAU
    local dx,dy=math.cos(angle)*sx,-math.sin(angle)*sy
    local norm=math.sqrt(dx*dx+dy*dy)
    return {x=w.l+(w.r-w.l)*u,y=w.t-(w.t-w.b)*v,dx=dx,dy=dy,
        nx=-math.sin(angle)*sx,ny=-math.cos(angle)*sy,
        length=2000*norm,rot=math.deg(math.atan2(dy,dx)),normalScale=sx*sy/norm}
end
function L.barrierStep(b,w,age)
    -- 0x643890：左、上、右、下分别按420/460/520/600帧周期运动；原作是伸缩矩形。
    local width,height=w.r-w.l,w.t-w.b
    b.l=w.l+width*(1+math.sin(age*.014959965017090475))*.25
    b.t=w.t-height*(1+math.cos(age*.013659098493865218))*.25
    b.r=w.l+width*(3+math.sin(age*.01208304866765))*.25
    b.b=w.t-height*(3+math.cos(age*.010471975511963333))*.25
    return b
end
function L.intersects(b,x,y,radius)
    -- 0x6548f0：圆与矩形相交，而非仅检查中心点；普通弹和自机都用判定半径。
    if not b or x==nil or y==nil then return false end
    local dx=math.max(b.l-x,0,x-b.r)
    local dy=math.max(b.b-y,0,y-b.t)
    return dx==0 and dy==0 or dx*dx+dy*dy<(radius or 0)^2
end
-- 0x6226b7：原作上为负、下为正；重力不参与方向反转和低速倍率。
function L.gravity(w,up)
    return (up and .3 or -1)*(w.t-w.b)/L.FIELD_HEIGHT
end
function L.slideStep(s,dx,dy,capx,capy,friction)
    -- 0x6229de..0x622d6f：输入/10累加，分轴限速，先积分再以0.05摩擦。
    local x=math.max(-capx,math.min(capx,s.x+dx/10))
    local y=math.max(-capy,math.min(capy,s.y+dy/10))
    local f=friction or .05
    s.x=x+(x<0 and f or -f);s.y=y+(y<0 and f or -f)
    return x,y
end
function L.visibilityScale(level,age)
    local target=({7.5,5,3.5})[level]
    return 10-(10-target)*math.min(100,math.max(0,age))/100
end
function L.visibilityAlpha(age)
    -- type93每帧留一张10帧遮罩：0、51..255、204..51，保留移动后的拖影。
    return age<5 and age*51 or (10-age)*51
end
return L
