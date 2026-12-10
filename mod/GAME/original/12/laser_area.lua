-- TH12 LaserArea/LaserCurveArea/SessionObjectTransition：按16像素切分直线，曲线逐节点裁掉前段。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/12/laser_packets.lua')
local f=V.f32
local A={}
local function outside(at,r)return at[1]+r<=-192 or at[1]-r>=192 or at[2]+r<=0 or at[2]-r>=448 end
local function emit(p,l,at,items,effect,effectFirst)
    if effect and effectFirst then assert(p.host.event)('clear_effect',l,at,l.color*2+4)end
    if items and not outside(at,32)then assert(p.host.event)('drop',at,9)end
    if effect and not effectFirst then assert(p.host.event)('clear_effect',l,at,l.color*2+4)end
end
local function polar(a,s)return f(math.cos(a)*s),f(math.sin(a)*s)end
function A.transition(p,l,items,protect)
    if type(items)=='number'then items=items~=0 end
    if protect and l.protection~=0 then return 0 end
    if l.kind==2 then
        for i,n in ipairs(l.nodes)do if(i-1)%3==0 then emit(p,l,{n.x,n.y,n.z},items,true)end end
        l.state=1;return 0
    end
    local dx,dy=polar(l.angle,8);local at={f(l.x+dx),f(l.y+dy),l.z};dx,dy=f(dx+dx),f(dy+dy)
    local distance,count=8,0
    if l.length>16 then repeat
        count=count+1
        if l.kind==0 or not outside(at,16)then emit(p,l,at,items,true,true)end
        at={f(at[1]+dx),f(at[2]+dy),at[3]};distance=f(distance+16)
    until not(l.length>distance+8)end
    l.state=1;return count
end
local function hit(at,center,radius,size)
    if size then
        return not(at[1]<f(center[1]-size[1]*.5)or at[1]>f(center[1]+size[1]*.5)or at[2]<f(center[2]-size[2]*.5)or at[2]>f(center[2]+size[2]*.5))
    end
    local dx,dy=f(center[1]-at[1]),f(center[2]-at[2]);return not(radius<f(dx*dx+dy*dy))
end
function A.apply(p,l,center,radius,items,protect,size)
    -- 圆形查询的直线/无限激光只看flags位0；矩形查询与曲线激光读取整个非零值。
    if type(items)=='number'then items=(size~=nil or l.kind==2)and items~=0 or bit.band(items,1)~=0 end
    if protect and l.protection~=0 then return 0 end
    radius=f(radius*radius)
    if l.kind==2 then
        local selected,hits={},0;local nodes=l.nodes;local count=#nodes
        for i,n in ipairs(nodes)do
            local at={n.x,n.y,n.z}
            if hit(at,center,radius,size)then hits=hits+1;selected[i]=true;if(i-1)%3==0 then emit(p,l,at,items,true)end end
        end
        if hits==0 then return 0 end
        if hits>=count then l.clearing=1;return hits end
        local index=1;while index<=count and selected[index]do index=index+1 end
        if index==1 then
            local kept=0;while index<=count and not selected[index]do index=index+1;kept=kept+1 end
            if index>count or kept==0 then return hits end
            while index<=count and selected[index]do index=index+1 end
            if index>count then for i=count,kept+1,-1 do nodes[i]=nil end;l.params.nodes=kept;return hits end
            for i=1,kept do local n=nodes[i];if(i-1)%3==0 then emit(p,l,{n.x,n.y,n.z},items,true)end end
        end
        local remain=count-index+1
        for i=1,remain do nodes[i]=nodes[i+index-1]end
        for i=count,remain+1,-1 do nodes[i]=nil end;l.params.nodes=remain;return hits
    end
    local origin={l.x,l.y,l.z};local dx,dy=polar(l.angle,8);local at={f(l.x+dx),f(l.y+dy),0};dx,dy=f(dx+dx),f(dy+dy)
    local selected,hits,count,distance={},0,0,8
    if(l.kind==0 and l.length>=16)or(l.kind==1 and l.length>16)then repeat
        count=count+1;assert(count<=256,'TH12激光分割缓冲区越界')
        if hit(at,center,radius,size)then
            hits=hits+1;selected[count]=true
            emit(p,l,at,items,l.kind==0 or not outside(at,32))
        end
        at={f(at[1]+dx),f(at[2]+dy),at[3]};distance=f(distance+16)
    until l.kind==0 and not(l.length>=distance+8)or l.kind==1 and not(l.length>distance+8)end
    if hits==0 then return 0 end
    if l.kind==0 and hits>=count then l.clearing=1;return hits end
    local index=1;while index<=count and selected[index]do index=index+1 end
    if index>1 then
        if l.kind==1 then l.length=0
        else
            local removed=f((index-1)*16);l.x,l.y=f(l.x+f(dx*(index-1))),f(l.y+f(dy*(index-1)));l.length=f(l.length-removed)
            if not(l.length>24)then l.clearing=1;return hits end
            l.params.limit,l.travel=l.length,removed
        end
    end
    if l.kind==0 or index==1 then
        local kept=0;while index<=count and not selected[index]do index=index+1;kept=kept+1 end
        if index>count then return hits end
        local keptLength=f(kept*16)
        if l.kind==0 then l.params.limit=f(l.params.limit-f(l.length-keptLength));l.length=keptLength;if keptLength<24 then l.clearing=1 end
        else l.length=keptLength end
    end
    while index<=count do
        while index<=count and selected[index]do index=index+1 end
        if index>count then break end
        local start,run=index-1,0;while index<=count and not selected[index]do index=index+1;run=run+1 end
        local position={f(origin[1]+f(dx*start)),f(origin[2]+f(dy*start)),origin[3]}
        local q=ffi.new(P.Line)
        if l.kind==0 then
            ffi.copy(q,l.params,ffi.sizeof(q));q.limit,q.length=f(run*16),f(run*16)
            if q.length>24 then q.position[0],q.position[1],q.position[2]=unpack(position);assert(p.host.spawn)(q,0)end
        elseif not outside(position,32)then
            q.position[0],q.position[1],q.position[2]=unpack(position);q.limit,q.length,q.speed,q.descriptor,q.variant,q.angle,q.width,q.end_distance=run*16,run*16,8,l.type,l.color,l.angle,l.width,f(l.params.limit-start*16)
            assert(p.host.spawn)(q,0)
        end
    end
    return hits
end
function A.query(l,center,radius)
    local dx,dy=f(center[1]-l.x),f(center[2]-l.y);local c,s=f(math.cos(-l.angle)),f(math.sin(-l.angle))
    local x,y=f(c*dx-s*dy),f(s*dx+c*dy)
    if f(x-radius)>l.length or f(y-radius)>l.width*.5 or f(x+radius)<0 or f(y+radius)<-l.width*.5 then return 0 end
    return 2
end
return A
