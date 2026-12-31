-- Diagnostic-only clients. Android uses the same isolated directory as official_six.lua.
local T={}
function T.install(android)
    if android then
        assert(AndroidPlatform.writable:match('/bossrush%-six%-validation/'))
    end
    local f=assert(io.open(android and 'User/lenen-request.json' or assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'))
    local q=DeSerialize(f:read('*a'));f:close()
    local report={mode=q.mode,game=q.game,frames=0,cases={},renders=0,peak=0,lasers=0}
    if q.portrait and not android then
        AndroidPortrait=assert(loadfile('android/portrait.lua'))()
        setting.androidPortrait=true
        AndroidPortrait.enabled=function()return stage.current_stage and not stage.current_stage.is_menu end
        AndroidPortrait.resetScreen=function()
            if not AndroidPortrait.enabled() then return false end
            screen.width,screen.height,screen.scale=540,960,setting.resy/960
            screen.dx,screen.dy=(setting.resx-540*screen.scale)/2,0
            return true
        end
    end
    local started,finished,current=false,false,nil
    local function save()
        local out=assert(io.open('User/lenen.json','wb'))
        out:write(Serialize(report));out:close()
    end
    local function finish(ok,err)
        report.passed=ok;report.error=err;finished=true;save()
    end
    cc.Director:getInstance():setAnimationInterval(1/1000)
    GetLastKey=function()return KEY.NULL end
    GetMouseState=function()return false end
    ext.Debugging=function()end
    AndroidFocus=function()end
    local input,frame,render=GetInput,FrameFunc,RenderFunc
    function GetInput()
        input()
        if not started then return end
        local story=player and IsValid(player) and player.lenenStory
        KeyState.shoot=q.fire==true or story==true;KeyState.spell=false;KeyState.slow=true
        if q.testBomb and q.pilot and current and IsValid(current) and current.lenen then
            local tick=current.lenen.tick
            if tick==750 and not report.grazeTest then
                for _=1,80 do item.PlayerGraze() end
                report.grazeTest=NativePlayers.state().flash
            end
            KeyState.slow=tick<720 or tick>840
            KeyState.spell=tick==200 or tick>=760 and tick<=830
        end
        KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
        if q.track and current and IsValid(current) and current.lenen
            and not story and player and IsValid(player) then
            local s=current.lenen
            local target=not s.row.road and current
            -- Suzumi's shots orbit the player below power 100 (47fa40).
            -- Approach with direction keys only. Do not inject power or pickups.
            if q.pilot==math.min(3,q.game+1) and player.lenenGun then
                local near=NativePlayers.state().power<100
                if near and s.mobs then
                    local best=math.huge
                    for _,o in pairs(s.mobs) do
                        if IsValid(o) and o.hp>0 and math.abs(o.x)<195 and math.abs(o.y)<224 then
                            local d=(o.x-player.x)^2+(o.y-player.y)^2
                            if d<best then best,target=d,o end
                        end
                    end
                end
                local dy=(near and (target and target.y-24 or 108) or -176)-player.y
                KeyState.up,KeyState.down=dy>2,dy < -2
                if near then report.approach=(report.approach or 0)+1 end
            end
            if target then
                local dx=target.x-player.x
                KeyState.left,KeyState.right=dx < -2,dx > 2
            end
            report.maxOffset=math.max(report.maxOffset or 0,math.abs(player.x))
        end
    end
    local function recordEconomy(gun,stats)
        report.economy={power=stats.power,start=stats.startPower,drops=gun.drops or 0,
            life=stats.life,bombs=stats.bombs,points=stats.points,flower=stats.flower,
            livesEarned=gun.addedLives,phaseDrops=gun.phaseDrops,cancelDrops=gun.cancelDrops,
            hits=gun.hits,captures=gun.captures,member=gun.member,souls=stats.souls,
            reserve=stats.reservePower,bottle=stats.bottle,
            collected=gun.collected or 0,kills=gun.kills or 0,score=gun.score or 0}
    end
    local function start()
        if android then
            report.renderer=assert(lstg.AndroidRendererInfo())
        else
            local window=lstg.MacWindowState()
            assert(not window.visible and not window.focused and window.activation_policy==2)
        end
        local level=51+q.game
        local w=assert(GameContent.ports[level],'missing port '..level)
        report.media=assert(w.media.stats)
        local lookup={}
        for _,v in ipairs(OriginalStageFlow.units(level))do
            local card=v.unit.sc_group[1].card
            assert(w.cards[v.id]==card and not lookup[v.id])
            lookup[v.id]=v.index
            local init,del=card.init,card.del
            card.init=function(o)
                init(o)
                current=o
                local record={id=v.id,tick=0,road=card.lenen.road~=nil}
                if record.road then record.expected=card.lenen.expected end
                report.cases[#report.cases+1]=record
                save()
            end
            card.del=function(o)
                local s=o.lenen
                if card.lenen.road then
                    assert(s.activated==card.lenen.expected,('enemy count %s / %d'):format(tostring(s.activated),card.lenen.expected))
                end
                if s.target or s.secondHits then
                    report.cases[#report.cases].secondHits=s.secondHits or 0
                end
                del(o)
                if q.pilot and not card.lenen.road then
                    assert(s.bonus~=nil,'missing original settlement '..v.id)
                    recordEconomy(player.lenenGun,NativePlayers.state())
                    assert(lstg.var.score==report.economy.score,'score drift at settlement')
                    report.cases[#report.cases].bonus=s.bonus
                    report.cases[#report.cases].survival=card.lenen.survival==true
                end
                assert(not s.target,'secondary boss leaked')
                assert(not s.mobs or next(s.mobs)==nil,'road objects leaked')
                assert(s and s.vm==nil and next(s.bullets)==nil and next(s.lasers)==nil,'phase not cleaned up')
                report.cases[#report.cases].ended=true
                current=nil
                save()
            end
        end
        local practice=dofile('mod/original_practice.lua')
        report.catalogue=#practice.cards(level)
        assert(report.catalogue==#w.rows,'practice catalogue mismatch')
        report.chapters=#practice.chapters(level)
        assert(report.chapters==(q.game==1 and 81 or q.game==3 and 120 or 108),'practice chapter mismatch')
        local default=dofile('mod/practice_players.lua').default(level)
        assert(default:match('^project:'),'missing project pilot')
        ran:Seed(42);math.randomseed(42)
        SaveResume.INTERVAL=math.huge
        started=true
        local machine=q.pilot and ('original:le%02d_p%d'):format(q.game,q.pilot) or 'project:reimu_player'
        if q.mode=='practice' then
            local index=assert(lookup[q.id])
            lstg.var.sc_index,lstg.var.sc_group=index,{level,index}
            stage.group.PracticeStart('Spell Practice@Spell Practice',true,machine)
        elseif q.mode=='sequence' then
            GameDebug.enabled=true
            assert(OriginalSequence.start(q.key,machine,nil,q.chapter))
            if not q.pilot then assert(lstg.var.practice_player==machine,'sequence pilot was reset') end
        elseif q.mode=='war' then
            lstg.var.player_name,lstg.var.rep_player='reimu_player','Reimu'
            local variant=q.road and 'single' or 'affixed'
            local filters=RogueTen.defaultFilters(variant)
            if q.road then filters.encounters={boss=false,road=true} end
            for code in pairs(filters.stages)do filters.stages[code]=code==w.code end
            assert(filters.stages[w.code])
            filters.rules.disable_tech=true
            assert(RogueTen.start(variant,filters))
        else error('unknown mode') end
    end
    local function step()
        if started then
            lstg.var.cheat=true
            if player and IsValid(player) then player.protect=600 end
        end
        assert(not frame(),'early exit')
        if started and q.portrait and not android and AndroidPortrait.resetScreen() then
            AndroidPortrait.layoutWorld()
        end
        local scene=stage.current_stage
        if not started then
            if scene and scene.stage_name=='menu' and scene.timer>=90 then start() end
            return
        end
        report.frames=report.frames+1
        if current and IsValid(current) and current.lenen then
            local s=current.lenen
            local rec=report.cases[#report.cases]
            rec.tick=s.tick
            rec.spawned=s.activated
            if player and IsValid(player) and player.lenenGun then
                local gun=player.lenenGun
                report.pilot=player.machine.id
                local stats=NativePlayers.state()
                -- Le03 switches to the reserve. Wait until its power differs
                -- from the damaged member's so the test can detect a lost swap.
                if q.testMiss and not report.miss and (q.game~=3 and s.tick==210
                    or q.game==3 and s.tick>=210 and stats.reservePower~=math.max(0,stats.power-100)) then
                    local before={life=stats.life,power=stats.power,bombs=stats.bombs,drops=gun.drops or 0,
                        reserve=stats.reservePower,member=gun.member}
                    NativePlayers.miss(player,true)
                    local power=q.game==3 and before.reserve or math.max(0,before.power-100)
                    assert(stats.life==before.life-1 and stats.power==power)
                    report.miss={before=before,life=stats.life,power=stats.power,bombs=stats.bombs,frame=report.frames}
                elseif report.miss and not report.miss.resumed and not PlayerRespawn.locked(player)
                    and player.death==0 and (not q.fire or (gun.count or 0)+(gun.beams or 0)>0) then
                    if q.game==3 then
                        assert(gun.member==1-report.miss.before.member,'miss did not switch pilot')
                        report.miss.member=gun.member
                    end
                    report.miss.resumed=report.frames-report.miss.frame
                end
                recordEconomy(gun,stats)
                if gun.normal then report.bomb=true end
                if gun.flash then report.flash=true end
                report.friendly=math.max(report.friendly or 0,(gun.count or 0)+(gun.beams or 0))
            end
            report.peak=math.max(report.peak,s.count or 0)
            report.lasers=math.max(report.lasers,s.beams or 0)
            report.dropped=math.max(report.dropped or 0,s.invalid or 0)
            if report.frames%300==0 then save() end
        end
        local n=#report.cases
        local full=q.mode=='sequence' and not q.chapter
        local run=lstg.var.sequence_run
        if full and run then
            report.extension=run.lenenExtension
            report.gateFlower=run.lenenFlower
            report.gateSouls=run.lenenSouls
            report.ending=run.lenenEnding
        end
        local done=not full or (run and run.finished and run.won)
        if q.complete and done and n>0 and report.cases[n].ended and n>=(q.phases or 1)
            or not q.complete and n>0 and report.cases[n].tick>=(q.ticks or 360) then
            assert(report.renders>0 and report.peak+report.lasers>0,'no rendered barrage')
            assert(report.media.fields>0,'no original field rendered')
            assert(report.media.mobs+report.media.bosses>0,'missing original enemies')
            if q.pilot then assert(report.media.players>0,'missing original player') end
            if q.pilot then
                assert(report.pilot==('le%02d_p%d'):format(q.game,q.pilot),'pilot selection mismatch')
                if q.fire then assert((report.friendly or 0)>0,'missing player projectiles') end
            end
            if full then
                assert((report.media.hud or 0)>0,'sequence HUD not rendered')
                if q.complete then assert((report.media.hudBoss or 0)>0,'missing original boss HUD') end
                if q.portrait then assert(report.media.hudLayout=='portrait','orientation mismatch') end
            else
                assert(not report.media.hud,'sequence HUD leaked outside the route')
            end
            if full and q.pilot then
                local e=report.economy
                assert(e.phaseDrops>0 and e.cancelDrops>0,'missing phase item generation')
                assert(e.flower>=0 and e.flower<=5000,'cloud flower out of range')
                if q.game==2 and n>23 then
                    assert(report.gateFlower and (report.gateFlower>=3000)==(report.extension~=nil))
                    assert(report.ending==(report.extension and 2 or 0),'Le02 ending mismatch')
                    if report.extension then
                        assert(e.livesEarned>=math.floor(report.gateFlower/1000),'missing flower extends')
                    end
                end
            end
            if full and q.game==3 and q.key:match('_[456]$') then
                assert(report.gateSouls and (report.gateSouls>=1000)==(n>23),'unexpected EX+α branch')
            end
            if q.testMiss then
                assert(report.miss and report.economy.drops>=report.miss.before.drops+10,'no miss drops')
                assert(report.miss.resumed,'pilot failed to resume after a miss')
            end
            if q.testBomb then
                assert(report.bomb,'bomb not activated')
                assert(report.grazeTest==(q.game==3 and 4000 or 6000),'flash did not charge')
                assert(report.flash,'flash did not activate')
            end
            if q.road then assert(report.cases[1].road,'war did not choose a road') end
            finish(true)
        end
        assert(report.frames<(q.max_frames or 30000),'host timeout')
    end
    function FrameFunc()
        if finished then return not android end
        for i=1,q.steps or 32 do
            local ok,err=xpcall(step,debug.traceback)
            if not ok then finish(false,err)end
            if finished then return not android end
            if player and IsValid(player) and player.lenenStory and not report.storyFrame then break end
        end
        return false
    end
    function RenderFunc()
        if finished then return end
        local ok,err=xpcall(function()
            render()
            if player and IsValid(player) and player.lenenStory and not report.storyFrame then
                report.storyFrame=report.frames
                if q.capture then
                    plus.CreateDirectory('snapshot')
                    Snapshot('snapshot/story.png')
                end
            end
            if current and IsValid(current) and current.lenen then
                report.renders=report.renders+1
                if q.capture and report.media.hud and not report.hudSnapshot and not current.lenen.row.road
                    and current.lenen.row.effect>0 and current.lenen.tick>=120 then
                    plus.CreateDirectory('snapshot')
                    report.hudSnapshot='snapshot/sequence-hud.png'
                    Snapshot(report.hudSnapshot)
                end
                if q.capture and report.media.hud and current.lenen.row.extension
                    and not report.longClockSnapshot and current.lenen.tick>=120 then
                    plus.CreateDirectory('snapshot')
                    report.longClockSnapshot='snapshot/sequence-clock.png'
                    Snapshot(report.longClockSnapshot)
                end
                if q.capture and not report.snapshot and current.lenen.tick>=480 then
                    plus.CreateDirectory('snapshot')
                    report.snapshot='snapshot/lenen-'..q.game..'.png'
                    Snapshot(report.snapshot)
                end
            end
        end,debug.traceback)
        if not ok then finish(false,err)end
    end
end
return T
