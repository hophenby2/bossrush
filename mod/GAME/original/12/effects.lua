-- TH12 SecondaryRibbon{Emitter,Effect,Update} 与 SecondaryGreenTrailEffect/TrailUpdate。
-- 这些对象由 ANM 主链在 ExecuteAnimationVm 前调用更新；不是 ECL 子弹。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Motion=dofile('mod/GAME/original/12/actor_motion.lua')
local Shots=dofile('mod/GAME/original/12/player_shots.lua')
local P=dofile('mod/GAME/original/12/player.lua')
local constants=dofile('mod/GAME/original/12/player_constants.lua')
local f=V.f32
local E={}
local pi,halfpi=f(math.pi),f(math.pi/2)
local function copy(p)return{p[1],p[2],p[3]}end
local function timer(n)local t={};Shots.reset_timer(t,n);return t end
local function direction(a,b)return f(math.atan2(f(a[2]-b[2]),f(a[1]-b[1])))end
local function difference(a,b)
    if a-b>pi then return f(a-(b+f(2*math.pi)))end
    if b-a>pi then return f(a-(b-f(2*math.pi)))end
    return f(a-b)
end
local function signed(e)return f(assert(e.host.random32)()/2147483648-1)end
local function unit(e)return f(assert(e.host.random32)()/4294967296)end
function E.new(player,host)return{player=assert(player),host=assert(host)}end
-- RetainedEffect 的 offset 直接存屏幕坐标。自机/敌机 ANM 则使用原作世界坐标。
function E.offset(vm,p)
    vm.effect_offset=copy(p);vm.native_origin={f(p[1]-224),f(p[2]-16),p[3]}
end
local function ribbon_draw(vm)
    local g=vm.retained_effect;local s=OriginalANM.sprite_resource(vm);local tw,th=GetTextureSize(s.tex)
    if lstg.SetTextureSamplerState then lstg.SetTextureSamplerState(s.tex,'linear+wrap')end
    local function vertex(i)
        local q=g.vertices[i];return{q[1]-224,240-q[2],q[3],q[4]*tw,q[5]*th,Color(q[6])}
    end
    for i=1,22,2 do
        local a,b,c,d=vertex(i),vertex(i+1),vertex(i+2),vertex(i+3)
        RenderTexture(s.tex,vm.blend,a,b,c,c);RenderTexture(s.tex,vm.blend,b,c,d,d)
    end
end
local function ribbon(e,vm,input)
    local m=Motion.new(input[1],464,0);m.speed=32;m.angle=V.normalize(V.normalize(f(input[3])))
    local g={kind=3,motion=m,history={},reference=copy(input.reference),time=timer(0),vertices={}}
    vm.retained_effect=g;E.offset(vm,m.position);vm.vars[10000]=12
    for i=1,12 do
        g.history[i]=copy(m.position)
        g.vertices[i*2-1]={m.position[1],464,0,0,(i-1)*4,bit.bor(0xffffff,bit.lshift(255-math.floor((i-1)*255/12),24))}
        g.vertices[i*2]={m.position[1],464,0,0,(i-1)*4,bit.bor(0xffffff,bit.lshift(192-math.floor((i-1)*192/12),24))}
    end
    g.area=P.circular_damage(e.player,m.position,20,-3,999,10)
    assert(g.area,'TH12 丝带初始伤害区分配失败');g.area.flags=bit.band(g.area.flags,bit.bnot(2));g.area.width,g.area.height=128,24
    vm.native_draw=ribbon_draw
    vm.native_update=function(v,scale)
        if g.time.current>=30000 then if g.area then g.area.flags=bit.band(g.area.flags,bit.bnot(1));g.area=nil end;return true end
        for i=12,2,-1 do g.history[i]=copy(g.history[i-1])end
        Motion.advance(m);Motion.compose(m);g.history[1]=copy(m.position)
        if math.abs(f(m.position[1]-g.reference[1]))>=40 then m.angle=V.normalize(f(difference(-halfpi,m.angle)-halfpi))end
        if g.history[12][2]<=0 then return true end
        local phase=f(f(-g.time.current)*m.speed*.0078125)
        if g.area then
            g.area.motion.position=copy(g.history[3]);g.area.angle=direction(g.history[2],g.history[1])
            if g.area.motion.position[2]<-64 then g.area.flags=bit.band(g.area.flags,bit.bnot(1));g.area=nil end
        end
        while phase<0 do phase=f(phase+1)end
        for i=1,12 do
            local theta
            if i>1 then theta=V.normalize(direction(g.history[i],g.history[i-1]))end
            if i<12 then
                local next=V.normalize(direction(g.history[i],g.history[i+1]))
                if i==1 then theta=V.normalize(difference(next,halfpi))
                else theta=V.normalize(f(V.normalize(f(next+theta))*.5));if V.normalize(difference(next,theta))<=0 then theta=V.normalize(f(theta+pi))end end
            else theta=V.normalize(f(theta+halfpi))end
            local x,y=f(g.history[i][1]+224),f(g.history[i][2]+16)
            local dx,dy=f(math.cos(theta)*12),f(math.sin(theta)*12)
            local a,b=g.vertices[i*2-1],g.vertices[i*2]
            -- sprite405 的两边 U 在首次绘制时由真实纹理尺寸解析。
            local sprite=OriginalANM.sprite_info(v)
            local size=constants.special.bullet_texture_sizes[sprite[1]+1]
            assert(size,'TH12 丝带纹理原始尺寸缺失')
            a[1],a[2],a[4],a[5]=f(x+dx),f(y+dy),f(v.u+sprite[2]/size[1]),phase
            b[1],b[2],b[4],b[5]=f(x-dx),f(y-dy),f(v.v+(sprite[2]+sprite[4])/size[1]),phase
            phase=f(m.speed*.0078125+phase)
        end
        Shots.tick_timer(g.time,scale,1)
    end
end
local function emitter(e,vm,p)
    local g={kind=4,position=copy(p),time=timer(0),offsets={0,0},speeds={18,-18}}
    vm.retained_effect=g;E.offset(vm,p)
    vm.native_update=function(v,scale)
        if g.time.current>=300 then return true end
        g.position=copy(v.effect_offset)
        if g.time.current~=g.time.previous and g.time.current%4==0 then
            assert(e.host.event)('sound',28,g.position[1])
            for _,index in ipairs({2,1})do
                local input={f(g.position[1]+g.offsets[index]),g.position[2],-halfpi,reference=copy(g.position)}
                g.offsets[index]=f(g.speeds[index]+g.offsets[index])
                -- 原版第二次反弹仍检查 offsets[2]。
                if math.abs(g.offsets[2])>=24 then g.speeds[index]=f(-g.speeds[index])end
                E.create(e,3,input)
            end
        end
        Shots.tick_timer(g.time,scale,1)
    end
end
local function trail(e,vm,p,kind)
    local initial=f(f(assert(e.host.random32)())/2147483648-1)
    local g={kind=kind,points={{p[1],p[2]}},colors={},angle=f(initial*pi),time=timer(1)}
    vm.retained_effect=g;E.offset(vm,p);vm.render_layer=13
    for i=0,15 do
        if i>0 then g.points[i+1]={0,0}end
        local color=kind==1 and 0xff0040ff or 0xff40ff00
        if i<8 then
            if kind==1 then color=bit.bor(bit.band(color,0xff00ffff),bit.lshift(255-i*32,16))
            else color=bit.bor(bit.band(color,0xffffff00),255-i*32)end
        else color=bit.bor(bit.band(color,0xffffff),bit.lshift(255-(i-8)*16,24))end
        g.colors[i+1]=color
    end
    vm.native_update=function(_,scale)
        local count=g.time.current;if count>=16 then return true end
        if count~=g.time.previous then
            for i=1,count do local color=g.colors[i];local a=bit.rshift(color,24);g.colors[i]=bit.bor(bit.band(color,0xffffff),bit.lshift(math.max(0,a-16),24))end
            local radius=f(unit(e)*8+8);local old=g.points[count]
            g.points[count+1]={f(old[1]+f(math.cos(g.angle)*radius)),f(old[2]+f(math.sin(g.angle)*radius))}
            g.angle=V.normalize(f(g.angle+f(f(signed(e)*pi)/10)))
        end
        Shots.tick_timer(g.time,scale,1)
    end
    vm.native_draw=function(v)
        -- DrawScenePolyline 的一像素线条，由宿主调用真实引擎绘制。
        assert(e.host.polyline,'TH12 原生折线绘制未接入')(g.points,g.colors,g.time.current,v)
    end
end
local function pulse(e,vm,p)
    local g={kind=2,position={f(p[1]+224),f(p[2]+16),p[3]},radius=128,center=0x40ff0000,edge=0x00ff00ff,time=timer(0)}
    vm.retained_effect=g;E.offset(vm,g.position);vm.render_layer=13
    vm.native_update=function(_,scale)
        if g.time.current>=50 then return true end
        if g.time.current~=g.time.previous then E.create(e,1,g.position);E.create(e,1,g.position)end
        g.radius=f(g.radius-1.5);g.edge=bit.bor(bit.band(g.edge,0xffffff),bit.lshift((bit.rshift(g.edge,24)+3)%256,24))
        Shots.tick_timer(g.time,scale,1)
    end
    vm.native_draw=function(v)
        assert(e.host.disc,'TH12 UFO脉冲圆盘绘制未接入')(g.position,g.radius,32,g.center,g.edge,v)
    end
end
function E.create(e,kind,input)
    assert(kind>=1 and kind<=5,'TH12 保留特效类型未接入：'..kind)
    local row=assert(constants.special.effect_descriptors[kind+1])
    local vm=P.effect(e.player,row[1],'bullet',nil,23)
    if kind==1 or kind==5 then trail(e,vm,input,kind)elseif kind==2 then pulse(e,vm,input)
    elseif kind==3 then ribbon(e,vm,input)else emitter(e,vm,input)end
    return vm
end
return E
