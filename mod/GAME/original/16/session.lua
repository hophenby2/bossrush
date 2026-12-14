-- 天空璋正式会话：练习和顺序模式共用原作管理器、资源及显示链。
local E=dofile('mod/GAME/original/16/engine.lua')
local F=dofile('mod/GAME/original/16/practice.lua')
local Player=dofile('mod/GAME/original/16/player.lua')
local Items=dofile('mod/GAME/original/16/items.lua')
local Timer=dofile('mod/GAME/original/16/timer.lua')
local Core=dofile('mod/GAME/original/16/bomb.lua')
local Records=dofile('mod/GAME/original/16/records.lua')
local Project=dofile('mod/GAME/original/16/project_player.lua')
local M={}
local Carrier
local fields={'score','next_score_extend_index','piv','full_value_item_count','full_value_item_score','num_point_items_collected',
    'item_spawn_count','graze','miss_count','season_power','life_fragments','bomb_fragments'}
local function replay()return ext.replay and ext.replay.IsReplay()end
local function live(m)return m and m.root and IsValid(m.root)and not m.root.stopped end
local function snapshot(w)local out={};for _,key in ipairs(fields)do out[key]=w[key]end;return out end
local function sync(m)
    if not live(m)then return end
    local w=m.root.runtime.world;local p=w.player;local v=lstg.var
    if m.project then
        m.state.life,m.state.power,m.state.bombs=Project.life(m),400,Project.stock(m).bombs
        v.score,v.graze=w.score*10,w.graze;return
    end
    m.state.life,m.state.power,m.state.bombs=w.lives,w.power,w.bombs
    v.lifeleft,v.power,v.bomb,v.score,v.graze=w.lives,w.power,w.bombs,w.score*10,w.graze
    if m.carrier and IsValid(m.carrier)then
        local o=m.carrier;o.x,o.y,o.vx,o.vy=p.pos.x,224-p.pos.y,0,0
        o.a,o.b=p.hurtbox_halfsize.x,p.hurtbox_halfsize.y;o.slow=p.focused and 1 or 0
        o.death=p.state==2 and 90 or p.state==4 and 1 or 0
    end
end
function M.spawn(state)
    assert(NativePlayers.enabled(lstg.var,44),'TH16原作机体尚未配置')
    if M.active then M.stop()end
    local machine=assert(NativePlayers.machine(44,lstg.var.native_player_id))
    local m={state=state,character=machine.character,season=machine.season,events={},records=Records.decode(scoredata.Original16Records)}
    if not Carrier then
        Carrier=Class(object,{
            init=function(o,session)
                o.session=session;o.group,o.layer,o.colli,o.bound=GROUP.PLAYER,LAYER.PLAYER,false,false
                o.x,o.y,o.vx,o.vy=0,-176,0,0;o.a,o.b,o.protect,o.nextspell,o.death,o.slow=0,0,0,0,0,0
                o.dialog,o.lock=false,false
            end,
            frame=function(o)if M.active~=o.session then object.RawDel(o)else sync(o.session)end end,
            render=function()end,
            del=function(o)if M.active==o.session then M.stop();M.active=nil end end,
        },true)
    end
    m.carrier=New(Carrier,m);m.carrier.name=machine.name;M.active=m
    player,lstg.player=m.carrier,m.carrier;return m.carrier
end
local function event(m,name,runtime,...)
    m.events[name]=(m.events[name]or 0)+1
    if name=='game_over'then m.state.life=-1
    elseif name=='dialogue'then return nil end
    return true
end
function M.start(case,options)
    options=options or{};local m=M.active
    if m and m.project and(m.carrier~=player or not IsValid(m.carrier))then M.stop(m);M.active=nil;m=nil end
    if not m then
        assert(player and IsValid(player),'TH16自机尚未生成')
        m={project=true,carrier=player,state={power=400,bombs=GameDrops.bombState(player)},
            character=lstg.var.player_name=='marisa_player'and 3 or 0,season=0,events={},records=Records.decode(scoredata.Original16Records)}
        M.active=m;m.state.life=Project.life(m)
    end
    local carry=live(m)and snapshot(m.root.runtime.world)or m.last_world
    local position=live(m)and{x=m.root.runtime.player.pos.x,y=m.root.runtime.player.pos.y}
    M.stop(m);m.recording=false
    local opts={difficulty=case.difficulty,character=m.character,season=case.season or(case.chapter==7 and 4 or m.season),
        power=m.state.power,lives=m.state.life,bombs=m.state.bombs,seed=ran:Int(0,65535),manual=options.manual,
        spell_id=case.spell_id,spell_practice=case.kind=='spell',stage_practice=not options.continuous,
        records=m.records,replay=true,
        highscore=math.floor((lstg.tmpvar.hiscore or 0)/10)}
    if m.project then opts.lives,opts.bombs=math.min(8,opts.lives),math.min(8,opts.bombs)end
    local root=E.create(case.chapter,opts,{
        event=function(name,_,runtime,...)return event(m,name,runtime,...)end,
        before_update=function(_,runtime,input)
            if m.project then return end
            local p=runtime.player;local o=m.carrier
            if runtime.preparing or lstg.var.cheat then Timer.set(p.iframes,1000000)end
            if o and IsValid(o)then
                if o.protect>0 then Timer.set(p.iframes,math.max(p.iframes.current,o.protect));o.protect=o.protect-1 end
                if o.lock or o.dialog then for k in pairs(input)do input[k]=false end end
            end
        end,
        update_project_player=m.project and function(runtime,input,scale)return Project.update(m,runtime,input,scale)end or nil,
        sample_damage=m.project and Project.damage or nil,project_refresh=m.project and Project.refresh or nil,
        after_update=function()if m.project then Project.sync(m)end;sync(m)end,
        stop=function()if m.project then Project.stop(m)end end})
    m.root=root;local runtime=root.runtime;local w=runtime.world
    if not m.project then runtime.player.touch_motion=dofile('mod/GAME/original/native_touch.lua').bind(m.carrier,128,0,224,runtime)end
    if m.project then Project.new(m)end
    local baseline=carry or snapshot(w)
    assert(not case.entry or case.entry=='main','TH16正式练习必须从完整main初始化协同对象')
    runtime.preparing=true;E.start(root,'main')
    if not options.continuous then F.prepare(runtime,case,function()E.step(root,{})end)end
    runtime.preparing=false
    if runtime.practice_preroll and runtime.practice_preroll>0 then
        w.lives,w.bombs,w.power=opts.lives,opts.bombs,opts.power
        Items.stop(runtime.items);runtime.items=Items.new(w,runtime.services);w.items=runtime.items
        Player.motion.quantize(runtime.player,position and position.x or 0,position and position.y or 400)
        Timer.set(runtime.player.iframes,120)
    end
    for _,key in ipairs(fields)do w[key]=baseline[key]end
    runtime.player.power=w.power;runtime.player.season_level=Core.season_level(w)
    if m.project then Project.refresh(runtime,runtime.player);Project.actors(m)else Player.motion.refresh(runtime.player)end
    opts.replay=replay()or false;m.recording=true
    if case.kind=='spell'and not replay()then Records.attempt(m.records,m.character,case.spell_id,runtime.spell.name,true)end
    E.refresh(root,runtime.practice_preroll and runtime.practice_preroll>0)
    sync(m);return root
end
function M.finished(root)return F.finished(root.runtime)end
function M.stop(m)
    m=m or M.active;if not m then return end
    if live(m)then
        sync(m);m.last_world=snapshot(m.root.runtime.world);E.stop(m.root)
        if not replay()then scoredata.Original16Records=Records.encode(m.records);SaveScoreData()end
    end
    m.root=nil;m.recording=false
    if m.project and(not m.carrier or not IsValid(m.carrier))and M.active==m then M.active=nil end
end
return M
