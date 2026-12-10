-- TH16 EffectManager与AnmGatherEffect；回调与普通ANM时间轴分开推进。
local bit=require('bit')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local Mesh=dofile('mod/GAME/original/16/mesh.lua')
local Jagged=dofile('mod/GAME/original/16/anm_jagged.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local E={}
local function copy(v)return{v[1],v[2],v[3]}end
local function sum(a,b)return{f(a[1]+b[1]),f(a[2]+b[2]),f(a[3]+b[3])}end
local function difference(a,b)return{f(a[1]-b[1]),f(a[2]-b[2]),f(a[3]-b[3])}end
local function polar(angle,radius)return{f(math.cos(angle)*radius),f(math.sin(angle)*radius),0}end
local function multiply(a,n)return{f(a[1]*n),f(a[2]*n),f(a[3]*n)}end
local function normalize(e,a)return{(e.normalize or Mesh.normalize)(a[1],a[2],a[3])}end
function E.new(animations,random,normalizer,unsafe_random,scale)
    local e={animations=assert(animations),random=assert(random),normalize=normalizer,unsafe_random=unsafe_random,scale=scale,last_used_index=0,ids={}}
    e.create_child=function(script)return A.create(animations,'effect',script,nil,0,-1,false)end
    for i=0,1023 do e.ids[i]=0 end;return e
end
function E.next_index(e)
    for _=1,1024 do
        local index=e.last_used_index;e.last_used_index=(index+1)%1024
        local id=e.ids[e.last_used_index]
        if id==0 then return index end
        if A.get(e.animations,id)then return index end
        e.ids[e.last_used_index]=0
    end
    return -1
end
function E.track(e,v)
    local index=E.next_index(e);if index<0 then return 0 end
    e.ids[index]=type(v)=='table'and v.manager_id or v;return bit.bor(index,0x80000000)
end
function E.update(e)
    for i=0,1023 do if not A.get(e.animations,e.ids[i])then e.ids[i]=0 end end
end
function E.create(e,kind,pos,tracked)
    local index
    if tracked then index=E.next_index(e);if index<0 then return nil end end
    local v=A.create(e.animations,'effect',0,nil,0,-1,false)
    v.entity_pos={unpack(pos)};E.init(e,v,kind)
    if tracked then e.ids[index]=v.manager_id end
    return v
end
function E.init(e,v,kind)
    if kind==2 or kind==3 then
        Jagged.init(v,kind,v.entity_pos,assert(e.unsafe_random,'TH16折线unsafe RNG未接入'))
        v.on_tick,v.on_draw,v.on_destroy,v.on_interrupt=3,3,3,3;return
    end
    assert(kind==1,'TH16动画效果尚未移植：'..kind)
    v.effect={ids={},mids={},tangents={},states={},timer=T.new(),mid_center={0,0,0},start_center={0,0,0},end_center={0,0,0}}
    for i=0,199 do v.effect.ids[i]=0;v.effect.states[i]=0;v.effect.mids[i]={0,0,0};v.effect.tangents[i]={0,0,0}end
    T.set(v.effect.timer,0);v.on_tick,v.on_draw,v.on_destroy,v.on_interrupt=2,2,2,2
end
local function bezier(v,time,initial,tangent_1,goal,tangent_2)
    local i=v.pos_i;i.duration,i.mode=time,8;i.initial,i.goal,i.bezier_1,i.bezier_2=copy(initial),copy(goal),copy(tangent_1),copy(tangent_2);T.reset(i.time)
end
function E.tick(e,v,scale)
    if v.on_tick==3 then return Jagged.tick(v,assert(e.scale,'TH16折线全局时间倍率未接入')(),e.unsafe_random)end
    assert(v.on_tick==2,'TH16动画每帧效果回调未移植：'..v.on_tick)
    local d=v.effect;local pos=v.entity_pos;local rotation=v.rotation[3]
    d.end_center=copy(pos);d.start_center=sum(pos,polar(rotation,300));d.mid_center=sum(pos,polar(f(v.vars[10035]+rotation),150))
    if d.timer.current~=d.timer.previous and d.timer.current<50 then
        local n=d.timer.current*4
        for i=0,3 do
            local child=e.create_child(i==3 and 154 or 153)
            d.ids[n+i]=child.manager_id;child.color_1={unpack(v.color_1)};child.vars[10000]=v.vars[10000]
            if i==3 then for axis=1,3 do child.color_1[axis]=(44-child.color_1[axis])%256 end end
        end
    end
    local alive=0
    for i=0,199 do
        local child=A.get(e.animations,d.ids[i])
        if not child then d.ids[i]=0
        else
            local root=v;while root.root and bit.band(root.flags_hi,65536)==0 do root=root.root end;child.slowdown=root.slowdown
            if d.states[i]==0 then
                local angle=R.signed_angle(e.random);local start=sum(d.start_center,polar(angle,f(R.float01(e.random)*150)))
                angle=R.signed_angle(e.random);local mid=sum(d.mid_center,polar(angle,f(R.float01(e.random)*50)))
                local b2=sum(normalize(e,difference(mid,start)),normalize(e,difference(d.end_center,mid)))
                local speed=f(f(R.float01(e.random)*200)+200);b2=multiply(normalize(e,b2),speed)
                speed=f(f(R.float01(e.random)*100)+100);local b1=multiply(normalize(e,difference(mid,start)),speed)
                bezier(child,v.vars[10000],start,b1,mid,b2);d.mids[i],d.tangents[i],d.states[i]=mid,b2,1
            elseif child.time_in_script.current>=v.vars[10000]+1 and d.states[i]==1 then
                local angle=R.signed_angle(e.random);local finish=sum(v.entity_pos,polar(angle,f(R.float01(e.random)*20)))
                angle=R.signed_angle(e.random);local b2=polar(angle,f(R.float01(e.random)*20))
                bezier(child,v.vars[10000],d.mids[i],d.tangents[i],finish,b2);d.states[i]=2
            end
            alive=alive+1
        end
    end
    if alive==0 then return -1 end;T.tick(d.timer,scale);return 0
end
function E.interrupt(e,v,event,scale)
    if v.on_interrupt==3 then return 0 end
    assert(v.on_interrupt==2,'TH16动画效果中断未移植：'..v.on_interrupt)
    if event==1 then
        local t=v.effect.timer;t.previous=t.current
        t.fraction=f(t.fraction+f(scale>f(.99)and scale<f(1.01)and 300 or f(scale*300)));t.current=math.floor(t.fraction)
    end
    return 0
end
function E.destroy(e,v)
    if v.on_destroy==3 then return 0 end
    assert(v.on_destroy==2,'TH16动画效果析构未移植：'..v.on_destroy)
    for i=0,199 do
        local child=A.get(e.animations,v.effect.ids[i])
        if child then child.flags_lo=bit.band(child.flags_lo,bit.bnot(1));child.pc=-1 else v.effect.ids[i]=0 end
    end
    return 0
end
return E
