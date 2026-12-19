-- Windows Sub 专用。运行器负责创建独立 User 和 replay 目录。
local T={}
function T.install()
    local key=assert(os.getenv('CAVE_KEY'))
    local fight=key:gsub('^spell%-','')
    local f=assert(dofile('mod/GAME/cave/catalog.lua').byKey[fight])
    local log=assert(io.open(key..'.log','w'))
    local render,mask=RenderFunc,mask_fader.frame
    local done,started,capture=false,false,nil
    local age,t,peak,hit=0,0,0,0
    SaveResume.INTERVAL=math.huge
    mask_fader.frame=function() end
    local function note(...)
        log:write(table.concat({...},' '),'\n') log:flush()
    end
    local input=GetInput
    function GetInput()
        input()
        KeyState.shoot=age>=600
        KeyState.spell=false
    end
    local function step()
        t=t+1
        assert(t<3500,'关卡启动超时')
        if player and IsValid(player) then player.protect=600 end
        DoFrame()
        mask(mask_fader)
        ext.achievement:frame()
        ext.MusicChange:frame()
        if not started and stage.current_stage and stage.current_stage.stage_name=='menu' and t>120 then
            local p=dofile('mod/original_practice.lua')
            note('目录',#p.chapters(f.level),#p.cards(f.level))
            started=true
            if fight~=key then
                local index
                for n,unit in ipairs(_sc_pr_table[f.level]) do
                    if unit.sc_group[1].card.cave_key==fight then index=n break end
                end
                lstg.var.sc_group={f.level,assert(index)}
                stage.group.PracticeStart('Spell Practice@Spell Practice',true,'project:reimu_player')
            else
                CavePractice.start(fight,'project:reimu_player')
            end
        end
        local a=stage.current_stage and stage.current_stage.caveBoss
        local s=a and a.cave
        if not s then return end
        if age==0 then
            assert(s.fight.key==fight)
            assert(GameContent.supportsRecord({stageName=stage.current_stage.stage_name,stageExtendInfo=Serialize(lstg.var)}))
        end
        age=age+1
        peak=math.max(peak,s.count or 0)
        hit=hit+#s.pending
        if age==250 or age==600 or age==800 or (not capture and age>250 and peak>80 and not s.captured) then
            if peak>80 then s.captured=true end
            capture=age
            note('渲染',age,#s.body,#s.targets,s.count or 0,s.rate,hit,s.health or '-',s.capacity or '-')
        end
        if age>=870 then done=true note('结束',age,peak,hit) end
    end
    function FrameFunc()
        local ok,err=xpcall(function()
            for _=1,16 do step() if done or capture then break end end
        end,debug.traceback)
        if not ok then note(err) done=true end
        return done
    end
    function RenderFunc()
        if done then return end
        local ok,err=xpcall(function()
            render()
            if capture then Snapshot('snapshot/'..key..'-'..capture..'.png') capture=nil end
        end,debug.traceback)
        if not ok then note(err) done=true end
    end
    GameExit=function() log:close() end
end
return T
