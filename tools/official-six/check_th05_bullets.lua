-- 正式TH05子弹池逐帧二进制状态；图形/火花/掉落/聚集仅为明确请求服务。
local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local ffi=require('ffi');local bit=require('bit')
local cases=dofile(arg[1]);local values={0,1,2,3,7,31,127,255}
local function u16(n)return ffi.string(ffi.new('uint16_t[1]',n%65536),2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n%4294967296),4)end
local function w(...)local a={...};local q=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do q[i-1]=n%65536 end;return ffi.string(q,#a*2)end
local function template(b)return string.char(b.spawn_type,b.pattern)..w(b.x,b.y)..string.char(b.group,b.special_motion,b.spread,b.spread_delta,b.stack,b.stack_delta,b.angle,b.speed)end
local function gather(g)return w(g.x,g.y,g.vx,g.vy,g.radius,g.ring_points)..string.char(g.color,g.angle_delta)end
local function record(e)
    return string.char(e.flag,e.age)..w(e.x,e.y,e.px,e.py,e.vx,e.vy)..string.char(e.group,e.unused,e.speed,e.angle,e.phase,e.movement,e.special,e.final_speed,e.timer_or_turns,e.delta_or_angle)..w(e.pattern,e.origin_x,e.origin_y,e.distance)
end
for id,q in ipairs(cases)do
    local m=B.new();local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=B.math.random(bytes,q.cursor)
    for i,row in ipairs(q.initial)do for k,n in pairs(row)do m.entities[i-1][k]=n end end
    m.score_delta=4294901760;m.graze=q.graze
    for frame=0,q.frames-1 do
        local events={};local c={player_x=frame*29%6144,player_y=frame*37%5888,playperf=values[math.floor(frame/37)%8+1],rank=q.rank,frame_mod2=frame%2,invincibility=frame%53<11 and 200 or 0,graze_score=q.rank==0 and 25 or q.rank==4 and 500 or q.rank==3 and 200 or q.rank==2 and 100 or 50,turbo=q.turbo,scroll_active=1,scroll_line=frame%400}
        m.player_hit=0;B.begin_frame(m);m.special_parameter=values[math.floor(frame/79)%8+1];m.special_angle=frame*11%256;m.zap_drop_items=frame%2
        local function sink(kind,p)
            if kind=='sparks'then events[#events+1]='s'..w(p.x,p.y,p.radius,p.count)
            elseif kind=='hud_graze'then events[#events+1]='h'..w(p)
            elseif kind=='point_number'then events[#events+1]='p'..w(p.x,p.y,p.value)
            elseif kind=='drop'then events[#events+1]='i'..w(p.x,p.y,p.item)
            elseif kind=='gather'then events[#events+1]='g'..gather(p)..template(p.template)
            elseif kind~='bonus_popup'then error(kind)end
        end
        if frame%200==0 and frame~=0 then for i=0,399 do m.entities[i].flag=0 end end
        if frame%101==100 then B.clear(m)end;if frame%173==172 then B.zap(m)end
        if frame%3==0 then
            local g=math.floor(frame/3)%20;local types={0,1,2,3,16,17,18,19,254,255};local b={spawn_type=types[math.floor(frame/9)%10+1],pattern=({0,0,48,52,68,84,116,224})[math.floor(frame/27)%8+1],x=frame%41==0 and c.player_x or(frame*17)%6400-128,y=frame%41==0 and c.player_y or(frame*23)%6144-128,group=g<16 and g or({16,31,127,255})[g-15],special_motion=math.floor(frame/7)%11,spread=values[math.floor(frame/13)%8+1],spread_delta=frame*7%256,stack=values[math.floor(frame/19)%8+1],stack_delta=frame*5%256,angle=frame*11%256,speed=frame*13%256}
            B.add(m,b,c,random,math.floor(frame/3)%4,sink)
        end
        B.update(m,c,sink)
        local body={};for i=0,399 do body[#body+1]=record(m.entities[i])end
        body[#body+1]=template(m.scratch)..u16(random.cursor)..string.char(m.special_parameter,m.special_angle,m.zap_frame,m.clear_time)..u16(m.graze)..u32(m.score_delta)..string.char(m.player_hit)..u16(m.slowdown)..string.char(m.slowdown_caused,m.group_special,m.group_fixedspeed,m.spread_angle,m.group_i,m.absolute_angle,m.group_speed)..w(m.group_vx,m.group_vy,m.draw_x,m.draw_y)..u32(m.bonus)..string.char(m.popup_id_new)..u16(m.overlay2)..string.char(m.zap_drop_items)
        body[#body+1]=u16(#m.pellet_clouds);for _,i in ipairs(m.pellet_clouds)do body[#body+1]=u16(0x5f2a+i*32)end
        body[#body+1]=u16(#m.pellets);for _,p in ipairs(m.pellets)do body[#body+1]=w(p.left,p.top)end
        body[#body+1]=gather(m.gather_template);body[#body+1]=table.concat(events)
        local data=table.concat(body);io.write(u32(#data),data)
    end
end
