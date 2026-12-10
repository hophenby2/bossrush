-- 原64槽火花、4槽unused及前14颗子弹的96槽地址别名逐帧核对。
local S=dofile('mod/GAME/original/pc98/th05_sparks.lua');local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local requests=dofile(arg[1]);local counts={0,1,8,24,64,65,256,-1}
for series,q in ipairs(requests)do
    local s,b=S.new(),B.new();s.ring_offset=q.offset
    for i,row in ipairs(q.sparks)do local g=i<=64 and s.entities[i-1]or s.unused[i-65];for k,n in pairs(row)do g[k]=n end end
    for i,row in ipairs(q.bullets)do for k,n in pairs(row)do b.entities[i-1][k]=n end end
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=B.math.random(bytes,254);local irand=0
    local function next_irand()local n=(irand*109+19)%32768;irand=irand+1;return n end
    for frame=0,1023 do
        local events={};local c={scroll_active=1,scroll_line=frame%400}
        if frame%128==0 then S.initialize(s,next_irand,b)end
        if frame%7==0 then S.add_random(s,frame*29%6400,frame*31%6144,frame%257-128,counts[math.floor(frame/7)%8+1],random)end
        if frame%11==0 then local n=counts[math.floor(frame/11)%8+1];if n==0 then n=256 end;S.add_circle(s,frame*23%6400,frame*37%6144,frame%513-256,n)end
        S.update(s)
        S.render(s,c,function(kind,p)if kind=='grcg_color'then events[#events+1]='c'..string.char(p)else events[#events+1]='s'..w(p.left,p.top,p.age)end end)
        S.invalidate(s,b,function(x,y,width,height)events[#events+1]='v'..w(x,y,width,height)end)
        local body={}
        for i=0,67 do local g=i<64 and s.entities[i]or s.unused[i-64];body[#body+1]=string.char(g.flag,g.age)..w(g.x,g.y,g.px,g.py,g.vx,g.vy,g.angle)end
        for i=0,13 do local e=b.entities[i];body[#body+1]=string.char(e.flag,e.age)..w(e.x,e.y,e.px,e.py,e.vx,e.vy)..string.char(e.group,e.unused,e.speed,e.angle,e.phase,e.movement,e.special,e.final_speed,e.timer_or_turns,e.delta_or_angle)..w(e.pattern,e.origin_x,e.origin_y,e.distance)end
        body[#body+1]=w(s.ring_offset,random.cursor,irand);body[#body+1]=table.concat(events);local data=table.concat(body);io.write(u32(#data),data)
    end
end
