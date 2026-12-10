-- TH02显示会话：原世界协程与56.42Hz刷新；对话/渐变/奖金保持同一原调用栈。
local W=dofile('mod/GAME/original/pc98/th02_world.lua')
local R=dofile('mod/GAME/original/pc98/th02_raster.lua')
local D=dofile('mod/GAME/original/pc98/th02_dialog.lua')
local Bonus=dofile('mod/GAME/original/pc98/th02_bonus.lua')
local Text=dofile('mod/GAME/original/pc98/th04_text.lua')
local Titles=dofile('mod/GAME/original/2/title_text.lua')
local S={refresh_period_ns=17723227}
local function gaiji(word)
    local bytes={};for i=1,#word do local c=word:byte(i);bytes[i]=c==32 and 207 or c==77 and 183 or c==78 and 182 or c>=48 and c<=57 and c-48+160 or c-65+170 end;return string.char(unpack(bytes))
end
local function title(s,w)
    local id=w.context.stage_id
    if id==5 then Text.string(s.raster.text,16,12,gaiji('EXTRA  STAGE'),193)else Text.string(s.raster.text,22,12,gaiji('STAGE'..(id+1)),193)end
    Text.sjis(s.raster.text,28-({10,13,11,12,13,13})[id+1],13,Titles.stage[id+1],225)
end
local function overlay(s,w)
    local t=s.raster.text
    if w.clock.stage_frame==160 then Text.sjis(t,4,12,string.rep(' ',48),225);Text.sjis(t,4,13,string.rep(' ',48),225)end
    if s.bgm_timer~=0 then
        if s.bgm_timer==1 then Text.gaiji(t,24,23,216,193);Text.sjis(t,26,23,assert(Titles.bgm[s.bgm_title+1]),225)end
        s.bgm_timer=s.bgm_timer+1;if s.bgm_timer>=160 then Text.sjis(t,24,23,string.rep(' ',26),225);s.bgm_timer=0 end
    end
end
function S.new(options,services)
    local s={options=options,services=services or{},raster=R.new(),dialog=D.new(),refreshes=0,pending_ns=0,keys=0,vsync=0,audio_events={},audio_count=0,complete=false}
    local function sound(w,k,q)
        s.audio_count=s.audio_count+1;local e={kind=k,value=q};s.audio_events[#s.audio_events+1]=e
        if s.services.audio then s.services.audio(s,e)end
    end
    local host={}
    local function wait(n)W.wait(s.world,n)end
    local function helpers(w)
        return{wait=function(n)W.wait(w,n)end,keys=function()return s.keys end,continues=w.stats.continues,
            score_bonus=function()W.modules.score.bonus(w.score,w.player,w.sink)end,
            key_delay=function()D.key_delay({keys=function()return s.keys end,wait=function(n)W.wait(w,n)end})end,
            fade=function(kind,speed)D.fade(w.context,w.sink,{wait=function(n)W.wait(w,n)end},kind,speed)end}
    end
    host.request=function(w,k,q)
        if R.request(s.raster,w,k,q)then return end
        if k=='sound'or k=='sound_force'or k=='sound_reset'or k=='sound_update'or k=='music_command'or k=='music_load'then sound(w,k,q)
        elseif k=='patterns_clean'or k=='patterns_load'or k=='patterns_append'or k=='tile_mode'or k=='enable_pillars'or k=='clear_enemies'or k=='invincibility'or k=='score'or k=='score_direct'or k=='stack_multiplier'
            or k=='pellet'or k=='bullet16'or k=='sparks'or k=='pillar'or k=='item'or k=='explode'then
        else error('TH02场景未实现原请求：'..tostring(k))end
    end
    host.stage_begin=function(w)R.stage_begin(s.raster,w);s.vsync=0 end
    host.stage_ready=function(w)
        -- 原加载阶段至少等待100个VF；等待时仍显示eye.pi和HUD。
        if s.vsync<100 then W.wait(w,100-s.vsync)end
        R.stage_ready(s.raster,w);D.load(s.dialog,w.stage.dialog);s.bgm_timer,s.bgm_title=1,w.context.stage_id*2
    end
    host.stage_enter=function(w)R.hud.fade(s.raster.text,241,function(n)W.wait(w,n)end);title(s,w)end
    host.overlay_update=function(w)overlay(s,w)end
    host.tile_row=function()end -- 原新行的复制在同一帧page_flip前完成。
    host.page_flip=function(w)
        R.page_flip(s.raster,w)
        if not s.boss_seen and w.clock.done then s.boss_seen=true;s.bgm_timer,s.bgm_title=1,w.context.stage_id*2+1 end
    end
    host.frame_wait=function(w,factor)
        assert(factor>=1 and factor<=3,'TH02原慢速因子越界')
        local n=factor==1 and 1 or math.max(0,factor-s.vsync);W.wait(w,n);s.vsync=0
    end
    host.dialog=function(w,name)s.in_dialog=true;D.script(s.dialog,name,w.player,w.context,w.sink,helpers(w));s.in_dialog=false end
    host.fade=function(w,kind,speed)D.fade(w.context,w.sink,{wait=function(n)W.wait(w,n)end},kind,speed)end
    host.key_delay=function(w)s.in_key_delay=true;D.key_delay(helpers(w));s.in_key_delay=false end
    host.overlay_leave=function(w)R.hud.fade(s.raster.text,207,function(n)W.wait(w,n)end)end
    host.stage_bonus=function(w,extra)s.in_bonus=true;s.last_bonus=Bonus.run(w,extra,w.sink,helpers(w));s.in_bonus=false end
    host.draw_player=function(w)D.put_player(s.dialog,w.player,w.context,w.sink)end
    host.save_clear=function(w,extra)if s.services.save_clear then s.services.save_clear(s,w.record,extra)end end
    host.game_clear=function(w,extra)s.result=extra and'extra_clear'or'clear';if s.services.game_clear then s.services.game_clear(s,extra)end end
    if s.services.sample_damage then host.sample_damage=function(...)return s.services.sample_damage(...)end end
    for _,key in ipairs({'before_frame','player_controls','player_update'})do
        local name=key;if s.services[name]then host[name]=function(w)if not s.preparing then return s.services[name](w)end end end
    end
    s.world=W.new(options,host);return s
end
function S.refresh(s,keys)
    assert(not s.stopped,'TH02会话已释放');if s.complete then return false end
    s.refreshes=s.refreshes+1;s.vsync=s.vsync+1;s.keys=keys or 0;s.audio_events={}
    local w=s.world
    if w.next_stage_requested then
        if s.services.hold_next_stage then return false end
        S.next_stage(s)
    end
    local start=w.completed_frames
    -- 一次原VF可完成上一个逻辑帧并进入下个帧的等待；frame本身不再重复消耗VF。
    local budget=0
    repeat
        W.step(w,s.keys);budget=budget+1;assert(budget<=4,'TH02同一VF未回到原等待')
    until w.last_yield=='wait'or coroutine.status(w.runner)=='dead'or w.completed or w.game_over or w.next_stage_requested
    if w.completed or w.game_over then s.complete=true;s.result=s.result or'game_over'end
    return w.completed_frames~=start
end
function S.next_stage(s)
    assert(s.world.next_stage_requested,'TH02没有下一关请求');W.next_stage(s.world);s.boss_seen=false
end
function S.rgba(s,slice)return R.rgba(s.raster,math.floor(s.refreshes/32)%2==0,slice)end
function S.stop(s)
    if s.stopped then return end;s.stopped=true;s.world.runner=nil;s.world.events={};s.audio_events={};s.raster=nil
end
S.world=W;S.raster=R
return S
