-- 幻想乡正式会话；同一原作MAIN用于练习、顺序和原作自机。
local E=dofile('mod/GAME/original/pc98/th04_engine.lua')
local F=dofile('mod/GAME/original/4/practice.lua')
local HUD=dofile('mod/GAME/original/pc98/th04_hud.lua')
local Shots=dofile('mod/GAME/original/pc98/th04_shots.lua')
local Score=dofile('mod/GAME/original/pc98/th04_score.lua')
local Scene=dofile('mod/GAME/original/pc98/th04_session.lua')
local Project=dofile('mod/GAME/original/4/project_player.lua')
local M={}
local Carrier
local function live(m)return m and m.root and IsValid(m.root)and not m.root.stopped end
local function sync(m)
    if not live(m)then return end
    local w=m.root.session.world;local v=lstg.var
    if m.project then
        m.state.life,m.state.power,m.state.bombs=Project.life(m)-1,128,Project.stock(m).bombs
        v.score,v.graze=Score.numeric_units(w.scoreboard.digits)*10,w.bullets.graze;return
    end
    m.state.life,m.state.power,m.state.bombs=w.game_over and-1 or w.score.remaining_lives-1,w.score.power,w.score.remaining_bombs
    v.lifeleft,v.power,v.bomb,v.graze=m.state.life,m.state.power,m.state.bombs,w.bullets.graze
    v.score=Score.numeric_units(w.scoreboard.digits)*10
    if m.carrier and IsValid(m.carrier)then
        local o=m.carrier;o.x,o.y,o.vx,o.vy=w.movement.x/16-192,184-w.movement.y/16,0,0
        o.slow=m.shift and 1 or 0;o.death=w.life.miss_time~=0 and 90 or 0;o.a,o.b=2,2
    end
end
function M.spawn(state)
    assert(NativePlayers.enabled(lstg.var,46),'TH04原作自机尚未配置')
    if M.active then M.stop();M.active=nil end
    local machine=assert(NativePlayers.machine(46,lstg.var.native_player_id))
    local m={state=state,character=machine.character,shot_type=machine.shot_type}
    if not Carrier then Carrier=Class(object,{
        init=function(o,session)
            o.session=session;o.group,o.layer,o.colli,o.bound=GROUP.PLAYER,LAYER.PLAYER,false,false
            o.x,o.y,o.vx,o.vy=0,-136,0,0;o.a,o.b,o.protect,o.nextspell,o.death,o.slow=2,2,0,0,0,0;o.dialog,o.lock=false,false
        end,
        frame=function(o)if M.active~=o.session then object.RawDel(o)else sync(o.session)end end,
        render=function()end,
        del=function(o)if M.active==o.session then M.stop();M.active=nil end end,
    },true)end
    m.carrier=New(Carrier,m);m.carrier.name=machine.name;M.active=m;player,lstg.player=m.carrier,m.carrier;return m.carrier
end
function M.start(case,options)
    options=options or{};local m=M.active
    if m and m.project and(m.carrier~=player or not IsValid(m.carrier))then M.stop(m);M.active=nil;m=nil end
    if not m then
        assert(player and IsValid(player),'TH04项目自机尚未生成')
        m={project=true,carrier=player,character=lstg.var.player_name=='marisa_player'and 1 or 0,shot_type=0,state={power=128}}
        M.active=m;m.state.life,m.state.bombs=Project.life(m)-1,Project.stock(m).bombs
    end
    if options.continuous and live(m)and m.continuous and m.root.session.world.rank==case.rank then
        local w=m.root.session.world
        if w.stage_id+1==case.stage and w.next_stage_requested then Scene.load_pending_stage(m.root.session)
        else assert(w.stage_id==case.stage,'TH04连续MAIN章节交接次序错误')end
        m.target_stage=case.stage;return m.root
    end
    M.stop(m)
    local character=m.character;m.target_stage,m.continuous=case.stage,options.continuous==true
    local root=E.create({character=character,shot_type=m.shot_type,stage=case.rank==4 and 6 or 0,rank=case.rank,
        seed=ran:Int(0,65535),lives=m.state.life+1,bombs=m.state.bombs,manual=options.manual,project=m.project,route_character=case.character or m.character,
        host=m.project and{
            begin_frame=function(w)Project.begin_frame(m,w)end,
            update_player=function(w)return Project.update_player(m,w)end,
            sample_damage=function(...)return Project.damage(m,...)end,
            bombing=function()return m.project_bomb_active end,
        }or nil},
        {should_run=function(e)
            if e.session.preparing then return true end
            if options.continuous then return e.session.world.stage_id==m.target_stage and not e.session.world.next_stage_requested end
            return not F.finished(e.session)
        end,
        before_refresh=function(e,keys,shift)
            local w=e.session.world;m.shift=shift
            if not e.session.preparing and not m.project then
                if lstg.var.cheat then w.life.invincibility=255 end
                local o=m.carrier;if o and IsValid(o)then
                    if o.protect>0 then w.life.invincibility=math.max(w.life.invincibility,math.min(255,o.protect));o.protect=o.protect-1 end
                    if o.lock or o.dialog then keys=0 end
                end
            end
            return keys,shift
        end,after_refresh=function()if m.project then Project.sync(m)end;sync(m)end,
        stop=function()if m.project then Project.stop(m)end end})
    m.root=root;E.layout(root)
    -- 从原作初始章节推进，不直接构造后续Boss或丢弃跨关状态。
    if not options.continuous then F.prepare(root.session,case)
    elseif case.stage>0 and case.stage<6 then F.prepare(root.session,F.roads[case.stage]);root.session.selected_case=nil end
    local w=root.session.world
    if not m.project then w.movement.touch_motion=dofile('mod/GAME/original/native_touch.lua').bind(m.carrier,16,192,184,root.session)end
    w.score.power,w.score.remaining_lives,w.score.remaining_bombs=m.state.power,m.state.life+1,m.state.bombs
    w.life.invincibility=64;w.life.miss_time,w.life.respawn_time,w.life.hit=0,0,0
    HUD.power(w.text,w.score.power,Shots.level_for_power(w.score.power));HUD.lives(w.text,w.score.remaining_lives);HUD.bombs(w.text,w.score.remaining_bombs)
    if m.project then Project.new(m)end
    if root.audio then PC98NativeAudio.reset_clock(root.audio)end;sync(m);return root
end
function M.finished(root)return F.finished(root.session)end
function M.stop(m)
    m=m or M.active;if not m then return end
    if live(m)then sync(m);E.stop(m.root)end;m.root=nil
end
M.engine=E;M.practice=F
M.project=Project
return M
