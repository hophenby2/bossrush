-- Diagnostic-only clients. Android uses the same isolated directory as official_six.lua.
local T={}
function T.install(android)
    if android then
        assert(AndroidPlatform.writable:match('/bossrush%-six%-validation/'))
    end
    local f=assert(io.open(android and 'User/lenen-request.json' or assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'))
    local q=DeSerialize(f:read('*a'));f:close()
    local report={mode=q.mode,game=q.game,frames=0,cases={},renders=0,peak=0,lasers=0}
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
        KeyState.shoot=q.fire==true;KeyState.spell=false;KeyState.slow=true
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
            and not current.lenen.row.road and player and IsValid(player) then
            local dx=current.x-player.x
            KeyState.left,KeyState.right=dx < -2,dx > 2
            report.maxOffset=math.max(report.maxOffset or 0,math.abs(player.x))
        end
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
        assert(report.chapters==(q.game==1 and 81 or 108),'practice chapter mismatch')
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
        if q.complete and n>0 and report.cases[n].ended and n>=(q.phases or 1)
            or not q.complete and n>0 and report.cases[n].tick>=(q.ticks or 360) then
            assert(report.renders>0 and report.peak+report.lasers>0,'no rendered barrage')
            if q.pilot then
                assert(report.pilot==('le%02d_p%d'):format(q.game,q.pilot),'pilot selection mismatch')
                if q.fire then assert((report.friendly or 0)>0,'missing player projectiles') end
            end
            if q.testBomb then
                assert(report.bomb,'bomb not activated')
                assert(report.grazeTest==6000,'flash did not charge')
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
        end
        return false
    end
    function RenderFunc()
        if finished then return end
        local ok,err=xpcall(function()
            render()
            if current and IsValid(current) and current.lenen then
                report.renders=report.renders+1
                if q.capture and not report.snapshot and current.lenen.tick>=240 then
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
