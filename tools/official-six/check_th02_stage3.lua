local T=dofile('mod/GAME/original/pc98/th02_stage3.lua');local S=dofile('mod/GAME/original/pc98/th02_boss_common.lua');local bit=require('bit');local frames=tonumber(arg[1])or 4000
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local series=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do for mode=0,3 do
    local m,s=T.new(),S.new();local c={rank=rank,reduce_effects=effects==1,palette_tone=100,slowdown=1,palette={}};for i=0,15 do c.palette[i]={r=i*7,g=i*11,b=i*13}end
    local fixture,score,event_hash,count=0,0,2166136261,0
    local function event(...)local q={...};for i=1,8 do event_hash=word(event_hash,q[i]or 0)end;count=count+1 end
    local function sink(kind,q)
        if kind=='sound'then event(1,q)elseif kind=='palette'then event(2,q.tone);for i=0,15 do local p=q.colors[i];for _,n in ipairs({p.r,p.g,p.b})do event_hash=word(event_hash,n)end end
        elseif kind=='grcg'then event(3,q)elseif kind=='grcg_off'then event(4)elseif kind=='invalidate'then event(7,q.x,q.y,q.width,q.height)
        elseif kind=='sparks'then event(16,q.x,q.y,q.speed,q.count,q.unused and 1 or 0)elseif kind=='draw32'then event(18,q.x,q.y,q.patnum)elseif kind=='draw_white'then event(19,q.x,q.y,q.patnum)
        elseif kind=='pellet'then event(21,q.x,q.y,q.angle,q.group,q.speed)elseif kind=='egc_off'then event(27)elseif kind=='pset'then event(42,q.x,q.y)
        elseif kind=='graph_scroll'then event(44,q.lines,q.address1,q.address2)elseif kind=='score'then score=(score+q+2147483648)%4294967296-2147483648 else error(kind)end
    end
    local host={hittest=function(x,y,w,h)event(43,x,y,w,h);return mode==1 and fixture%13==0 and 10 or mode==2 and 80 or mode==3 and x<200 and fixture%7==0 and 20 or 0 end}
    local function pool()
        local h=2166136261
        for _,axis in ipairs({'x','y'})do for i=0,4 do for page=0,1 do h=word(h,s.stones[i].mid_pos[page][axis])end end end
        for page=0,1 do for i=0,63 do local p=m.dots[page][i];h=word(word(h,p.x),p.y)end end
        for i=0,4 do h=word(h,s.stones[i].damage)end;for i=0,4 do h=update(h,s.stones[i].flag)end;for i=0,4 do h=word(h,s.stones[i].patnum)end
        for i=0,1 do h=word(h,m.mid_kill[i])end;for i=0,15 do local p=c.palette[i];for _,n in ipairs({p.r,p.g,p.b})do h=update(h,n)end end;return h
    end
    local active=false
    for frame=0,frames-1 do
        fixture=frame;c.page_back,c.scroll_line,c.stage_frame,c.tile_rows_scrolled,c.scroll_speed_this_frame=frame%2,frame%400,frame,103+math.floor(frame/4),frame%4==0 and 1 or 0;event_hash,count=2166136261,0
        T.bg_invalidate(m,c,sink);T.bg_update(m,s,c,sink);if active then active=T.mid_invalidate(m,s,c,sink)~=0 end;if c.tile_rows_scrolled==103 then active=true end;if active then T.mid_update(m,s,c,sink,host)end
        print(series,frame,pool(),event_hash,count,active and 1 or 0,s.word_20686,m.radius,m.cx,m.cy,m.angle,m.mid_angle[0],m.mid_angle[1],m.rounds,s.phase_frame,s.shot_target_left,s.shot_target_top,score,c.palette_tone,c.slowdown)
    end;series=series+1
end end end
