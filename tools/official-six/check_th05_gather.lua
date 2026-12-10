-- 16槽聚集原BSS、有效8槽和原函数请求；无宿主图形近似。
local G=dofile('mod/GAME/original/pc98/th05_gather.lua');local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function template(t)return string.char(t.spawn_type,t.pattern)..w(t.x,t.y)..string.char(t.group,t.special_motion,t.spread,t.spread_delta,t.stack,t.stack_delta,t.angle,t.speed)end
local radii={0,1,31,32,33,1024,32767,-32768};local counts={-1,0,1,2,8,17,127,257}
for series=0,7 do
    local m=G.new();local c={bullet_template=B.template(),scroll_active=1,scroll_line=0}
    for i=8,15 do local g=m.entities[i];g.flag,g.x,g.y,g.radius,g.color=1,i*23,i*31,i*47,i end
    for frame=0,511 do
        local events={};c.scroll_line=frame%400
        local function out(kind,p)
            if kind=='bullet'then events[#events+1]='b'..string.char(p.slot)..template(p.template)
            elseif kind=='grcg_color'then events[#events+1]='c'..string.char(p)
            else events[#events+1]='p'..w(p.left,p.top)end
        end
        local t={x=frame*13%6400-128,y=frame*17%6144-128,vx=frame%65-32,vy=32-frame%65,radius=radii[(math.floor(frame/7)+series)%8+1],ring_points=counts[(math.floor(frame/11)+series)%8+1],color=frame*31%256,angle_delta=frame*7%256}
        if frame%2==0 then
            c.bullet_template={spawn_type=({0,16,254,255})[math.floor(frame/2)%4+1],pattern=frame%256,x=-100,y=100,group=frame*3%256,special_motion=frame%11,spread=7,spread_delta=3,stack=4,stack_delta=2,angle=frame%256,speed=42}
            if frame%3==0 then G.add(m,t,c.bullet_template,false)else G.add(m,t,c.bullet_template,true)end
        end
        if frame%19<6 then G.add_only_3stack(m,t,frame%19,0x12ff,0x1234,c.bullet_template)end
        G.update(m,c,out);G.render(m,c,out)
        local body={}
        for i=0,15 do local g=m.entities[i];body[#body+1]=string.char(g.flag,g.color)..w(g.x,g.y,g.px,g.py,g.vx,g.vy,g.radius,g.ring_points)..string.char(g.angle,g.angle_delta)..w(g.previous_radius,g.radius_delta)..template(g.bullet)end
        body[#body+1]=template(c.bullet_template)..w(m.draw_x,m.draw_y);body[#body+1]=w(t.x,t.y,t.vx,t.vy,t.radius,t.ring_points)..string.char(t.color,t.angle_delta);body[#body+1]=table.concat(events)
        local data=table.concat(body);io.write(u32(#data),data)
    end
end
