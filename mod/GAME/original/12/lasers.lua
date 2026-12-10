-- TH12独立激光宿主：256对象链、嵌入ANM、三种原始family及ECL602..611。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/12/laser_packets.lua')
local Motion=dofile('mod/GAME/original/12/laser_motion.lua')
local Area=dofile('mod/GAME/original/12/laser_area.lua')
local Geometry=dofile('mod/GAME/original/12/laser_geometry.lua')
local types=dofile('mod/GAME/original/12/bullet_types.lua').types
local f=V.f32
local L={}
local function event(p,name,...)return assert(p.outer.event,'TH12激光事件未接入：'..name)(name,...)end
local function release(p,vm)if vm then event(p,'release_animation',vm)end end
local function bind(p,l,script,selector)
    release(p,l.vm);l.vm=OriginalANM.new(12,'bullet',script,nil,selector,p.outer.random,nil,p.outer.animation_context)
end
local function initialize(p,l)
    l.type,l.color=tonumber(l.params.descriptor),tonumber(l.params.variant)
    local definition=assert(types[l.type],'TH12激光弹型不存在：'..l.type)
    bind(p,l,l.kind==2 and l.type+217 or definition.script,function(sprite)
        if l.kind==2 then return l.color+480 end
        return definition.sprites[1]<0 and sprite or assert(definition.sprites[l.color*3+sprite+1],'TH12激光精灵越界')
    end)
    OriginalANM.signal(l.vm,2);OriginalANM.step(l.vm);l.vm.blend='mul+add'
    l.glow=OriginalANM.new(12,'bullet',l.color+53,nil,nil,p.outer.random,nil,p.outer.animation_context)
    OriginalANM.signal(l.glow,2);OriginalANM.step(l.glow);l.glow.blend='mul+add'
end
function L.new(host)
    local p={outer=assert(host),serial=0,count=0,emitted=0}
    p.host={event=function(name,...)
        if name=='rebind'then local l,type,color=...;bind(p,l,assert(types[type]).script+color)
        else return event(p,name,...)end
    end,
        spawn=function(q,kind)return L.spawn(p,q,kind)end,
        emit=function(r)return assert(host.emit,'TH12激光派生子弹未接入')(r)end,
        transition=function(l,items,protect)return Area.transition(p,l,items,protect)end,
        boss=function()return assert(host.boss,'TH12激光跟随Boss未接入')()end,
        collision=function(...)return assert(host.collision,'TH12激光碰撞未接入')(...)end,
        hit=function(l)return Area.apply(p,l,assert(host.player)(),0,false,true,{32,32})end,
        graze=function(l)return event(p,'graze',l)end,
        animate=function(l,scale)
            if l.kind~=2 then
                local sprite=assert(OriginalANM.sprite_info(l.vm),'TH12激光更新缺少精灵')
                l.vm.scale[1],l.vm.scale[2]=f(l.width/sprite[5]),f(l.length/sprite[4]);OriginalANM.step(l.vm,scale)
                if l.travel==0 then OriginalANM.step(l.glow,scale)end
            else OriginalANM.step(l.glow,scale)end
        end}
    return p
end
function L.spawn(p,packet,kind)
    if p.count>=256 then return 0 end
    p.serial=bit.tobit(p.serial+1);if p.serial<65536 then p.serial=65536 end
    if kind~=0 and kind~=1 and kind~=2 then return p.serial end
    local q=ffi.new(kind==0 and P.Line or kind==1 and P.Infinite or P.Curve);ffi.copy(q,packet,ffi.sizeof(q))
    local l=Motion.new(q,kind,{aim=p.outer.aim,sound=function(id,o)return event(p,'sound',id,o.x)end})
    if kind~=1 then l.id=p.serial end
    l.previous=p.tail;if p.tail then p.tail.next=l else p.head=l end;p.tail=l;p.count=p.count+1;p.emitted=p.emitted+1
    initialize(p,l);if q.sound>=0 then event(p,'sound',tonumber(q.sound),0)end;event(p,'spawn',l);return p.serial
end
function L.find(p,id)
    if id==0 then return end
    local l=p.head;while l do if l.id==id then return l end;l=l.next end
end
function L.command(p,a,v,row)
    local op,args=row.op,row.args
    if op==602 or op==603 or op==611 then local packet,kind=P.build(a.guns,v,row);L.spawn(p,packet,kind);return true end
    if op<604 or op>610 then return false end
    local function I(n)return V.argument(v,args[n],'i',n)end
    local function F(n)return V.argument(v,args[n],'f',n)end
    if op==610 then
        for _=1,65536 do local l=L.find(p,I(1));if not l then return true end;Area.transition(p,l,false,false);l.id=0 end
        error('TH12删除同ID激光未收敛')
    end
    local l=L.find(p,I(1));if not l then return true end
    if op==604 then l.x,l.y,l.z=F(2),F(3),0
    elseif op==605 then local raw=ffi.cast('float*',l.params);raw[3],raw[4],raw[5]=F(2),F(3),0
    elseif op==606 then l.speed=F(2)
    elseif op==607 then l.width=F(2)
    elseif op==608 then l.angle=F(2)
    elseif op==609 then
        ffi.cast('float*',l.params)[7]=F(2)
        if l.kind==2 then
            assert(l.params.nodes>0 and l.params.nodes<=#l.nodes,'TH12修改曲线节点超出原始分配')
            for i=#l.nodes,l.params.nodes+1,-1 do l.nodes[i]=nil end
        end
    end
    return true
end
function L.mark(p)
    local l=p.head;while l do l.grace.previous,l.grace.current,l.grace.fraction,l.grace.flags=-1,0,0,bit.bor(l.grace.flags,1);l.protection=0;Area.transition(p,l,true,false);l=l.next end
end
function L.clear(p,items,protect)
    local l=p.head;while l do local next=l.next;if l.state~=1 then Area.transition(p,l,items,protect)end;l=next end
end
function L.clear_radius(p,center,radius,items,protect)
    local count,l=0,p.head;while l do local next=l.next;if l.state~=1 then count=count+Area.apply(p,l,center,radius,items,protect)end;l=next end;return count
end
function L.clear_rectangle(p,center,size,items,protect)
    local count,l=0,p.head;while l do local next=l.next;if l.state~=1 then count=count+Area.apply(p,l,center,0,items,protect,size)end;l=next end;return count
end
function L.update(p,scale)
    local l=p.head;scale=f(scale or 1)
    while l do
        local next=l.next;if l.clearing~=0 then l.clearing=(l.clearing+1)%256 end
        if l.clearing>=2 or l.state==1 or Motion.step(p,l,scale)~=0 then
            release(p,l.vm);release(p,l.glow)
            if l.previous then l.previous.next=l.next else p.head=l.next end
            if l.next then l.next.previous=l.previous else p.tail=l.previous end
            l.deleted=true;p.count=p.count-1;event(p,'delete',l)
        else Motion.tick(l.timer,scale);event(p,'update',l)end
        l=next
    end
end
function L.draw(p)
    local l=p.head
    while l do
        if l.state~=1 then
            if l.kind==2 then
                Geometry.draw(l)
                if #l.nodes>=l.timer.current then local n=l.nodes[#l.nodes];OriginalANM.draw(l.glow,n.x,224-n.y)end
            else
                local vm=l.vm;local sprite=assert(OriginalANM.sprite_info(vm));local angle=V.normalize(f(l.angle+f(math.pi/2)))
                -- 原VM的Y锚点为2：局部[-height,0]经旋转后转换为引擎的中心精灵。
                local half=f(sprite[5]*vm.scale[2]*.5);local x,y=f(l.x+f(math.sin(angle)*half)),f(l.y-f(math.cos(angle)*half))
                OriginalANM.draw(vm,x,224-y,nil,nil,nil,nil,nil,nil,-angle*180/math.pi)
                if l.travel==0 then OriginalANM.draw(l.glow,l.x,224-l.y)end
            end
        end
        l=l.next
    end
end
return L
