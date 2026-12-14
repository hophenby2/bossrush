-- 封魔录正式入口：原作三机体、项目自机和连续章节共用原MAIN会话。
local E=dofile('mod/GAME/original/pc98/th02_engine.lua')
local F=dofile('mod/GAME/original/2/practice.lua')
local Project=dofile('mod/GAME/original/2/project_player.lua')
local M={};local Carrier
local function live(m)return m and m.root and IsValid(m.root)and not m.root.stopped end
local function sync(m)
    if not live(m)then return end;local w,p,v=m.root.session.world,m.root.session.world.player,lstg.var
    v.score=w.score.score*10;v.graze=0
    if m.project then m.state.life,m.state.power,m.state.bombs=Project.life(m)-1,80,Project.stock(m).bombs;return end
    m.state.life,m.state.power,m.state.bombs=w.game_over and-1 or p.lives,p.power,p.bombs
    v.lifeleft,v.power,v.bomb=m.state.life,m.state.power,m.state.bombs
    if m.carrier and IsValid(m.carrier)then local o=m.carrier;o.x,o.y,o.vx,o.vy=p.x-208,176-p.y,0,0;o.death=p.miss_active and 90 or 0;o.slow=0;o.a,o.b=5,5 end
end
function M.spawn(state)
    assert(NativePlayers.enabled(lstg.var,45),'TH02原作自机尚未配置');if M.active then M.stop();M.active=nil end
    local machine=assert(NativePlayers.machine(45,lstg.var.native_player_id));local m={state=state,shot_type=machine.shot_type}
    if not Carrier then Carrier=Class(object,{
        init=function(o,session)o.session=session;o.group,o.layer,o.colli,o.bound=GROUP.PLAYER,LAYER.PLAYER,false,false;o.x,o.y,o.vx,o.vy=0,-160,0,0;o.a,o.b,o.protect,o.nextspell,o.death,o.slow=5,5,0,0,0,0;o.dialog,o.lock=false,false end,
        frame=function(o)if M.active~=o.session then object.RawDel(o)else sync(o.session)end end,
        render=function()end,del=function(o)if M.active==o.session then M.stop();M.active=nil end end,
    },true)end
    m.carrier=New(Carrier,m);m.carrier.name=machine.name;M.active=m;player,lstg.player=m.carrier,m.carrier;return m.carrier
end
function M.start(row,options)
    options=options or{};local m=M.active
    if m and m.project and(m.carrier~=player or not IsValid(m.carrier))then M.stop(m);M.active=nil;m=nil end
    if not m then assert(player and IsValid(player),'TH02项目自机尚未生成');m={project=true,carrier=player,shot_type=0,state={power=80}};M.active=m;m.state.life,m.state.bombs=Project.life(m)-1,Project.stock(m).bombs end
    if options.continuous and live(m)and m.continuous and m.root.session.world.context.rank==row.rank then
        local w=m.root.session.world
        if w.next_stage_requested then assert(w.context.stage_id==row.stage,'TH02连续章节次序错误');E.session.next_stage(m.root.session)
        else assert(w.context.stage_id==row.stage,'TH02连续章节目标错误')end
        m.target_stage=row.stage;return m.root
    end
    M.stop(m);m.target_stage,m.continuous=row.stage,options.continuous==true
    local seed=ran:Int(0,65535)
    if not options.continuous and row.entry_seed then seed=row.entry_seed end
    local root=E.create({shot_type=m.shot_type,stage=row.rank==4 and 5 or 0,rank=row.rank,seed=seed,lives=m.state.life,bombs=m.state.bombs,start_lives=3,start_bombs=3,
        power=m.state.power,repair_unowned_lines=true,repair_bombs_last_frame=true,manual=options.manual,project=m.project},
        {hold_next_stage=true,
            before_frame=m.project and function(w)Project.begin_frame(m,w)end or nil,
            player_controls=m.project and function(w)return Project.controls(m,w)end or nil,
            player_update=m.project and function(w)return Project.update_player(m,w)end or nil,
            sample_damage=m.project and function(...)return Project.damage(m,...)end or nil,
            should_run=function(e)
                if e.session.preparing or not e.session.world.initialized then return true end
                if options.continuous then return e.session.world.context.stage_id==m.target_stage and not e.session.world.next_stage_requested end
                return not F.finished(e.session)
            end,
            before_refresh=function(e,keys)
                if not m.project then local w=e.session.world;local o=m.carrier
                    if lstg.var.cheat then w.player.invincibility=203 end
                    if o and IsValid(o)then if o.protect>0 then w.player.invincibility=math.max(w.player.invincibility,math.min(255,o.protect));o.protect=o.protect-1 end;if o.lock or o.dialog then keys=0 end end
                end;return keys
            end,
            after_refresh=function()if m.project then Project.sync(m)end;sync(m)end,
            stop=function()if m.project then Project.stop(m)end end})
    m.root=root;if m.project then Project.new(m)end;E.layout(root)
    if not options.continuous then F.prepare(root.session,row)
    elseif row.stage>0 and row.stage<5 then F.prepare(root.session,F.roads[row.stage]);root.session.selected_case=nil end
    if m.project then local w=root.session.world;local shots=E.session.world.modules.shots;shots.invalidate(w.player.shots,w.context,w.sink);shots.clear(w.player.shots)end
    if not m.project then root.session.world.player.touch_motion=dofile('mod/GAME/original/native_touch.lua').bind(m.carrier,1,208,176,root.session)end
    root.session.world.player.invincibility=203;if root.audio then PC98NativeAudio.reset_clock(root.audio)end;sync(m);return root
end
function M.finished(root)return F.finished(root.session)end
function M.stop(m)m=m or M.active;if not m then return end;if live(m)then sync(m);E.stop(m.root)end;m.root=nil end
M.engine,M.practice,M.project=E,F,Project
return M
