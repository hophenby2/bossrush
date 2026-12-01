-- 使用实际桌面开关与原生窗口，不替换竖屏布局或分辨率接口。
local T={}
function T.install()
    local frame,render=FrameFunc,RenderFunc
    local phase,age='boot',0
    local report={default_off=not setting.desktopPortrait}
    local settings,orientation,originalWidth,originalHeight
    local function finish()
        report.passed=true
        local f=assert(io.open('User/desktop-portrait.json','wb'));f:write(Serialize(report));f:close()
    end
    function FrameFunc()
        local result=frame();age=age+1
        if phase=='boot' and stage.current_stage.stage_name=='menu' and stage.current_stage.timer>60 then
            assert(report.default_off and not AndroidPortrait.enabled(),'桌面未默认横屏')
            originalWidth,originalHeight=setting.resx,setting.resy
            plus.CreateDirectory('snapshot')
            settings=New(game_setting,function()end);settings.hide=true
            for _,m in ipairs(settings.menus)do for _,item in ipairs(m.setting_item)do
                if item.name=='desktopPortrait'then orientation=item;assert(m.display_name=='画面','竖屏入口不在画面设置')end
            end end
            assert(orientation,'桌面竖屏选项缺失')
            cur_setting.desktopPortrait=true;orientation.otherfunction();phase,age='portrait',0
        elseif phase=='portrait' and age==45 then
            assert(setting.resy>setting.resx and screen.width==540 and AndroidPortrait.enabled(),'原生窗口未切换竖屏')
            report.portrait={width=setting.resx,height=setting.resy,canvas_height=screen.height}
            save_setting();loadConfigure();assert(setting.desktopPortrait,'竖屏选择没有保存')
            plus.CreateDirectory('snapshot');report.portrait_menu=true
            cur_setting.desktopPortrait=false;orientation.otherfunction();phase,age='landscape',0
        elseif phase=='landscape' and age==45 then
            assert(not AndroidPortrait.enabled() and screen.width==960,'没有切回横屏')
            assert(setting.resx==originalWidth and setting.resy==originalHeight,'没有恢复原横屏客户区')
            report.landscape={width=setting.resx,height=setting.resy}
            object.RawDel(settings)
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH35=true}
            -- 固定四行仅验证合成与遮挡，不作为词条随机分布验证。
            RogueAffixes.draw=function()return {'extend','gravity','bomb_seal','reverse_x'}end
            report.fixed_tags=true
            lstg.var.player_name,lstg.var.rep_player='reimu_player','Reimu'
            assert(RogueTen.start('affixed',filters));phase,age='battle',0
        elseif phase=='battle' then
            local run=lstg.var.rogue_run
            if run and run.affixes and run.affixes.age==165 then
                cur_setting.desktopPortrait=true;orientation.otherfunction()
            elseif run and run.affixes and run.affixes.age==220 then report.battle=true;finish();return true end
        end
        assert(age<1800,'桌面竖屏检查超时：'..phase)
        return result
    end
    function RenderFunc()
        render()
        if phase=='portrait' and age==30 then Snapshot('snapshot/desktop-portrait-menu.png')end
        local run=lstg.var.rogue_run
        if phase=='battle' and run and run.affixes and run.affixes.age==160 then Snapshot('snapshot/desktop-landscape-tags.png')end
        if phase=='battle' and run and run.affixes and run.affixes.age==210 then Snapshot('snapshot/desktop-portrait-tags.png')end
    end
end
return T
