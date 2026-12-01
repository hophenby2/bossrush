-- 挑战模式2：词条使用独立随机源，每张卡重新抽取，状态随本局保存。
local Titles=dofile('mod/rogue_titles.lua')
local A={INTERVAL=30,FADE_IN=12,HOLD=60,FADE_OUT=24,bulletRate=1,playerRate=1,powerRate=1,hpRate=1}
A.terms={
    bullet_slow={text='子弹减速',kind='positive',axis='bullet',field='bulletRate',rate=.8},
    player_fast={text='自机加速',kind='positive',axis='player',field='playerRate',rate=1.2},
    hp_less={text='敌方血量减少',kind='positive',axis='hp',field='hpRate',rate=.8},
    power_more={text='自机火力增加',kind='positive',axis='power',field='powerRate',rate=1.2},
    bullet_fast={text='子弹加速',kind='negative',axis='bullet',field='bulletRate',rate=1.2},
    player_slow={text='自机减速',kind='negative',axis='player',field='playerRate',rate=.8},
    hp_more={text='敌方血量增加',kind='negative',axis='hp',field='hpRate',rate=1.2},
    power_less={text='自机火力减少',kind='negative',axis='power',field='powerRate',rate=.8},
    laser_array={text='激光阵',kind='negative'},
    poor_visibility={text='视野不良',kind='negative'},
    gravity={text='高重力',kind='negative',axis='gravity',field='gravityRate',rate=-.15},
    antigravity={text='反重力',kind='negative',axis='gravity',field='gravityRate',rate=.1},
    extend={text='extend',kind='positive'},
    bomb_seal={text='bomb封印',kind='negative'},
    delay_barrier={text='延迟结界',kind='negative'},
    black_bullets={text='黑化病',kind='negative'},
    fast_only={text='速度限制【高速】',kind='negative',axis='focus',field='focus',rate=false},
    slow_only={text='速度限制【低速】',kind='negative',axis='focus',field='focus',rate=true},
    high_fire_1={text='高火力 lv1',kind='negative',axis='missCost',field='missCost',rate=2},
    high_fire_2={text='高火力 lv2',kind='negative',axis='missCost',field='missCost',rate=3},
    high_fire_3={text='高火力 lv3',kind='negative',axis='missCost',field='missCost',rate=4},
    high_fire_4={text='高火力 lv4',kind='negative',axis='missCost',field='missCost',rate=5},
    oil_leak={text='漏油',kind='negative'},
    slippery={text='注意打滑',kind='calamity'},
    immortal={text='不死',kind='calamity'},
    reverse_x={text='左右反转',kind='calamity',axis='reverse',field='reverse',rate='x'},
    reverse_y={text='上下反转',kind='calamity',axis='reverse',field='reverse',rate='y'},
    reverse_xy={text='完全反转',kind='calamity',axis='reverse',field='reverse',rate='xy'},
    giant_bullets={text='大玉之灾',kind='calamity'},
}
local positive={'bullet_slow','player_fast','hp_less','power_more','extend'}
local negative={'bullet_fast','player_slow','hp_more','power_less','laser_array','poor_visibility',
    'gravity','antigravity','bomb_seal','delay_barrier','black_bullets','fast_only','slow_only',
    'high_fire_1','high_fire_2','high_fire_3','high_fire_4','oil_leak'}
local calamities={'slippery','immortal','reverse_x','reverse_y','reverse_xy','giant_bullets'}
local Effects=dofile('mod/rogue_affix_effects.lua')(A)
A.effects=Effects
local naturalBlind={[352]=true,[466]=true,[467]=true,[468]=true,[469]=true}
function A.hasNightblind(entry)
    return entry and (entry.nightblind or entry.level==29 and naturalBlind[entry.cardId]) or false
end
local colors={positive={110,235,145},negative={255,225,90},calamity={255,65,80}}
function A.enabled(run)
    run=run or lstg.var.rogue_run
    return run and run.mode=='affixed' and not run.finished
end
function A.counts(number,gen)
    if number==1 then return 1,0,false end
    if number==2 then return 1,gen:Int(1,2)==1 and 1 or 0,false end
    if number==3 then return 1,1,false end
    if number==4 then return 1,gen:Int(1,2)==1 and 2 or 1,false end
    if number==5 then return 1,2,false end
    if number==6 then return 0,2,gen:Int(1,10)==1 end
    return 0,3,gen:Int(1,4)==1
end
function A.draw(seed,index,number,entry)
    local gen=Rand();gen:Seed((seed+index*524287+7919)%2147483647)
    local good,bad,disaster=A.counts(number,gen)
    local rows,axes={},{}
    local function take(pool,n)
        for _=1,n do
            local available={}
            for _,id in ipairs(pool) do
                local t=A.terms[id]
                if not axes[t.axis or id] and not (id=='poor_visibility' and A.hasNightblind(entry)) then available[#available+1]=id end
            end
            local id=assert(available[gen:Int(1,#available)])
            rows[#rows+1]=id;axes[A.terms[id].axis or id]=true
        end
    end
    take(positive,good);take(negative,bad)
    if disaster then take(calamities,1) end
    return rows
end
function A.reset()
    A.bulletRate,A.playerRate,A.powerRate,A.hpRate=1,1,1,1
    A.slippery,A.immortal=false,false
    A.laser_array,A.poor_visibility,A.extend,A.bomb_seal,A.delay_barrier,A.black_bullets=false,false,false,false,false,false
    A.gravityRate,A.reverse,A.focus,A.barrier=0,nil,nil,nil
    A.giant_bullets,A.oil_leak,A.missCost=false,false,1
    A.enginePositions=nil
end
function A.begin(run,number)
    Effects.clear()
    A.reset()
    if GameDrops and GameDrops.clearPending then GameDrops.clearPending() end
    -- 复用中央演出区域，只清掉上一张卡的显示对象；得分结算已由Boss系统完成。
    if GROUP.GHOST then for _,o in ObjList(GROUP.GHOST) do
        local c=o.class
        if c and (c==hinter_bonus or c==kill_timer or c==kill_timer2 or c==card_percent
                or c==hinter and (o.img=='hint.bonusfail' or o.img=='hint.getbonus')) then
            o.hide=true;object.RawDel(o)
        end
    end end
    local rows=A.draw(run.seed,run.current,number,run.encounter)
    run.affixes={rows=rows,age=0,active=false,calamity=false,combatAge=0,
        startMisses=lstg.var.dead or 0,startBombs=run.affix_bombs or 0}
    for _,id in ipairs(rows) do
        if A.terms[id].kind=='calamity' then run.affixes.calamity=true end
    end
    run.affixes.duration=(#rows-1)*A.INTERVAL+A.FADE_IN+A.HOLD+A.FADE_OUT
    return run.affixes.duration
end
function A.syncLives(run)
    stage.current_stage.AllowMissCount=9+(run.extra_lives or 0)-(run.affix_life_penalty or 0)
end
function A.activate(run)
    A.reset()
    local s=run and run.affixes
    if not A.enabled(run) or not s then return end
    A.syncLives(run)
    s.active=true
    for _,id in ipairs(s.rows) do
        local t=A.terms[id]
        if t.field then A[t.field]=t.rate else A[id]=true end
    end
    A.barrier=A.delay_barrier and s.barrier or nil
end
function A.clear(run)
    Effects.clear()
    A.reset()
    if run then run.affixes=nil end
    if player and IsValid(player) then player._affix_slide=nil end
end
function A.frame(run)
    if not A.enabled(run) then Effects.clear();A.reset();return end
    local s=run.affixes
    if s and not s.active then
        s.age=s.age+1
        if player and IsValid(player) then player.protect=math.max(player.protect or 0,120) end
    elseif s then
        -- 续玩恢复后重新绑定本阶段倍率，模块本身不保存跨局状态。
        A.activate(run)
        s.combatAge=(s.combatAge or 0)+1
        Effects.frame(run,s)
        A.barrier=A.delay_barrier and s.barrier or nil
    end
end
function A.inputKey(key,value)
    if key=='slow' and A.focus~=nil then return A.focus end
    if key=='spell' and A.bomb_seal then return false end
    return value
end
function A.bombUsed()
    local run=lstg.var.rogue_run
    if A.enabled(run) and run.affixes then run.affix_bombs=(run.affix_bombs or 0)+1 end
end
function A.lifeRewards(run)
    local s=run.affixes;if not s then return 0 end
    local perfect=A.extend and (lstg.var.dead or 0)==s.startMisses
        and (run.affix_bombs or 0)==s.startBombs and not (player and player.__deathbomb_pending)
    return (s.calamity and 1 or 0)+(perfect and 1 or 0)
end
function A.touchDelta(dx,dy)
    local x=A.reverse=='x' or A.reverse=='xy'
    local y=A.reverse=='y' or A.reverse=='xy'
    return dx*A.playerRate*(x and -1 or 1),dy*A.playerRate*(y and -1 or 1)
end
function A.playerMotion(p,dx,dy)
    -- 触控灵敏度在输入目标生成时已缩放；录像中的目标也已经包含该倍率。
    if not p._touch_movement_used then dx,dy=A.touchDelta(dx,dy) end
    local death=p.death or 0
    local controlled=not p.lock and not p.dialog and not p.hide and (death<50 or death>90) and not p.time_stop
    local gravity=controlled and (A.gravityRate or 0) or 0
    if not A.slippery or p.lock or p.dialog or (p.death or 0)>0 then
        p._affix_slide=nil;return dx,dy+gravity
    end
    local s=p._affix_slide or {x=0,y=0};p._affix_slide=s
    s.x,s.y=s.x*.8+dx*.2,s.y*.8+dy*.2
    if math.abs(s.x)<.001 then s.x=0 end
    if math.abs(s.y)<.001 then s.y=0 end
    return s.x,s.y+gravity
end
function A.isBoss(o)
    return o and (o.IsBoss or o._bosssys or o.asl and o.asl.kind=='boss')
end
function A.invulnerable(o) return A.immortal and A.isBoss(o) end
function A.isLaser(o)
    return o and (o.IsLaser or o.group==GROUP.LASER or o.kind=='laser'
        or o.kind=='beam' or o.kind=='curve' or o.mode=='laser' or o.mode=='ray' or o.mode=='bend'
        or o.asl and (o.asl.kind=='beam' or o.asl.kind=='curve')
        or o.mhj and (o.mhj.kind=='laser' or o.mhj.kind=='beam' or o.mhj.kind=='curve'))
end
function A.motionRate(o,x,y,isLaser)
    local friendly=o and (o.group==GROUP.PLAYER_BULLET or o.controller and o.controller.friendly)
    local rate=friendly and 1 or A.bulletRate
    local b=A.barrier
    if b and not (isLaser or A.isLaser(o)) then
        x,y=x or o.x,y or o.y
        if math.abs(x-b.x)<=b.half and math.abs(y-b.y)<=b.half then rate=rate*.5 end
    end
    return rate
end
-- 旧作、祈华梦和栖霞园的普通弹使用引擎速度积分；只补最终位移，
-- 不改vx/ax和事件参数，后续SetV、反弹、加速度仍使用原始数值。
function A.beforeObjects()
    if A.bulletRate==1 and not A.barrier then return end
    local rows={};A.enginePositions=rows
    for _,group in ipairs({GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.INDES,GROUP.LASER,GROUP.PLAYER_BULLET}) do
        if group then for _,o in ObjList(group) do
            if o.vx~=0 or o.vy~=0 or o.ax~=0 or o.ay~=0 then rows[o]={o.x,o.y} end
        end end
    end
end
function A.afterObjects()
    local rows=A.enginePositions;A.enginePositions=nil
    if not rows then return end
    local paused=GetCurrentSuperPause and GetCurrentSuperPause()>0
    for _,group in ipairs({GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.INDES,GROUP.LASER,GROUP.PLAYER_BULLET}) do
        if group then for _,o in ObjList(group) do
            local old=rows[o]
            -- 同帧出生的弹体也已参与引擎积分；冻结且位置未变的旧弹保持原地。
            if (o.vx~=0 or o.vy~=0) and not (paused and not o.nopause)
                and (not old or o.x~=old[1] or o.y~=old[2]) then
                local extra=A.motionRate(o,old and old[1],old and old[2])-1
                o.x,o.y=o.x+o.vx*extra,o.y+o.vy*extra
            end
        end end
    end
end
local lifeItem
function A.onMiss()
    local run=lstg.var.rogue_run
    if not A.enabled(run) or not (run.affixes and run.affixes.active) or A.missCost==1 then return end
    -- Miss统计仍只加一次；额外残机消耗独立累计，决死成功不会经过这里。
    run.affix_life_penalty=(run.affix_life_penalty or 0)+A.missCost-1
    A.syncLives(run)
end
function A.addLife(run)
    if not A.enabled(run) then return end
    run.extra_lives=(run.extra_lives or 0)+1
    A.syncLives(run)
end
function A.awardLife(run,x)
    if not lifeItem then
        lifeItem=Class(item,{
            init=function(o,x,y)
                item.init(o,x,y,7)
                o.native_pickup=true -- 保留灾厄奖励，不受宿主关闭普通实物掉落的开关影响。
            end,
            collect=function(o)
                if o._affix_collected then return end
                o._affix_collected=true;A.addLife(lstg.var.rogue_run);PlaySound('extend',.5)
            end,
        },true) -- 首次灾厄通关时才建立，须立即整理六个引擎回调。
    end
    New(lifeItem,x or 0,80)
end
function A.beginWorld() return Effects.beginWorld() end
function A.endWorld(s) Effects.endWorld(s) end
function A.beforeDraw() Effects.beforeDraw() end
function A.afterDraw() Effects.afterDraw() end
function A.layout(s)
    local rows={};local gap=58
    local fade=math.max(0,math.min(1,(s.duration-s.age)/A.FADE_OUT))
    for i,id in ipairs(s.rows) do
        local t=A.terms[id]
        local alpha=255*math.min(fade,math.max(0,math.min(1,(s.age-(i-1)*A.INTERVAL)/A.FADE_IN)))
        rows[#rows+1]={text=t.text,color=colors[t.kind],alpha=alpha,x=screen.width/2,
            y=screen.height/2+(#s.rows+1-2*i)*gap/2,
            size=math.min(1.8,(screen.width-48)/math.max(1,Titles.textWidth(t.text)))}
    end
    return rows
end
function A.render(run)
    local s=A.enabled(run) and run.affixes
    if not s or s.active then return end
    Titles.canvas(function()
        for _,r in ipairs(A.layout(s)) do
            ui:RenderText('title',r.text,r.x,r.y,r.size,Color(r.alpha,unpack(r.color)),'centerpoint')
        end
    end)
end
RogueAffixes=A
return A
