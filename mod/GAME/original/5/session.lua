-- 怪绮谈正式原作/项目自机会话；练习和连续章节共用同一原MAIN。
local E=dofile('mod/GAME/original/pc98/th05_engine.lua')
local F=dofile('mod/GAME/original/5/practice.lua')
local HUD=dofile('mod/GAME/original/pc98/th05_hud.lua')
local Shots=dofile('mod/GAME/original/pc98/th05_shots.lua')
local Score=dofile('mod/GAME/original/pc98/th05_score.lua')
local Scene=dofile('mod/GAME/original/pc98/th05_session.lua')
local Project=dofile('mod/GAME/original/5/project_player.lua')
local M={};local Carrier
local function live(m)return m and m.root and IsValid(m.root)and not m.root.stopped end
local function sync(m)
    if not live(m)then return end
    local s=m.root.session;local w=s.world;local p=w.player;local v=lstg.var
    v.score,v.graze=Score.numeric_units(w.score.digits)*10,w.bullets.graze
    if m.project then m.state.life,m.state.power,m.state.bombs=Project.life(m)-1,128,Project.stock(m).bombs;return end
    m.state.life,m.state.power,m.state.bombs=s.game_over and-1 or p.lives-1,p.power,p.bombs
    v.lifeleft,v.power,v.bomb=m.state.life,m.state.power,m.state.bombs
    local o=m.carrier;if o and IsValid(o)then
        o.x,o.y,o.vx,o.vy=p.x/16-192,184-p.y/16,0,0;o.slow=m.shift and 1 or 0;o.death=p.miss_time~=0 and 90 or 0;o.a,o.b=2,2
    end
end
function M.spawn(state)
    assert(NativePlayers.enabled(lstg.var,47),'TH05原作自机尚未配置')
    if M.active then M.stop();M.active=nil end
    local machine=assert(NativePlayers.machine(47,lstg.var.native_player_id));local m={state=state,character=machine.character}
    if not Carrier then Carrier=Class(object,{
        init=function(o,session)
            o.session=session;o.group,o.layer,o.colli,o.bound=GROUP.PLAYER,LAYER.PLAYER,false,false
            o.x,o.y,o.vx,o.vy=0,-136,0,0;o.a,o.b,o.protect,o.nextspell,o.death,o.slow=2,2,0,0,0,0;o.dialog,o.lock=false,false
        end,
        frame=function(o)if M.active~=o.session then object.RawDel(o)else sync(o.session)end end,
        render=function()end,del=function(o)if M.active==o.session then M.stop();M.active=nil end end,
    },true)end
    m.carrier=New(Carrier,m);m.carrier.name=machine.name;M.active=m;player,lstg.player=m.carrier,m.carrier;return m.carrier
end
function M.start(case,options)
    options=options or{};local m=M.active
    if m and m.project and(m.carrier~=player or not IsValid(m.carrier))then M.stop(m);M.active=nil;m=nil end
    if not m then
        assert(player and IsValid(player),'TH05项目自机尚未生成')
        m={project=true,carrier=player,character=lstg.var.player_name=='marisa_player'and 1 or 0,state={power=128}};M.active=m
        m.state.life,m.state.bombs=Project.life(m)-1,Project.stock(m).bombs
    end
    if options.continuous and live(m)and m.continuous and m.root.session.world.c.rank==case.rank then
        local s,w=m.root.session,m.root.session.world
        if w.c.stage_id+1==case.stage and w.next_stage_requested then Scene.load_pending_stage(s)
        else assert(w.c.stage_id==case.stage,'TH05连续MAIN章节交接次序错误')end
        m.target_stage=case.stage;return m.root
    end
    M.stop(m);m.target_stage,m.continuous=case.stage,options.continuous==true
    local services={
        should_run=function(e)
            if e.session.preparing then return true end
            if options.continuous then return e.session.world.c.stage_id==m.target_stage and not e.session.world.next_stage_requested end
            return not F.finished(e.session)
        end,
        before_refresh=function(e,keys,shift)
            local w=e.session.world;m.shift=shift
            if not e.session.preparing and not m.project then
                if lstg.var.cheat then w.player.invincibility=255 end
                local o=m.carrier;if o and IsValid(o)then
                    if o.protect>0 then w.player.invincibility=math.max(w.player.invincibility,math.min(255,o.protect));o.protect=o.protect-1 end
                    if o.lock or o.dialog then keys=0 end
                end
            end
            return keys,shift
        end,
        after_refresh=function()if m.project and m.project_rows then Project.sync(m)end;sync(m)end,
        stop=function()if m.project then Project.stop(m)end end,
    }
    if m.project then
        services.begin_frame=function(w)if m.project_rows then Project.begin_frame(m,w)end end
        services.update_player=function(w)if m.project_rows then return Project.update_player(m,w)end end
        services.sample_damage=function(...)if m.project_rows then return Project.damage(m,...)end;return 0 end
    end
    local root=E.create({character=m.character,stage=case.rank==4 and 6 or 0,rank=case.rank,seed=ran:Int(0,65535),
        lives=m.state.life+1,bombs=m.state.bombs,manual=options.manual,project=m.project,hold_next_stage=true},services)
    m.root=root;E.layout(root)
    if not options.continuous then F.prepare(root.session,case)
    elseif case.stage>0 and case.stage<6 then F.prepare(root.session,F.roads[case.stage]);root.session.selected_case=nil end
    local w=root.session.world;local p=w.player
    if not m.project then p.touch_motion=dofile('mod/GAME/original/native_touch.lua').bind(m.carrier,16,192,184,root.session)end
    p.power,p.lives,p.bombs=m.state.power,m.state.life+1,m.state.bombs;p.shot_level=Shots.level(p.power)
    p.invincibility,p.miss_time,p.respawn_time,p.hit=64,0,0,0
    HUD.power(w.hud,p,w.out);HUD.lives(p.lives,w.out);HUD.bombs(p.bombs,w.out)
    if m.project then Project.new(m)end;if root.audio then PC98NativeAudio.reset_clock(root.audio)end;sync(m);return root
end
function M.finished(root)return F.finished(root.session)end
function M.stop(m)
    m=m or M.active;if not m then return end
    if live(m)then sync(m);E.stop(m.root)end;m.root=nil
end
M.engine,M.practice,M.project=E,F,Project
return M
