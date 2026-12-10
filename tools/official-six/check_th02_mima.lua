local M=dofile('mod/GAME/original/pc98/th02_mima.lua');local A=dofile('mod/GAME/original/pc98/th02_marisa.lua');local S=dofile('mod/GAME/original/pc98/th02_boss_common.lua');local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 30000;local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local fields='left_26c56 word_26c58 left_26c5a x_26c5c top_26c5e word_26c60 top_26c62 y_26c64 word_26c66 word_26c68 word_26c6a word_26cbc word_26cbe byte_26cc0 byte_26cc1 byte_26cc2 byte_26cc3 byte_26cc4 byte_26cc5 byte_26cc6 byte_26cc7 byte_26cc8 byte_26cc9 byte_26cca word_26ccc word_26cce word_26cd0 angle_26cd2 byte_26cd3 byte_26cd4 point_26cd6.x point_26cd6.y angle_26cda speed_26cdb angle_26cdc point_26cde.x point_26cde.y angle_26ce2 direction_26ce3 angle_26ce4 word_26ce6 word_26ce8 word_26cea angle_26cec angle_26ced angle_26cee byte_26cef word_26cf0 word_26cf2 word_26cf4 word_26cf6 byte_26cf8 byte_26cf9 byte_26cfa angle_1ee54 word_1ee56';local fieldkeys={};for k in fields:gmatch('%S+')do fieldkeys[#fieldkeys+1]=k end
local function long(n)return(n+2147483648)%4294967296-2147483648 end
local series=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do for continues=0,1 do for mode=0,1 do
    local m,s,r,a=M.new(),S.new(),W.random(bytes),A.new();s.special={u1=0,u2=0,u3=0}
    local p={pos={[0]={x=0,y=0},[1]={x=0,y=0}},option={[0]={x=0,y=0},[1]={x=0,y=0}},shots={bomb_mask=1},x=0,y=0,hit=0,lives=2,bombs=4}
    local c={rank=rank,reduce_effects=effects==1,palette_tone=100,palette={},scroll_line=0,scroll_line_vo=0,tile_mode=1};for i=0,15 do c.palette[i]={r=i*7,g=i*11,b=i*13}end
    local stats={continues=continues,total_misses=7,total_bombs=3,item_skill=31,skill=0,highest=123456,score=0,stage=0,lives=0,bombs=0}
    local hash,count,score_delta,score,invincibility,fixture,cursor=2166136261,0,0,0,0,0,0
    local function event(...)local q={...};for i=1,8 do hash=word(hash,q[i]or 0)end;count=count+1 end
    local function sink(k,q)
        if k=='sound'then event(1,q)elseif k=='palette'then event(2,q.tone);for i=0,15 do local p=q.colors[i];for _,n in ipairs({p.r,p.g,p.b})do hash=word(hash,n)end end
        elseif k=='grcg'then event(3,q)elseif k=='grcg_off'then event(4)elseif k=='invalidate'then event(7,q.x,q.y,q.width,q.height)
        elseif k=='draw32'then event(18,q.x,q.y,q.patnum)elseif k=='pellet'then event(21,q.x,q.y,q.angle,q.group,q.speed)elseif k=='bullet16'then event(22,q.x,q.y,q.angle,q.group,q.patnum,q.speed)
        elseif k=='circle_dot'then event(25,q.x,q.y,q.size)elseif k=='egc_off'then event(27)elseif k=='clip'then event(28,q.left,q.top,q.right,q.bottom)
        elseif k=='music_load'then assert(q.filename=='mima.m');event(29,q.mode)elseif k=='music_command'then event(30,q.command,q.argument)
        elseif k=='item'then event(44,q.x,q.y,q.type)elseif k=='draw_rect'then event(45,q.x,q.y,q.patnum)elseif k=='draw_unrolled'then event(46,q.x,q.y,q.patnum)elseif k=='draw16'then event(47,q.x,q.y,q.patnum)
        elseif k=='line'then event(49,q.x1,q.y1,q.x2,q.y2)elseif k=='access_page'then event(50,q)elseif k=='byte_box'then event(51,q.left,q.top,q.right,q.bottom)
        elseif k=='graph_clear'then event(56)elseif k=='graph_scroll'then event(58,q)elseif k=='patterns_clean'then event(60,q.first,q.last)
        elseif k=='patterns_load'then cursor=q.first;event(61,cursor,q.filename=='mima1.bft'and 3 or 4)elseif k=='patterns_append'then event(61,cursor,q=='mima.bft'and 0 or 2)
        elseif k=='circle_fill'then event(65,q.x,q.y,q.radius)elseif k=='circle'then event(66,q.x,q.y,q.radius)elseif k=='grcg_fill'then event(67)
        elseif k=='vsync_reset'then event(76)elseif k=='tile_mode'then c.tile_mode=2;event(77,2)
        elseif k=='stack_multiplier'then event(78,q)elseif k=='circle_dots'then event(79,q.x,q.y,q.radius,q.step)elseif k=='mima_flash'then event(83,q.x,q.y,q.patnum)
        elseif k=='score_direct'then score=long(score+q)elseif k=='invincibility'then invincibility=q else error(k)end
    end
    local h={stats=stats,hittest=function(x,y,w,height)event(43,x,y,w,height,1);return mode==0 and(fixture>=2000 and fixture%13==0 and 5 or 0)or 2 end,
        dialog=function(k)local stage={stage5_pre_intro=0,stage5_pre_unsealed=1,stage5_pre_winged=2,stage5_form1defeat=3,stage5_post=4};if stage[k]then event(80,stage[k])elseif k=='pre'then event(31)elseif k=='post'then event(32)else error(k)end end,
        fade=function(k,n)event(k=='white_out'and 40 or 41,n)end,frame_delay=function(n)event(57,n)end,sound_update=function()event(68)end,draw_player=function()event(59)end,
        clear_shots=function()event(71)end,clear_bullets=function()event(15)end,save_clear=function()event(81)end,
        game_clear=function()stats.highest=math.max(stats.highest,score);stats.score,stats.stage,stats.lives,stats.bombs=long(score*10+stats.continues),127,p.lives,p.bombs;M.skill(c,stats);event(82)end}
    h.intro_player=function()A.intro_player(a,s,p,c,sink,h)end;h.intro_vortex=function()A.intro_vortex(a,s,p,c,sink,h)end;h.sidebars=function()A.sidebars(a,c,sink)end
    local function report(section,f)
        local pool=2166136261
        for i=0,7 do local e=m.spheres[i];for page=0,1 do local q=e.pos[page];pool=word(word(pool,q.x),q.y)end;pool=word(pool,e.active)end
        for page=0,1 do for _,n in ipairs({p.pos[page].x,p.pos[page].y,p.option[page].x,p.option[page].y})do pool=word(pool,n)end end
        for i=0,15 do local p=c.palette[i];for _,n in ipairs({p.r,p.g,p.b})do pool=update(pool,n)end end
        local q={series,section,f,pool,hash,count,r.cursor,r.samples}
        for _,key in ipairs(fieldkeys)do local parent,child=key:match('^(.+)%.(.+)$');q[#q+1]=parent and m[parent][child]or m[key]end
        for _,n in ipairs({s.pos[0].x,s.pos[0].y,s.pos[1].x,s.pos[1].y,s.phase_frame,s.damage,s.killed,s.b6b,s.patnum,s.b6e,s.b6f,s.group,s.b71,s.b72,s.shot_target_left,s.shot_target_top,score_delta,score,invincibility,p.hit,s.special.u3,c.palette_tone,c.scroll_line,c.scroll_line_vo,c.tile_mode,m.finished and 1 or 0,stats.highest,stats.score,stats.skill,stats.stage,stats.lives,stats.bombs,stats.item_skill})do q[#q+1]=n end
        print(unpack(q))
    end
    local function inputs(f)fixture=f;c.page_back,c.page_front,c.stage_frame=f%2,1-f%2,f;p.x,p.y,p.hit=40+math.floor(f/32)*47%330,16+math.floor(f/64)*67%300,0;for page=0,1 do p.pos[page].x,p.pos[page].y=p.x,p.y end end
    for f=0,255 do inputs(f);m.byte_26cc1,m.byte_26cc2,m.byte_26cc3,m.byte_26cc4,m.byte_26cc5=f,math.floor(f/2),f%16,(f+3)%16,(f+9)%16;hash,count=2166136261,0;M.bg(m,s,c,sink);report(0,f)end
    hash,count,c.scroll_line=2166136261,0,37;M.init(m,s,p,c,sink,h);report(1,0)
    for f=0,frames-1 do inputs(f);hash,count=2166136261,0;if not m.finished then M.spheres_invalidate(m,c,sink);local b,a=s.pos[c.page_back],s.pos[c.page_front];b.x,b.y=a.x,a.y;M.update(m,s,p,c,r,sink,h)end;report(2,f)end;series=series+1
end end end end
