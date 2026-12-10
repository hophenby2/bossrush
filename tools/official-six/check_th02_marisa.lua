local M=dofile('mod/GAME/original/pc98/th02_marisa.lua');local S=dofile('mod/GAME/original/pc98/th02_boss_common.lua');local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 20000;local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local series=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do for mode=0,3 do
    local m,s,r=M.new(),S.new(),W.random(bytes);s.special={u1=0,u2=0,u3=0}
    local p={pos={[0]={x=0,y=0},[1]={x=0,y=0}},option={[0]={x=0,y=0},[1]={x=0,y=0}},shots={bomb_mask=1},power=0,x=0,y=0,hit=0}
    local c={rank=rank,reduce_effects=effects==1,palette_tone=100,palette={},stage_id=0,midboss_tile_row=944,tile_mode=1,scroll_line_vo=0};for i=0,15 do c.palette[i]={r=i*7,g=i*11,b=i*13}end
    local dots={initial_speed=0,accel=0,size_speed=0,color=0};local hash,count,score,invincibility,fixture=2166136261,0,0,0,0
    local function event(...)local q={...};for i=1,8 do hash=word(hash,q[i]or 0)end;count=count+1 end
    local function sink(k,q)
        if k=='sound'then event(1,q)elseif k=='palette'then event(2,q.tone);for i=0,15 do local p=q.colors[i];for _,n in ipairs({p.r,p.g,p.b})do hash=word(hash,n)end end
        elseif k=='grcg'then event(3,q)elseif k=='grcg_off'then event(4)elseif k=='invalidate'then event(7,q.x,q.y,q.width,q.height)
        elseif k=='sparks'then event(16,q.x,q.y,q.speed,q.count,q.unused and 1 or 0)elseif k=='draw32'then event(18,q.x,q.y,q.patnum)elseif k=='draw_white'then event(19,q.x,q.y,q.patnum)
        elseif k=='zoom'then event(20,q.x,q.y,q.zoom,q.patnum)elseif k=='pellet'then event(21,q.x,q.y,q.angle,q.group,q.speed)elseif k=='bullet16'then event(22,q.x,q.y,q.angle,q.group,q.patnum,q.speed)
        elseif k=='pillar'then event(23,q.x,q.y,q.duration,q.patnum)elseif k=='egc_off'then event(27)elseif k=='clip'then event(28,q.left,q.top,q.right,q.bottom)
        elseif k=='music_load'then assert(q.filename=='boss3.m');event(29,q.mode)elseif k=='music_command'then event(30,q.command,q.argument)elseif k=='overlay_leave'then event(36)
        elseif k=='explode'then event(38,q.x,q.y,q.frame)elseif k=='item'then event(44,q.x,q.y,q.type)elseif k=='draw_rect'then event(45,q.x,q.y,q.patnum)
        elseif k=='draw_unrolled'then event(46,q.x,q.y,q.patnum)elseif k=='draw16'then event(47,q.x,q.y,q.patnum)elseif k=='draw_plane'then event(48,q.x,q.y,q.patnum,q.color,q.mode)
        elseif k=='line'then event(49,q.x1,q.y1,q.x2,q.y2)elseif k=='access_page'then event(50,q)elseif k=='byte_box'then event(51,q.left,q.top,q.right,q.bottom)
        elseif k=='egc_register'then event(52,q.port,q.value)elseif k=='egc_on'then event(53)elseif k=='tiles_render'then event(54)elseif k=='tile'then event(55,q.x,q.y,q.patnum)
        elseif k=='graph_clear'then event(56)elseif k=='graph_scroll'then event(58,q)elseif k=='patterns_clean'then event(60,q.first,q.last)
        elseif k=='patterns_load'then event(61,q.first,q.filename=='mima.bft'and 0 or 1)elseif k=='patterns_append'then assert(q=='stage3_b.btt');event(61,128,2)
        elseif k=='circle_fill'then event(65,q.x,q.y,q.radius)elseif k=='circle'then event(66,q.x,q.y,q.radius)elseif k=='grcg_fill'then event(67)
        elseif k=='copy_page'then event(69,q)elseif k=='show_page'then event(70,q)elseif k=='marisa_flash'then event(75,q.x,q.y,q.patnum)elseif k=='vsync_reset'then event(76)
        elseif k=='tile_mode'then assert(q=='none');c.tile_mode=2;event(77,2)
        elseif k=='score'then score=(score+q+2147483648)%4294967296-2147483648 elseif k=='invincibility'then invincibility=q else error(k)end
    end
    local h={hittest=function(x,y,w,height)event(43,x,y,w,height,p.shots.bomb_mask);return mode==1 and fixture%13==0 and 10 or mode==2 and 80 or mode==3 and w==24 and 1 or 0 end,
        dialog=function(k)local ids={pre=31,post=32,stage4_pre_intro=62,stage4_pre_marisa=63,stage4_post=64};if k=='preboss'then event(33,0)elseif k=='postboss'then event(33,1)else local id=assert(ids[k],k);event(id)end end,
        fade=function(k,n)event(k=='white_out'and 40 or 41,n)end,frame_delay=function(n)event(57,n)end,sound_update=function()event(68)end,draw_player=function()event(59)end,
        clear_shots=function()event(71)end,stage_bonus=function()event(34)end,dots=dots,dot_add=function(x,y,a)event(72,x,y,a)end,dots_update=function()event(73)end,dots_invalidate=function()event(74)end}
    local function report(section,f,result)
        local pool=2166136261
        for page=0,1 do for i=0,3 do local q=m.bits[i].pos[page];pool=word(word(pool,q.x),q.y)end end
        for i=0,3 do local b=m.bits[i];for _,n in ipairs({b.hits,b.state,b.hit,b.radius,b.speed,b.flash_frame})do pool=word(pool,n)end;pool=update(update(pool,b.angle),b.spin)end
        for page=0,1 do for _,n in ipairs({p.pos[page].x,p.pos[page].y,p.option[page].x,p.option[page].y})do pool=word(pool,n)end end
        print(series,section,f,pool,hash,count,r.cursor,r.samples,result,m.phase,m.dir,m.mid_bullet_top,m.x,m.y,m.mid_active,m.mid_pattern,m.mid_patterns_done,m.mid_kill_frame,m.defeat_frame,m.vulnerable,m.drift_angle,m.drift_sign,m.state_sum,m.bg_col,m.pattern,m.cycle,m.patterns_seen,m.bg_top,m.initial_fan,m.angle7f,m.angle80,m.dir81,m.cx,m.cy,m.angle86,m.angle87,m.angle88,m.byte89,m.dx,m.dy,m.rounds,
            s.pos[0].x,s.pos[0].y,s.pos[1].x,s.pos[1].y,s.phase_frame,s.damage,s.killed,s.b6b,s.patnum,s.b6e,s.b6f,s.group,s.b71,s.angle_1e510,s.pillar_frames_new,s.shot_target_left,s.shot_target_top,score,invincibility,c.stage_id,s.special.u1,s.special.u2,s.special.u3,p.hit,p.shots.bomb_mask,dots.initial_speed,dots.accel,dots.size_speed,dots.color,c.palette_tone,c.scroll_line,c.midboss_tile_row,c.tile_mode,c.scroll_line_vo)
    end
    local function inputs(f)fixture=f;c.page_back,c.page_front,c.stage_frame=f%2,1-f%2,f;p.x,p.y,p.hit=40+math.floor(f/32)*47%330,16+math.floor(f/64)*67%300,0;for page=0,1 do p.pos[page].x,p.pos[page].y=p.x,p.y end end
    local active=false
    for f=0,1999 do inputs(f);c.scroll_line=f%400;hash,count=2166136261,0;M.stage_bg(m,s,c,sink);if active then active=M.mid_invalidate(m,s,c,sink)~=0 end;if f==0 then active=true end;if active then M.mid_update(m,s,p,c,r,sink,h)end;report(0,f,active and 1 or 0)end
    hash,count,c.scroll_line=2166136261,0,37;M.init(m,s,p,c,sink,h);report(1,0,0);local done=false
    for f=0,frames-1 do inputs(f);hash,count=2166136261,0;local result=0;if not done then M.bg(m,s,c,sink,h);result=M.update(m,s,p,c,r,sink,h);if result==2 then M.finish(m,s,c,sink,h);done=true end end;report(2,f,result)end;series=series+1
end end end
