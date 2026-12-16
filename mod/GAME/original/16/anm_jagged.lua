-- TH16 406510/406930/406690：Bomb折线特效的64点状态和原始unsafe RNG。
local bit=require('bit')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local Random=dofile('mod/GAME/original/16/random.lua')
local Timer=dofile('mod/GAME/original/16/timer.lua')
local Values=dofile('mod/GAME/original/modern_vm.lua');local f=Values.f32
local Geometry=dofile('mod/GAME/original/16/anm_geometry.lua')
local J={}
function J.init(v,kind,pos,random)
    assert(kind==2 or kind==3,'TH16折线特效种类无效')
    local data={offsets={},colors={},angle=Random.signed_angle(assert(random)),timer=Timer.new()};v.jagged=data
    for n=0,63 do
        data.offsets[n+1]={0,0}
        local color=kind==2 and{0,128,255,255}or{80,80,80,255}
        if n<8 then color[kind==2 and 1 or 3]=bit.band(bit.bnot(bit.lshift(n,5)),255)end
        if n>=32 then color[4]=bit.band(bit.bnot(bit.lshift(n-32,4)),255)end
        data.colors[n+1]=color
    end
    if kind==2 then data.offsets[1]={f(pos[1]+320),f(pos[2]+16)}end
    v.entity_pos={unpack(pos)};Timer.set(data.timer,1);VM.layer(v,kind==2 and 15 or 19)
    v.flags_lo=bit.bor(bit.band(v.flags_lo,bit.bnot(0x1e0)),kind==2 and 32 or 0)
    if kind==2 then VM.interpolate(v,'alpha1_i',64,0,{255},{0},true)end
    return 0
end
function J.tick(v,scale,random)
    local data=assert(v.jagged);local n=data.timer.current
    if n>=64 then return 1 end
    assert(n>=1,'TH16折线特效时间越界')
    if n~=data.timer.previous then
        for i=1,n do data.colors[i][4]=math.max(0,data.colors[i][4]-16)end
        local radius=f(f(Random.float01(assert(random))*5)+4)
        local p=data.offsets[n+1];p[1],p[2]=f(math.cos(data.angle)*radius),f(math.sin(data.angle)*radius)
        -- 原sincosmul仅写X/Y；指针虽强转为Float3，仍不写Z或后一个点。
        p[1],p[2]=f(p[1]+data.offsets[n][1]),f(p[2]+data.offsets[n][2])
        data.angle=Values.normalize(f(f(Random.signed_angle(random)/5)+data.angle))
    end
    Timer.tick(data.timer,scale);return 0
end
function J.draw(v,context)
    local data=assert(v.jagged);local count=data.timer.current
    assert(count>=0 and count<=64,'TH16折线绘制点数越界')
    if count<2 then return true end
    local center=Geometry.position(v,context);local vertices={};local pixel=assert(context.pixel_center)
    for n=1,count do
        local p,color=data.offsets[n],data.colors[n]
        local x,y,z=assert(context.to_engine)(f(f(center[1]+p[1])+pixel),f(f(p[2]+center[2])+pixel),0)
        local tint=Color(color[4],color[1],color[2],color[3])
        vertices[n]=context.draw_native and {x,y,z,8,8,tint} or {x,y,z,tint}
    end
    local texture=assert(context.primitive_texture,'TH16折线白纹理服务未接入')()
    local mode=assert(context.blend)(bit.band(bit.rshift(v.flags_lo,5),15))
    if context.draw_native then return context.draw_native(texture,mode,'line',vertices)end
    local resource=assert(FindResTexture(texture)or FindResRenderTarget(texture),'TH16折线白纹理不存在')
    assert(lstg.AndroidRenderLineStrip,'TH16原生LINE_STRIP接口未提供')(resource,mode,vertices)
    return true
end
return J
