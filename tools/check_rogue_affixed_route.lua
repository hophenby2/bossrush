-- 复用正式注册与关卡协程，验证38张路线、演出先后和独立菜单状态。
local f=assert(io.open('tools/check_roguelike.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('local bossFilters=R.defaultFilters',1,true))-1)
setup=setup:gsub('New=function%(class,cards%)','New=function(class,cards,...)')
setup=setup:gsub('if cards then','if type(cards)=="table" and cards[1] then')
setup=setup:gsub('elseif class.init then class.init%(obj%);','elseif class.init then class.init(obj,cards,...);')
local checks=[=[
local A=RogueAffixes
local option=stage.Option
function stage:Option()
    option(self)
    lstg.var.upgrades={players={{bombs=3,bomb_fraction=0,blue=10000},{bombs=3,bomb_fraction=0,blue=10000}}}
end
A.prepare=function()end -- 资源与实际绘制由Le04展示专项覆盖。
A.effects.frame=function()end -- 路线夹具不执行弹幕和画面，效果由专项及原生场景验证。
RogueBossHUD.updateHeaders=function() end -- 此夹具没有原生字体对象；画面另作实际运行检查。
GameDrops.clearPending=function() end
GameQuiz={TIME=120,clearSelection=function() end}
item={init=function(o,x,y,style) o.group,o.x,o.y,o.style=4,x,y,style end}
item.DropsEnabled=function()return false end;GROUP.ITEM,GROUP.ITEM2=4,11
ObjList=function()return function()end end -- 此夹具只跟踪Boss寿命，道具与提示枚举由独立检查覆盖。
local itemFile=assert(io.open('THlib/item/item.lua','rb'));local itemSource=itemFile:read('*a');itemFile:close()
local gate=itemSource:sub((assert(itemSource:find('local discarded_pickup = Class',1,true))))
gate=gate:sub(1,assert(gate:find('\nInclude(',1,true))-1)
assert(loadstring(gate))() -- 使用正式New拦截器，普通实物掉落在随机模式中默认关闭。
local filters=R.defaultFilters('affixed')
check(not filters.rules.enhanced and not filters.stages.TH42,'默认无强化且排除Like Dreamer')
check(not filters.rules.disable_tech,'科技树强化默认启用')
check(not filters.rules.disable_tags and not R.copyFilters({rules={}},'affixed').rules.disable_tags,'旧设置与默认设置保持词条启用')
local function keys(cards) local t={};for _,c in ipairs(cards)do t[#t+1]=c.key end;return table.concat(t,',') end
for seed=1,25 do
    check(keys(R.drawStages(seed,filters))==keys(R.drawStages(seed,R.copyFilters(filters,'staged'))),'与挑战模式抽卡完全一致')
end
local menu=dofile('THlib/UI/rogue_pool.lua');ext.mouse={isPress=function()return false end}
for variant,mode in pairs({single='roguelike',staged='roguelike2',affixed='rogue_affixed'})do
    check(R.defaultFilters(variant).rules.auto_bomb and R.copyFilters({rules={}},variant).rules.auto_bomb,'自动雷默认启用，缺省选项沿用默认')
    local o={};menu.fresh(o,mode)
    local index
    for i,entry in ipairs(menu.entries(o))do if entry.key=='auto_bomb' then index=i end end
    menu.toggle(o,assert(index))
    check(not R.savedFilters(variant).rules.auto_bomb,'高级选项关闭自动雷并独立保存')
    menu.fresh(o,mode);check(not o.pool_options.rules.auto_bomb,'再次打开准备界面记住关闭状态')
    menu.toggle(o,index)
end
local view={};menu.fresh(view,'rogue_affixed')
check(view.pool_variant=='affixed' and view.pool_status.valid,'菜单新模式可进入')
local techIndex
for i,entry in ipairs(menu.entries(view)) do
    check(entry.key~='enhanced' and entry.key~='TH42','战记高级选项没有常规强化与Like Dreamer')
    if entry.key=='disable_tech' then techIndex=i end
end
menu.toggle(view,assert(techIndex))
check(R.savedFilters('affixed').rules.disable_tech and not R.savedFilters('staged').rules.disable_tech,'停用科技选项独立保存')
menu.toggle(view,techIndex)
check(not R.savedFilters('affixed').rules.disable_tech,'可重新启用科技强化')
local tagIndex
for i,entry in ipairs(menu.entries(view))do if entry.key=='disable_tags' then tagIndex=i end end
menu.toggle(view,assert(tagIndex))
check(R.savedFilters('affixed').rules.disable_tags and not R.savedFilters('staged').rules.disable_tags,'禁用tag选项独立保存')
menu.fresh(view,'rogue_affixed');check(view.pool_options.rules.disable_tags,'重新进入准备界面保留禁用tag')
menu.toggle(view,tagIndex)
do
    local oldKey,oldLast,oldMenu,oldSetting,oldMouse,oldBounds=KEY,GetLastKey,_G.menu,setting,ext.mouse,sp.math.PointBoundCheck
    KEY={ENTER=13,Z=90,F1=112,F12=123,UP=38,DOWN=40,LEFT=37,RIGHT=39};setting={keys={shoot=90}}
    ext.mouse={x=-100,y=-100,_wheel=0,isPress=function()return false end}
    sp.math.PointBoundCheck=function()return false end
    local key=0;GetLastKey=function()return key end
    _G.menu=setmetatable({},{__index=function(_,name)
        local keys={keyUp=KEY.UP,keyDown=KEY.DOWN,keyLeft=KEY.LEFT,keyRight=KEY.RIGHT}
        return function()return keys[name]~=nil and key==keys[name]end
    end})
    for _,mode in ipairs({'roguelike','roguelike2','rogue_affixed'})do
        local confirmed=0;local o={fixed_player=true,timer=0,yes=function()confirmed=confirmed+1 end}
        menu.fresh(o,mode)
        check(o.pool_focus~=1,'键盘初始焦点不能落在高级选项标题')
        key=KEY.F1;menu.frame(o);check(not o.pool_expanded,'F1不再开合高级选项')
        key=KEY.F12;menu.frame(o)
        check(o.pool_expanded and o.pool_focus==2 and confirmed==0,'F12展开后直接选中红魔乡，不触发确认')
        local options=menu.entries(o)
        check(options[1].key=='TH32','展开首项不是红魔乡')
        local firstState=o.pool_options.stages.TH32
        key=KEY.Z;menu.frame(o);check(o.pool_options.stages.TH32~=firstState and confirmed==0,'展开后Z应切换红魔乡')
        menu.toggle(o,1)
        o.pool_focus=#options+2;menu.frame(o);check(confirmed==1,'Z在开始按钮确认开始')
        local index,entry
        for i,row in ipairs(menu.entries(o))do if row.key=='auto_bomb' then index,entry=i,row end end
        local before=o.pool_options.rules.auto_bomb;o.pool_focus=assert(index)+1
        menu.frame(o);check(o.pool_options.rules.auto_bomb~=before,'Z确认切换当前高级选项')
        menu.toggle(o,index)
        key=KEY.F12;menu.frame(o);check(not o.pool_expanded and o.pool_focus==2 and confirmed==1,'F12关闭后移到开始按钮')
        key=KEY.Z;menu.frame(o);check(not o.pool_expanded and confirmed==2,'折叠时Z仍确认开始')
        key=KEY.F12;menu.frame(o)
        local function focusKey()
            local row=menu.entries(o)[o.pool_focus-1];return row and row.key
        end
        local function arrow(code,wanted)
            key=code;menu.frame(o);check(focusKey()==wanted,'四方向焦点没有按可见行列移动：'..mode..':'..tostring(wanted))
        end
        check(focusKey()=='TH32','再次展开没有选中红魔乡')
        arrow(KEY.RIGHT,'TH34');arrow(KEY.DOWN,'TH38')
        arrow(KEY.RIGHT,'TH41');arrow(KEY.DOWN,mode=='roguelike'and'TH42'or'TH44');arrow(KEY.UP,'TH41')
        arrow(KEY.LEFT,'TH38');arrow(KEY.UP,'TH34')
        arrow(KEY.DOWN,'TH38');arrow(KEY.DOWN,'TH39');arrow(KEY.LEFT,'TH37');arrow(KEY.RIGHT,'TH39')
        arrow(KEY.UP,'TH38');arrow(KEY.RIGHT,'TH41');arrow(KEY.RIGHT,'TH43')
        local qixia=menu.entries(o)[o.pool_focus-1]
        check(qixia.x==823 and qixia.y==354,'栖霞园没有放到祈华梦右侧那格')
        local works={};for _,row in ipairs(menu.entries(o))do if row.group=='stages'then works[row.key]=true end end
        for _,code in ipairs({'TH44','TH45','TH46','TH47','TH48','TH49'})do check(works[code],'新增六作没有进入高级筛选：'..code)end
        o.pool_focus=2
        for _=1,#options+3 do
            key=KEY.UP;menu.frame(o);check(o.pool_focus~=1,'上键进入了高级选项标题')
        end
        local first=mode=='rogue_affixed' and 'disable_tech' or mode=='roguelike2' and 'enhanced' or 'nonspell'
        for i,row in ipairs(menu.entries(o))do if row.key==first then o.pool_focus=i+1 end end
        o.pool_nav_x=nil
        if mode=='rogue_affixed' then
            arrow(KEY.RIGHT,'survival');arrow(KEY.DOWN,'disable_tags');arrow(KEY.LEFT,'auto_bomb');arrow(KEY.UP,'disable_tech')
        elseif mode=='roguelike2' then
            arrow(KEY.RIGHT,'survival');arrow(KEY.DOWN,'auto_bomb');arrow(KEY.UP,'survival')
        else
            arrow(KEY.RIGHT,'spell');arrow(KEY.DOWN,'enhanced');arrow(KEY.DOWN,'auto_bomb');arrow(KEY.UP,'enhanced')
        end
        o.fixed_player=false;local changes=0;o.addpos1=function(_,n)changes=changes+n end
        arrow(KEY.LEFT,mode=='roguelike' and 'survival' or mode=='roguelike2' and 'enhanced' or 'disable_tech')
        check(changes==0,'高级选项的左右键错误地切换机体')
        o.pool_focus=0;key=KEY.RIGHT;menu.frame(o);check(changes==1,'选人焦点的左右键没有保留机体选择')
        key=KEY.DOWN;menu.frame(o);check(o.pool_focus==2,'选人向下应进入红魔乡，不经过标题')
        o.fixed_player=true
        sp.math.PointBoundCheck=function(x,y,l,r,b,t)return x>=l and x<=r and y>=b and y<=t end
        local down=false;ext.mouse.isPress=function()return down end
        ext.mouse.x,ext.mouse.y=600,440;down=true;key=0;menu.frame(o)
        check(not o.pool_expanded and o.pool_focus==1,'鼠标/触屏不能点标题关闭并获得标题焦点')
        down=false;menu.frame(o);down=true;menu.frame(o)
        check(o.pool_expanded and o.pool_focus==1,'鼠标/触屏不能点标题展开')
        down=false;key=KEY.UP;menu.frame(o);check(o.pool_focus==2,'标题点击后上键没有跳到作品区')
        ext.mouse.x,ext.mouse.y=-100,-100;ext.mouse.isPress=function()return false end
        sp.math.PointBoundCheck=function()return false end
    end
    KEY,GetLastKey,_G.menu,setting,ext.mouse,sp.math.PointBoundCheck=oldKey,oldLast,oldMenu,oldSetting,oldMouse,oldBounds
end
local workIndex
for i,entry in ipairs(menu.entries(view))do if entry.group=='stages' and entry.key=='TH31' then workIndex=i end end
menu.toggle(view,assert(workIndex))
check(not R.savedFilters('affixed').stages.TH31 and R.savedFilters('staged').stages.TH31,'筛选与原挑战模式独立')
filters.stages={TH31=true}
local seed
for candidate=1,100 do
    for i=30,38 do for _,id in ipairs(A.draw(candidate,i,6)) do
        if A.terms[id].kind=='calamity' then seed=candidate;break end
    end;if seed then break end end
    if seed then break end
end
lstg.var={ran_seed=assert(seed)-1,player_name='marisa_player',rep_player='Marisa'};lstg.tmpvar={}
local phases,lifeDrops={},{}
local create=New
New=function(class,...)
    local cards=...
    local run=lstg.var.rogue_run
    if type(cards)=='table' and cards[1] then
        check(run.affixes and run.affixes.active,'Boss只在词条演出结束后创建')
        check(run.affixes.age>=run.affixes.duration-1,'完整等待词条入场、停留和退场')
        check(run.card_title and run.card_title.preview and run.card_title.age==0,'Boss创建前应已预告卡名，飞行时钟尚未开始')
        check(not run.stage_banner and #(run.banner_queue or {})==0,'阶段报幕应在词条期间播完，Boss入场不能再播一次')
        phases[run.current]=phases[run.current] or {rows=run.affixes.rows,calamity=run.affixes.calamity}
    end
    local o=create(class,...)
    if o.style==7 then
        check(IsValid(o) and o.native_pickup,'灾厄残机不被普通道具禁用开关删除')
        lifeDrops[#lifeDrops+1]=o
    end
    return o
end
check(R.start('affixed',filters),'可以开始挑战模式2')
check(lstg.var.player_name=='reimu_player' and lstg.var.rep_player=='Reimu','战记开局固定项目原生灵梦')
local scene=stage.next_stage;stage.next_stage=nil;stage.current_stage=scene;scene.timer=0;scene:init()
local run=lstg.var.rogue_run
check(run.mode=='affixed' and not run.enhanced and run.extra_lives==0,'独立模式状态且关闭成长')
check(scene.AllowMissCount==2 and R.missLimit(run)==3,'初始2残，不含当前自机，第三次Miss才结束')
ui={}
local banners={}
for _=1,16000 do
    if not RogueEncounter.preloadFrame() then
        task.Do(scene);scene:frame();scene.timer=scene.timer+1
    end
    if run.affixes and not run.affixes.active then
        check(run.card_title and run.card_title.preview and run.card_title.age==0,'词条期间未显示卡名预告或提前飞走')
        if run.affixes.age==1 then
            local number,left=1,run.current
            while left>R.STAGE_COUNTS[number] do left=left-R.STAGE_COUNTS[number];number=number+1 end
            local text=left==1 and 'Stage '..number or left==R.STAGE_COUNTS[number] and 'Final Spell !' or nil
            check((run.stage_banner and run.stage_banner.text)==text,'首末张报幕必须与词条同时开始，普通张不报幕')
            if text then
                check(run.stage_banner.stage==number and run.stage_banner.age==1,'提前报幕后面数或动画时钟错误')
                banners[#banners+1]=text
            end
        end
    end
    for _,row in ipairs(spawned)do if row.obj._live then
        row.obj.life=row.obj.life-1;if row.obj.life<=0 then row.obj._live=false end
    end end
    if run.endless_choice then run.endless_choice.answer=1 end
    if stage.next_stage then break end
end
check(run.completed==38 and run.won and run.finished,'真实协程完成38张并正常结算')
check(#banners==12,'六面首末张都在词条期间报幕')
local disasters,perfectRewards=0,0
for i=1,38 do
    local p=assert(phases[i]);if p.calamity then disasters=disasters+1 end
    for _,id in ipairs(p.rows)do if id=='extend' then perfectRewards=perfectRewards+1 end end
    local good,bad,calamity=0,0,0
    for _,id in ipairs(p.rows)do local kind=A.terms[id].kind
        if kind=='positive' then good=good+1 elseif kind=='negative' then bad=bad+1 else calamity=calamity+1 end
    end
    local number,left=1,i
    while left>R.STAGE_COUNTS[number]do left=left-R.STAGE_COUNTS[number];number=number+1 end
    local limits={{1,2},{2,2},{2,3},{3,3},{3,4},{4,4}}
    check(#p.rows>=limits[number][1] and #p.rows<=limits[number][2],'各面实际演出数量匹配新规则')
    local expected=A.draw(run.seed,i,number,run.cards[i])
    check(table.concat(p.rows,',')==table.concat(expected,','),'实际路线按本面的新概率抽取词条')
    check(good<=1 and calamity<=(number==6 and 2 or 1),'正面替换及六面双灾厄不超数量')
end
check(disasters>0 and #lifeDrops==disasters+perfectRewards,'灾厄与NMNB奖励分别掉落，能够叠加')
check(G.factor()==1 and A.bulletRate==1 and A.powerRate==1 and not A.immortal,'结算清理阶段倍率且没有成长累计')
stage.current_stage=stage.next_stage;stage.next_stage=nil;stage.current_stage:init()
check(scoredata.rogue_affixed.played==1 and scoredata.rogue_affixed.cleared==1 and not scoredata.rogue2,'结算记录独立保存')
for _,answer in ipairs({2})do
    stage.current_stage=stage.stages.menu;lstg.var={ran_seed=seed-1,player_name='reimu_player'};lstg.tmpvar={}
    check(R.start('affixed',filters),'通关后可再开本模式')
    scene=stage.next_stage;stage.next_stage=nil;stage.current_stage=scene;scene.timer=0;task.Clear(scene);scene:init()
    run=lstg.var.rogue_run
    check(run.extend_unlocked,'本模式通关记录解锁extend选择')
    local observed
    for _=1,18000 do
        if not RogueEncounter.preloadFrame() then task.Do(scene);scene:frame();scene.timer=scene.timer+1 end
        for _,row in ipairs(spawned)do if row.obj._live then row.obj.life=row.obj.life-1;if row.obj.life<=0 then row.obj._live=false end end end
        if run.endless_choice then run.endless_choice.answer=answer end
        if run.current>=42 and run.affixes and run.affixes.active then
            observed=true
            local good,bad,calamity=0,0,0
            for _,id in ipairs(run.affixes.rows)do
                local kind=A.terms[id].kind
                if kind=='positive' then good=good+1 elseif kind=='negative' then bad=bad+1 else calamity=calamity+1 end
            end
            check(good==0 and bad+calamity==4 and calamity<=1,'无尽与extend均为四条，负面替换灾厄不额外增行')
            for _,entry in ipairs(run.overtime_cards)do
                check(entry.spell and (entry.stage==6 or entry.difficulty=='extra'),'无尽仅六面符卡，extend可包含EX/PH')
            end
            check(R.progressLabel(run)=='∞+#4','无尽显示与原挑战模式一致')
            check(G.factor()==1 and not run.enhanced,'无尽也不自然强化')
            lstg.var.dead=R.missLimit(run);scene:frame();break
        end
    end
    check(observed and run.finished and run.won,'通关后无尽死亡仍按胜利结算')
    check(A.bulletRate==1 and A.hpRate==1 and not A.slippery and not A.immortal,'无尽结算清理全部词条')
end
print('挑战模式2路线检查通过：'..total..'项；38阶段，灾厄奖励'..disasters..'个')
]=]
assert(loadstring(setup..checks))()
