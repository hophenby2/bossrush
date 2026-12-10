local M=dofile('mod/GAME/original/pc98/th02_sigma.lua');local A=dofile('mod/GAME/original/pc98/th02_marisa.lua');local S=dofile('mod/GAME/original/pc98/th02_boss_common.lua');local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 16000;local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function long(n)return(n+2147483648)%4294967296-2147483648 end
local keys={'15d56','15e84','15f6f','15f95','16176','1619c','162d3','16421','16555','16606','16650','1668e'};local ids={};for i,k in ipairs(keys)do ids[k]=i end
local series=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do for mode=0,2 do
    local m,s,r,a=M.new(),S.new(),W.random(bytes),A.new();s.special={u1=0,u2=0,u3=0}
    local p={pos={[0]={x=0,y=0},[1]={x=0,y=0}},option={[0]={x=0,y=0},[1]={x=0,y=0}},x=0,y=0,hit=0}
    local c={rank=rank,reduce_effects=effects==1,palette_tone=100,palette={},scroll_line=0,scroll_line_vo=0,tile_mode=1,slowdown=1};for i=0,15 do c.palette[i]={r=i*7,g=i*11,b=i*13}end
    local hash,count,score,fixture,cursor,finished,record,record_stage=2166136261,0,0,0,0,false,0,0
    local function event(...)local q={...};for i=1,8 do hash=word(hash,q[i]or 0)end;count=count+1 end
    local function sink(k,q)
        if k=='sound'then event(1,q)elseif k=='grcg'then event(3,q)elseif k=='grcg_off'then event(4)elseif k=='draw32'then event(18,q.x,q.y,q.patnum)
        elseif k=='pellet'then event(21,q.x,q.y,q.angle,q.group,q.speed)elseif k=='bullet16'then event(22,q.x,q.y,q.angle,q.group,q.patnum,q.speed)
        elseif k=='pillar'then event(23,q.x,q.y,q.duration,q.patnum,s.pillar_frames_new)elseif k=='egc_off'then event(27)elseif k=='clip'then event(28,q.left,q.top,q.right,q.bottom)
        elseif k=='music_load'then assert(q.filename=='boss5.m');event(29,q.mode)elseif k=='music_command'then event(30,q.command,q.argument)elseif k=='key_delay'then event(35)
        elseif k=='draw_rect'then event(45,q.x,q.y,q.patnum)elseif k=='draw16'then event(47,q.x,q.y,q.patnum)elseif k=='access_page'then event(50,q)
        elseif k=='byte_box'then event(51,q.left,q.top,q.right,q.bottom)elseif k=='graph_clear'then event(56)elseif k=='graph_scroll'then if type(q)=='number'then event(58,q)else event(84,q.line1,q.adr1,q.adr2)end
        elseif k=='patterns_clean'then event(60,q.first,q.last)elseif k=='patterns_load'then cursor=q.first;assert(q.filename=='stage5b1.bft');event(61,cursor,5)elseif k=='patterns_append'then assert(q=='stage5b2.bft');event(61,cursor,6)
        elseif k=='circle_fill'then event(65,q.x,q.y,q.radius)elseif k=='circle'then event(66,q.x,q.y,q.radius)elseif k=='vsync_reset'then event(76)
        elseif k=='tile_mode'then c.tile_mode=2;event(77,2)elseif k=='circle_dots'then event(79,q.x,q.y,q.radius,q.step)elseif k=='vline'then event(85,q.x,q.top,q.bottom)
        elseif k=='tile_both'then event(24,q.x,q.y,q.patnum)elseif k=='score_direct'then score=long(score+q)else error(k)end
    end
    local h={hittest=function(x,y,w,height)event(43,x,y,w,height,1);return mode==0 and(m.patterns_done~=0 and 8 or 0)or mode==1 and 2 or 80 end,
        dialog=function(k)if k=='pre'then event(31)elseif k=='post'then event(32)elseif k=='preboss'then event(33,0)elseif k=='postboss'then event(33,1)elseif k=='extra_pre_intro'then event(86)else error(k)end end,
        fade=function(k,n)event(k=='white_out'and 40 or 41,n)end,frame_delay=function(n)event(57,n)end,
        clear_shots=function()event(71)end,clear_bullets=function()event(15)end,extra_bonus=function()event(88)end,
        extra_clear=function()record_stage,record=127,long(score*10+1);event(87);event(82);finished=true end}
    h.intro_player=function()A.intro_player(a,s,p,c,sink,h)end
    local function report(section,f,result)
        local pool=2166136261
        for i=0,29 do local e=m.tiles[i];pool=update(update(pool,e.flag),e.frame);pool=word(word(pool,e.x),e.y);for _,n in ipairs({e.group,e.angle,e.speed,e.padding})do pool=update(pool,n%256)end end
        for i=0,15 do local e=m.circles[i];pool=update(update(pool,e.flag),e.frame);pool=word(word(word(pool,e.x),e.y),e.radius_max);pool=update(update(pool,e.cel),e.radius)end
        for page=0,1 do for _,n in ipairs({p.pos[page].x,p.pos[page].y,p.option[page].x,p.option[page].y})do pool=word(pool,n)end end
        print(series,section,f,pool,hash,count,r.cursor,r.samples,result,m.mid_active,m.bullet_x,m.bullet_y,m.x,m.y,m.mid_spread,m.circle_mask,m.circle_shrink,m.beam_w,m.beam_vram_left,m.beam_vram_right,m.beam_left,m.beam_right,m.frames_15d56,m.velocity_15d56,m.velocity_15ef7,m.cx_15f95,m.cy_15f95,m.angle_15f95,m.left_1619c,m.round_1619c,m.pillar_i,m.velocity_16421.x,m.velocity_16421.y,m.left1_16421,m.top_16421,m.vx2_16421,m.left2_16421,m.velocity_165a5,m.angle_16650,m.phase,m.patterns_done,m.pattern,m.phase_damage,m.ring_angle,ids[m.functions[0]]or 0,ids[m.functions[1]]or 0,ids[m.functions[2]]or 0,
            s.pos[0].x,s.pos[0].y,s.pos[1].x,s.pos[1].y,s.phase_frame,s.damage,s.killed,s.patnum,s.pillar_frames_new,s.shot_target_left,s.shot_target_top,score,s.sigma_frame,p.hit,s.special.u3,c.palette_tone,c.scroll_line,c.scroll_line_vo,c.tile_mode,c.slowdown,finished and 1 or 0,record,record_stage)
    end
    local function inputs(f)fixture=f;c.page_back,c.page_front,c.stage_frame=f%2,1-f%2,f;p.x,p.y,p.hit=40+math.floor(f/32)*47%330,16+math.floor(f/64)*67%300,0;for page=0,1 do p.pos[page].x,p.pos[page].y=p.x,p.y end end
    local active=false
    for f=0,1599 do inputs(f);c.scroll_line=f%400;hash,count=2166136261,0;if active then active=M.mid_invalidate(m)~=0 end;if f==0 then active=true end;if active then M.mid_update(m,s,c,sink)end;report(0,f,active and 1 or 0)end
    hash,count,c.scroll_line=2166136261,0,37;M.init(m,s,p,c,sink,h);report(1,0,0)
    for f=0,frames-1 do inputs(f);hash,count=2166136261,0;local result=0;if not finished then M.bg(m,s,c,sink);result=M.update(m,s,p,c,r,sink,h);if result==2 then M.finish(m,s,p,c,sink,h)end end;report(2,f,result)end;series=series+1
end end end
