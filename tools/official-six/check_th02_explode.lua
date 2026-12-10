local X=dofile('mod/GAME/original/pc98/th02_explode.lua');local bit=require('bit')
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local points={};for _,x in ipairs({16,200,415})do for _,y in ipairs({1,112,383})do points[#points+1]={x,y}end end;points[#points+1]={-32768,32767};points[#points+1]={32767,-32768}
local series=0;io.stdout:setvbuf('line')
for _,position in ipairs(points)do for _,angle in ipairs({0,32,64,255})do for _,line in ipairs({0,399})do
    local c={scroll_line=line,palette_tone=83,slowdown=7,palette={}};for i=0,15 do c.palette[i]={r=i,g=i,b=i}end;local s={angle_1e510=angle}
    for frame=-1,62 do
        c.page_back,c.page_front=frame%2,1-frame%2;local hash,count=2166136261,0
        local function event(...)local q={...};for i=1,5 do hash=word(hash,q[i]or 0)end;count=count+1 end
        local function sink(kind,q)
            if kind=='grcg'then event(1,q)elseif kind=='grcg_off'then event(2)elseif kind=='access_page'then event(3,q)
            elseif kind=='bytebox'then event(4,q.left,q.top,q.right,q.bottom)elseif kind=='sound'then event(5,q)elseif kind=='egc_start_noframe'then event(6)
            elseif kind=='circle_tiles'then event(7,q.x,q.y,q.radius,q.width)elseif kind=='egc_off'then event(8)elseif kind=='circle_dots'then event(9,q.x,q.y,q.radius,q.width)
            elseif kind=='invalidate'then event(10,q.x,q.y,q.width,q.height)elseif kind=='tiles_render'then event(11)
            elseif kind=='draw16'then event(12,q.x,q.y,q.patnum)elseif kind=='palette'then event(13,q.tone)elseif kind=='graph_scroll'then event(14,q.lines,q.address1,q.address2)else error(kind)end
        end
        X.render(s,position[1],position[2],frame,c,sink);print(series,frame,hash,count,c.palette_tone,c.slowdown)
    end;series=series+1
end end end
