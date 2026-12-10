local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH05 runtime/gameplay_loop.cpp的状态与原帧调用顺序；图形服务消费本帧有序请求。
local function load(n)return dofile('mod/GAME/original/pc98/th05_'..n..'.lua')end
local M,T,VM,U=load('math'),load('stage'),load('vm'),load('setup')
local P,Shots,Weapons,Bomb,BombDraw=load('player'),load('shots'),load('weapons'),load('bomb'),load('bomb_draw')
local Bullets,Gather,Sparks,Lasers,Enemies,Mid=load('bullets'),load('gather'),load('sparks'),load('lasers'),load('enemies'),load('midboss')
local Items,Points,Circles,Score,HUD=load('items'),load('pointnums'),load('circles'),load('score'),load('hud')
local Boss,Explosions,BG,BossBG,Stage2,Draw,Bonus,Shake,Perf,Tune,Cheetos=load('boss'),load('explosions'),load('background'),load('boss_background'),load('stage2'),load('draw'),load('bonus'),load('shake'),load('playperf'),load('tune'),load('cheetos')
local Ball4=load('b4balls');local Overlay=load('overlay');local Tiles=load('tiles')
local bosses={};for _,n in ipairs({'sara','louise','alice','mai_yuki','yuki','mai','yumeko','shinki','exalice'})do bosses[n]=load(n)end
local Raw=dofile('mod/GAME/original/pc98/assets.lua');local W={}
-- 原DS中一个字段可能由多个子系统读写，禁止用帧末复制覆盖同帧副作用。
local function aliases(t,fields)
    local old=getmetatable(t);assert(not old,'TH05状态别名只能绑定一次');for key in pairs(fields)do rawset(t,key,nil)end
    setmetatable(t,{__index=function(_,k)local a=fields[k];if a then return a[1][a[2]]end end,__newindex=function(o,k,v)local a=fields[k];if a then a[1][a[2]]=v else rawset(o,k,v)end end})
end
local function bind(w)
    local c,p=w.c,w.player
    aliases(c,{player_x={p,'x'},player_y={p,'y'},player_hit={p,'hit'},invincibility={p,'invincibility'},shot_time={p,'shot_time'},shot_level={p,'shot_level'},lives={p,'lives'},
        boss_phase={w.boss,'phase'},boss_phase_state={w.boss,'phase_state'},boss_angle={w.boss,'angle'},bombing={w.bomb,'active'},bomb_frame={w.bomb,'frame'},bombing_disabled={w.bomb,'disabled'},
        clear_time={w.bullets,'clear_time'},bullet_clear_time={w.bullets,'clear_time'},zap_frame={w.bullets,'zap_frame'},bullet_zap={w.bullets,'zap_frame'},bullet_zap_drop_point_items={w.bullets,'zap_drop_items'},
        stage_graze={w.bullets,'graze'},score_delta={w.score,'delta'},bullet_template={w.bullets,'scratch'},gather_template={w.bullets,'gather_template'},special_parameter={w.bullets,'special_parameter'},special_angle={w.bullets,'special_angle'},
        scroll_speed={w.background,'speed'},scroll_line={w.background,'scroll_line'},scroll_delta={w.background,'last_delta'},scroll_active={w.background,'scroll_active'},tile_ring={w.background,'ring'},
        stage_point_items={w.items,'stage_points'},extend_point_items={w.items,'extend_points'},extends_gained={w.items,'extends'},circles_color={w.circles,'color'},
        miss_count={w.resident,'miss_count'},bombs_used={w.resident,'bombs_used'},credit_lives={w.resident,'credit_lives'},total_std_frames={w.resident,'std_frames'},mod2={c,'frame_mod2'},mod4={c,'frame_mod4'},playchar={c,'character'}})
    for _,o in ipairs({w.enemies,w.shots,w.bullets})do
        local f={score_delta={w.score,'delta'}}
        if o~=w.shots then f.player_hit={p,'hit'}end
        if o==w.enemies then f.gone={w.resident,'enemies_gone'};f.killed_count={w.resident,'enemies_killed'};f.homing_x={c,'homing_x'};f.homing_y={c,'homing_y'}end
        if o==w.bullets then f.popup_id_new={c,'overlay_popup_id_new'};f.overlay2={c,'overlay2'};f.bonus={c,'overlay_popup_bonus'};f.slowdown={c,'slowdown'};f.slowdown_caused={c,'slowdown_caused'};f.draw_x={c,'draw_x'};f.draw_y={c,'draw_y'}end
        aliases(o,f)
    end
    for _,o in ipairs({w.items,w.gathers,w.lasers})do local f={draw_x={c,'draw_x'},draw_y={c,'draw_y'}}
        if o==w.items then for _,k in ipairs({'spawned','collected','total_points','max_points'})do f[k]={w.resident,({spawned='items_spawned',collected='items_collected',total_points='point_items_collected',max_points='max_valued_point_items_collected'})[k]}end
        else if o==w.lasers then f.player_hit={p,'hit'}end end;aliases(o,f)
    end
    aliases(w.cheetos,{player_hit={p,'hit'}})
end
local function clone(v)if type(v)~='table'then return v end;local t={};for k,n in pairs(v)do t[k]=clone(n)end;return t end
local function emit(w,kind,v)
    local c=w.c;w.events[#w.events+1]={kind=kind,value=clone(v)}
    local out=w.out
    if kind=='tiles_render'then return Tiles.render(w.tiles,w,out)
    elseif kind=='tiles_render_all'then return Tiles.render_all(w.tiles,w,out)
    elseif kind=='tiles_invalidate_all'then return Tiles.all(w.tiles,1)
    elseif kind=='tiles_redraw_invalidated'then return Tiles.redraw(w.tiles,w,out)
    elseif kind=='tile_strip'then return Tiles.strip(w.tiles,w,v.line,v.height,out)
    elseif kind=='bb_put'or kind=='bb_invalidate'then
        local bytes=assert(w.services.bb_bytes,'TH05缺少BB原始字节服务')(w,c.tiles_bb_seg);return Tiles.bb(w.tiles,w,bytes,v,kind=='bb_invalidate',out)
    elseif kind=='bullet'then return Bullets.fire(w.bullets,v,c,w.random,out)
    elseif kind=='gather'then return Gather.add(w.gathers,v,v.template,false)
    elseif kind=='gather_only'then return Gather.add(w.gathers,c.gather_template,c.bullet_template,true)
    elseif kind=='gather_3stack'then return Gather.add_only_3stack(w.gathers,c.gather_template,v.frame,v.first,v.other,c.bullet_template)
    elseif kind=='sparks'then return Sparks.add_random(w.sparks,v.x,v.y,v.radius,v.count,w.random)
    elseif kind=='sparks_circle'then return Sparks.add_circle(w.sparks,v.x,v.y,v.radius,v.count)
    elseif kind=='player_sparks_circle'then return Sparks.add_circle(w.sparks,c.player_x,c.player_y,192,24)
    elseif kind=='drop'then return Items.add(w.items,c,v.x,v.y,v.item)
    elseif kind=='item'then return Items.add(w.items,c,v.x,v.y,v.type)
    elseif kind=='pointnum'then return Points.add(w.points,v.x,v.y,v.points,v.yellow==true)
    elseif kind=='point_number'then return Points.add(w.points,v.x,v.y,v.value,false)
    elseif kind=='circle_grow'or kind=='circle_shrink'or kind=='circle_growing'or kind=='circle_shrinking'then return Circles.add(w.circles,v.x,v.y,kind=='circle_shrink'or kind=='circle_shrinking')
    elseif kind=='explosion_small'or kind=='explosion2_small'then return Explosions.small(w.explosions,kind=='explosion_small'and w.boss or w.boss2,v,out)
    elseif kind=='explosion_big'or kind=='explosion2_big'then return Explosions.big(w.explosions,kind=='explosion_big'and w.boss or w.boss2,out)
    elseif kind=='explosions_small_update'then return Explosions.render_small(w.explosions,c,out)
    elseif kind=='explosions_big_update'then return Explosions.render_big(w.explosions,c,out)
    elseif kind=='hud_hp'then return HUD.hp_update(w.hud,v.current,v.maximum,out)
    elseif kind=='hud_dream'then return HUD.dream(w.hud,c,out)
    elseif kind=='hud_lives'then return HUD.lives(w.player.lives,out)
    elseif kind=='hud_bombs'then return HUD.bombs(w.player.bombs,out)
    elseif kind=='hud_graze'then return HUD.graze(w.hud,c.stage_graze,out)
    elseif kind=='hud_point_items'then return HUD.points(w.hud,w.items,out)
    elseif kind=='hud_points'then return HUD.points_number(w.hud,v.x,v.y,v.points,out)
    elseif kind=='hud_number'then return HUD.number(w.hud,v.x,v.y,v.value,v.attribute,out)
    elseif kind=='stage_clear_bonus'or kind=='stage_allclear_bonus'then return Bonus.tally(c,kind=='stage_allclear_bonus',out)
    elseif kind=='bomb_draw'then return BombDraw.render(w.bomb_animation,c,w.random,out)
    elseif kind=='bonus_popup'then return
    elseif kind=='dialog_animate'then
        assert(coroutine.running(),'TH05对话必须在可挂起的原帧中执行');w.pending={kind=kind,value=v};coroutine.yield(w.pending);w.pending=nil;return
    elseif kind=='end_game'or kind=='end_extra'then w.ending=kind
    elseif kind=='frame_delay'then w.wait_refreshes=w.wait_refreshes+(v%65536)
    elseif kind=='load_bfnt'or kind=='load_cdg'or kind=='load_bb'or kind=='dialog_load'or kind=='convert_tiny'then
        return assert(w.services.resource,'TH05缺少素材装载服务')(w,kind,v)
    else w.draws[#w.draws+1]={kind=kind,value=clone(v)};if w.services.request then return w.services.request(w,kind,v)end end
end
local function setup_defaults(c)
    c.null_near,c.null_far=U.null_near,U.null_far;c.tiles_render_all=0x0ddc;c.tiles_render=0x0f3e;c.std_update_done=0x8be5;c.std_update=0x8bec;c.overlay_popup_func,c.overlay_boss_bgm_func,c.overlay_stage_leave_func=0x7459,0x732a,0x7020
    c.overlay1,c.overlay2,c.overlay_popup_id_new,c.overlay_popup_bonus=Overlay.enter,c.null_near,0,0
    c.frame,c.frame_mod2,c.frame_mod4,c.frame_mod8,c.frame_mod16,c.page_front,c.page_back=0,0,0,0,0,0,1
    c.playperf,c.playperf_min,c.playperf_max=Perf.initial[c.rank],Perf.minimum[c.rank],Perf.maximum[c.rank]
    c.dream,c.items_pull_to_player,c.homing_x,c.homing_y,c.against_boss=1,0,-15984,-15984,0
    c.palette_tone,c.palette_changed,c.palette0,c.draw_x,c.draw_y=100,0,{r=0,g=0,b=0},0,0;c.tri_x1,c.tri_y1,c.tri_x2,c.tri_y2=0,0,0,0
    c.shake_x,c.shake_y,c.shake_time,c.shake_redraw,c.quit,c.wait_refreshes,c.slowdown,c.slowdown_caused=0,0,0,0,0,0,1,0
    c.bonus_previous_miss_count,c.bonus_previous_bomb_count,c.continues_used=0,0,0
    c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry,c.pointnum_times_2=0,0,0,0,0
    c.boss_clamp={left=512,right=5632,top=384,bottom=2048};c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay,c.next_y_direction=0,0,0,0
    c.boss_state={};for i=0,15 do c.boss_state[i]=0 end
    for n,v in pairs(U.bosses)do c[n..'_bg_func']=v.background end
    c.cheetos_render_func,c.mai_yuki_survivor_render_func,c.b4balls_render_func,c.yumeko_swords_render_func,c.shinki_custom_render_func,c.exalice_custom_render_func=0x811b,0x5b2f,0x5acf,0x95d0,0x81e5,0x6d69
    c.midboss_invalidate_func=0x5bad;c.midboss_active=0;c.pattern5,c.patternx,c.orbit_center_x,c.orbit_center_y,c.transition_center_x=0,0x1234,0,0,0
    c.sara_pattern,c.louise_pattern,c.mai_pattern,c.yuki_pattern,c.boss_solo_pattern,c.yumeko_pattern,c.shinki_early_pattern,c.shinki_wing_pattern,c.exalice_pattern=0,0,0,0,0,0,0,0,0
    c.mai_next_y_direction,c.yuki_next_y_direction,c.mai_laser_count,c.mai_laser_speed,c.mai_laser_fraction,c.mai_laser_pattern=0,0,0,0,0,0
    c.shinki_laser_grow_delay,c.shinki_float_direction,c.exalice_bomb_invincibility,c.exalice_backdrop,c.exalice_laser_slot,c.exalice_sweep_x,c.exalice_aim_x,c.exalice_aim_y=0,0,0,0,0,3072,0,0
    c.firewaves={[0]={alive=0,right=0,bottom=0,amp=0},[1]={alive=0,right=0,bottom=0,amp=0}};c.pellet_bottom_color=9
    c.stage2_particles_spawned,c.stage2_palette_level,c.stage2_tone_offset,c.stage2_palette_falling=0,0,0,0
    c.mai_yuki_titles=load('titles');c.bb_playchar_seg=0
    c.item_point_score_at_full_dream=({6000,10000,15000,20000,40000})[c.rank+1];c.graze_score=({25,50,100,200,500})[c.rank+1]
    c.aligned_speed,c.diagonal_speed=({56,64,72,56})[c.character+1],({40,48,52,40})[c.character+1];c.turbo=c.rank==4 or c.turbo==true
    bosses.alice.initialize(c)
end
local function prepare(w,id)
    local c=w.c;c.stage_id=id;c.boss2,c.lasers,c.cheetos,c.custom=w.boss2,w.lasers,w.cheetos,w.cheetos.entities
    c.bg_bombing_func=c.tiles_render_all;w.bomb.disabled=0;Bomb.reset(w.bomb,c)
    w.player.shot_level=Shots.level(w.player.power);w.circles.color=13
    local g=c.gather_template;g.ring_points,g.color,g.radius,g.angle_delta,g.vx,g.vy=8,9,1024,2,0,0
    M.refill(w.random,w.generator);Items.initialize(w.items,c,function()return M.irand(w.generator)end);Sparks.initialize(w.sparks,function()return M.irand(w.generator)end,w.bullets);Points.initialize(w.points)
    w.midboss.update,w.midboss.render,w.midboss.invalidate=c.null_far,c.null_near,c.null_near;U.stage(id,w.midboss,w.boss,w.boss2,c,w.explosions,w.out)
    c.bg_render_not_bombing=id==5 and U.bosses.shinki.background or c.tiles_render;c.pellet_bottom_color=9;if id==5 then c.bg_bombing_func=c.bg_render_not_bombing end
    w.boss_name=U.names[id];HUD.put(w.hud,w.player,w.items,c,w.score,w.out)
end
function W.new(options,services)
    assert(options.character>=0 and options.character<=3,'TH05自机无效');assert(options.rank>=0 and options.rank<=4 and((options.stage==6)==(options.rank==4)),'TH05关卡和难度不匹配')
    local w={services=assert(services),stage=T.new(),generator={seed=assert(options.seed)},c={rank=options.rank,character=options.character,turbo=options.turbo},player=P.new(),shots=Shots.new(),bullets=Bullets.new(),gathers=Gather.new(),sparks=Sparks.new(),lasers=Lasers.new(),enemies=Enemies.new(),midboss=Mid.new(),boss=Boss.new(),boss2=Boss.new(),items=Items.new(),points=Points.new(),circles=Circles.new(),score=Score.new(),bomb=Bomb.new(),bomb_animation=BombDraw.new(),explosions=Explosions.new(),boss_background=BossBG.new(),overlay=Overlay.new(),tiles=Tiles.new(),cheetos=Cheetos.new(),events={},draws={},wait_refreshes=0,completed_frames=0}
    w.resident={credit_lives=options.lives or 3,credit_bombs=options.bombs or 3,miss_count=0,bombs_used=0,demo_num=0,graze=0,std_frames=0,items_spawned=0,items_collected=0,point_items_collected=0,max_valued_point_items_collected=0,enemies_gone=0,enemies_killed=0,slow_frames=0,frames=0,stage=options.stage,stage_score={}}
    for j=0,5 do w.resident.stage_score[j]={};for i=0,7 do w.resident.stage_score[j][i]=0 end end
    w.player.lives,w.player.bombs=w.resident.credit_lives,w.resident.credit_bombs;w.c.resident=w.resident;setup_defaults(w.c)
    local data=T.load(w.stage,options.stage);w.c.stage_title,w.c.stage_bgm_title,w.c.boss_bgm_title=data.stage_title,data.stage_bgm,data.boss_bgm;w.background=BG.new(Raw.read(w.stage.assets,string.format('a2/ST%02d.MAP',options.stage)),data)
    local bytes={};for i=1,256 do bytes[i]=0 end;w.random=M.random(bytes);w.hud=HUD.new(w.score);bind(w);w.out=function(kind,v)return emit(w,kind,v)end
    local function hittest(c,laser)
        local kind=w.hit_kind;local owner=kind=='midboss'and w.midboss or w.boss
        if not laser and w.boss_name=='mai_yuki'and c.shot_box_x==w.boss2.x and c.shot_box_y==w.boss2.y then owner=w.boss2 end
        if kind=='boss'and w.boss_name=='alice'and not laser then
            for i=0,1 do local p=c.custom[i];if p.flag==1 and p.x==c.shot_box_x and p.y==c.shot_box_y then kind,owner='puppet',p;break end end
        end
        if c.project_hit_owner then kind,owner='enemy',c.project_hit_owner end
        if laser then w.beam_owner=w.beam_owner or{};owner=w.beam_owner;kind='beam'end
        local damage
        if w.services.sample_damage then damage=w.services.sample_damage(w,kind,owner,c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry,c.against_boss~=0,laser)
        elseif w.services.shots_hittest and not laser then damage=w.services.shots_hittest(w,c)
        else damage=Shots.hittest(w.shots,c,c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry,laser,w.random,w.out)end
        damage=assert(damage)%65536;w.frame_damage=(w.frame_damage or 0)+damage;return damage
    end
    w.host={tune=function(t)Tune.apply(t,w.c.rank,w.c.playperf)end,shots_hittest=function(c)return hittest(c,false)end,shots_hittest_laser=function(c)return hittest(c,true)end}
    w.player_host={shot=function(p,c)Weapons.fire(w.shots,p,c.character,p.shot_level,w.random,w.out)end,bomb=function(p,c)Bomb.start(w.bomb,p,c,w.out)end,items_miss=function(p)Items.miss_add(w.items,p,w.random)end,
        shot_level=function(p)p.shot_level=Shots.level(p.power);HUD.power(w.hud,p,w.out)end,lower_playperf=function(value,n)return Perf.lower(value,n,w.c.playperf_min)end,
        gameover=function(p,c)assert(w.services.gameover,'TH05缺少原Game Over服务');return w.services.gameover(w,p,c)end}
    w.bomb_animation.tail_word=function(at)
        if at==540 then return M.word(w.explosions.big.unused+w.explosions.big.angle*256)elseif at==542 then return M.word(w.c.mai_next_y_direction+w.c.yuki_next_y_direction*256)end
        error('TH05灵梦Bomb读取未声明的相邻状态：'..at)
    end
    prepare(w,options.stage);return w
end
local function callback_name(c,field,list,key)
    local value=c[field];if value==c.null_near or value==c.null_far then return nil end
    for name,info in pairs(list)do if value==info[key]then return name end end
    if field=='boss_update'and(value=='mai'or value=='yuki')then return value end
    error('TH05未接入原回调：'..field..'='..tostring(value))
end
local function frame(w,keys,shift)
    Affix.before(5)
    local c,out=w.c,w.out;c.keys,c.shift=keys,(shift==true or type(shift)=='number'and shift~=0)and 1 or 0;w.draw_foreground=false;w.frame_damage=0
    if w.services.begin_frame then w.services.begin_frame(w)end
    U.std_update(c,out)
    T.run(w.stage,c,function(spawn)Enemies.add(w.enemies,spawn,w.stage,c,w.random)end,function()Mid.activate(w.midboss,c.frame,c)end)
    local bg=c.bombing==0 and c.bg_render_not_bombing or c.bg_bombing
    if bg~=c.null_near then
        local name;for n,info in pairs(U.bosses)do if info.background==bg then name=n;break end end
        if name then BossBG.render(w.boss_background,name,w.boss,c,w.random,out)else assert(bg==c.tiles_render_all or bg==c.tiles_render,'TH05未知背景回调');out(bg==c.tiles_render_all and'tiles_render_all'or'tiles_render')end
    end
    Points.update(w.points);Circles.update(w.circles);Sparks.update(w.sparks)
    if w.services.before_player then w.services.before_player(w)end
    if not w.services.update_player or not w.services.update_player(w)then P.update(w.player,c,w.player_host,out)end
    Shots.update(w.shots,c);Lasers.update(w.lasers,c,out);Bullets.update(w.bullets,c,out)
    Enemies.update(w.enemies,w.stage.stage,c,w.random,{hittest=function(x,y,rx,ry,e)
        if w.services.sample_damage then local d=assert(w.services.sample_damage(w,'enemy',e,x,y,rx,ry,false,false));w.frame_damage=w.frame_damage+d;return d end
        if w.services.enemy_hittest then return w.services.enemy_hittest(w,e,x,y,rx,ry)end;return Shots.hittest(w.shots,c,x,y,rx,ry,false,w.random,out)
    end},out,w.host.tune)
    w.hit_kind='midboss';if w.midboss.update~=c.null_far then local index=callback_name({update=w.midboss.update,null_far=c.null_far},'update',U.midbosses,'update');local f=assert(Mid['update'..(index+1)]);f(w.midboss,c,w.random,w.host,out)end
    w.hit_kind='boss';local name=callback_name(c,'boss_update',U.bosses,'update');if name then w.boss_name=name;bosses[name].update(w.boss,w.player,c,w.score.digits,w.random,w.host,out)end
    Items.update(w.items,w.player,c,out);Gather.update(w.gathers,c,out)
    if c.stage_render~=c.null_near then assert(c.stage_render==0x6adc,'TH05未知关卡绘制回调');Stage2.render(w.boss,c,w.random,function()return M.irand(w.generator)end,out)end
    if c.bombing~=0 then Bomb.update(w.bomb,c,out)end
    w.draw_foreground=true
    if c.boss_fg_render~=c.null_near then
        local survivor=c.boss_fg_render==c.mai_yuki_survivor_render_func;local fg=survivor and'yuki'or callback_name(c,'boss_fg_render',U.bosses,'foreground');assert(fg);bosses[fg].render(w.boss,c,out)
    end
    if w.midboss.render~=c.null_near then local index=callback_name({render=w.midboss.render,null_near=c.null_near},'render',U.midbosses,'render');assert(Mid['render'..(index+1)])(w.midboss,c,out)end
    Enemies.prepare_render(w.enemies,out);w.rendering_shots=true;Draw.shots(w.shots,c,out);w.rendering_shots=false;w.rendering_player=true;Draw.player(w.player,c,out);w.rendering_player=false;out('grcg_mode',192)
    local custom=c.boss_custombullets_render
    if custom~=c.null_near then
        if custom==c.cheetos_render_func then Cheetos.render(w.cheetos,out)
        elseif custom==c.b4balls_render_func then Ball4.render(c,out)
        elseif custom==c.yumeko_swords_render_func then bosses.yumeko.swords_render(c,out)
        elseif custom==c.shinki_custom_render_func then bosses.shinki.custom_render(c,out)
        elseif custom==c.exalice_custom_render_func then bosses.exalice.custom_render(c,out)
        else error('TH05未知特殊弹绘制回调：'..tostring(custom))end
    end
    Lasers.render(w.lasers,c,out);Gather.render(w.gathers,c,out);Sparks.render(w.sparks,c,out);Items.render(w.items,c,out);Points.render(w.points,c,out);Draw.bullets(w.bullets,c,out);Circles.render(w.circles,out);out('grcg_off')
    Overlay.render(w.overlay,c,out);Shake.render(c,out)
    w.resident.slow_frames=(w.resident.slow_frames+(c.slowdown_caused~=0 and 1 or 0))%4294967296;w.resident.frames=(w.resident.frames+1)%4294967296
    w.frame_slowdown=c.slowdown;c.slowdown=1
    if c.palette_changed~=0 then out('palette_show');c.palette_changed=0 end
    BG.advance(w.background,c,out);out('swap_pages',{access=c.page_front,show=c.page_back});c.page_front,c.page_back=c.page_back,1-c.page_back;out('sound_update')
    if c.quit==2 and c.stage_id<5 then w.next_stage_requested=true end
    c.frame=(c.frame+1)%65536;c.frame_mod16,c.frame_mod8,c.frame_mod4,c.frame_mod2=c.frame%16,c.frame%8,c.frame%4,c.frame%2
    if c.frame%4096==0 then c.playperf=Perf.raise(c.playperf,1,c.playperf_max)end;Score.update(w.score,c,out);w.completed_frames=w.completed_frames+1;return true
end
function W.update(w,keys,shift)
    if w.c.quit~=0 or w.pending then return false end
    if not w.thread then w.events,w.draws={},{};w.thread=coroutine.create(function()return frame(w,keys,shift)end)end
    local ok,value=coroutine.resume(w.thread);if not ok then error(debug.traceback(w.thread,tostring(value)))end
    if coroutine.status(w.thread)=='dead'then w.thread=nil;return value end;return false
end
function W.next_stage(w)
    local c=w.c;assert(c.quit==2 and c.stage_id<5,'TH05没有原下一关请求');local id=c.stage_id+1
    -- stage_state_init只清原声明的池，模板、Boss/中Boss状态、蛇弹尾迹保留。
    w.shots.entities,w.shots.hitshots,w.shots.alive,w.shots.alive_count,w.shots.hitshot_next=Shots.new().entities,Shots.new().hitshots,{},0,0
    w.lasers.entities=Lasers.new().entities;w.bullets.entities=Bullets.new().entities;w.sparks.entities=Sparks.new().entities;w.enemies.entities=Enemies.new().entities
    w.cheetos.entities=Cheetos.new().entities;w.circles.entities=Circles.new().entities;w.items.entities=Items.new().entities;w.points.entities=Points.new().entities;w.gathers.entities=Gather.new().entities
    w.next_stage_requested=nil;c.frame,c.frame_mod2,c.frame_mod4,c.frame_mod8,c.frame_mod16,c.quit,c.palette_changed,c.bullet_zap,c.stage_graze,c.slowdown,c.slowdown_caused=0,0,0,0,0,0,0,0,0,1,0
    c.shake_x,c.shake_y,c.midboss_active=0,0,0;c.std_update=0x8bec
    local p=w.player;p.x,p.px,p.y,p.py,p.respawn_time,p.miss_time,p.hit,p.invincibility,p.shot_time=3072,3072,5120,5120,0,0,0,64,0
    w.items.stage_points=0;local data=T.load(w.stage,id);c.stage_title,c.stage_bgm_title,c.boss_bgm_title=data.stage_title,data.stage_bgm,data.boss_bgm
    local background=BG.new(Raw.read(w.stage.assets,string.format('a2/ST%02d.MAP',id)),data,w.background.ring);for k,v in pairs(background)do w.background[k]=v end
    c.page_front,c.page_back,c.scroll_active=0,1,1;w.events,w.draws,w.thread,w.pending,w.ending,w.wait_refreshes={},{},nil,nil,nil,0
    Tiles.all(w.tiles,0);prepare(w,id)
end
function W.resume_dialog(w)assert(w.pending and w.pending.kind=='dialog_animate','TH05没有已挂起的对话');w.pending=nil end
W.modules={stage=T,background=BG,boss_background=BossBG,draw=Draw,setup=U,tiles=Tiles}
return W
