-- 显式原生检查：隔离存档，复用真实确认框与横竖屏科技界面。
local T={}
function T.install()
    local frame,create,getLast=FrameFunc,New,GetLastKey
    local phase,age,inject=0,0,nil
    local dialog,tree
    local report={}
    local function nextPhase(n)phase=n;age=0 end
    function GetLastKey()return inject or getLast()end
    function New(cls,...)
        local o=create(cls,...)
        if cls==SimpleChoose then dialog=o end
        if WarChronicleTree and cls==WarChronicleTree.class then tree=o end
        return o
    end
    ext.Debugging=function()end;AndroidFocus=function()end
    local function title()
        local o=GameDebug.title
        return stage.current_stage.stage_name=='menu'and IsValid(o)and not o.locked and o.alpha>=.99 and o
    end
    local function choose(o,text)
        for i,label in ipairs(o.text)do if label==text then o.func[i]();return end end
        error('缺少菜单项：'..text)
    end
    local function orient(value)
        local o=New(game_setting,function()end);o.hide=true
        for _,m in ipairs(o.menus)do for _,v in ipairs(m.setting_item)do
            if v.name=='desktopPortrait'then cur_setting.desktopPortrait=value;v.otherfunction()end
        end end
        object.RawDel(o)
    end
    function FrameFunc()
        local done=frame();inject=nil;age=age+1
        local main=title()
        if phase==0 and main then
            plus.CreateDirectory('snapshot')
            orient(false)
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH31=true}
            local entry=RogueTen.drawStages(12345,filters)[3]
            scoredata.war_chronicle_checkpoint={version=1,state='ready',pending=false,position='1:R:3',
                card={key=entry.key,name=entry.title},tags={'hp_more'},life=9,bombs=3,gauge=0,misses=0,bombUses=0}
            WarChronicleTech.data().clears=50;SaveScoreData()
            choose(main,'科技树');nextPhase(1)
        elseif phase==1 and age>45 then
            assert(IsValid(tree)and not tree.locked)
            WarChronicleTree.home(tree)
            local button=WarChronicleTree.buttons(tree)[1]
            assert(button.purchase and not button.enabled,'有存档的科技按钮未置灰')
            WarChronicleTree.purchase(tree)
            assert(not WarChronicleTech.data().nodes.n01 and WarChronicleTech.points()==10,'有存档仍可点亮节点')
            Snapshot('snapshot/war-locked-tech-landscape.png')
            orient(true);WarChronicleTree.home(tree);nextPhase(2)
        elseif phase==2 and age>35 then
            Snapshot('snapshot/war-locked-tech-portrait.png');report.locked=true
            tree.back();orient(false);nextPhase(3)
        elseif phase==3 and main then
            choose(main,'开启新游戏');nextPhase(4)
        elseif phase==4 and IsValid(dialog)and not dialog.lock and age>45 then
            assert(dialog.class==SimpleChoose and dialog.pos==2 and dialog.yes_text=='是'and dialog.no_text=='否')
            assert(dialog.text=='是否放弃当前存档并开启新游戏？')
            Snapshot('snapshot/war-new-confirm-landscape.png')
            inject=KEY.ENTER;nextPhase(5)
        elseif phase==5 and main then
            assert(WarChronicleSave.available(),'取消确认损坏了存档')
            report.cancelled=true;orient(true);choose(main,'开启新游戏');nextPhase(6)
        elseif phase==6 and IsValid(dialog)and not dialog.lock and age>45 then
            Snapshot('snapshot/war-new-confirm-portrait.png')
            -- 真实竖屏绑定把触摸转换成确认键，覆盖“是”按钮的输入路径。
            local x=screen.width/2-dialog.width*.7/2
            local y=screen.height/2-(dialog.height+dialog.pheight/2)*.7
            AndroidPortrait.touch(721,x,y,'began')
            AndroidPortrait.touch(721,x,y,'ended')
            nextPhase(7)
        elseif phase==7 and stage.current_stage.stage_name==RogueTen.modes.affixed.result and stage.current_stage.timer>60 then
            local run=lstg.var.rogue_run
            assert(run.exit_reason=='abandon'and run.no_replay and not WarChronicleSave.available())
            assert(not WarChronicleSave.interrupted(),'放弃结算没有清除待结算标记')
            report.confirmed=true;RogueTen.confirmResult(stage.current_stage);nextPhase(8)
        elseif phase==8 and main then
            for _,label in ipairs(main.text)do assert(label~='继续游戏','放弃后仍有继续游戏')end
            choose(main,'科技树');nextPhase(9)
        elseif phase==9 and age>45 then
            assert(IsValid(tree)and not tree.locked)
            assert(WarChronicleTree.buttons(tree)[1].enabled,'放弃后科技按钮未恢复')
            WarChronicleTree.purchase(tree)
            assert(WarChronicleTech.data().nodes.n01 and WarChronicleTech.points()==9)
            report.unlocked=true;report.passed=true
            local f=assert(io.open('User/war-saved-menu.json','wb'));f:write(Serialize(report));f:close()
            return true
        end
        assert(age<6000,'存档菜单原生检查超时，阶段 '..phase)
        return done
    end
end
return T
