local M=dofile('mod/GAME/original/pc98/th02_meira.lua');local R=dofile('mod/GAME/original/pc98/th02_rika.lua');local S=dofile('mod/GAME/original/pc98/th02_boss_common.lua');local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 5000;local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local series=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do for mode=0,3 do
    local m,r,s,random=M.new(),R.new(),S.new(),W.random(bytes);s.special={u3=1};local p={x=0,y=0,hit=0}
    local c={rank=rank,reduce_effects=effects==1,palette_tone=100,palette={},stage_id=0};for i=0,15 do c.palette[i]={r=i*7,g=i*11,b=i*13}end
    local event_hash,count,score,invincibility,fixture=2166136261,0,0,0,0
    local function event(...)local q={...};for i=1,8 do event_hash=word(event_hash,q[i]or 0)end;count=count+1 end
    local function sink(kind,q)
        if kind=='sound'then event(1,q)elseif kind=='palette'then event(2,q.tone);for i=0,15 do local p=q.colors[i];for _,n in ipairs({p.r,p.g,p.b})do event_hash=word(event_hash,n)end end
        elseif kind=='grcg'then event(3,q)elseif kind=='grcg_off'then event(4)
        elseif kind=='invalidate'then event(7,q.x,q.y,q.width,q.height)elseif kind=='sparks'then event(16,q.x,q.y,q.speed,q.count,q.unused and 1 or 0)
        elseif kind=='draw32'then event(18,q.x,q.y,q.patnum)elseif kind=='draw16'then event(42,q.x,q.y,q.patnum)elseif kind=='draw_white'then event(19,q.x,q.y,q.patnum,15)
        elseif kind=='draw_plane'then assert(q.color==14);event(19,q.x,q.y,q.patnum,q.color)elseif kind=='zoom'then event(20,q.x,q.y,q.zoom,q.patnum)
        elseif kind=='pellet'then event(21,q.x,q.y,q.angle,q.group,q.speed)elseif kind=='bullet16'then event(22,q.x,q.y,q.angle,q.group,q.patnum,q.speed)
        elseif kind=='circle_dot'then event(25,q.x,q.y,q.radius)elseif kind=='egc_off'then event(27)elseif kind=='clip'then event(28,q.left,q.top,q.right,q.bottom)
        elseif kind=='music_load'then assert(q.filename=='boss4.m');event(29,q.mode)elseif kind=='music_command'then event(30,q.command,q.argument)
        elseif kind=='key_delay'then event(35)elseif kind=='overlay_leave'then event(36)elseif kind=='explode'then event(38,q.x,q.y,q.frame)
        elseif kind=='score'then score=(score+q+2147483648)%4294967296-2147483648 elseif kind=='invincibility'then invincibility=q else error(kind)end
    end
    local host={hittest=function(x,y,w,h)event(43,x,y,w,h);return mode==1 and fixture%13==0 and 10 or mode==2 and 80 or 0 end,
        stage1_particle_add=function(x,y,rng)R.particle_add(r,x,y,rng)end,stage1_particles_render=function(ctx,out)R.bg_particles(r,ctx,out)end,
        dialog=function(kind)if kind=='pre'then event(31)elseif kind=='post'then event(32)elseif kind=='preboss'then event(33,0)elseif kind=='postboss'then event(33,1)elseif kind=='stage2_pre_intro'then event(39)else error(kind)end end,
        fade=function(kind,n)event(kind=='white_out'and 40 or 41,n)end,stage_bonus=function()event(34)end}
    local function report(section,frame,result)
        local hash=2166136261
        for i=0,49 do local e=r.particles[i];hash=update(update(hash,e.flag),e.padding);hash=word(word(hash,e.pos[0].x),e.pos[1].x);hash=word(word(hash,e.pos[0].y),e.pos[1].y);hash=word(hash,e.speed)end
        for i=0,39 do local e=m.flowers[i];hash=update(update(hash,e.flag),e.group);hash=word(word(hash,e.x),e.y);for _,n in ipairs({e.angle,e.frame,e.speed,e.patnum,e.frames_left,e.padding})do hash=update(hash,n%256)end end
        for _,axis in ipairs({'x','y'})do for page=0,1 do for i=0,2 do hash=word(hash,m.trails[page][i][axis])end end end
        for i=0,15 do local p=c.palette[i];for _,n in ipairs({p.r,p.g,p.b})do hash=update(hash,n)end end
        print(series,section,frame,hash,event_hash,count,random.cursor,random.samples,result,m.mid_active,m.lightning_next,m.trail_active,m.flower_patnum,m.flower_fire_i,m.flower_group,m.flower_speed,m.flower_frames,m.dir,m.speed1,m.speed2,m.origin_x,m.origin_y,m.target_x,m.target_y,m.step,m.phase,m.pattern,m.bg_frame,m.bg_clip_reset and 1 or 0,m.mid_kill_frame,m.kill_frame,
            s.pos[0].x,s.pos[0].y,s.pos[1].x,s.pos[1].y,s.phase_frame,s.damage,s.killed,s.patnum,s.b6e,s.b6f,s.group,s.angle_1e510,s.shot_target_left,s.shot_target_top,s.lightning_frame,s.spark_accel_x,score,invincibility,c.stage_frame,c.stage_id,s.special.u3,p.hit,c.palette_tone)
    end
    local function inputs(frame)fixture=frame;c.page_back,c.stage_frame=frame%2,frame;p.x,p.y,p.hit=40+math.floor(frame/32)*47%330,16+math.floor(frame/64)*67%300,0 end
    local active=false
    for frame=0,1999 do
        inputs(frame);c.scroll_line,c.tile_rows_scrolled=frame%400,80+math.floor(frame/4);event_hash,count=2166136261,0
        R.bg_invalidate(r,c,sink);M.bg_update(m,s,c,random,sink,host);if active then active=M.mid_invalidate(m,s,c,sink)~=0 end;if c.tile_rows_scrolled==80 then active=true end
        if active then M.mid_update(m,s,c,sink,host)end;report(0,frame,active and 1 or 0)
    end
    event_hash,count,c.scroll_line=2166136261,0,37;M.init(m,s,c,sink,host);if mode==3 then s.damage=1501 end;report(1,0,0);local done=false
    for frame=0,frames-1 do
        inputs(frame);event_hash,count=2166136261,0;R.bg_invalidate(r,c,sink);M.bg_update(m,s,c,random,sink,host);local result=0
        if not done then M.boss_bg(m,s,c,sink);result=M.update(m,s,p,c,random,sink,host);if result==2 then M.finish(m,s,c,sink,host);done=true end end;report(2,frame,result)
    end;series=series+1
end end end
