-- TH16直线激光的嵌入ANM：身体、起点、尖端；不加入托管世界链。
local bit=require('bit')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local V=dofile('mod/GAME/original/modern_vm.lua')
local definitions=dofile('mod/GAME/original/16/bullet_types.lua').types
local CurveGeometry=dofile('mod/GAME/original/16/laser_curve_geometry.lua')
local f=V.f32
local X={}
local function blend(v,n)v.flags_lo=bit.bor(bit.band(v.flags_lo,bit.bnot(0x1e0)),bit.lshift(n,5))end
local function origin(v)v.flags_hi=bit.bor(bit.band(v.flags_hi,bit.bnot(0x80000)),0x40000)end
local function render(v,n)v.flags_lo=bit.bor(bit.band(v.flags_lo,bit.bnot(0x3e000000)),bit.lshift(n,25))end
function X.new(animations,draw,draw_strip,geometry_context)
    local x={};local m=assert(animations);local service=A.bullet_service(m)
    function x.initialize(l)
        local script,resolver
        if l.kind==2 then
            script=l.bullet_type==1 and 0x142 or l.bullet_type+0x8e
            if l.bullet_type~=1 then resolver=function()return l.bullet_color+0x20c end end
        else
            local d=assert(definitions[l.bullet_type]);script=d.script;resolver=function(id)return d.sprites[1]>=0 and assert(d.sprites[l.bullet_color*4+id+1],'TH16激光精灵映射越界')or id end
        end
        l.body=service.new(script,resolver,l,false);VM.signal(l.body,2);VM.run(l.body,m.host.scale(),false);blend(l.body,1)
        l.body.flags_lo=bit.bor(bit.band(l.body.flags_lo,bit.bnot(0x1e00000)),bit.lshift(2,23));render(l.body,1)
        l.origin=A.copy_into(m,'bullet',l.bullet_color+0x38,l.origin);VM.run(l.origin,m.host.scale(),false);VM.signal(l.origin,2);VM.run(l.origin,m.host.scale(),false)
        blend(l.origin,1);render(l.origin,1);origin(l.origin)
        if l.kind==0 then
            local alternate=l.bullet_type>17 and l.bullet_type~=38
            l.tip=A.copy_into(m,'bullet',l.bullet_color+(alternate and 0x53 or 0x5b),l.tip);VM.run(l.tip,m.host.scale(),false)
            if not alternate then blend(l.tip,1)end;origin(l.tip)
        end
    end
    function x.replace(l,kind,offset)
        l.body=A.copy_into(m,'bullet',assert(definitions[kind]).script+offset,l.body);VM.run(l.body,m.host.scale(),false)
    end
    function x.blend(l,n)blend(l.body,n)end
    function x.tick(l,scale)
        if l.kind~=2 then l.body.scale={f(l.width/l.body.sprite_size[1]),f(l.hit_length/l.body.sprite_size[2])};l.body.flags_lo=bit.bor(l.body.flags_lo,8)end
        VM.run(l.body,scale,false);if l.start_offset==0 then VM.run(l.origin,scale,false)end;if l.tip then VM.run(l.tip,scale,false)end
    end
    function x.draw(l)
        local p=l.position;l.body.pos={p.x,p.y,p.z};l.body.rotation[3]=V.normalize(f(l.angle+f(math.pi/2)));l.body.flags_lo=bit.bor(l.body.flags_lo,4)
        assert(draw,'TH16激光绘制后端未接入')(l.body)
        if l.tip then l.tip.pos={f(p.x+f(math.cos(l.angle)*l.hit_length)),f(p.y+f(math.sin(l.angle)*l.hit_length)),0};draw(l.tip)end
        if l.start_offset==0 then l.origin.pos={p.x,p.y,p.z};draw(l.origin)end;return 0
    end
    function x.curve_draw(l)
        local vertices=CurveGeometry.build(l,assert(geometry_context,'TH16曲线绘制坐标系未提供'))
        assert(draw_strip,'TH16曲线条带后端未提供')(l.body,vertices)
        if tonumber(l.inner.segment_count)>=l.segment_timer.current then
            local p=l.segments[tonumber(l.inner.segment_count)-1].pos;l.origin.pos={p.x,p.y,p.z};assert(draw)(l.origin)
        end;return 0
    end
    return x
end
return X
