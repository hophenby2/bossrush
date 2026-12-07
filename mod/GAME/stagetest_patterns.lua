-- 原创试验关：由连续发射和弹龄差生成结构，不添加题材装饰。
-- 单位为游戏逻辑坐标、60 Hz帧；所有角度使用弧度。
local M={VERSION=6,TITLE='原创符卡试验场'}
local sin,cos,sqrt,pi=math.sin,math.cos,math.sqrt,math.pi
local tau,rad=2*pi,pi/180
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
M.catalog={
    {name='星潮「三臂银河的潮汐」',theme=1,cycle=300},
    {name='透镜「星光的双重焦散」',theme=1,cycle=256},
    {name='彗星「等面积的流星雨」',theme=1,cycle=360},
    {name='内潮「交错的潮汐帘」',theme=2,cycle=336},
    {name='海螺「双旋海流的等角涡」',theme=2,cycle=300},
    {name='水母「重叠的伞状脉冲」',theme=2,cycle=240},
    {name='摆钟「二与三之间的钟摆」',theme=3,cycle=360},
    {name='星盘「十一齿与十三齿」',theme=3,cycle=48},
    {name='镜廊「两次回响之间」',theme=3,cycle=240},
    {name='花潮「彼此错开的六重花序」',theme=4,cycle=252},
    {name='种子「黄金角的迁徙花园」',theme=4,cycle=288},
    {name='萌芽「一分为二的绿色回声」',theme=4,cycle=300},
    {name='风雨「长街斜雨」',theme=5,cycle=300,batch=2},
    {name='雨燕「穿过雨幕的归航」',theme=5,cycle=336,batch=2},
    {name='骤雨「堤岸上的回风」',theme=5,cycle=300,batch=2},
    {name='海渊「礁隙回流」',theme=6,cycle=288,batch=2},
    {name='鲸歌「深水中的回声」',theme=6,cycle=360,batch=2},
    {name='海雪「沉向无光之处」',theme=6,cycle=300,batch=2},
    {name='熔岩「地底的赤色脉搏」',theme=7,cycle=336,batch=3},
    {name='焰火「散入长夜的余烬」',theme=7,cycle=336,batch=3},
    {name='浮冰「缓慢合拢的航道」',theme=8,cycle=336,batch=3},
    {name='冰海「冰面下的游鱼」',theme=8,cycle=336,batch=3},
}
M.themes={
    {name='宇宙',colors={6,4}},
    {name='深海',colors={8,16}},
    {name='钟表机巧',colors={14,16}},
    {name='植物与菌丝',colors={10,4}},
    {name='风雨',colors={8,16}},
    {name='海渊',colors={8,6}},
    {name='火与余烬',colors={14,2,16}},
    {name='冰海',colors={8,6,16}},
}
-- 保留原卡索引与历史ID；新批次另设连打，题材入口由目录生成。
function M.chapters()
    local all={}
    local fresh,second={},{}
    local out={{key='math:all',title='连打全部'..#M.catalog..'张',level=100,math_cards=all},
        {key='math:batch:3',title='新作 · 火与冰海（4张）',level=100,math_cards=fresh},
        {key='math:batch:2',title='第二批 · 风雨与海渊（6张）',level=100,math_cards=second}}
    for i in ipairs(M.catalog) do all[#all+1]=i end
    for i,card in ipairs(M.catalog) do
        if card.batch==3 then fresh[#fresh+1]=i elseif card.batch==2 then second[#second+1]=i end
    end
    for theme,entry in ipairs(M.themes) do
        local cards={}
        for i,card in ipairs(M.catalog) do if card.theme==theme then cards[#cards+1]=i end end
        out[#out+1]={key='math:theme:'..theme,title=entry.name,level=100,math_cards=cards}
    end
    return out
end
-- 原贴图的纹素尺寸及原登记判定半轴；第三批按同一个scale缩放显示与判定。
local profiles={
    ball_huge={64,13.5,13.5},ball_big={32,8,8},ball_mid_c={16,4,4},ball_small={16,2,2},
    star_big={32,5.5,5.5},star_small={16,3,3},ellipse={32,4.5,4.5},
    grain_a={16,2.5,2.5},grain_b={16,2.5,2.5},
}
function M.appearance(b)
    local style=b.style or 'grain_a'
    if not b.sized then
        -- 前两批保留旧显示、判定及图层，避免改变其录像行为。
        local round=style=='ball_small' or style=='star_small'
        return {scale=style=='star_small' and .7 or .8,a=1.8,b=round and 1.8 or 1.25,margin=24,layer=0}
    end
    local p=assert(profiles[style],'未登记的原创弹型：'..style)
    local scale=b.scale or 1
    assert(scale>0 and scale<=1.5,'原创弹体缩放越界')
    return {scale=scale,a=p[2]*scale,b=p[3]*scale,diameter=p[1]*scale,
        margin=math.max(24,math.ceil(p[1]*scale/2)),layer=p[1]*scale*.0001}
end
function M.new(index)
    assert(M.catalog[index],'未知数学符卡：'..tostring(index))
    return {index=index,t=-1,spawned=0,pending={}}
end
local function vortex(b,a)
    local r=b.radius*math.exp(.003*a)
    local angle=b.angle+b.hand*.009*a
    return b.cx+r*cos(angle),112-1.05*a+r*sin(angle)
end
-- 第三个返回值为碰撞是否激活；第四个返回值为模型是否已结束该弹体。
function M.sample(b,t)
    local a=math.max(0,t-b.born)
    if b.kind=='magma' or b.kind=='shell' or b.kind=='spark' then
        return b.x+b.vx*a,b.y+b.vy*a+.5*b.gravity*a*a,true,b.retire~=nil and t>=b.retire
    elseif b.kind=='shoal' then
        return b.x+b.drift*a+22*(sin(b.phase+.025*a)-sin(b.phase)),b.y-1.55*a,true,false
    elseif b.kind=='gust' then
        -- 同一阵风具有共同时间相位；源点的出生相位仍留在弹列中。
        local sway=b.sway*(sin(b.phase+b.omega*a)-sin(b.phase))
        return b.x+b.vx*a+sway,b.y+b.vy*a,true,false
    elseif b.kind=='undertow' then
        -- 横向速度在84弹龄过零，随后反向；竖向持续下沉。
        return b.x+b.vx*a+.5*b.ax*a*a,b.y+b.vy*a+.5*b.ay*a*a,true,false
    elseif b.kind=='marine_snow' then
        local n=math.min(a,120)
        local fall=.55*n+.005625*n*n+(a-n)*1.9
        local sway=10*(sin(b.phase+.028*a)-sin(b.phase))
        return b.x+b.vx*a+sway,b.y-fall,true,false
    end
    if b.kind=='vortex' then
        if a<=180 then local x,y=vortex(b,a);return x,y,true,false end
        return b.rx+b.vx*(a-180),b.ry+b.vy*(a-180),true,false
    end
    local length=a
    if b.kind=='comet' or b.kind=='seed' then
        local n=math.min(a,90)
        -- 前90次更新按v*(1+.0025*n)增长；之后保持末速。
        length=n+.00125*n*(n+1)+(a-n)*1.225
    end
    local x,y=b.x+b.vx*length,b.y+b.vy*length
    if b.kind=='mirror' then
        if b.vx<0 and x< -184 then x=-368-x
        elseif b.vx>0 and x>184 then x=368-x end
    end
    return x,y,true,b.retire~=nil and t>=b.retire
end
local function fire(s,emit,x,y,vx,vy,color,extra)
    local b=extra or {}
    b.kind=b.kind or 'line';b.born=s.t
    b.x,b.y,b.vx,b.vy=x,y,vx,vy;b.color=color or 1
    if M.catalog[s.index].batch==3 then b.sized=true end
    s.spawned=s.spawned+1
    if b.kind=='branch' or b.kind=='magma' or b.kind=='shell' or b.kind=='shoal' and b.head then
        s.pending[#s.pending+1]=b
    end
    emit(b)
    return b
end
local function polar(s,emit,x,y,v,a,color,extra)
    return fire(s,emit,x,y,v*cos(a),v*sin(a),color,extra)
end
function M.kepler(t)
    local mean=-pi/2+tau*(t%360)/360
    local e=mean
    for _=1,7 do e=e-(e-.5*sin(e)-mean)/(1-.5*cos(e)) end
    local edot=(tau/360)/(1-.5*cos(e))
    return 96*(cos(e)-.5),112+96*sqrt(.75)*sin(e),e,
        -96*sin(e)*edot,96*sqrt(.75)*cos(e)*edot
end
local function branches(s,emit)
    local waiting=s.pending;s.pending={}
    for _,b in ipairs(waiting) do
        if not b.dead then
            if s.t-b.born==60 then
                local x,y=M.sample(b,s.t)
                b.retire=s.t
                local spread=(b.generation==0 and 20 or 15)*rad
                for _,u in ipairs({-1,1}) do
                    local g=b.generation+1
                    polar(s,emit,x,y,g==1 and 1.5 or 1.25,b.angle+u*spread,u<0 and 1 or 2,
                        {kind=g==1 and 'branch' or 'line',generation=g,angle=b.angle+u*spread,family=b.family})
                end
            else s.pending[#s.pending+1]=b end
        end
    end
end
local function companions(s,emit)
    local waiting=s.pending;s.pending={}
    for _,b in ipairs(waiting) do
        if not b.dead then
            local age=s.t-b.born
            if b.kind=='magma' and age==(b.generation==0 and 72 or 54) then
                local x,y=M.sample(b,s.t)
                local vx,vy=b.vx,b.vy+b.gravity*age
                local v=sqrt(vx*vx+vy*vy);local nx,ny=-vy/v,vx/v
                b.retire=s.t
                local generation=b.generation+1
                for q=-1,1 do
                    fire(s,emit,x,y,vx+.42*q*nx,vy+.42*q*ny,generation==1 and 2 or 3,
                        {kind=generation==1 and 'magma' or 'spark',gravity=b.gravity,
                         style=generation==1 and 'ball_big' or 'grain_a',scale=generation==1 and 1.44/sqrt(3) or .96,
                         generation=generation,family=b.family,ray=q})
                end
            elseif b.kind=='shell' and age==45 then
                local x,y=M.sample(b,s.t);b.retire=s.t
                for ray=0,9 do for layer=0,2 do
                    local a=tau*ray/10+b.phase
                    local v=1.15*(1-.28*layer)
                    fire(s,emit,x,y,.12*sin(b.phase)+v*cos(a),-.70+v*sin(a),layer+1,
                        {kind='spark',gravity=-.0075,style=({'star_big','star_small','grain_a'})[layer+1],
                         scale=({.85,.75,.65})[layer+1],family=b.family,ray=ray,layer=layer})
                end end
            elseif b.kind=='shoal' and b.head and age%8==0 and age<=40 then
                local segment=age/8
                fire(s,emit,b.x,b.y,b.vx,b.vy,segment==1 and 2 or 3,
                    {kind='shoal',drift=b.drift,phase=b.phase,family=b.family,segment=segment,
                     style=segment==1 and 'ball_mid_c' or 'grain_b',scale=({.95,.85,.72,.59,.46})[segment]})
                if age<40 then s.pending[#s.pending+1]=b end
            else s.pending[#s.pending+1]=b end
        end
    end
end
function M.step(s,px,py,emit)
    s.t=s.t+1
    local t=s.t;local id=s.index
    local cycle=M.catalog[id].cycle
    local c,wave=t%cycle,math.floor(t/cycle)
    s.cycle_time,s.wave=c,wave
    if id==12 then branches(s,emit) end
    if id==19 or id==20 or id==22 then companions(s,emit) end
    if id==1 then
        -- 36拍，每6帧推进6°；三臂各三条细流、三档速度。
        if c<216 and c%6==0 then
            local k=c/6;local phase=-pi/2+(6*k+20*wave)*rad
            for arm=0,2 do for j=-1,1 do for q=0,2 do
                polar(s,emit,0,112,1.25+.3*q,phase+tau*arm/3+j*2*rad,arm%2+1,
                    {style='grain_a',family=arm,shot=k,layer=q})
            end end end
        end
    elseif id==2 then
        -- 16幅星图均在本轮T192到达两个焦点；旧波不重采样自机。
        if c==0 then s.fx=clamp(px,-80,80) end
        if c<=120 and c%8==0 then
            for u=-1,1,2 do for j=0,31 do
                local a=tau*j/32+c*.008+wave*pi/8
                local x,y=72*cos(a),112+72*sin(a)
                local fx,fy=s.fx+48*u,-16
                fire(s,emit,x,y,(fx-x)/(192-c),(fy-y)/(192-c),u<0 and 1 or 2,
                    {style='ball_small',focus_x=fx,focus_y=fy,arrival=t-c+192,shot=c/8})
            end end
        end
    elseif id==3 then
        -- 镜像椭圆源将流星向下排出；横向分量结合轨道切向与向内偏置。
        -- 每个方向六颗共线彗星，速度/加速度同比例。
        if c<270 and c%6==0 then
            local x,y,_,dx,dy=M.kepler(t)
            for _,u in ipairs({-1,1}) do
                local tangent=sqrt(dx*dx+dy*dy)
                local angle=math.atan2(-1,.4*u*dx/tangent-u*x/192)
                for j=-1,1 do for q=0,5 do
                    polar(s,emit,u*x,y,1.2+.11*q,angle+j*6*rad,u<0 and 1 or 2,
                        {kind='comet',style='star_small',family=u,ray=j,layer=q,shot=c/6})
                end end
            end
        end
    elseif id==4 then
        -- 24道帘，12帧一拍；空间相位同时决定出生高度与恒定速度。
        if c<288 and c%12==0 then
            local k=c/12
            for j=-13,13 do
                local phase=pi*j/8+k*pi/8+wave*pi
                fire(s,emit,14*j,186+16*sin(phase),.3*sin(phase),-1.55+.25*cos(phase),k%2+1,
                    {style='ball_small',shot=k,ray=j})
            end
        end
    elseif id==5 then
        -- 小圆环持续放流；不同弹龄自行排成螺线，180帧后沿末帧位移释放。
        if c<216 and c%6==0 then
            local hand=wave%2==0 and 1 or -1
            for j=0,9 do for q=0,1 do
                local b={kind='vortex',style='grain_a',cx=0,radius=40+6*q,
                    angle=tau*j/10+hand*c*.004,hand=hand,shot=c/6,layer=q}
                local x,y=vortex(b,0)
                b.rx,b.ry=vortex(b,180)
                local ax,ay=vortex(b,179)
                fire(s,emit,x,y,b.rx-ax,b.ry-ay,q+1,b)
            end end
        end
    elseif id==6 then
        -- 每拍两个平移圆；加速的后排逐渐追近前排，形成伞状叠层。
        if c<168 and c%7==0 then
            local k=c/7;local cx=wave%2==0 and -54 or 54
            local drift=12*sin(k*pi/12)
            for _,u in ipairs({-1,1}) do for j=0,15 do
                local a=tau*j/16+k*2*rad
                polar(s,emit,cx+drift+36*cos(a),136+36*sin(a),1.05+.04*k,
                    (-90+u*(13+3*sin(k*pi/12)))*rad,u<0 and 1 or 2,
                    {style='ball_small',family=u,shot=k,ray=j})
            end end
        end
    elseif id==7 then
        -- 连续的2:3摆动源，法向两侧各三向、两档；曲线由出生历史形成。
        if t%6==0 then
            local a=tau*t/360
            local x,y=96*sin(2*a),40*sin(3*a)
            local dx,dy=192*cos(2*a),120*cos(3*a)
            for _,source in ipairs({-1,1}) do
                local normal=math.atan2(source*dx,-source*dy)
                for _,u in ipairs({-1,1}) do for j=-1,1 do for q=0,1 do
                    polar(s,emit,source*x,128+source*y,1.35+.4*q,
                        normal+(u<0 and pi or 0)+j*2.5*rad,source<0 and 1 or 2,
                        {style='grain_a',shot=t/6,layer=q})
                end end end
            end
        end
    elseif id==8 then
        -- 四次短促连射，随后36帧余响；两圈分别转动，速度层形成径向短列。
        if c<=12 and c%4==0 then
            for group=1,2 do
                local n=group==1 and 11 or 13
                local base=-pi/2+(group==1 and wave*pi/143 or (1-wave)*pi/143)
                for j=0,n-1 do for q=0,1 do
                    local a=base+tau*j/n
                    polar(s,emit,24*cos(a),112+24*sin(a),1.35+.45*q,a,group,
                        {style='grain_a',family=group,ray=j,shot=c/4,layer=q})
                end end
            end
        end
    elseif id==9 then
        if c<144 and c%6==0 then
            for _,u in ipairs({-1,1}) do for j=-4,4 do for q=0,1 do
                local a=(-116+4*j)*rad
                local v=1.65+.45*q
                fire(s,emit,u*56,152,-u*v*cos(a),v*sin(a),u<0 and 1 or 2,
                    {kind='mirror',style='grain_a',shot=c/6,ray=j,layer=q})
            end end end
        end
    elseif id==10 then
        -- 圆形出膛点+反向五倍角恒定速度：六重卷折由飞行生成。
        if c<162 and c%9==0 then
            local k=c/9;local phase=(5*k+10*wave)*rad
            local cx=24*sin(wave*tau/3)
            for j=0,71 do
                local a=tau*j/72
                fire(s,emit,cx+64*cos(a+phase),112+64*sin(a+phase),
                    .45*cos(-5*a+phase),-1.35+.45*sin(-5*a+phase),k%2+1,
                    {style='grain_a',shot=k,ray=j})
            end
        end
    elseif id==11 then
        if c<216 then
            local a=c*pi*(3-sqrt(5))+wave*pi/5
            for _,u in ipairs({-1,1}) do for q=0,2 do
                local angle=u>0 and a or pi-a
                polar(s,emit,u*36,132,1.15+.26*q,angle,u<0 and 1 or 2,
                    {kind='seed',style='grain_a',shot=c,layer=q})
            end end
        end
    elseif id==12 then
        if c<144 and c%12==0 then
            for j=0,11 do
                local a=(-123+6*j)*rad
                polar(s,emit,0,152,1.8,a,j%2+1,
                    {kind='branch',generation=0,angle=a,style='grain_a',family=t*12+j})
            end
        end
    elseif id==13 then
        -- 一阵斜雨36拍，随后90帧停发。云带位移与落速共同压缩/拉开前后拍。
        if c<216 and c%6==0 then
            local k=c/6;local hand=wave%2==0 and 1 or -1
            for j=-9,9 do
                local phase=tau*k/36+tau*j/19
                fire(s,emit,19*j+12*sin(phase),184+8*cos(phase),
                    hand*(.55+.45*cos(phase)),-2.10-.25*sin(phase),1,
                    {style='grain_a',shot=k,ray=j})
            end
        end
    elseif id==14 then
        -- 每24帧一对归燕；同点出生的速度在两翼分别仿射，飞行后展开成尖端领先的飞阵。
        if c<168 and c%24==0 then
            for _,side in ipairs({-1,1}) do
                local vx,vy=-side*.95+.15*sin(c*pi/84),-1.75
                local v=sqrt(vx*vx+vy*vy);local ux,uy=vx/v,vy/v
                for layer=0,1 do for q=-3,3 do
                    local lag=math.abs(q)*.11;local scale=1-.13*layer
                    fire(s,emit,side*124,174+9*sin(c*pi/84),
                        scale*(vx-.14*q*uy-lag*ux),scale*(vy+.14*q*ux-lag*uy),2,
                        {style='grain_b',family=side,shot=c/24,ray=q,layer=layer})
                end end
            end
        end
        if c<252 and c%18==0 then
            for j=-6,6 do
                fire(s,emit,j*29,190,.2,-2.15,1,{style='grain_a',rain=true})
            end
        end
    elseif id==15 then
        -- 每72帧七拍短阵风，共三阵。共同风场平移旧弹，源点历史留下弯曲的窄帘。
        if c<216 and c%72<42 and c%6==0 then
            local hand=wave%2==0 and 1 or -1
            for j=-2,3 do
                local phase=.022*t+.35*j
                local x=-30+60*j+hand*12*sin(phase)
                for ray=-1,1 do for layer=0,1 do
                    fire(s,emit,x,184,.09*ray,-1.8-.45*layer,layer+1,
                        {kind='gust',style='grain_a',phase=phase,omega=.022,sway=hand*32,
                         shot=c/6,ray=ray,layer=layer,family=j})
                end end
            end
        end
    elseif id==16 then
        -- 两侧流入，减小横速后沿外侧回落；各条流内的速度差把转折铺成弧带。
        if c<192 and c%8==0 then
            for _,side in ipairs({-1,1}) do for q=-2,2 do for layer=0,1 do
                local vx=-side*(2.4+.25*layer)
                fire(s,emit,side*168,146+10*sin(c*pi/96),vx,-.65-.12*q,1,
                    {kind='undertow',style='grain_a',ax=-vx/84,ay=-.014,
                     family=side,shot=c/8,ray=q,layer=layer})
            end end end
        end
        -- 少量缓慢的本体落弹进入中央通路，给回流之间留出选择站位的节奏。
        if c==36 or c==108 or c==180 then
            for j=-3,3 do
                polar(s,emit,0,126,1.45,(-90+10*j+5*sin(wave*pi/2))*rad,2,
                    {style='ball_small',shot=c,ray=j})
            end
        end
    elseif id==17 then
        -- 六拍双源回声：每拍是两枚下沉的扩张环；后拍稍快，逐渐追叠前拍。
        if c<=120 and c%24==0 then
            local k=c/24;local center=24*sin(wave*pi/2)
            for _,side in ipairs({-1,1}) do for j=0,31 do
                local a=tau*j/32+side*k*2*rad
                local v=.36+.04*k
                fire(s,emit,center+side*44+24*cos(a),146+24*sin(a),
                    v*cos(a),-1.3-.07*k+v*sin(a),side<0 and 1 or 2,
                    {style='ball_small',family=side,shot=k,ray=j})
            end end
        end
    elseif id==18 then
        -- 每100帧60帧海雪、40帧空隙；共同沉降尺度与横向相位保留疏密层。
        if c%100<60 and c%6==0 then
            for j=-6,6 do
                local phase=.028*t+j*tau/13
                fire(s,emit,29*j+11*sin(phase),182+12*sin(2*phase),.08*cos(wave*pi/2),-.55,1,
                    {kind='marine_snow',style='ball_small',phase=phase,shot=c/6,ray=j})
            end
        end
    elseif id==19 then
        -- 熔核→三块熔片→九粒飞灰。每次分解保留母弹瞬时速度的均值。
        if c<=144 and c%48==0 then
            local k=c/48
            for j=0,3 do
                local a=(-123+22*j+6*sin(wave*pi/2+k*pi/3))*rad
                polar(s,emit,30*sin(wave*pi/2),148,1.15+.08*k,a,1,
                    {kind='magma',gravity=-.004,style='ball_huge',scale=.72,
                     generation=0,family=t*4+j})
            end
        end
        if c<216 and c%12==0 then
            for j=-4,4 do
                polar(s,emit,0,154,1.55,(-90+13*j+5*sin(c*pi/108))*rad,3,
                    {style='grain_b',scale=.65,ash=true})
            end
        end
    elseif id==20 then
        -- 上升的烟火弹在45弹龄绽开；大星领头、小星与米弹以相同比例速度跟随。
        if c<=180 and c%30==0 then
            local k=c/30;local phase=(17*k+23*wave)*rad
            fire(s,emit,96*sin(k*pi/3+wave*pi/2),80,.12*sin(phase),1.1,1,
                {kind='shell',gravity=-.004,style='ball_big',scale=.85,phase=phase,family=t})
        end
    elseif id==21 then
        -- 大浮冰慢行，碎冰穿过其间；外侧浮冰更大更慢，航道宽度随行次漂移。
        if c<=200 and c%40==0 then
            local k=c/40;local phase=k*pi/3+wave*pi/2
            local offset=10*sin(phase);local drift=.18*cos(phase)
            for j=-2,2 do
                fire(s,emit,72*j+offset,184,drift,-1.08-.09*(2-math.abs(j)),1,
                    {style='ball_huge',scale=.62+.06*math.abs(j),family=k,ray=j,role='floe'})
            end
            for j=-2,1 do
                fire(s,emit,72*(j+.5)+offset,190,drift,-1.8,2,
                    {style='ball_mid_c',scale=.95,family=k,ray=j,role='chip'})
                for _,side in ipairs({-1,1}) do
                    fire(s,emit,72*(j+.5)+offset+side*10,190,drift+side*.045,-2.05,3,
                        {style='grain_b',scale=.65,family=k,ray=j,role='snow'})
                end
            end
        end
    elseif id==22 then
        -- 鱼首、颈部与细尾逐次进入同一路径，延迟相同、体积依次收细。
        if c<=224 and c%32==0 then
            for j=-1,1 do
                local phase=.025*t+j*pi/3
                local drift=.10*sin(wave*pi/2)
                fire(s,emit,120*j,176,drift+.55*cos(phase),-1.55,1,
                    {kind='shoal',style='ellipse',scale=.9,head=true,phase=phase,drift=drift,family=t*3+j})
            end
        end
        if c<240 and c%30==0 then
            for j=-2,1 do for layer=0,1 do
                fire(s,emit,72*(j+.5),184,.16*sin(c*pi/120),-1.0-.18*layer,2,
                    {style='ball_small',scale=.7+.15*layer,bubble=true})
            end end
        end
    end
end
return M
