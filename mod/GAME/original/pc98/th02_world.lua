local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH02 main_01a.cpp::stage_init/stage_loop的池与调用顺序所有者。
-- 原等待/对话在同一协程栈上挂起，不能提前运行其后的原逻辑；像素/声音由明确宿主服务消费。
local function load(n)return dofile('mod/GAME/original/pc98/th02_'..n..'.lua')end
local V,C,A,Common=load('math'),load('clock'),load('assets'),load('boss_common')
local P,S,B,E,I,F,Bomb,Pillar,Dots,Score,Explode=load('player'),load('shots'),load('bullets'),load('enemies'),load('items'),load('sparks'),load('bomb'),load('pillars'),load('dots'),load('score'),load('explode')
local R,Meira,T,Stones,Marisa,Mima,Sigma=load('rika'),load('meira'),load('stage3'),load('stones'),load('marisa'),load('mima'),load('sigma')
local W={}
local function context(w)
    local c,k,p=w.context,w.clock,w.player
    c.page_back,c.page_front,c.scroll_line,c.scroll_line_vo,c.stage_frame,c.tile_rows_scrolled,c.scroll_speed_this_frame=k.page_back,k.page_front,k.line,k.line_vo,k.stage_frame,k.rows,k.speed_this_frame
    c.midboss_tile_row,c.midboss_active,c.player_x,c.player_y,c.player_left_front,c.bombing,c.playperf=k.midboss_row,w.mid_active,p.x,p.y,p.pos[k.page_front].x,w.bomb.bombing,p.playperf
    return c
end
local function apply_clock(w)
    local c,k=w.context,w.clock;k.line,k.line_vo,k.midboss_row=c.scroll_line,c.scroll_line_vo,c.midboss_tile_row
end
local function emit(w,k,q)
    local c,p=w.context,w.player
    if k=='pellet'then B.pellet(w.bullets,q,c,w.random)
    elseif k=='bullet16'then B.bullet16(w.bullets,q,c,w.random)
    elseif k=='sparks'then F.add(w.sparks,q.x,q.y,q.speed,q.count,q.unused,c)
    elseif k=='pillar'then Pillar.add(w.pillars,w.common,q.x,q.y,q.duration,q.patnum,w.sink)
    elseif k=='item'then if q.semirandom then I.semirandom(w.items,p,q.x,q.y,w.random)else I.add(w.items,p,q.x,q.y,assert(q.type))end
    elseif k=='score'then w.score.delta=Score.long(w.score.delta+q)
    elseif k=='score_direct'then w.score.score=Score.long(w.score.score+q)
    elseif k=='invincibility'then p.invincibility=q
    elseif k=='explode'then Explode.render(w.common,q.x,q.y,q.frame,c,w.sink)
    elseif k=='enable_pillars'then Pillar.enable(w.pillars)
    elseif k=='clear_enemies'then E.clear(w.enemies)
    elseif k=='stack_multiplier'then B.set_stack_multiplier(w.bullets,q)
    elseif k=='patterns_clean'then A.clean(w.assets,q.first,q.last)
    elseif k=='patterns_load'then A.load_patterns(w.assets,q.filename,q.first)
    elseif k=='patterns_append'then A.load_patterns(w.assets,q)
    elseif k=='tile_mode'then assert(q=='none','TH02未知图块模式请求');c.tile_mode=2
    elseif k=='palette_100'then c.palette_tone=100
    elseif k=='key_delay'then return assert(w.services.key_delay)(w)
    elseif k=='overlay_leave'then return assert(w.services.overlay_leave)(w)
    end
    -- 请求流有界，每次宿主step清空。服务可立即写入双页VRAM，不积存整个战斗历史。
    w.events[#w.events+1]={kind=k,value=q};w.services.request(w,k,q)
end
local function boss_init(w)
    local a,s,p,c,o,h=w.actors,w.common,w.player,w.context,w.sink,w.host;local id=c.stage_id
    if id==0 then R.init(a.rika,s,c,o,h)elseif id==1 then Meira.init(a.meira,s,c,o,h)elseif id==2 then Stones.init(a.stones,s,c,o,h)
    elseif id==3 then Marisa.init(a.marisa,s,p,c,o,h)elseif id==4 then Mima.init(a.mima,s,p,c,o,h)elseif id==5 then Sigma.init(a.sigma,s,p,c,o,h)end
end
local function boss_bg(w)
    if not w.boss_active then return end;local a,s,c,o,h=w.actors,w.common,w.context,w.sink,w.host;local id=c.stage_id
    if id==0 then R.boss_bg(a.rika,s,c,o)elseif id==1 then Meira.boss_bg(a.meira,s,c,o)elseif id==2 then Stones.bg(a.stones,s,c,o)
    elseif id==3 then Marisa.bg(a.marisa,s,c,o,h)elseif id==4 then Mima.bg(a.mima,s,c,o)elseif id==5 then Sigma.bg(a.sigma,s,c,o)end
end
local function boss_update(w)
    if not w.boss_active then return 0 end;local a,s,p,c,r,o,h=w.actors,w.common,w.player,w.context,w.random,w.sink,w.host;local id=c.stage_id
    if id==0 then return R.update(a.rika,s,c,o,h)elseif id==1 then return Meira.update(a.meira,s,p,c,r,o,h)elseif id==2 then return Stones.update(a.stones,s,p,c,r,o,h)
    elseif id==3 then return Marisa.update(a.marisa,s,p,c,r,o,h)elseif id==4 then return Mima.update(a.mima,s,p,c,r,o,h)elseif id==5 then return Sigma.update(a.sigma,s,p,c,r,o,h)end
end
local function boss_finish(w)
    local a,s,p,c,r,o,h=w.actors,w.common,w.player,w.context,w.random,w.sink,w.host;local id=c.stage_id
    if id==0 then R.finish(a.rika,s,c,o,h)elseif id==1 then Meira.finish(a.meira,s,c,o,h)elseif id==2 then Stones.finish(a.stones,s,c,o,h)
    elseif id==3 then Marisa.finish(a.marisa,s,c,o,h)elseif id==5 then Sigma.finish(a.sigma,s,p,c,o,h)else error('TH02魅魔从原内部流程交接，不能重复调用Boss结束')end
end
local function mid_invalidate(w)
    local a,s,c,o=w.actors,w.common,w.context,w.sink;local id=c.stage_id
    if id==0 then return R.mid_invalidate(a.rika,s,c,o)~=0 elseif id==1 then return Meira.mid_invalidate(a.meira,s,c,o)~=0 elseif id==2 then return T.mid_invalidate(a.stage3,s,c,o)~=0
    elseif id==3 then return Marisa.mid_invalidate(a.marisa,s,c,o)~=0 elseif id==5 then return Sigma.mid_invalidate(a.sigma)~=0 end;return false
end
local function mid_update(w)
    local a,s,p,c,r,o,h=w.actors,w.common,w.player,w.context,w.random,w.sink,w.host;local id=c.stage_id
    if id==0 then R.mid_update(a.rika,s,c,o,h)elseif id==1 then Meira.mid_update(a.meira,s,c,o,h)elseif id==2 then T.mid_update(a.stage3,s,c,o,h)
    elseif id==3 then Marisa.mid_update(a.marisa,s,p,c,r,o,h)elseif id==5 then Sigma.mid_update(a.sigma,s,c,o)end
end
local function stage_bg(w,before)
    local a,s,c,r,o,h=w.actors,w.common,w.context,w.random,w.sink,w.host;local id=c.stage_id
    if id==0 or id==1 then if before then R.bg_invalidate(a.rika,c,o)elseif id==0 then R.bg_update(a.rika,s,c,r,o,h)else Meira.bg_update(a.meira,s,c,r,o,h)end
    elseif id==2 then if before then T.bg_invalidate(a.stage3,c,o)else T.bg_update(a.stage3,s,c,o)end
    elseif id==3 and not before and not w.boss_active and not c.reduce_effects then Marisa.stage_bg(a.marisa,s,c,o)end
end
function W.wait(w,n)
    assert(n>=0 and n%1==0,'TH02原等待帧数无效');for i=1,n do coroutine.yield('wait')end
end
local function make_host(w)
    local h={dots=w.dots,stats=w.stats};local function service(name,...)return assert(w.services[name],'TH02缺少宿主原流程：'..name)(w,...)end
    h.hittest=function(x,y,width,height,owner)
        if w.in_enemies then w.score.delta=Score.long(w.enemies.score_delta)end
        if w.services.sample_damage then return w.services.sample_damage(w,x,y,width,height,owner or w.damage_owner)end
        local shot=w.player.shots;shot.score_delta=w.score.delta%4294967296;local d=S.hittest(shot,x,y,width,height,w.player.shot_level,w.context,w.sink);w.score.delta=Score.long(shot.score_delta)
        if w.in_enemies then w.enemies.score_delta=w.score.delta%4294967296 end;return d
    end
    h.clear_bullets=function()B.clear(w.bullets,w.context,w.sink)end;h.clear_shots=function()S.clear(w.player.shots)end
    h.bomb=function()Bomb.start(w.bomb,w.player,w.context,w.sink,h);w.context.bombing=w.bomb.bombing end
    h.score_commit=function()Score.commit(w.score)end
    h.miss_items=function(p,x,y,gameover)w.items.miss_gameover=gameover;I.miss(w.items,p,x,y,w.random)end
    h.power_update=function()I.power_update(w.player,w.sink)end
    h.lightning_update=function()Meira.lightning(w.actors.meira,w.common,w.context,w.random,w.sink)end
    h.stage1_particle_add=function(x,y,r)R.particle_add(w.actors.rika,x,y,r)end
    h.stage1_particles_render=function(c,o)R.bg_particles(w.actors.rika,c,o)end
    h.dot_add=function(x,y,a)Dots.add(w.dots,x,y,a)end;h.dots_update=function(c,o)Dots.update(w.dots,c,o)end;h.dots_invalidate=function(c,o)Dots.invalidate(w.dots,c,o)end
    h.frame_delay=function(n)W.wait(w,n)end;h.sound_update=function()w.sink('sound_update')end
    h.dialog=function(name)return service('dialog',name)end;h.fade=function(name,n)return service('fade',name,n)end
    h.stage_bonus=function()return service('stage_bonus',false)end;h.extra_bonus=function()return service('stage_bonus',true)end
    h.draw_player=function()return service('draw_player')end
    h.intro_player=function()Marisa.intro_player(w.actors.marisa,w.common,w.player,w.context,w.sink,h)end
    h.intro_vortex=function()Marisa.intro_vortex(w.actors.marisa,w.common,w.player,w.context,w.sink,h)end
    h.sidebars=function()Marisa.sidebars(w.actors.marisa,w.context,w.sink)end
    h.save_clear=function()return service('save_clear',false)end
    h.game_clear=function()
        local t=w.stats;t.total_misses,t.total_bombs,t.item_skill=w.player.total_misses,w.bomb.total_used,w.items.skill
        w.record.highest=math.max(w.record.highest,w.score.score);w.record.score,w.record.stage,w.record.lives,w.record.bombs=Score.long(w.score.score*10+t.continues),127,w.player.lives,w.player.bombs
        w.record.skill=Mima.skill(w.context,t);w.items.skill=t.item_skill;service('game_clear',false);w.completed=true
    end
    h.extra_clear=function()w.record.stage,w.record.score=127,Score.long(w.score.score*10+w.stats.continues);service('save_clear',true);service('game_clear',true);w.completed=true end;return h
end
function W.stage_init(w,id)
    local c=w.context;w.draw_foreground=false;c.stage_id=id;c.tile_mode,c.tiles_all,c.slowdown,c.palette_tone=1,false,1,100
    -- main()的next_stage在stage_init之前用resident->frame重置IRand；环游标仍保留。
    w.generator.seed=(w.clock and w.clock.resident_frame or w.options.seed)%4294967296
    w.services.stage_begin(w,id);B.init(w.bullets,c,function()return w.generator:next()end);F.init(w.sparks,w.bullets);E.reset(w.enemies);Dots.reset(w.dots);Pillar.reset(w.pillars,w.common);w.pillars.enabled=false;Bomb.stage_reset(w.bomb);Common.reset(w.common)
    w.sink('sound_reset');V.refill(w.random,function()return w.generator:next()end);P.stage_position(w.player)
    w.stage=A.stage(w.assets,id,c.rank);c.palette=w.stage.palette;w.data=w.stage.data
    if w.clock then C.load(w.clock,id,w.data.map_length)else w.clock=C.new(id,w.data.map_length);w.clock.resident_frame=w.options.seed%4294967296 end
    w.mid_active,w.boss_active,w.enemies_enabled,w.stage_result,w.next_stage_requested=false,false,true,0,false
    P.setup(w.player,w.player.kind);w.common.shot_target_left,w.common.shot_target_top=-1,-1
    if id==3 or id==5 then Pillar.enable(w.pillars)end
    context(w);I.reset(w.items,c,w.random);Score.extend_init(w.score);w.services.stage_ready(w)
    w.sink('music_command',{command=1,argument=0});w.sink('music_load',{filename='stage'..id..'.m',mode=0x600});w.sink('music_command',{command=0,argument=0})
    if w.services.stage_enter then w.services.stage_enter(w)end
    w.initialized=true
end
local function frame(w)
    Affix.before(2)
    local c,k,p,s,o=w.context,w.clock,w.player,w.common,w.sink;w.draw_foreground=false
    if w.services.before_frame then w.services.before_frame(w)end
    context(w);o('sound_update');w.services.overlay_update(w)
    C.begin(k);context(w);boss_bg(w);if w.mid_active then w.mid_active=mid_invalidate(w)end
    if w.enemies_enabled then E.invalidate(w.enemies,c,o)end
    P.invalidate(p,c,o);B.invalidate(w.bullets,c,o);if w.pillars.enabled then Pillar.invalidate(w.pillars,c,o)end;I.invalidate(w.items,c,o);F.invalidate(w.sparks,c,o);Bomb.invalidate(w.bomb,p.kind,c,o)
    if C.take_spawn(k)then c.midboss_active=w.mid_active;E.spawn(w.enemies,w.data,c,w.random)end
    o('egc_start_copy');stage_bg(w,true);o('tiles_render');stage_bg(w,false);o('egc_off_after_copy')
    if k.rows==k.midboss_row then w.mid_active=true end
    C.scroll(k);context(w);c.keys=w.keys;p.shots.target_left,p.shots.target_top=s.shot_target_left,s.shot_target_top
    w.draw_foreground=true
    if not(w.services.player_controls and w.services.player_controls(w))then P.controls(p,c,w.random,o,w.host)end
    context(w);Bomb.update(w.bomb,p,p.kind,c,w.random,o,w.host);c.bombing=w.bomb.bombing
    if w.enemies_enabled then
        c.player_x,c.player_y,c.player_left_front=p.x,p.y,p.pos[c.page_front].x;w.enemies.player_is_hit=p.hit~=0;w.enemies.score_delta=w.score.delta%4294967296;w.in_enemies=true
        E.update(w.enemies,w.data,c,w.random,w.host,o);w.in_enemies=false;w.score.delta=Score.long(w.enemies.score_delta);if w.enemies.player_is_hit then p.hit=1 end;s.shot_target_left,s.shot_target_top=w.enemies.shot_target_left,w.enemies.shot_target_top
    end
    w.damage_owner=w.actors[({'rika','meira','stones','marisa','mima','sigma'})[c.stage_id+1]]
    w.stage_result=boss_update(w);if w.completed then return end
    if w.mid_active then mid_update(w)end
    if not(w.services.player_update and w.services.player_update(w))then P.update(p,c,o,w.host)end
    I.update(w.items,p,w.score,c,o);if w.pillars.enabled then Pillar.update(w.pillars,p,c,o)end
    c.player_x,c.player_y=p.x,p.y;w.bullets.player_is_hit=p.hit~=0;B.update(w.bullets,c,o);if w.bullets.player_is_hit then p.hit=1 end;w.sparks.accel_x=s.spark_accel_x;F.update(w.sparks,c,o)
    apply_clock(w)
    -- 原vsync_Count1在慢速帧累计，普通帧总会等待一次；具体VF等待由显示宿主管理。
    if w.services.frame_wait then w.services.frame_wait(w,c.slowdown)end
    C.finish(k,nil,nil,function(clock)context(w);w.services.tile_row(w,clock)end,function()
        context(w);w.services.page_flip(w)
        if not w.boss_active and k.done then
            if c.stage_id==2 then c.palette[0]={r=0,g=0,b=0};o('palette',{tone=c.palette_tone,colors=c.palette})end
            boss_init(w);apply_clock(w);E.clear(w.enemies);w.enemies_enabled,w.boss_active=false,true;k.cycle=255
        end
    end)
    context(w);w.completed_frames=w.completed_frames+1
    if w.stage_result==2 and not p.quit then
        if c.stage_id==2 then c.palette[0]={r=0,g=0,b=0};o('palette',{tone=c.palette_tone,colors=c.palette})end
        boss_finish(w);w.next_stage_requested=not w.completed;return
    end
    C.raise_performance(k,p,w.playperf_max);Score.update(w.score,p,c,o)
    if p.quit then Score.commit(w.score);p.quit=false;w.game_over=true end
end
function W.new(options,services)
    assert(options.rank>=0 and options.rank<=4 and options.shot_type>=0 and options.shot_type<=2,'TH02原难度/机体无效')
    for _,key in ipairs({'request','stage_begin','stage_ready','overlay_update','tile_row','page_flip'})do assert(type(services[key])=='function','TH02缺少场景服务：'..key)end
    local p=P.new();p.kind,p.power,p.lives,p.bombs,p.start_bombs,p.playperf=options.shot_type,assert(options.power),assert(options.lives),assert(options.bombs),assert(options.start_bombs),options.playperf or 0
    local w={options=options,services=services,player=p,assets=A.new(options),context={rank=options.rank,reduce_effects=options.reduce_effects==true,palette={}},generator=V.irand(assert(options.seed)),
        common=Common.new(),bullets=B.new(),enemies=E.new(),items=I.new(),sparks=F.new(),bomb=Bomb.new(options),pillars=Pillar.new(),dots=Dots.new(),score=Score.new(),
        record={highest=options.highscore or 0,score=0,stage=0,lives=0,bombs=0,skill=0},stats={continues=options.continues or 0,total_misses=0,total_bombs=0,item_skill=0},actors={rika=R.new(),meira=Meira.new(),stage3=T.new(),stones=Stones.new(),marisa=Marisa.new(),mima=Mima.new(),sigma=Sigma.new()},events={},keys=0,completed_frames=0,playperf_max=options.rank==0 and 4 or 16}
    -- 随机环始终使用同一BYTE数组与跨关游标；每关IRand种子由resident帧号提供。
    local bytes={};for i=1,256 do bytes[i]=0 end;w.random=V.random(bytes)
    w.score.hiscore=options.highscore or 0
    w.common.special=w.bullets.special;w.sink=function(kind,value)return emit(w,kind,value)end;w.host=make_host(w)
    Bomb.load(w.bomb,A.read(w.assets,'bombs.bft'),A.read(w.assets,'bomb1.bft'));I.power_update(p,w.sink)
    w.runner=coroutine.create(function()W.stage_init(w,assert(options.stage));while not(w.completed or w.game_over or w.next_stage_requested)do frame(w);coroutine.yield('frame')end end);return w
end
function W.step(w,keys)
    assert(not w.failed,'TH02已失败场景不能继续');if coroutine.status(w.runner)=='dead'then return false end
    w.keys,w.events=keys or 0,{};local ok,reason=coroutine.resume(w.runner);if not ok then w.failed=true;error(debug.traceback(w.runner,reason),0)end;w.last_yield=reason;return true
end
function W.next_stage(w)
    assert(w.next_stage_requested and w.context.stage_id>=1 and w.context.stage_id<=4,'TH02没有原下一关请求');local id=w.context.stage_id;w.next_stage_requested=false
    w.runner=coroutine.create(function()W.stage_init(w,id);while not(w.completed or w.game_over or w.next_stage_requested)do frame(w);coroutine.yield('frame')end end)
end
W.modules={clock=C,assets=A,player=P,shots=S,bullets=B,enemies=E,items=I,sparks=F,bomb=Bomb,pillars=Pillar,dots=Dots,score=Score,math=V}
return W
