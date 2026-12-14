-- 星莲船正式练习会话；原作自机、资源、HUD与执行层由同一runtime持有。
local E=dofile('mod/GAME/original/12/engine.lua')
local F=dofile('mod/GAME/original/12/practice.lua')
local H=dofile('mod/GAME/original/12/hud.lua')
local Names=dofile('mod/GAME/original/12/name_text.lua')
local Player=dofile('mod/GAME/original/12/player.lua')
local Items=dofile('mod/GAME/original/12/items.lua')
local Scene=dofile('mod/GAME/original/12/scene.lua')
local Records=dofile('mod/GAME/original/12/records.lua')
local Shots=dofile('mod/GAME/original/12/player_shots.lua')
local Project=dofile('mod/GAME/original/12/project_player.lua')
local bit=require('bit')
local M={}
local Carrier
local notifications={}
-- 这些通知的状态/动画已由Scene、Runtime或其池完成；会话保留计数，不重复执行。
for _,name in ipairs({'bullet_appearance','bullet_clear_effect','bullet_delete','bullet_release_animation','bullet_spawn','bullet_update',
    'laser_clear_effect','laser_delete','laser_release_animation','laser_spawn','laser_update','clear_actors','clear_rectangle',
    'clock','delete','outside','remove','slot','spawn','stage_setting','transition','visibility','hud_flag',
    'scene_transition','spell_attempt','spell_clear','actor_updated'})do notifications[name]=true end
local function live(m)return m and m.root and IsValid(m.root)and not m.root.stopped end
local function replay()return ext.replay and ext.replay.IsReplay()end
local function copy(t)local out={};for k,v in pairs(t)do out[k]=type(v)=='table'and copy(v)or v end;return out end
local function resources(m)
    local saved={}
    if live(m)then
        local r=m.root.runtime.resources
        for k,v in pairs(r)do if type(v)=='number'or k=='queue'then saved[k]=type(v)=='table'and copy(v)or v end end
    end
    return next(saved)and saved or copy(m.last_resources or{})
end
local function sync(m)
    if not live(m)then return end
    local runtime=m.root.runtime;local c=runtime.controller;local p=c.player;local v=lstg.var
    if m.project then
        m.state.life,m.state.power,m.state.bombs=Project.life(m),400,Project.stock(m).bombs
        v.score,v.graze=runtime.resources.score*10,runtime.resources.graze
        return
    end
    m.state.life,m.state.power,m.state.bombs=c.lives,p.power,c.bombs
    v.lifeleft,v.power,v.bomb,v.score,v.graze=c.lives,p.power,c.bombs,runtime.resources.score*10,runtime.resources.graze
    local carrier=m.carrier
    if carrier and IsValid(carrier)then
        carrier.x,carrier.y,carrier.vx,carrier.vy=p.x,224-p.y,0,0
        carrier.a,carrier.b=p.half_size,p.half_size;carrier.slow=p.focused and 1 or 0
        carrier.death=p.state==2 and 90 or p.state==4 and 1 or 0
    end
end
local function event(m,name,...)
    m.events[name]=(m.events[name]or 0)+1
    if H.event(m.hud,name,...)then return true end
    if name=='score'then lstg.var.score=(...)*10
    elseif name=='graze'then lstg.var.graze=(lstg.var.graze or 0)+1
    elseif name=='hit'then if ext.sc_pr then lstg.var.dead=(lstg.var.dead or 0)+1 end
    elseif name=='death'then lstg.var.miss=(lstg.var.miss or 0)+1
    elseif name=='bomb'then lstg.var.bomb_used=(lstg.var.bomb_used or 0)+1
    elseif name=='scene_transition'then
        local actor,value=...
        -- 项目顺序流程直接推进战斗，不创建原作叙事MSG窗口；419据此不等待对话。
        if value==0 and live(m)then E.music(m.root,true)end
    elseif name=='game_over'then m.state.life=-1
    elseif not notifications[name]then error('TH12 正式会话事件未接入：'..name)end
    return true
end
function M.spawn(state)
    assert(NativePlayers.enabled(lstg.var,43),'TH12 项目自机桥尚未接入')
    if M.active then M.stop()end
    local machine=assert(NativePlayers.machine(43,lstg.var.native_player_id))
    local m={state=state,selection=machine.selection,events={},records=Records.decode(scoredata.Original12Records)}
    if not Carrier then
        local methods={}
        function methods:init(session)
            self.session=session;self.group,self.layer,self.colli,self.bound=GROUP.PLAYER,LAYER.PLAYER,false,false
            self.x,self.y,self.vx,self.vy=0,-176,0,0
            self.a,self.b,self.protect,self.nextspell,self.death,self.slow=0,0,0,0,0,0
            self.dialog,self.lock=false,false
        end
        function methods:frame()
            if M.active~=self.session then object.RawDel(self);return end
            sync(self.session)
        end
        -- 机身在原作绘制链24显示；碰撞也由runtime分类，不能再走引擎自机碰撞。
        function methods:render()end
        function methods:del()if M.active==self.session then M.stop();M.active=nil end end
        Carrier=Class(object,methods,true)
    end
    m.carrier=New(Carrier,m);m.carrier.name=machine.name;M.active=m
    player,lstg.player=m.carrier,m.carrier;return m.carrier
end
function M.start(case,options)
    local m=M.active;options=options or{}
    if m and m.project and(m.carrier~=player or not IsValid(m.carrier))then M.stop(m);M.active=nil;m=nil end
    if not m then
        assert(player and IsValid(player),'TH12 自机尚未生成')
        m={project=true,carrier=player,state={power=400,bombs=GameDrops.bombState(player)},
            selection=lstg.var.player_name=='marisa_player'and 2 or 0,events={},records=Records.decode(scoredata.Original12Records)}
        M.active=m
        m.state.life=Project.life(m)
    end
    local saved=resources(m);local before=copy(m.state);local position
    if live(m)then local p=m.root.runtime.controller.player;position={p.x,p.y}end
    M.stop(m)
    local opts={difficulty=case.difficulty,power=before.power,lives=before.life,bombs=before.bombs,
        seed=ran:Int(0,65535),records=m.records,replay=true,manual=false,native_mode=case.kind=='road'and 0 or 8,
        highscore=math.floor((lstg.tmpvar.hiscore or 0)/10)}
    if m.project then opts.lives,opts.bombs=math.min(8,opts.lives),math.min(8,opts.bombs)end
    m.options=opts;m.hud=nil
    local root=E.create(case.chapter,m.selection,opts,{
        event=function(name,_,runtime,...)
            assert(m.hud,'TH12 HUD初始化前收到会话事件：'..name);return event(m,name,...)
        end,
        format_name=Names.format,draw_hud=function()H.draw(m.hud)end,
        draw_text=function(_,_,pass)H.draw_text(m.hud,pass)end,draw_overlay=function()H.draw_overlay(m.hud)end,
        before_update=function(owner,runtime,input)
            runtime.controller.cheat=runtime.preparing or lstg.var.cheat or false
            if m.project then return end
            if m.carrier and IsValid(m.carrier)then
                runtime.controller.dialogue=m.carrier.dialog
                if m.carrier.protect>0 then
                    local t=runtime.controller.grace
                    if t.current<m.carrier.protect then Shots.reset_timer(t,m.carrier.protect)end
                    m.carrier.protect=m.carrier.protect-1
                end
                if m.carrier.lock or m.carrier.dialog then for k in pairs(input)do input[k]=false end end
            end
        end,
        before_damage=m.project and Project.before_damage or nil,
        sample_damage=m.project and Project.damage or nil,
        update_project_player=m.project and function(runtime,scale)Project.update(m,runtime,scale)end or nil,
        project_refresh=m.project and Project.refresh or nil,
        after_update=function()if m.project then Project.sync(m)end;sync(m)end,
        stop=function()
            if m.project then Project.stop(m)end
            if m.hud then H.stop(m.hud)end
        end})
    m.root=root;local runtime=root.runtime;m.controller=runtime.controller
    if not m.project then m.controller.player.touch_motion=dofile('mod/GAME/original/native_touch.lua').bind(m.carrier,128,0,224,runtime)end
    if m.project then
        Project.new(m)
        runtime.project_counts=function()return{life=math.max(0,Project.life(m)),bombs=Project.stock(m).bombs,power=GameDrops.power(m.carrier)}end
    end
    m.hud=H.new(runtime)
    m.controller.carrier=m.carrier
    if not next(saved)then saved=resources(m)end
    E.start(root,case.entry,{x=0,y=128,z=0,life=1000})
    if not options.continuous then F.prepare(runtime,case,function()E.step(root,{})end)end
    -- 强制击破前置阶段只重建敌机；不把此前掉落、分数或符卡尝试带入所选条目。
    if runtime.practice_preroll and runtime.practice_preroll>0 then
        local c,p=runtime.controller,runtime.controller.player
        c.lives,c.bombs,p.power=opts.lives,opts.bombs,before.power
        if position then Player.quantize(p,position[1],position[2])else Player.quantize(p,0,400)end
        Player.refresh(p);Shots.reset_timer(c.grace,120)
        for _,item in pairs(runtime.items.slots)do
            for _,key in ipairs({'vm','secondary_vm','animation_id'})do
                local vm=item[key];if type(vm)=='table'then Scene.release_animation(runtime.scene,vm)end
            end
        end
        runtime.items=Items.new(runtime.items.host)
    end
    for k,v in pairs(saved)do runtime.resources[k]=type(v)=='table'and copy(v)or v end
    opts.replay=replay()or false
    if not opts.replay and case.kind=='spell'and bit.band(runtime.spell.flags,1)~=0 then
        Records.attempt(m.records,m.selection,runtime.spell.frame,runtime.spell.name)
    end
    H.refresh(m.hud);E.music(root,case.kind~='road');if m.project then Project.actors(m)end;sync(m);return root
end
function M.finished(root)return F.finished(root.runtime)end
function M.stop(m)
    m=m or M.active;if not m then return end
    if live(m)then
        if not m.project or m.carrier and IsValid(m.carrier)then sync(m)end
        m.last_resources=resources(m);E.stop(m.root)
        if not replay()then scoredata.Original12Records=Records.encode(m.records);SaveScoreData()end
    end
    m.root,m.hud=nil,nil
    if m.project and(not m.carrier or not IsValid(m.carrier))and M.active==m then M.active=nil end
end
return M
