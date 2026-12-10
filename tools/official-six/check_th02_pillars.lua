local G=dofile('mod/GAME/original/pc98/th02_pillars.lua');local bit=require('bit');local frames=tonumber(arg[1])or 1024;local m=G.new();local s={pillar_frames_new=0}
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pool()
    local h=2166136261;for i=0,11 do local e=m.entities[i];h=update(update(h,e.flag),e.phase);for _,n in ipairs({e.x,e.y,e.frames,e.duration})do h=word(h,n)end;h=update(update(h,e.cel),e.patnum)end
    return update(word(word(h,m.cur.x),m.cur.y),s.pillar_frames_new)
end
local cases=0;io.stdout:setvbuf('line')
for _,start in ipairs({0,65530,4294967280})do for scroll_mode=0,1 do
    G.reset(m,s);G.enable(m);assert(m.enabled)
    for frame=0,frames-1 do
        local c={stage_frame=(start+frame)%4294967296,scroll_line=(scroll_mode==0 and frame or 399-frame)%400};local p={x=40+math.floor(frame/32)*47%330,y=16+math.floor(frame/64)*67%300,hit=0};local hash,count=2166136261,0
        local function event(...)local q={...};for i=1,5 do hash=word(hash,q[i]or 0)end;count=count+1 end
        local function sink(kind,q)
            if kind=='invalidate'then event(1,q.x,q.y,q.width,q.height)elseif kind=='draw16'then event(2,q.x,q.y,q.patnum)elseif kind=='draw32'then event(3,q.x,q.y,q.patnum)elseif kind=='sound'then event(4,q)else error(kind)end
        end
        G.invalidate(m,c,sink);if frame%97==0 then s.pillar_frames_new=({0,16,64,255})[math.floor(frame/97)%4+1]end
        if frame%7==0 then G.add(m,s,frame*29%440,frame*7%400-16,({0,1,8,64,160,-1})[math.floor(frame/7)%6+1],111+frame%3,sink)end;G.update(m,p,c,sink)
        print(cases,frame,pool(),hash,count,p.hit)
    end;cases=cases+1
end end
