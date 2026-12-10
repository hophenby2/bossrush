-- 挑战模式2：词条使用独立随机源，每张卡重新抽取，状态随本局保存。
local Tags=dofile('mod/rogue_tag_le04.lua')
local A={INTERVAL=Tags.INTERVAL,bulletRate=1,playerRate=1,powerRate=1,hpRate=1}
local Tech=WarChronicleTech or dofile('mod/war_chronicle_tech.lua')
A.le04=dofile('mod/rogue_le04_effects.lua')
A.terms={
    bullet_slow={text='慢枪手',kind='positive',axis='bullet',field='bulletRate',rate=.8},
    player_fast={text='飞毛腿',kind='negative',axis='player',field='playerRate',rate=1.2},
    hp_less={text='装甲劣化',kind='positive',axis='hp',field='hpRate',rate=.8},
    power_more={text='精神抖擞',kind='positive',axis='power',field='powerRate',rate=1.2},
    bullet_fast={text='快枪手',kind='negative',axis='bullet',field='bulletRate',rate=1.2},
    player_slow={text='减速慢行',kind='negative',axis='player',field='playerRate',rate=.8},
    hp_more={text='装甲强化',kind='negative',axis='hp',field='hpRate',rate=1.2},
    power_less={text='精神萎靡',kind='negative',axis='power',field='powerRate',rate=.8},
    laser_array={text='激光阵 lv1',kind='negative',axis='laser',field='laser_array',rate=1},
    laser_array_2={text='激光阵 lv2',kind='negative',axis='laser',field='laser_array',rate=2},
    laser_array_3={text='激光阵 lv3',kind='negative',axis='laser',field='laser_array',rate=3},
    laser_array_4={text='激光阵 lv4',kind='negative',axis='laser',field='laser_array',rate=4},
    poor_visibility={text='视野不良 lv1',kind='negative',axis='visibility',field='poor_visibility',rate=1},
    poor_visibility_2={text='视野不良 lv2',kind='negative',axis='visibility',field='poor_visibility',rate=2},
    poor_visibility_3={text='视野不良 lv3',kind='negative',axis='visibility',field='poor_visibility',rate=3},
    gravity={text='高重力',kind='negative',axis='gravity',field='gravityRate',rate=-1},
    antigravity={text='反重力',kind='negative',axis='gravity',field='gravityRate',rate=.3},
    extend={text='extend',kind='positive'},
    bomb_seal={text='bomb封印',kind='calamity'},
    delay_barrier={text='延迟结界',kind='calamity'},
    black_bullets={text='黑化病',kind='negative',axis='bullet_tint'},
    white_bullets={text='白化病',kind='negative',axis='bullet_tint'},
    fast_only={text='速度限制【高速】',kind='negative',axis='focus',field='focus',rate=false},
    slow_only={text='速度限制【低速】',kind='negative',axis='focus',field='focus',rate=true},
    high_fire_1={text='一石二鸟',kind='negative',axis='missCost',field='missCost',rate=2},
    oil_leak={text='漏油',kind='negative'},
    slippery={text='小心地滑',kind='calamity'},
    immortal={text='不死',kind='calamity'},
    reverse_x={text='左右反转',kind='calamity',axis='reverse',field='reverse',rate='x'},
    reverse_y={text='上下反转',kind='calamity',axis='reverse',field='reverse',rate='y'},
    reverse_xy={text='完全反转',kind='calamity',axis='reverse',field='reverse',rate='xy'},
    giant_bullets={text='大玉之灾',kind='calamity'},
    chaos={text='混沌',kind='calamity'},
}
local positive={'bullet_slow','hp_less','power_more','extend'}
local negative={'bullet_fast','player_fast','player_slow','hp_more','power_less','laser_array','laser_array_2','laser_array_3','laser_array_4',
    'poor_visibility','poor_visibility_2','poor_visibility_3',
    'gravity','antigravity','black_bullets','white_bullets','fast_only','slow_only',
    'high_fire_1','oil_leak'}
local calamities={'slippery','immortal','reverse_x','reverse_y','reverse_xy','giant_bullets','chaos','bomb_seal','delay_barrier'}
local Effects=dofile('mod/rogue_affix_effects.lua')(A)
local Chaos=dofile('mod/rogue_chaos.lua')(A,Effects)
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
function A.counts(number,gen,context)
    if context and context.mode=='affixed' and context.round==2 then
        if context.special_round then return 0,3,1 end
        local replace=gen:Int(1,2)==1
        return 0,replace and 3 or 4,replace and 1 or 0
    end
    local good,bad,calamity=1,0,0
    if number==1 then bad=gen:Int(1,2)==1 and 1 or 0
    elseif number==2 then bad=1
    elseif number==3 then bad=gen:Int(1,2)==1 and 2 or 1
    elseif number==4 then bad=2
    elseif number==5 then bad=gen:Int(1,2)==1 and 3 or 2
    elseif number==6 then
        bad=3
        if gen:Int(1,10)==1 then bad,calamity=bad-1,1 end
    else
        good,bad=0,4
        if gen:Int(1,4)==1 then bad,calamity=bad-1,1 end
    end
    -- 每个正面独立判定一次：1%灾厄、25%负面、74%保留，互斥且不增加行数。
    local positives=good
    for _=1,positives do
        local result=gen:Int(1,100)
        if result==1 then good,calamity=good-1,calamity+1
        elseif result<=26 then good,bad=good-1,bad+1 end
    end
    return good,bad,calamity
end
function A.draw(seed,index,number,entry,context)
    local gen=Rand();gen:Seed((seed+index*524287+7919)%2147483647)
    local good,bad,calamity=A.counts(number,gen,context)
    local rows,axes={},{}
    local function take(pool,n)
        for _=1,n do
            local available,groups={},{}
            for _,id in ipairs(pool) do
                local t=A.terms[id]
                local axis=t.axis or id
                if not axes[axis] and not (t.axis=='visibility' and A.hasNightblind(entry))
                    and not(id=='immortal'and entry and entry.no_timeout)then
                    -- 等级/互斥变体共用一份权重；先选类型，再在类型内等概率选择。
                    local group=groups[axis]
                    if not group then group={};groups[axis]=group;available[#available+1]=group end
                    group[#group+1]=id
                end
            end
            local group=assert(available[gen:Int(1,#available)])
            local id=group[#group>1 and gen:Int(1,#group) or 1]
            rows[#rows+1]=id;axes[A.terms[id].axis or id]=true
        end
    end
    take(positive,good);take(negative,bad);take(calamities,calamity)
    return rows
end
function A.reset()
    A.bulletRate,A.playerRate,A.powerRate,A.hpRate=1,1,1,1
    A.slippery,A.immortal=false,false
    A.laser_array,A.poor_visibility,A.extend,A.bomb_seal,A.delay_barrier,A.black_bullets=false,false,false,false,false,false
    A.white_bullets=false
    A.gravityRate,A.reverse,A.focus,A.barrier=0,nil,nil,nil
    A.giant_bullets,A.oil_leak,A.missCost=false,false,1
    A.chaos=false
    A.bomb_unseal=false
    A.enginePositions=nil
    A.slideFriction=.05;A.oilRate=1;A.immortalDamage=0;A.barrierSpeedRate=.5
end
function A.begin(run,number,restoredRows)
    if NativeRogueAffixes then NativeRogueAffixes.clear()end
    Chaos.clear()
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
    -- 禁用时整局不抽取、不恢复词条；科技树和正常报幕仍沿原流程运行。
    local disabled=run.filters and run.filters.rules and run.filters.rules.disable_tags
    local rows=disabled and {} or restoredRows or A.draw(run.seed,run.current,number,run.encounter,run)
    run.affixes={rows=rows,age=0,active=false,calamity=false,combatAge=0,activeAge=0,tag_sound_index=0,
        startMisses=lstg.var.dead or 0,startBombs=run.affix_bombs or 0}
    for _,id in ipairs(rows) do
        if A.terms[id].kind=='calamity' then run.affixes.calamity=true end
    end
    run.affixes.duration=Tags.duration(#rows)
    A.apply(run)
    return run.affixes.duration
end
function A.syncLives(run)
    stage.current_stage.AllowMissCount=2+(run.extra_lives or 0)-(run.affix_life_penalty or 0)
end
function A.apply(run)
    A.reset()
    local s=run and run.affixes
    if not A.enabled(run) or not s then return end
    A.syncLives(run)
    s.effects_active=true
    for _,id in ipairs(s.rows) do
        local t=A.terms[id]
        if t.field then A[t.field]=t.rate else A[id]=true end
    end
    local t=Tech.effects(run)
    A.bomb_unseal=t.bomb_unseal~=nil
    if A.reverse and t['reverse_'..A.reverse..'_null'] then A.reverse=nil end
    A.powerRate=A.powerRate*(1+(t.power or 0))
    if t.gravity_half and A.gravityRate<0 then A.gravityRate=A.gravityRate*.5 end
    if t.antigravity_half and A.gravityRate>0 then A.gravityRate=A.gravityRate*.5 end
    if t.visibility_relief and A.poor_visibility then A.poor_visibility=math.max(0,A.poor_visibility-1)end
    if t.slide_brake then A.slideFriction=.1 end
    if t.miss_relief then A.missCost=math.max(1,A.missCost-1)end
    if t.oil_half then A.oilRate=.5 end
    if t.immortal_half then A.immortalDamage=.5 end
    if t.slow_relief and A.playerRate<1 then A.playerRate=.9 end
    if t.bullet_relief and A.bulletRate>1 then A.bulletRate=1.1 end
    if t.hp_relief and A.hpRate>1 then A.hpRate=1.1 end
    if t.power_relief and A.powerRate/(1+(t.power or 0))<1 then A.powerRate=.9*(1+(t.power or 0))end
    if t.barrier_relief then A.barrierSpeedRate=.8 end
    A.barrier=A.delay_barrier and s.barrier or nil
    if A.bomb_seal and not A.bomb_unseal and not s.seal_sound_played then
        s.seal_sound_played=true
        (GameFeedback or dofile('THlib/player/feedback.lua')).play('bomb_seal')
    end
end
function A.activate(run)
    A.apply(run)
    if A.enabled(run) and run.affixes then run.affixes.active=true end
end
function A.clear(run)
    if NativeRogueAffixes then NativeRogueAffixes.clear()end
    Chaos.clear()
    Effects.clear()
    A.reset()
    if run then run.affixes=nil end
    if player and IsValid(player) then player._affix_slide=nil end
end
function A.frame(run)
    if not A.enabled(run) then Chaos.clear();Effects.clear();A.reset();return end
    -- 原作0x6548a5使用本局连续时钟驱动结界，换小关不重置四条边的相位。
    run.affix_time=(run.affix_time or 0)+1
    local s=run.affixes
    if s then A.apply(run) end
    if s and not s.active then
        s.age=s.age+1
        Tags.frame(s)
        if player and IsValid(player) then player.protect=math.max(player.protect or 0,120) end
    end
    if s then
        -- 词条和专用对象从报幕起推进；active仍标记演出结束后的正式战斗。
        s.combatAge=(s.combatAge or 0)+1
        if s.active then s.activeAge=(s.activeAge or 0)+1 end
        Effects.frame(run,s)
        A.barrier=A.delay_barrier and s.barrier or nil
    end
end
function A.inputKey(key,value)
    local run=lstg.var.rogue_run
    if key=='spell' and run and run.special_intro then return false end
    if key=='slow' and A.focus~=nil then return A.focus end
    if key=='spell' and A.bomb_seal and not A.bomb_unseal then return false end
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
function A.barrierRate(o,x,y)
    local radius=o and math.max(o.a or 0,o.b or 0) or 0
    return A.le04.intersects(A.barrier,x or o and o.x,y or o and o.y,radius) and A.barrierSpeedRate or 1
end
function A.playerBarrierRate(p) return A.barrierRate(p) end
function A.touchDelta(dx,dy,p)
    local x=A.reverse=='x' or A.reverse=='xy'
    local y=A.reverse=='y' or A.reverse=='xy'
    local rate=A.playerRate*A.playerBarrierRate(p or player)
    return dx*rate*(x and -1 or 1),dy*rate*(y and -1 or 1)
end
function A.playerMotion(p,dx,dy)
    -- 触控灵敏度在输入目标生成时已缩放；录像中的目标也已经包含该倍率。
    if not p._touch_movement_used then dx,dy=A.touchDelta(dx,dy,p) end
    local death=p.death or 0
    local controlled=not p.lock and not p.dialog and not p.hide and (death<50 or death>90) and not p.time_stop
    local w=lstg.world
    local sx,sy=(w.r-w.l)/A.le04.FIELD_WIDTH,(w.t-w.b)/A.le04.FIELD_HEIGHT
    local gravity=controlled and (A.gravityRate or 0)*sy or 0
    -- 环境位移也移动当前触点的目标，否则下一帧追赶旧目标会抵消上一帧的重力。
    -- 只改本地持有的触点；录像/远端收到的逐帧目标已经包含这部分位移。
    if gravity~=0 and p._touch_movement_used and AndroidInput and AndroidInput.offsetMovementTarget then
        AndroidInput.offsetMovementTarget(p,0,gravity)
    end
    if not A.slippery or not controlled or death>0 then
        p._affix_slide=nil;return dx,dy+gravity
    end
    local s=p._affix_slide or {x=0,y=0};p._affix_slide=s
    -- 原作低速只改变输入加速度；0x622a60..0x622ca4还会将惯性上限乘结界倍率。
    local cap=(p.hspeed or 4)*A.playerBarrierRate(p)
    if dx~=0 and dy~=0 then cap=cap*math.sqrt(.5) end
    local x,y=A.le04.slideStep(s,dx/sx,-dy/sy,cap/sx,cap/sy,A.slideFriction)
    if ext and ext.replay and ext.replay.IsReplay() and lstg.var.__rogue_motion_version~=1 then
        return x*sx,-y*sy+gravity
    end
    -- 打滑影响减半：正常输入与原惯性位移各占一半，保留稳态移速并缩短松手滑行。
    return (dx+x*sx)*.5,(dy-y*sy)*.5+gravity
end
function A.isBoss(o)
    return o and (o.IsBoss or o._bosssys or o.asl and o.asl.kind=='boss')
end
function A.damageRate(o)
    if o and o._affix_damage_scaled then return 1 end
    return A.immortal and A.isBoss(o) and A.immortalDamage or 1
end
function A.invulnerable(o) return A.damageRate(o)==0 end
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
        rate=rate*A.barrierRate(o,x,y)
    end
    return rate
end
-- 旧作、祈华梦和栖霞园的普通弹使用引擎速度积分；只补最终位移，
-- 不改vx/ax和事件参数，后续SetV、反弹、加速度仍使用原始数值。
function A.beforeLogic() Chaos.restore() end
function A.deferChaosSweep(o,sweep)
    o._affix_chaos_sweep,o._affix_chaos_sweep_state=sweep,o.mhj
end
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
    if rows then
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
    if A.slippery and player and player._touch_movement_used and AndroidInput and AndroidInput.rebaseMovementTarget then
        -- 实际移动和边界裁切完成后对齐活动触点；下一帧只把新拖动量作为输入。
        -- 不改已记录的按键，录像仍用本帧目标减自机位置得到同一加速度。
        AndroidInput.rebaseMovementTarget(player)
    end
    Chaos.apply()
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
                o._affix_collected=true;A.addLife(lstg.var.rogue_run);(GameFeedback or dofile('THlib/player/feedback.lua')).play('life')
            end,
        },true) -- 首次灾厄通关时才建立，须立即整理六个引擎回调。
    end
    New(lifeItem,x or 0,80)
end
function A.beginWorld() return Effects.beginWorld() end
function A.endWorld(s) Effects.endWorld(s) end
function A.beforeDraw() Effects.beforeDraw() end
function A.afterDraw() Effects.afterDraw() end
function A.prepare() Tags.prepare();Effects.prepare() end
function A.layout(s) return Tags.layout(s,A.terms,colors) end
function A.render(run)
    local s=A.enabled(run) and run.affixes
    if not s or s.active then return end
    Tags.render(s,A.terms,colors)
end
RogueAffixes=A
return A
