-- 显式原生专项，使用BOSSRUSH_MAC_DATA隔离存档；真实菜单、触摸派发与战斗入口。
local T={}
function T.install()
    local frame,render=FrameFunc,RenderFunc
    local phase,age='boot',0
    local main,tree,orientation,prepare
    local pool=dofile('THlib/UI/rogue_pool.lua')
    local report={}
    local uiOnly=os.getenv('BOSSRUSH_MAC_TEST_UI_ONLY')=='1'
    GameDebug.enabled=false
    local function finish()
        report.passed=true
        local f=assert(io.open('User/war-chronicle-tech.json','wb'));f:write(Serialize(report));f:close()
    end
    function FrameFunc()
        if IsValid(player)then player.protect=6000 end
        local result=frame();age=age+1
        if phase=='boot'and stage.current_stage.stage_name=='menu'and stage.current_stage.timer>60 then
            plus.CreateDirectory('snapshot')
            for _,o in ObjList(GROUP.GHOST)do if o.class==main_menu and o.text then
                for _,s in ipairs(o.text)do if s=='战记模式'then main=o end end
            end end
            assert(main,'没有战记模式入口')
            local techEntry
            for i,s in ipairs(main.text)do
                assert(s~='挑战模式'and s~='混沌模式','非调试仍有旧随机入口')
                if s=='科技树'then techEntry=i end
            end
            assert(main.text[1]=='战记模式'and techEntry)
            report.menu=true;main.func[techEntry]();phase,age='tree',0
        elseif phase=='tree'and age==50 then
            for _,o in ObjList(GROUP.GHOST)do if o.class==WarChronicleTree.class then tree=o end end
            assert(tree and not tree.locked,'科技树未打开')
            local count=0
            for _,n in ipairs(WarChronicleTech.nodes)do if WarChronicleTech.status(n.id)=='available'then count=count+1 end end
            assert(count==1,'初始不止一个可点节点')
            local b=WarChronicleTree.buttons(tree)[1]
            assert(b.purchase and b.cost==1 and not b.enabled,'余额不足时按钮未置灰')
            report.initial=true
        elseif phase=='tree'and age==75 then
            local d=WarChronicleTech.data();d.clears=50
            WarChronicleTree.purchase(tree)
            assert(d.nodes.n01 and WarChronicleTech.points()==9)
            for _,b in ipairs(WarChronicleTree.buttons(tree))do assert(not b.purchase,'已点亮仍显示购买按钮')end
            WarChronicleTree.focus(tree,'n02')
            local b=WarChronicleTree.buttons(tree)[1]
            assert(b.purchase and b.cost==2 and b.enabled,'可购买的大节点按钮错误')
            if not uiOnly then
                WarChronicleTree.purchase(tree)
                assert(d.nodes.n02 and WarChronicleTech.points()==7)
                WarChronicleTree.overview(tree)
            end
            report.conditional_buttons=true
            report.purchase=true
        elseif phase=='tree'and age==85 and uiOnly then
            WarChronicleTree.purchase(tree)
            assert(WarChronicleTech.data().nodes.n02 and WarChronicleTech.points()==7)
            for _,b in ipairs(WarChronicleTree.buttons(tree))do assert(not b.purchase,'已点亮仍显示购买按钮')end
        elseif phase=='tree'and age==95 and uiOnly then
            WarChronicleTree.overview(tree)
        elseif phase=='tree'and age==105 then
            local settings=New(game_setting,function()end);settings.hide=true
            for _,m in ipairs(settings.menus)do for _,item in ipairs(m.setting_item)do if item.name=='desktopPortrait'then orientation=item end end end
            assert(orientation);cur_setting.desktopPortrait=true;orientation.otherfunction();object.RawDel(settings)
            WarChronicleTree.home(tree);phase,age='portrait',0
        elseif phase=='portrait'and age==45 then
            local v=WarChronicleTree.layout(tree)
            local x,y=screen.width/2,(v.b+v.t)/2
            local old=tree.pany
            AndroidPortrait.touch(710,x,y,'began');AndroidPortrait.dispatch()
            AndroidPortrait.touch(710,x+60,y+140,'moved');AndroidPortrait.dispatch()
            AndroidPortrait.touch(710,x+60,y+140,'ended');AndroidPortrait.dispatch()
            assert(tree.pany~=old,'竖屏拖动没有生效')
            if uiOnly then WarChronicleTree.overview(tree)else WarChronicleTree.home(tree)end
            report.portrait_drag=true
        elseif phase=='portrait'and age==60 then
            WarChronicleTree.focus(tree,'n11')
        elseif phase=='portrait'and age==70 then
            local b=WarChronicleTree.buttons(tree)[1];local x,y=(b.x1+b.x2)/2,(b.y1+b.y2)/2
            AndroidPortrait.touch(711,x,y,'began');AndroidPortrait.dispatch()
            AndroidPortrait.touch(711,x,y,'ended');AndroidPortrait.dispatch()
            assert(WarChronicleTech.data().nodes.n11,'竖屏点亮按钮无效')
            report.portrait_purchase=true
        elseif phase=='portrait'and age==100 then
            tree.back();cur_setting.desktopPortrait=false;orientation.otherfunction();phase,age='back',0
        elseif phase=='back'and age==45 then
            if uiOnly then
                scoredata.player_select=4
                for i,s in ipairs(main.text)do if s=='战记模式'then main.func[i]()end end
                phase,age='options',0
            else
            -- 开局只持有前三个科技，固定前三项词条，实际跑过五关验证逐关累计。
            RogueAffixes.draw=function()return {'gravity','poor_visibility_3','immortal'}end
            local d=WarChronicleTech.data()
            assert(WarChronicleTech.purchase('n26'),'不死半伤节点前置')
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH35=true}
            lstg.var.player_name,lstg.var.rep_player='reimu_player','Reimu'
            report.before_clears=d.clears
            assert(RogueTen.start('affixed',filters));phase,age='battle',0
            end
        elseif phase=='options'and age==45 then
            for _,o in ObjList(GROUP.GHOST)do if o.class==player_system_select then prepare=o end end
            assert(prepare and prepare.fixed_player and prepare.pos1==1,'战记未固定灵梦')
            prepare:addpos1(1);assert(prepare.pos1==1,'固定机体仍能切换')
            pool.expand(prepare)
            for i,e in ipairs(pool.entries(prepare))do if e.key=='disable_tech'then pool.toggle(prepare,i)end end
            assert(prepare.pool_options.rules.disable_tech,'停用科技选项无效')
            report.fixed_reimu=true
        elseif phase=='options'and age==75 then
            cur_setting.desktopPortrait=true;orientation.otherfunction();phase,age='portrait-options',0
        elseif phase=='portrait-options'and (age==30 or age==45) then
            -- 使用竖屏实际登记的触点命中区域，而非直接调用开关函数。
            local x,y=270+605-715,AndroidPortrait.playerOptionsY()+130-270
            AndroidPortrait.touch(712,x,y,'began');AndroidPortrait.dispatch()
            AndroidPortrait.touch(712,x,y,'ended');AndroidPortrait.dispatch()
            assert(prepare.pool_options.rules.disable_tech==(age==45),'竖屏高级选项点击无效')
            report.portrait_options=true
        elseif phase=='portrait-options'and age==75 then
            prepare:fresh('roguelike2')
            assert(not prepare.fixed_player and prepare.pos1==4,'原挑战模式丢失机体选择')
            prepare:addpos1(-1);assert(prepare.pos1==3,'其他模式不能选择机体')
            prepare:fresh('rogue_affixed')
            assert(prepare.pos1==1 and prepare.pool_options.rules.disable_tech,'战记筛选未记住')
            prepare.pool_options.stages={TH35=true}
            RogueAffixes.draw=function()return {'gravity'}end
            prepare:yes()
            assert(scoredata.player_select==4,'战记覆盖了其他模式记住的机体')
            phase,age='unboosted',0
        elseif phase=='unboosted'then
            local run=lstg.var.rogue_run;local s=run and run.affixes
            if s and s.active then
                assert(lstg.var.player_name=='reimu_player' and lstg.var.rep_player=='Reimu','实际开局不是灵梦')
                assert(run.filters.rules.disable_tech and run.tech.effects.life==1,'停用科技破坏存档快照')
                assert(run.extra_lives==0 and RogueAffixes.gravityRate==-1,'停用后仍应用科技效果')
                report.ui_only,report.unboosted_battle=true,true;finish();return true
            end
        elseif phase=='battle'then
            local run=lstg.var.rogue_run;local s=run and run.affixes
            if s and s.active then
                assert(run.extra_lives>=1 and run.enhanced==false,'初始残机科技或强化开关错误')
                assert(RogueAffixes.gravityRate==-.5 and RogueAffixes.immortalDamage==.5,'科技没应用')
                assert(RogueAffixes.poor_visibility==3,'未点亮的视野科技意外生效')
                if s.combatAge==160 then
                    local masks=assert(RogueAffixes.effects.blind).masks
                    assert(#masks==10 and masks[1].age==9,'视野拖影未按10帧回收')
                    local tested=0
                    for group=0,15 do for _,b in ObjList(group)do if RogueAffixes.isBoss(b)and b.is_combat then
                        b.protect=false;b.dmg_factor=1;b.DMG_factor=1;b.astral_dmg_factor=1
                        local hp=b.hp;boss.take_damage(b,20)
                        assert(b.hp<hp,'不死半伤科技不能伤害实际Boss');tested=tested+1
                    end end end
                    assert(tested>0,'实际Boss枚举为空');report.damage=true
                elseif s.combatAge>=240 then
                    for group=0,15 do for _,b in ObjList(group)do if RogueAffixes.isBoss(b)then b.hp=0 end end end
                end
                if run.completed>=5 then
                    local d=WarChronicleTech.data()
                    assert(d.clears==report.before_clears+run.completed,'实际过关未累计科技进度')
                    local clears,spent,serial=d.clears,d.spent,d.serial
                    SaveScoreData();InitScoreData();local loaded=WarChronicleTech.data()
                    assert(loaded.clears==clears and loaded.spent==spent and loaded.serial==serial and loaded.nodes.n26,'科技存档重载不一致')
                    report.points=WarChronicleTech.points()
                    report.clears=run.completed;finish();return true
                end
            end
        end
        assert(age<12000,'科技原生专项超时：'..phase)
        return result
    end
    function RenderFunc()
        render()
        if phase=='tree'and age==60 then Snapshot('snapshot/tech-initial.png')end
        if uiOnly and phase=='tree'and age==84 then Snapshot('snapshot/tech-available.png')end
        if phase=='tree'and age==90 then Snapshot(uiOnly and 'snapshot/tech-detail.png'or 'snapshot/tech-overview.png')end
        if uiOnly and phase=='tree'and age==100 then Snapshot('snapshot/tech-overview.png')end
        if phase=='portrait'and age==90 then Snapshot('snapshot/tech-portrait.png')end
        if phase=='options'and age==60 then Snapshot('snapshot/war-options-landscape.png')end
        if phase=='portrait-options'and age==60 then Snapshot('snapshot/war-options-portrait.png')end
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if phase=='battle'and run and run.current==1 and s and s.active and s.combatAge==170 then Snapshot('snapshot/tech-visibility-battle.png')end
    end
end
return T
