local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH04完整MAIN逻辑所有者；调用顺序来自port64/main_state.cpp、stage_session.cpp。
-- 场景/素材/输入由调用方所有；绘制只消费每原作逻辑帧准备一次的缓存。
local function load(name)return dofile('mod/GAME/original/pc98/th04_'..name..'.lua')end
local V,C=load('vm'),load('boss_common')
local P,S,B,E,I,F=load('player'),load('shots'),load('bullets'),load('enemies'),load('items'),load('effects')
local Circle,Point,Score,Shake,Bomb=load('circles'),load('point_numbers'),load('score'),load('shake'),load('bomb')
local BG,Dialog,T,Bonus,PR=load('background'),load('dialog'),load('transition'),load('bonus'),load('player_render')
local Text,HUD,Popup=load('text'),load('hud'),load('popup')
local Titles=load('titles')
local MidCommon=load('midboss_common')
local Mid={[0]=load('midboss1'),load('midboss2'),load('midboss3'),load('midboss4'),[6]=load('midbossx')}
local Boss={orange=load('orange'),kurumi=load('kurumi'),elly=load('elly'),reimu=load('reimu'),marisa=load('marisa'),yuuka5=load('yuuka5'),yuuka6=load('yuuka6'),mugetsu=load('mugetsu'),gengetsu=load('gengetsu')}
local Laser,Y6BG,Y6FG,Y6E=load('lasers'),load('yuuka6_background'),load('yuuka6_foreground'),load('yuuka6_entities')
local W={}
local minimum,maximum={[0]=4,11,20,22,16},{[0]=16,24,32,34,20}
local function award(w,n)w.score.score_delta=(w.score.score_delta+n)%4294967296 end
local function record(w,kind,a,b,c,d)w.events[#w.events+1]={kind=kind,a=a or 0,b=b or 0,c=c or 0,d=d or 0}end
local function refill(w)
    local bytes={};for index=256,1,-1 do bytes[index]=w.generator:next_byte()end;w.random=V.random(bytes)
    w.drops={cycle=w.generator:next_byte()%16};F.spark.initialize(w.sparks,function()return w.generator:next_byte()end)
end
function W.boss(w)return w.boss_name=='orange'and w.actor or w.actor.boss end
local function initialize_stage(w,stage,data,background,previous_boss,previous_mid)
    w.stage_id,w.frame,w.program,w.background=stage,0,V.schedule(data),background;w.data=data
    w.boss_active,w.dialog_pending,w.dialog_finished,w.suspended=false,nil,false,nil
    w.departure,w.clear_bonus,w.next_stage_requested,w.ending=nil,nil,false,nil
    w.homing_target=nil;w.overlay={callback=1,time=0};w.player_draws={};w.shake.x,w.shake.y=0,0
    w.bullet_render_clear,w.bullet_render_zap=0,0;w.bomb_frame={active=false}
    if stage==0 then w.midboss=Mid[0].new();w.boss_name,w.actor='orange',Boss.orange.new()
    elseif stage==1 then w.midboss=Mid[1].prepare(previous_mid);w.boss_name,w.actor='kurumi',Boss.kurumi.new(w.rank,previous_boss)
    elseif stage==2 then w.midboss=Mid[2].prepare(previous_mid);w.boss_name,w.actor='elly',Boss.elly.new(previous_boss)
    elseif stage==3 then
        w.midboss=Mid[3].prepare(previous_mid)
        if w.route_character==1 then w.boss_name,w.actor='reimu',Boss.reimu.new(w.rank,previous_boss)
        else w.boss_name,w.actor='marisa',Boss.marisa.new(previous_boss)end
    elseif stage==4 or stage==5 then
        w.midboss=MidCommon.new(previous_mid);local a=w.midboss.actor;a.active,a.hp,a.start_frame=false,0,60000
        w.boss_name=stage==4 and'yuuka5'or'yuuka6';w.actor=Boss[w.boss_name].new(w.rank,previous_boss)
    elseif stage==6 then w.midboss=Mid[6].prepare(previous_mid);w.boss_name,w.actor='mugetsu',Boss.mugetsu.new(previous_boss)
    else error('TH04关卡号越界')end
    if previous_boss then
        local b=W.boss(w);b.background,b.slowdown,b.shake_x,b.shake_y,b.bombing_disabled,b.palette_tone,b.invincibility=0,1,0,0,0,100,64
    end
    P.prepare_stage(w.life);w.life.palette_tone=100
    if not w.text then
        w.text=Text.new()
        for row=0,24 do for col=0,79 do Text.character(w.text,col,row,32,row>=1 and row<24 and col>=4 and col<52 and 225 or 5)end end
    end
    Score.render(w.scoreboard);w.shot_level=S.level_for_power(w.score.power);HUD.initialize(w.text,w)
    for row=1,23 do for col=4,51 do Text.character(w.text,col,row,32,5)end end
    w.popup=w.popup or Popup.new();w.popup.active=false
    w.titles=w.titles or Titles.new();w.title_draws={}
end
function W.new(options,data,background)
    assert(options.character==0 or options.character==1,'TH04自机无效');assert(options.shot_type==0 or options.shot_type==1,'TH04机体无效')
    assert(options.rank>=0 and options.rank<=4,'TH04难度无效');assert((options.stage==6)==(options.rank==4),'TH04 Extra难度/关卡不匹配')
    local w={character=options.character,route_character=options.route_character or options.character,shot_type=options.shot_type,rank=options.rank,turbo=options.stage==6 or options.turbo==true,
        generator=F.generator(assert(options.seed,'TH04缺少进程随机种子')),performance=options.rank==2 and 20 or(options.rank==3 and 22 or 16),
        credit_lives=options.lives or 3,credit_bombs=options.bombs or 2,score=I.score(),scoreboard=Score.new(),movement=P.movement(),life=P.life(),
        shots=S.new(),bullets=B.new(),enemies=E.new(),sparks=F.spark.new(),gathers=F.gather.new(),circles=Circle.new(),items=I.new(),points=Point.new(),
        lasers=Laser.new(),y6bg=Y6BG.new(),y6fg=Y6FG.new(),y6entities=Y6E.new(),bomb=Bomb.new(),shake=Shake.new(),hp_previous={value=0},events={},
        accumulated_graze=0,game_over=false,completed_frames=0,consume_player_hits=options.consume_player_hits~=false,host=options.host}
    w.score.power,w.score.remaining_lives,w.score.remaining_bombs=1,w.credit_lives,w.credit_bombs
    w.scoreboard.lives,w.scoreboard.performance,w.scoreboard.minimum,w.scoreboard.maximum=w.credit_lives,w.performance,minimum[w.rank],maximum[w.rank]
    refill(w);Laser.initialize(w.lasers);initialize_stage(w,options.stage,data,background)
    return w
end
function W.next_stage(w,data,background)
    assert(w.next_stage_requested and w.stage_id<5,'TH04没有真实的下一关请求')
    local boss,mid=C.copy(W.boss(w)),C.copy(w.midboss.actor)
    P.reset_stage_position(w.movement)
    local fresh=S.new();w.shots.entities=fresh.entities;w.shots.time,w.shots.laser.time,w.shots.laser.style=0,0,2
    w.enemies.entities=E.new().entities;w.enemies.player_hit=false
    w.bullets.entities=B.new().entities;w.bullets.zap_frame,w.bullets.graze,w.bullets.slowdown,w.bullets.player_hit=0,0,1,false
    w.sparks.entities=F.spark.new().entities;w.gathers.entities=F.gather.new().entities
    local g=w.gathers.scratch;g.vx,g.vy,g.radius,g.ring_points,g.color,g.angle_delta=0,0,1024,8,9,2
    w.circles.entities=Circle.new().entities;w.circles.color=13;I.reset_stage(w.items)
    w.points.entities=Point.new().entities;Point.initialize(w.points)
    w.score.stage_point_items_collected,w.score.dream_items_collected,w.score.dream_score=0,0,0
    refill(w);Laser.initialize(w.lasers);initialize_stage(w,w.stage_id+1,data,background,boss,mid)
end
function W.dialog_ready(w)
    return not w.boss_active and(w.stage_id==0 or not w.midboss.actor.active)and w.program and(w.stage_id==2 or w.program.stopped)
        and Dialog.stage_gate(w.background.speed,1-w.frame%2)
end
function W.begin_boss_dialog(w)
    assert(W.dialog_ready(w),'TH04尚未到战前对话入口')
    if w.stage_id>=5 then BG.release_finished_streams(w.background);w.program=nil end
    w.dialog_pending='before'
end
function W.finish_dialog(w,palette_zero)
    assert(w.dialog_pending,'TH04没有待返回的对话')
    if w.dialog_pending=='before'then
        w.boss_active=true;local b=W.boss(w);b.palette_zero=C.copy(palette_zero)
        if w.boss_name=='yuuka5'then w.actor.midboss_frames_until=60000-65536
        elseif w.boss_name=='yuuka6'then w.y6bg.palette_zero=C.copy(palette_zero)
        elseif w.boss_name=='mugetsu'then w.actor.midboss_frames_until=V.wrap(w.midboss.actor.start_frame)end
        Titles.request_boss(w.titles,w.overlay,w.stage_id,w.route_character)
    elseif w.dialog_pending=='gengetsu'then
        local actor=Boss.gengetsu.new();actor.boss=C.copy(W.boss(w));actor.bomb_invincibility=w.actor.bomb_invincibility;actor.lasers=C.copy(w.lasers)
        w.actor,w.boss_name=Boss.gengetsu.prepare_after_dialog(actor),'gengetsu';w.extra_handoff_resumed=true;w.dialog_finished=true
        w.titles.bgm_id=15;w.overlay.callback=4
    else
        w.dialog_finished=true
        if w.boss_name=='yuuka5'and Boss.yuuka5.bad_ending_after_defeat(w.stage_id,w.rank,w.scoreboard.digits[0])then w.ending='bad'end
        if w.dialog_pending=='extra_final'then w.extra_final_dialog_finished=true end
    end
    w.dialog_pending=nil
end
local function collision(w)
    return w.bullets.player_hit or w.enemies.player_hit or w.lasers.player_hit~=0 or
        (w.boss_active and(w.actor.player_hit and w.actor.player_hit~=0 or w.boss_name=='gengetsu'and w.actor.lasers.player_hit~=0))or false
end
local function life_context(w)
    return{score=w.score,movement=w.movement,shots=w.shots,performance=w.performance,minimum=minimum[w.rank],credit_bombs=w.credit_bombs,scroll_line=w.background.scroll_line,
        event=function(kind,value)
            record(w,'player_'..kind,value)
            if kind=='fire'then S.fire(w.shots,w.character,w.shot_type,S.level_for_power(w.score.power),w.movement,w.random,w.homing_target)
            elseif kind=='miss_items'then I.add_miss(w.items,w.random,w.movement.x,w.movement.y,w.score.remaining_lives)
            elseif kind=='scroll'then BG.set_display_line(w.background,value)
            elseif kind=='hud_dream'then HUD.dream(w.text,w.score.dream_score)
            elseif kind=='shot_level'then HUD.power(w.text,w.score.power,S.level_for_power(w.score.power))
            elseif kind=='hud_lives'then HUD.lives(w.text,w.score.remaining_lives)
            elseif kind=='hud_bombs'then HUD.bombs(w.text,w.score.remaining_bombs)end
        end,
        game_over=function()w.game_over=true;return nil end,
        character_bomb=function(life)
            Bomb.render(w.bomb,w.character,{life=life,random=w.random,circles=w.circles,stage_frame=w.frame,stage_mod4=w.frame%4})
            for _,draw in ipairs(w.bomb.draws)do if draw.kind==3 then record(w,'sound',draw.value)end end
        end}
end
local function shot_hit(w,c,x,y,rx,ry,against,kind,owner)
    if w.host and w.host.sample_damage then
        local hit=w.host.sample_damage(w,kind or'boss',owner or w.actor,x,y,rx,ry,against)
        w.frame_damage=(w.frame_damage or 0)+hit.damage
        if kind~='enemy'then award(w,hit.damage)end;return hit
    end
    local previous=w.shots.score_delta
    local hit=S.hittest(w.shots,x,y,rx,ry,c.bombing,against,c.frame_mod2,c.frame_mod4)
    w.frame_damage=(w.frame_damage or 0)+hit.damage
    award(w,(w.shots.score_delta-previous)%4294967296)
    for _,p in ipairs(hit.sparks)do F.spark.add_random(w.sparks,p.x,p.y,128,1,w.random)end
    return hit
end
local function apply_bonus(w,all_clear)
    assert(not w.clear_bonus,'TH04重复结算')
    local s={score_delta=w.score.score_delta,bombs=w.score.remaining_bombs,performance=w.performance,minimum=minimum[w.rank],maximum=maximum[w.rank]}
    w.clear_bonus=Bonus.apply({stage=w.stage_id,resource_stage=w.stage_id,rank=w.rank,credit_lives=w.credit_lives,power=w.score.power,dream=w.score.dream_score,
        graze=w.bullets.graze,point_items=w.score.stage_point_items_collected,remaining_lives=w.score.remaining_lives,defeated_in_time=W.boss(w).patterns_or_bonus,
        continues=w.scoreboard.digits[0],misses=w.life.misses,bombs_used=w.life.bombs_used},s,all_clear)
    w.score.score_delta,w.score.remaining_bombs,w.performance=s.score_delta,s.bombs,s.performance
    for _,e in ipairs(w.clear_bonus.events)do
        if e.kind==1 then Text.sjis(w.text,e.left,e.row,e.bytes,e.color)
        elseif e.kind==2 then Text.string(w.text,e.left,e.row,e.bytes,e.color)
        elseif e.kind==5 then HUD.bombs(w.text,w.score.remaining_bombs)end
    end
    if all_clear then w.scoreboard.extends=s.extends end
end
local function boss_graphics(w,from_life)
    if not w.boss_active then return end;local b=W.boss(w)
    if from_life then b.palette_tone,b.circle_color=w.life.palette_tone,w.life.circle_color
    else w.life.palette_tone,w.life.circle_color=b.palette_tone,b.circle_color end
end
function W.update(w,keys,shift,pull_items)
    if w.game_over or w.ending or w.next_stage_requested or w.dialog_pending then return false end
    if not w.suspended then Affix.before(4)end
    local resumed=w.suspended~=nil;local c,bc,mc,pull
    w.events={}
    local function bullet_sink(kind,x,y,value,count,saved)
        record(w,'bullet_'..kind,x,y,value,count)
        if kind=='sparks'then F.spark.add_random(w.sparks,x,y,value,count,w.random)
        elseif kind=='gather'then F.gather.request(w.gathers,kind,saved)
        elseif kind=='point_number'then Point.add(w.points,x,y,value,false,false)
        elseif kind=='bonus_popup'then Popup.request(w.popup,2,w.bullets.bonus)end
    end
    if resumed then
        if not w.dialog_finished then return false end
        c,bc,mc,pull=w.suspended.c,w.suspended.bc,w.suspended.mc,w.suspended.pull
    else
        local b=W.boss(w);if w.boss_active then b.slowdown=1 end
        w.frame_damage=0
        if w.host and w.host.begin_frame then w.host.begin_frame(w)end
        w.bomb_retain_background=w.life.bombing~=0 and w.life.background==2
        w.background_phase,w.background_clock=b.phase,b.phase_frame
        c={player_x=w.movement.x,player_y=w.movement.y,rank=w.rank,performance=w.performance,scroll_delta=w.background.last_delta,frame_mod2=w.frame%2,frame_mod4=w.frame%4}
        if w.program and(not w.boss_active or w.boss_name=='elly')then
            for _,spawn in ipairs(w.program:run(w.frame%65536,w.midboss.actor.active))do E.add(w.enemies,spawn,c,w.random)end
        end
        if w.program and not w.boss_active then MidCommon.activate(w.midboss,w.frame%65536)end
        if w.boss_active and w.boss_name=='yuuka6' then Y6BG.prepare_render(w.y6bg,b.phase,b.phase_frame,w.random);b.palette_zero=C.copy(w.y6bg.palette_zero)end
        BG.begin_frame(w.background);Point.update(w.points);Circle.update(w.circles);F.spark.update(w.sparks)
        w.life.clear_time=w.bullets.clear_time;w.life.bombing_disabled=w.boss_active and b.bombing_disabled or 0;w.life.hit=w.consume_player_hits and collision(w)and 1 or 0
        w.bullets.player_hit,w.enemies.player_hit,w.lasers.player_hit=false,false,0
        if w.actor.player_hit~=nil then w.actor.player_hit=0 end
        if w.boss_name=='gengetsu'then w.actor.lasers.player_hit=0 end
        if w.host and w.host.before_player then w.host.before_player(w,keys,shift)end
        boss_graphics(w,false);local lc=life_context(w)
        if not(w.host and w.host.update_player and w.host.update_player(w,keys,shift,lc))then P.update(w.life,keys,shift,lc)end
        w.performance=lc.performance;w.bullets.clear_time=w.life.clear_time
        -- 原作最后一命在自机调用中冻结MAIN；项目宿主接管Game Over，不再执行本帧后缀。
        if w.game_over then return false end
        S.update_entities(w.shots,w.life.options)
        c.player_x,c.player_y,c.performance,c.bombing=w.movement.x,w.movement.y,w.performance,w.life.bombing~=0 or(w.host and w.host.bombing and w.host.bombing(w))or false
        pull=pull_items or w.life.pull_items~=0
        bc={player_x=c.player_x,player_y=c.player_y,rank=w.rank,performance=w.performance,frame_mod2=c.frame_mod2,turbo=w.turbo,invincibility=w.life.invincibility,graze_score=({[0]=100,250,400,500,2560})[w.rank],hud_graze=function(value)HUD.graze(w.text,value)end}
        local before=w.bullets.score_delta;B.begin_frame(w.bullets);B.update(w.bullets,bc,bullet_sink);w.popup.bonus=w.bullets.bonus;award(w,(w.bullets.score_delta-before)%4294967296)
        if w.program then
            before=w.enemies.score_delta
            E.update(w.enemies,w.data,c,w.random,{hittest=function(x,y,rx,ry,_,__,___,____,owner)
                if w.host and w.host.sample_damage then return shot_hit(w,c,x,y,rx,ry,false,'enemy',owner)end
                return S.hittest(w.shots,x,y,rx,ry,c.bombing,false,c.frame_mod2,c.frame_mod4)
            end},function(kind,x,y,value,count,template)
                record(w,'enemy_'..kind,x,y,value,count)
                if kind=='tile_ring'then BG.set_tile_vram(w.background,x,y,value)
                elseif kind=='fire'then B.fire(w.bullets,{value=value,bullet=template},bc,w.random,bullet_sink)
                elseif kind=='sparks'then F.spark.add_random(w.sparks,x,y,value,count,w.random)
                elseif kind=='drop'then if value==255 then I.add_enemy_drop(w.items,x,y,w.drops)elseif value<=6 then I.add(w.items,x,y,value)end end
            end)
            -- 普通敌机将命中伤害计入自身score_delta；这里不重复收取shots的镜像累计值。
            award(w,(w.enemies.score_delta-before)%4294967296)
        end
        w.homing_target=w.enemies.homing_target
        mc={frame=w.frame%65536,scroll_delta=w.background.last_delta,scroll_fraction=w.background.fraction,scroll_line=w.background.scroll_line,scroll_speed=w.background.speed,
            scroll_active=w.life.scroll_active~=0,bullets=bc,hp_previous=w.hp_previous,
            hit=function(x,y,rx,ry)return shot_hit(w,c,x,y,rx,ry,false,'midboss',w.midboss.actor).damage end}
        if w.midboss.actor.active and Mid[w.stage_id]then
            before=w.midboss.score_delta
            local function sink(kind,x,y,value,count)
                record(w,'midboss_'..kind,x,y,value,count)
                if kind==0 then BG.set_tile(w.background,x,y,value)
                elseif kind==2 then F.spark.add_circle(w.sparks,x,y,value,count)
                elseif kind==3 then w.homing_target={x=x,y=y}
                elseif kind==5 then HUD.hp(w.text,V.wrap(value))
                elseif kind==6 then Point.add(w.points,x,y,value,true,false)
                elseif kind==7 then w.background.speed=value%256
                elseif kind==8 then w.shake.time=V.wrap(value)
                elseif kind==11 then I.add(w.items,x,y,value)end
            end
            if w.stage_id==0 or w.stage_id==6 then Mid[w.stage_id].update(w.midboss,mc,w.bullets,w.random,sink)
            else Mid[w.stage_id].update(w.midboss,mc,w.bullets,w.gathers,w.random,sink)end
            award(w,(w.midboss.score_delta-before)%4294967296)
        end
    end
    local b=W.boss(w)
    if w.boss_active then boss_graphics(w,true);b.invincibility=w.life.invincibility end
    local function suspend(kind)w.dialog_pending=kind;w.suspended={c=c,bc=bc,mc=mc,pull=pull};w.dialog_finished=false end
    if resumed and w.extra_handoff_resumed then w.extra_handoff_resumed=false;w.suspended=nil;w.dialog_finished=false
    elseif w.boss_active and w.boss_name=='mugetsu'and b.phase==255 then
        b.palette_tone,w.life.palette_tone=60,60;w.accumulated_graze=(w.accumulated_graze+w.bullets.graze)%65536;suspend('gengetsu');return false
    elseif w.boss_active and b.phase==255 then
        if not w.departure then w.departure=T.departure();w.departure.frame,w.departure.stage,w.departure.stage_graze,w.departure.graze=b.phase_frame,w.stage_id,w.bullets.graze,w.accumulated_graze end
        local mode=w.boss_name=='yuuka6'and'final'or(w.boss_name=='gengetsu'and'extra'or nil)
        local ended=T.update(w.departure,w.overlay,not resumed and not w.clear_bonus,function(kind,value)
            record(w,'departure',kind,value)
            if kind==1 then w.accumulated_graze=w.departure.graze
            elseif kind==2 or kind==6 then apply_bonus(w,kind==6)
            elseif kind==4 then w.next_stage_requested=true end
        end,mode)
        local d=w.departure;b.phase_frame,b.homing_x,b.homing_y,b.palette_tone,b.palette_changed=d.frame,d.homing_x,d.homing_y,d.palette_tone,d.palette_changed
        if d.blocked then suspend(mode=='extra'and'extra_final'or'after');return false end
        if ended then w.ending=mode=='final'and'good'or'extra';return false end
        w.suspended,w.dialog_finished,w.homing_target=nil,false,nil
    elseif w.boss_active then
        local context={frame=w.frame%65536,bullets=bc,power=w.score.power,bombing=c.bombing,repair_flystep_zero_divisor=true}
        context.hit=function(x,y,rx,ry)return shot_hit(w,c,x,y,rx,ry,true).damage end
        local ordinary=function(x,y,rx,ry,owner)return shot_hit(w,c,x,y,rx,ry,false,owner and'minion'or'boss',owner).damage end
        context.scythe_hit,context.orb_hit,context.bit_hit,context.ordinary_hit=ordinary,ordinary,ordinary,ordinary
        local before,publishes=b.score_delta,b.phase~=254
        local function sink(kind,x,y,value,count)
            record(w,'boss_'..kind,x,y,value,count)
            if kind==2 then Circle.add(w.circles,x,y,count~=0)
            elseif kind==3 then Point.add(w.points,x,y,value,true,false)
            elseif kind==4 then I.add(w.items,x,y,value)
            elseif kind==5 then
                local current,limit=V.wrap(value),V.wrap(count);local target=current<=0 and 0 or(current>=limit and 128 or math.floor(current*128/limit)+1)
                if w.hp_previous.value<target then w.hp_previous.value=w.hp_previous.value+1 end;if w.hp_previous.value>target then w.hp_previous.value=target end
                HUD.hp(w.text,w.hp_previous.value)
            end
        end
        local api=Boss[w.boss_name]
        if w.boss_name=='yuuka6'then
            if w.bullets.player_hit then w.lasers.player_hit=1 end
            api.update(w.actor,context,w.bullets,w.gathers,w.sparks,w.lasers,w.y6entities,w.random,sink)
        elseif w.boss_name=='yuuka5' then
            if w.bullets.player_hit then w.lasers.player_hit=1 end
            api.update(w.actor,context,w.bullets,w.gathers,w.lasers,w.random,sink)
        elseif w.boss_name=='gengetsu'or w.boss_name=='mugetsu'then
            if w.boss_name=='gengetsu'then w.actor.lasers.player_hit=w.bullets.player_hit and 1 or 0 end
            api.update(w.actor,context,w.bullets,w.gathers,w.random,sink)
        else api.update(w.actor,context,w.bullets,w.gathers,w.sparks,w.random,sink)end
        if w.boss_name=='gengetsu'and w.actor.lasers.player_hit~=0 or(w.boss_name=='yuuka5'or w.boss_name=='yuuka6')and w.lasers.player_hit~=0 then w.bullets.player_hit=true end
        w.life.invincibility,w.circles.color=b.invincibility,b.circle_color;award(w,(b.score_delta-before)%4294967296)
        if publishes then w.homing_target=not(b.homing_x==-15984 and b.homing_y==-15984)and{x=b.homing_x,y=b.homing_y}or nil end
    end
    local item_events=I.update(w.items,w.score,w.movement.x,w.movement.y,pull,w.life.miss_time,function(effect)
        if effect.bullets_cleared then B.clear(w.bullets);Popup.request(w.popup,3)end
        if effect.shot_level_changed then HUD.power(w.text,w.score.power,S.level_for_power(w.score.power))end
        if effect.hud_bombs_changed then HUD.bombs(w.text,w.score.remaining_bombs)end
        if effect.hud_lives_changed then HUD.lives(w.text,w.score.remaining_lives)end
        if effect.extend_sound then record(w,'sound',7)end
        if effect.hud_point_items_changed then HUD.points(w.text,w.score.stage_point_items_collected)end
        if effect.hud_dream_changed then HUD.dream(w.text,w.score.dream_score)end
    end,function(id)record(w,'sound',id)end)
    for index=0,31 do local event=item_events[index];if event and event.collected then local e=event.collection;Point.add(w.points,event.x,event.y,e.base_points,e.yellow_point_number,pull)end end
    F.gather.update(w.gathers,function(saved)B.release(w.bullets,saved,bc,w.random,bullet_sink)end)
    boss_graphics(w,false);w.life.clear_time=w.bullets.clear_time
    w.bomb_frame={active=w.life.bombing~=0,frame=w.life.bomb_frame,scroll_line=w.background.scroll_line,retain_background=w.bomb_retain_background}
    P.render_bomb(w.life,life_context(w));w.bullet_render_clear,w.bullet_render_zap=w.bullets.clear_time,w.bullets.zap_frame
    boss_graphics(w,true);w.circles.color=w.life.circle_color
    if w.boss_active then
        local api=Boss[w.boss_name]
        if w.boss_name=='yuuka6'then if w.bullets.player_hit then w.lasers.player_hit=1 end;Y6FG.prepare_render(w.y6fg,w.actor,w.frame%65536,w.lasers,w.y6entities)
        elseif w.boss_name=='yuuka5' then if w.bullets.player_hit then w.lasers.player_hit=1 end;api.prepare_render(w.actor,w.frame%65536,w.lasers)
        else api.prepare_render(w.actor,w.frame%65536)end
    end
    boss_graphics(w,false)
    if w.midboss.actor.active and Mid[w.stage_id]then Mid[w.stage_id].prepare_render(w.midboss,mc)end
    E.prepare_render(w.enemies);Point.prepare_render(w.points,w.life.scroll_active~=0,w.background.scroll_line)
    w.life.hit=w.consume_player_hits and collision(w)and 1 or 0
    w.player_draws=PR.requests(w.life,w.movement,S.level_for_power(w.score.power),w.character==0 and 38 or 39,w.frame%4,w.background.scroll_line)
    for index=0,31 do local event=item_events[index];if event then
        if event.collected then w.performance=math.min((w.performance+event.collection.playperf_raised)%256,maximum[w.rank])
        elseif event.missed then local n=(w.performance-event.miss.playperf_lowered)%256;w.performance=(n>=128 and n-256 or n)<minimum[w.rank]and minimum[w.rank]or n end
    end end
    local overlay_before=w.overlay.callback;w.overlay_writes=T.overlay(w.overlay)
    for _,write in ipairs(w.overlay_writes)do if write.kind==1 then Text.gaiji(w.text,write.left,write.row,write.value,write.attribute)else Text.character(w.text,write.left,write.row,write.value,write.attribute)end end
    w.title_draws={}
    if overlay_before==1 and w.overlay.callback==3 then w.titles.frame=0
    else w.title_draws=Titles.update(w.titles,w.overlay,w.text,w.stage_id,w.character,w.background.scroll_line,w.life.scroll_active~=0)end
    Popup.update(w.popup,w.text);w.shift=Shake.update(w.shake,w.frame%2,w.frame%4)
    w.frame,w.completed_frames=w.frame+1,w.completed_frames+1
    local interval=w.score.remaining_lives>=10 and 1000 or 6000-w.score.remaining_lives*500
    if w.frame%65536%interval==0 then w.performance=math.min((w.performance+1)%256,maximum[w.rank])end
    local s=w.scoreboard;s.delta,s.lives,s.performance,s.bullet_clear=w.score.score_delta,w.score.remaining_lives,w.performance,w.bullets.clear_time
    s.popup_id,s.popup_callback=w.popup.requested,w.popup.active
    w.score_events=Score.update(s)
    if s.popup_callback then Popup.request(w.popup,s.popup_id)end
    for _,e in ipairs(w.score_events)do
        if e.kind==0 then Text.string(w.text,e.left,e.row,e.bytes,e.value)
        elseif e.kind==1 then record(w,'sound',e.value)
        elseif e.kind==2 then HUD.lives(w.text,s.lives)end
    end
    w.score.score_delta,w.score.remaining_lives,w.performance=s.delta,s.lives,s.performance
    if s.bullet_clear>w.bullets.clear_time then B.clear(w.bullets)end;w.life.clear_time=w.bullets.clear_time
    return true
end
W.modules={background=BG,boss=Boss,midboss=Mid,score=Score,player=P}
return W
