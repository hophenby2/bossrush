-- 显式专项：实际挑战模式2同时叠加援护与结界，核对对象回收、材质和横竖屏反色。
local T={}
function T.install()
    local frame,render=FrameFunc,RenderFunc
    local started,finished=false,false
    local report={max_lasers=0,samples=0}
    local orientation
    function FrameFunc()
        if IsValid(player)then player.protect=60000 end
        local result=frame()
        if not started and stage.current_stage.stage_name=='menu' and stage.current_stage.timer>60 then
            RogueAffixes.draw=function()return {'laser_array','delay_barrier'}end
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH35=true}
            lstg.var.player_name,lstg.var.rep_player='reimu_player','Reimu'
            plus.CreateDirectory('snapshot')
            assert(RogueTen.start('affixed',filters));started=true
        end
        local run=lstg.var.rogue_run
        local s=run and run.affixes
        if s and s.active and not finished then
            local count=0
            for o in pairs(RogueAffixes.effects.objects)do
                if IsValid(o)and o._affix_laser then
                    count=count+1
                    assert(o._le04_support and o.timer<=121,'援护激光未按120帧回收')
                end
            end
            report.max_lasers=math.max(report.max_lasers,count)
            report.samples=report.samples+1
            assert(count<=3,'Lunatic援护激光持续积累')
            local b=assert(s.barrier)
            assert(b.l<=b.r and b.b<=b.t,'反色矩形边界顺序错误')
            if s.combatAge==280 then
                local settings=New(game_setting,function()end);settings.hide=true
                for _,m in ipairs(settings.menus)do for _,item in ipairs(m.setting_item)do
                    if item.name=='desktopPortrait'then orientation=item end
                end end
                assert(orientation);cur_setting.desktopPortrait=true;orientation.otherfunction()
                object.RawDel(settings)
            elseif s.combatAge>=650 then
                assert(report.max_lasers==3 and report.landscape and report.portrait,'未覆盖援护/横竖屏')
                RogueAffixes.clear(run);finished=true;report.passed=true
                local f=assert(io.open('User/le04-affixes.json','wb'));f:write(Serialize(report));f:close()
                return true
            end
        end
        return result
    end
    function RenderFunc()
        render()
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if s and s.active and(s.combatAge==225 or s.combatAge==425)then
            local layout=s.combatAge==225 and 'landscape' or 'portrait'
            Snapshot('snapshot/le04-affixes-'..layout..'.png');report[layout]=true
        end
    end
end
return T
