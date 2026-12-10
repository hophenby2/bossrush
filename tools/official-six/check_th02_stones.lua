local T=dofile('mod/GAME/original/pc98/th02_stage3.lua');local B=dofile('mod/GAME/original/pc98/th02_stones.lua');local S=dofile('mod/GAME/original/pc98/th02_boss_common.lua');local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local frames=tonumber(arg[1])or 8000
local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local series=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do for mode=0,3 do
    local m,b,s,random=T.new(),B.new(),S.new(),W.random(bytes);local p={x=0,y=0};local c={rank=rank,reduce_effects=effects==1,palette_tone=100,slowdown=1,palette={},stage_id=0};for i=0,15 do c.palette[i]={r=i*7,g=i*11,b=i*13}end
    local fixture,score,invincibility,event_hash,count=0,0,0,2166136261,0
    local function event(...)local q={...};for i=1,8 do event_hash=word(event_hash,q[i]or 0)end;count=count+1 end
    local function sink(kind,q)
        if kind=='sound'then event(1,q)elseif kind=='palette'then event(2,q.tone);for i=0,15 do local p=q.colors[i];for _,n in ipairs({p.r,p.g,p.b})do event_hash=word(event_hash,n)end end
        elseif kind=='grcg'then event(3,q)elseif kind=='grcg_off'then event(4)elseif kind=='invalidate'then event(7,q.x,q.y,q.width,q.height)
        elseif kind=='sparks'then event(16,q.x,q.y,q.speed,q.count,q.unused and 1 or 0)elseif kind=='draw32'then event(18,q.x,q.y,q.patnum)elseif kind=='draw_white'then event(19,q.x,q.y,q.patnum)
        elseif kind=='pellet'then event(21,q.x,q.y,q.angle,q.group,q.speed)elseif kind=='bullet16'then event(22,q.x,q.y,q.angle,q.group,q.patnum,q.speed)
        elseif kind=='pillar'then event(23,q.x,q.y,q.duration,q.patnum)elseif kind=='tile'then event(24,q.x,q.y,q.patnum)elseif kind=='egc_off'then event(27)
        elseif kind=='music_load'then assert(q.filename=='boss2.m');event(29,q.mode)elseif kind=='music_command'then event(30,q.command,q.argument)
        elseif kind=='overlay_leave'then event(36)elseif kind=='enable_pillars'then event(37)elseif kind=='explode'then event(38,q.x,q.y,q.frame)
        elseif kind=='pset'then event(42,q.x,q.y)elseif kind=='graph_scroll'then event(44,q.lines,q.address1,q.address2)
        elseif kind=='item'then event(45,q.x,q.y,q.type)elseif kind=='stack_multiplier'then event(46,q)elseif kind=='clear_enemies'then event(47)
        elseif kind=='draw_unrolled'then event(48,q.x,q.y,q.patnum)elseif kind=='egc_start_noframe'then event(49)
        elseif kind=='score'then score=(score+q+2147483648)%4294967296-2147483648 elseif kind=='invincibility'then invincibility=q else error(kind)end
    end
    local host={hittest=function(x,y,w,h)event(43,x,y,w,h);return mode==1 and fixture%13==0 and 10 or mode==2 and 80 or mode==3 and x<200 and fixture%7==0 and 20 or 0 end,
        dialog=function(kind)if kind=='pre'then event(31)elseif kind=='post'then event(32)elseif kind=='preboss'then event(33,0)elseif kind=='postboss'then event(33,1)else error(kind)end end,stage_bonus=function()event(34)end}
    local function pool()
        local h=2166136261
        for _,axis in ipairs({'x','y'})do for i=0,4 do for page=0,1 do h=word(h,s.stones[i].mid_pos[page][axis])end end end
        for page=0,1 do for i=0,63 do local p=m.dots[page][i];h=word(word(h,p.x),p.y)end end
        for i=0,4 do h=word(h,s.stones[i].damage)end;for i=0,4 do h=update(h,s.stones[i].flag)end;for i=0,4 do h=word(h,s.stones[i].patnum)end;for i=0,1 do h=word(h,m.mid_kill[i])end
        for _,key in ipairs({'left','top'})do for i=0,4 do h=word(h,s.stones[i][key])end end;for i=0,4 do h=update(h,s.stones[i].unknown)end;for i=0,4 do h=word(h,b.kill_frame[i])end;for i=0,4 do h=update(h,b.angles_fb1[i])end;for i=0,23 do h=update(h,b.ring_flags[i])end
        for i=0,15 do local p=c.palette[i];for _,n in ipairs({p.r,p.g,p.b})do h=update(h,n)end end;return h
    end
    local function report(section,frame,result)
        print(series,section,frame,pool(),event_hash,count,random.cursor,random.samples,result,b.frames,b.phase,b.pattern,b.pattern_frame,b.bullet_x,b.bullet_y,b.ring_y,b.angle_1eb28,b.pillar_x,b.pillar_state,b.angle_faf,b.angle_fb0,b.ring_phase,b.ring_i,b.ring_done,b.ring_tiles[1],b.ring_tiles[2],b.ring_tiles[3],s.word_20686,m.radius,m.cx,m.cy,m.angle,m.mid_angle[0],m.mid_angle[1],m.rounds,s.phase_frame,s.shot_target_left,s.shot_target_top,score,c.palette_tone,c.slowdown,s.b6e,s.b6f,s.group,s.b71,s.angle_1e510,s.pillar_frames_new,invincibility,c.stage_id)
    end
    local active=false
    for frame=0,1999 do
        fixture=frame;c.page_back,c.scroll_line,c.stage_frame,c.tile_rows_scrolled,c.scroll_speed_this_frame=frame%2,frame%400,frame,103+math.floor(frame/4),frame%4==0 and 1 or 0;event_hash,count=2166136261,0
        T.bg_invalidate(m,c,sink);T.bg_update(m,s,c,sink);if active then active=T.mid_invalidate(m,s,c,sink)~=0 end;if c.tile_rows_scrolled==103 then active=true end;if active then T.mid_update(m,s,c,sink,host)end;report(0,frame,active and 1 or 0)
    end
    event_hash,count,c.scroll_line=2166136261,0,37;B.init(b,s,c,sink,host);report(1,0,0);local done=false
    for frame=0,frames-1 do
        fixture=frame;c.page_back,c.stage_frame=frame%2,frame;p.x,p.y=40+math.floor(frame/32)*47%330,16+math.floor(frame/64)*67%300;event_hash,count=2166136261,0
        T.bg_invalidate(m,c,sink);T.bg_update(m,s,c,sink);local result=0;if not done then B.bg(b,s,c,sink);result=B.update(b,s,p,c,random,sink,host);if result==2 then B.finish(b,s,c,sink,host);done=true end end;report(2,frame,result)
    end;series=series+1
end end end
