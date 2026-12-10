local F=dofile('mod/GAME/original/pc98/th02_sparks.lua');local bit=require('bit');local frames=tonumber(arg[1])or 1024;local m=F.new()
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pool()
    local h=2166136261;for i=0,63 do local e=m.entities[i];h=update(update(h,e.flag),e.age)
        for page=0,1 do h=word(word(h,e.pos[page].x),e.pos[page].y)end;h=word(word(h,e.vx),e.vy)
        for _,n in ipairs({e.render_as,e.unused1,e.angle,e.speed_base,e.unused2,e.default_render_as})do h=update(h,n%256)end
    end;return h
end
local cases=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do
    local interval=effects==1 and 7 or 1;m.age_max=effects==1 and 24 or 48
    for i=0,63 do local e=m.entities[i];e.flag,e.angle,e.speed_base,e.default_render_as=0,(i*17+23)%256,(i*7+3)%64,bit.band(i,interval)==0 and 14 or 0 end
    for frame=0,frames-1 do
        local c={page_back=frame%2,scroll_line=frame%400};m.accel_x=frame%17-8;local hash,count=2166136261,0
        local function event(...)local q={...};for i=1,5 do hash=word(hash,q[i]or 0)end;count=count+1 end
        local function sink(kind,q)
            if kind=='invalidate'then event(1,q.x,q.y,q.width,q.height)elseif kind=='grcg'then event(2,q)elseif kind=='grcg_off'then event(3)
            elseif kind=='spark_dot'then event(4,q.x,q.y)elseif kind=='spark_sprite'then event(5,q.x,q.y,q.cel)else error(kind)end
        end
        F.invalidate(m,c,sink);if frame%3==0 then F.add(m,frame*29%440,frame*31%900,frame%256,({0,1,8,16,32,64,65,-1})[math.floor(frame/3)%8+1],math.floor(frame/3)%2==1,c)end;F.update(m,c,sink)
        print(cases,frame,pool(),hash,count,m.ring)
    end;cases=cases+1
end end
