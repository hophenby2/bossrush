-- 64活动槽及其后72字节原未用区；基础0/1级、运动、命中与24个命中特效。
local S=dofile('mod/GAME/original/pc98/th05_shots.lua');local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local ffi=require('ffi');local q=dofile(arg[1])
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function shot(s)return string.char(s.flag,s.age)..w(s.x,s.y,s.px,s.py,s.vx,s.vy)..string.char(s.pattern,s.type,s.damage,s.angle)end
local function template(b)return string.char(b.spawn_type,b.pattern)..w(b.x,b.y)..string.char(b.group,b.special_motion,b.spread,b.spread_delta,b.stack,b.stack_delta,b.angle,b.speed)end
for series,r in ipairs(q)do
    local m=S.new();for i,v in ipairs(r.shots)do m.entities[i-1]=v end;for i,v in ipairs(r.hitshots)do m.hitshots[i-1]=v end
    m.shot_ptr,m.last_id,m.hitshot_next,m.hit_spark_cycle,m.score_delta=63*18,21,23,255,4294901760
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=S.math.random(bytes,254)
    local c={bullet_template={spawn_type=0,pattern=48,x=100,y=-100,group=2,special_motion=255,spread=7,spread_delta=3,stack=4,stack_delta=2,angle=253,speed=42}}
    for frame=0,1023 do
        local events={};local p={x=frame*29%6144,y=frame*37%5888,shot_time=frame%18+1}
        local function out(kind,v)
            if kind=='sound'then events[#events+1]='e'..w(v)elseif kind=='sparks'then events[#events+1]='s'..w(v.x,v.y,v.radius,v.count)else events[#events+1]='b'..template(v.template)end
        end
        if frame%127==0 then
            for i=0,63 do local s=m.entities[i];s.flag,s.age,s.type,s.angle,s.damage,s.pattern=1,i%32,i%5,i*13%256,i*37%256,i%2==0 and 20 or 22;s.x,s.y=i*83%6144,i*107%5888;s.vx,s.vy=i-32,32-i end
        end
        if frame%37==0 then m.shot_ptr=63*18;m.entities[64].flag=0;S.add(m,p)end
        S.basic(m,p,frame%2,random,out)
        c.homing_x,c.homing_y=frame%7==0 and -15984 or p.x,p.y;S.update(m,c)
        local a=m.alive[frame%math.max(1,m.alive_count)+1];local x,y=a and a.x or p.x,a and a.y or p.y
        local radius=({0,128,256,32767})[math.floor(frame/17)%4+1]
        c.rank=frame%5;c.frame_mod4=frame%4;c.character=(series-1)%4;c.stage_id=math.floor(frame/101)%7;c.bombing=frame%53<19 and 1 or 0;c.against_boss=math.floor(frame/11)%2;c.bomb_frame=frame%100;c.player_x,c.player_y=p.x,p.y
        local damage=S.hittest(m,c,x,y,radius,radius,math.floor(frame/23)%2==1,random,out)
        local body={};for i=0,67 do body[#body+1]=shot(m.entities[i])end
        for i=0,23 do local h=m.hitshots[i];body[#body+1]=string.char(h.age,h.pattern)..w(h.x,h.y,h.px,h.py,h.vx,h.vy)end
        body[#body+1]=w(0xba8e+m.shot_ptr)..string.char(m.last_id)..w(m.hitshot_next)..string.char(m.hit_spark_cycle)..u32(m.score_delta)..w(random.cursor,damage,m.alive_count)
        for _,a in ipairs(m.alive)do body[#body+1]=w(a.x,a.y,0xba8e+a.index*18)end
        body[#body+1]=template(c.bullet_template);body[#body+1]=table.concat(events);local data=table.concat(body);io.write(u32(#data),data)
    end
end
