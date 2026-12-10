-- TH12 SceneTransitionCreation/Update/Drawing；更新链优先级14，STD相机2的视口偏移。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local Shots=dofile('mod/GAME/original/12/player_shots.lua')
local S={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function S.new(host)return{host=assert(host),effects={},camera_offset={0,0},serial=0}end
function S.add(s,kind,duration,a,b,c,priority)
    assert(kind>=0 and kind<=8 and kind==math.floor(kind),'TH12 转场类型未接入：'..kind)
    local t={};Shots.reset_timer(t,0);s.serial=s.serial+1
    local e={kind=kind,duration=duration,values={a,b,c},priority=priority,phase=0,alpha=kind==3 and 255 or 0,time=t,serial=s.serial}
    table.insert(s.effects,1,e);return e
end
local function shake(s,magnitude)
    local x,y=assert(s.host.random32)()%3,s.host.random32()%3
    s.camera_offset={x==0 and 0 or x==1 and magnitude or-magnitude,y==0 and 0 or y==1 and magnitude or-magnitude}
end
function S.step(s,e,scale,flags,ending)
    local kind,t,d,v=e.kind,e.time,e.duration,e.values
    if kind==0 or kind==3 then
        if ending then return 7 end
        if d~=0 then e.alpha=math.max(0,trunc(255-t.fraction*255/d))end
        if t.current>=d then return 7 end
    elseif kind==2 or kind==5 then
        if ending then return 7 end
        if d~=0 then e.alpha=t.current<d and trunc(t.fraction*255/d)or 255;e.alpha=math.max(0,e.alpha)end
        if t.current>=bit.tobit(d+2)then return 7 end
        if flags and bit.band(bit.bor(bit.rshift(flags,2),flags),1)~=0 then return 1 end
    elseif kind==6 or kind==7 then
        if e.phase==0 then if d~=0 and t.current<=d then e.alpha=trunc(t.fraction*128/d)end
        elseif t.current<=8 then e.alpha=128-trunc(t.fraction*128*.125)
        else return 7 end
    elseif kind==4 then
        if ending then return 0 end
        if t.current<d then
            local alpha=bit.rshift(v[2],24);local reduction=trunc(t.fraction*alpha/d)%4294967296
            e.alpha=math.max(0,bit.tobit(alpha-reduction))
        else
            v[1]=bit.tobit(v[1]-1);e.alpha=0
            if v[1]<=0 then return 0 end
            Shots.reset_timer(t,0)
        end
    elseif kind==1 then
        if ending then return 7 end
        Shots.tick_timer(t,scale,1);if t.current>=d then return 7 end
        local magnitude=f(bit.tobit(v[2]-v[1])*t.fraction);magnitude=f(magnitude/d);magnitude=f(magnitude+bit.tobit(v[1]))
        shake(s,magnitude);return 1
    elseif kind==8 then
        if ending then return 7 end
        if flags and bit.band(bit.bor(bit.rshift(flags,2),flags),1)==0 and bit.band(flags,0x72)==0 then
            Shots.tick_timer(t,scale,1);local factor
            if t.current<bit.tobit(v[1])then factor=f(t.fraction/bit.tobit(v[1]))
            elseif t.current<bit.tobit(v[1]+v[2])then factor=1
            elseif t.current<bit.tobit(v[1]+v[2]+v[3])then factor=f(f(v[1]+v[2]+v[3]-t.fraction)/v[3])
            else return 7 end
            shake(s,f(d*factor))
        end
        return 1
    end
    Shots.tick_timer(t,scale,1);return 1
end
function S.update(s,scale)
    local flags=assert(s.host.session_flags)();local ending=assert(s.host.ending)();local index=1
    while index<=#s.effects do
        local e=s.effects[index];local result=e.update_disabled and 1 or S.step(s,e,f(scale or 1),flags,ending)
        if result==7 then table.remove(s.effects,index)
        else
            -- Chain 返回0仅注销更新节点；原 owner 及绘制节点留到场景清理。
            if result==0 then e.update_disabled=true end
            index=index+1
        end
    end
    return 1
end
function S.draw(s,minimum,maximum)
    local rows={};for _,e in ipairs(s.effects)do
        if e.kind~=1 and e.kind~=8 and e.priority>=minimum and e.priority<=maximum then rows[#rows+1]=e end
    end
    table.sort(rows,function(a,b)return a.priority<b.priority or a.priority==b.priority and a.serial>b.serial end)
    for _,e in ipairs(rows)do
        local full=e.kind==0 or e.kind==5 or e.kind==6
        local rgb=e.kind==4 and bit.band(e.values[2],0xffffff)or e.values[1]
        local color=bit.bor(bit.lshift(e.alpha,24),rgb)
        assert(s.host.rectangle,'TH12 原始转场矩形绘制未接入')(full and 0 or 32,full and 0 or 16,full and 640 or 416,full and 480 or 464,color)
    end
end
return S
