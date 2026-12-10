local D=dofile('mod/GAME/original/pc98/th02_dots.lua');local bit=require('bit');local frames=tonumber(arg[1])or 2048;local m=D.new()
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pool()
    local h=2166136261;for _,n in ipairs({m.initial_speed,m.accel,m.turn,m.size_speed})do h=word(h,n)end
    h=update(update(update(update(h,m.color),m.erase_color),m.style%256),0)
    for i=0,29 do local e=m.entities[i];h=update(update(h,e.flag),e.angle);for p=0,1 do h=word(word(h,e.pos[p].x),e.pos[p].y)end;h=update(update(h,e.size),e.speed)end
    h=word(word(h,m.left),m.top);h=update(update(h,m.current_style),m.current_color);return h
end
io.stdout:setvbuf('line');local series=0
for effects=0,1 do for params=0,4 do
    D.reset(m);m.initial_speed=({32,24,255,0,127})[params+1];m.accel=({1,4,-3,256,17})[params+1];m.turn=({0,1,-7,256,63})[params+1];m.size_speed=({32,24,48,16,1})[params+1]
    for f=0,frames-1 do
        local c={page_back=f%2,page_front=1-f%2,reduce_effects=effects==1};local hash,count=2166136261,0
        local function event(...)local q={...};for i=1,4 do hash=word(hash,q[i]or 0)end;count=count+1 end
        local function sink(k,q)
            if k=='grcg'then event(1,q)elseif k=='grcg_off'then event(2)elseif k=='dot_unput'then event(3,q.x,q.y,q.height)elseif k=='circle_dot'then event(4,q.x,q.y,q.size)else error(k)end
        end
        D.invalidate(m,c,sink);if f%2==0 then D.add(m,16+f*31%420,8+f*17%380,f*23)end;D.update(m,c,sink)
        print(series,f,pool(),hash,count)
    end;series=series+1
end end
