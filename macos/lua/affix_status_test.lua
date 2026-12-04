-- 原生战记场景：库存笼子、按钮红叉，以及四行词条与两层报幕同时显示的最密布局。
local T={}
function T.install()
    local frame,render=FrameFunc,RenderFunc
    local S=AffixStatus
    local started=false
    local report={landscape={inventory=0,buttons=0},portrait={inventory=0,buttons=0},cross_low=0,cross_high=0}
    local inventory,button,cross=S.inventory,S.bombButton,S.slowButton
    local previewPortrait,previewRestored,combatPortrait,high,cleared=false,false,false,false,false
    local function orient(value)
        local settings=New(game_setting,function()end);settings.hide=true
        local orientation
        for _,m in ipairs(settings.menus)do for _,v in ipairs(m.setting_item)do if v.name=='desktopPortrait'then orientation=v end end end
        assert(orientation);cur_setting.desktopPortrait=value;orientation.otherfunction();object.RawDel(settings)
    end
    local function layout()return AndroidPortrait.enabled() and 'portrait' or 'landscape'end
    S.inventory=function(...)
        local done=inventory(...)
        if done then local r=report[layout()];r.inventory=r.inventory+1 end
        return done
    end
    S.bombButton=function(...)
        local done=button(...)
        if done then local r=report[layout()];r.buttons=r.buttons+1 end
        return done
    end
    S.slowButton=function(...)
        local done=cross(...)
        if done then local key=RogueAffixes.focus and 'cross_low' or 'cross_high';report[key]=report[key]+1 end
        return done
    end
    function FrameFunc()
        if IsValid(player)then player.protect=60000 end
        local result=frame()
        if not started and stage.current_stage.stage_name=='menu'and stage.current_stage.timer>60 then
            -- 同时覆盖正面绿底、负面黄底与灾厄红底，仍保留封印和低速锁的按钮检查。
            RogueAffixes.draw=function()return {'bomb_seal','slow_only','player_fast','hp_less'}end
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH35=true}
            plus.CreateDirectory('snapshot')
            assert(RogueTen.start('affixed',filters));AndroidInput.preview=true;started=true
        end
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if s and not s.active then
            -- 诊断中固定报幕在最密的四行词条上方，检查Stage/Final两种字样；不改变正式时钟。
            if s.age>=130 and s.age<240 then
                run.stage_banner={text=previewPortrait and 'Final Spell !' or 'Stage 1',stage=previewPortrait and 6 or 1,age=18,preview_rows=#s.rows}
            end
            if s.age>=170 and not previewPortrait then orient(true);previewPortrait=true end
            if s.age>=240 and not previewRestored then orient(false);run.stage_banner=nil;previewRestored=true end
        end
        if s and s.active then
            if s.combatAge>=60 and not combatPortrait then orient(true);combatPortrait=true end
            if s.combatAge>=100 and not high then s.rows={'bomb_seal','fast_only'};high=true end
            if s.combatAge>=140 and not cleared then s.rows={};cleared=true end
            if s.combatAge>=170 then
                assert(report.landscape.inventory>0 and report.landscape.buttons>0,'横屏未绘制库存笼子/按钮红叉')
                assert(report.portrait.inventory>0 and report.portrait.buttons>0,'竖屏未绘制库存笼子/按钮红叉')
                assert(report.cross_low>0 and report.cross_high>0,'未覆盖高速/低速两种红叉')
                assert(report.presentation_landscape and report.presentation_portrait,'未覆盖四词条和两层报幕的横竖屏布局')
                assert(not S.speedLocked()and S.progress()==0,'效果结束后覆盖未清除')
                report.passed=true
                local f=assert(io.open('User/affix-status.json','wb'));f:write(Serialize(report));f:close()
                return true
            end
        end
        return result
    end
    function RenderFunc()
        render()
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if s and not s.active then
            if s.age>=150 and s.age<170 and not report.presentation_landscape then
                Snapshot('snapshot/presentation-landscape.png');report.presentation_landscape=true
            elseif s.age>=210 and s.age<240 and not report.presentation_portrait then
                Snapshot('snapshot/presentation-portrait.png');report.presentation_portrait=true
            end
        end
        if s and s.active then
            local name=({[15]='landscape-closing',[35]='landscape-closed',[90]='portrait-low',[120]='portrait-high',[160]='cleared'})[s.combatAge]
            if name then Snapshot('snapshot/affix-status-'..name..'.png')end
        end
    end
end
return T
