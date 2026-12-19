-- 击破或超时后的火力、恢复速度、立即获得Bomb三选一。
local Status=AffixStatus or dofile('THlib/UI/affix_status.lua')
local Feedback=GameFeedback or dofile('THlib/player/feedback.lua')
local D={VERSION=9,UNIT=100,TIME=2*60,MIN=100,MAX=100000,HITBOX_MIN=2500,BOMB_FRAMES=30*60,BOMB_INITIAL=3,HUD_SLOTS=9}
-- red/green/blue保留为成长逻辑键；条、文字、遮罩和选项中玉共用显示配色。
D.palette={red={205,145,255,name='紫',bullet=4},green={110,235,145,name='绿',bullet=10},blue={110,190,255,name='蓝',bullet=6}}
-- 数值以百分之一为整数单位；只做加法和有理数乘法，避免长局累计浮点误差。
-- 恢复倍率+0.1、火力×1.2、库存+1；Bomb库存不使用百分数单位。
D.colorPool={
    {{'blue','add',10}},{{'red','mul',6,5}},
    {{'bombs','add',1}},
}
function D.enabled() return lstg.var.__drops_version==D.VERSION end
D.bombsEnabled=D.enabled
function D.bombLimit() return math.huge end
local function fresh()
    return {red=10000,blue=10000,green=10000,bombs=D.BOMB_INITIAL,bomb_fraction=0}
end
local function allowDrops(scene)
    -- 项目机体保留基础 Bomb 和自然恢复，只关闭各阶段的强化奖励。
    if lstg.var.__fixed_practice then return false end
    scene=scene or (stage and stage.current_stage)
    local run=lstg.var.rogue_run
    local group=scene and scene.group
    if run and run.mode=='affixed' then return false end
    if group and (group._name=='RogueTen' or group._name=='RogueTwo') and run and run.enhanced==false then return false end
    return lstg.var.__sequence_version~=1 and not (scene and scene.group and scene.group._name=='RogueChain')
end
function D.reset()
    lstg.var.upgrades=D.enabled() and {count=0,players={fresh(),fresh()},queue={}} or nil
end
local function peek() return D.enabled() and lstg.var.upgrades end
function D.active()
    local s=peek();return s and s.active~=nil and stage.current_stage and not stage.current_stage.is_menu
end
local function ensure()
    if not D.enabled() then return end
    local s=peek();if not s then D.reset();s=peek() end;return s
end
function D.slot(o)
    if type(o)=='number' then return o==2 and 2 or 1 end
    if type(o)=='table' then
        local slot=o._drop_owner or o._net_slot
        if slot==1 or slot==2 then return slot end
    end
    return 1
end
-- HUD 只读，不能因渲染而改变零帧保存点。
function D.values(o)
    if lstg.var.__fixed_practice then return 100,100,100 end
    local s=peek();local p=s and s.players[D.slot(o)]
    return p and p.red/100 or 100,p and p.blue/100 or 100,p and p.green/100 or 100
end
function D.hitboxScale(o)
    if not D.enabled() then return 1 end
    local _,_,green=D.values(o)
    return green/100
end
function D.updateHitbox(p)
    if not D.enabled() and not p._drop_hitbox then return end
    local box=p._drop_hitbox
    if not box then box={baseA=p.A,baseB=p.B};p._drop_hitbox=box
    else
        -- 行走图每帧会把A/B复制给a/b；只保存未缩小的基础值，不能逐帧重复相乘。
        if p.A~=box.A then box.baseA=p.A end
        if p.B~=box.B then box.baseB=p.B end
    end
    local scale=D.hitboxScale(p)
    box.A,box.B=box.baseA*scale,box.baseB*scale
    p.A,p.B=box.A,box.B
    p.a,p.b=box.A,box.B -- 原作手动激光/体术读A/B，引擎普通弹判定读a/b。
end
function D.laserInset(p,angle)
    local box=p._drop_hitbox
    if not D.enabled() or not box or box.A==box.baseA and box.B==box.baseB then return 0 end
    local a=angle*math.pi/180
    local x,y=math.abs(math.sin(a)),math.abs(math.cos(a))
    local function radius(w,h)
        if p.rect then return w*x+h*y end
        return math.sqrt((w*x)^2+(h*y)^2)
    end
    -- 旧直线激光直接比较自机中心到光轴的距离；扣除缩小量，100%时沿用原阈值。
    return math.max(0,radius(box.baseA,box.baseB)-radius(box.A,box.B))
end
function D.power(o)
    if lstg.var.__fixed_practice then return 1 end
    local red=D.values(o)
    return (D.enabled() and red/100 or 1)*(RogueAffixes and RogueAffixes.powerRate or 1)
end
function D.bombPower() return D.enabled() and GameHPScale and GameHPScale.factor() or 1 end
-- 只限制绘制倍率，不改判定；Bomb和普通射击使用各自的强化来源。
function D.bulletScale(o) return math.min(5,o and o._drop_bomb and D.bombPower() or D.power(o)) end
function D.inheritShot(o,parent)
    if parent then o._drop_owner=parent._drop_owner;o._drop_bomb=parent._drop_bomb end
    return o
end
function D.markBomb(o,owner)
    if D.enabled() then o._drop_owner=D.slot(owner);o._drop_bomb=true end
    return o
end
function D.recoveryRate(o) local _,blue=D.values(o);return D.enabled() and blue/100 or 1 end
function D.bombState(o)
    local s=peek();local p=s and s.players[D.slot(o)]
    return p and p.bombs or 0,p and p.bomb_fraction/(D.BOMB_FRAMES*10000) or 0
end
-- 持续消耗先扣恢复条；耗尽后拆一颗库存雷，下一条固定从99%开始。
-- 最后一颗拆开后仍可消耗剩余条，直到0雷0条；不触发受击或残机逻辑。
function D.drainBombGauge(o,numerator,denominator)
    local s=ensure();if not s then return end
    local p=s.players[D.slot(o)];local unit=D.BOMB_FRAMES*10000
    local amount=math.floor(unit*numerator/denominator+.5)
    if amount<=0 then return end
    if p.bomb_fraction>amount then p.bomb_fraction=p.bomb_fraction-amount
    elseif p.bombs>0 then
        p.bombs=p.bombs-1;p.bomb_fraction=unit*99/100
        Feedback.play('bomb_lost')
    else p.bombs,p.bomb_fraction=0,0 end
end
function D.damage(amount,o) return amount*(o and o._drop_bomb and D.bombPower() or D.power(o)) end
function D.renderBullet(o)
    local factor=D.bulletScale(o)
    if factor==1 then return DefaultRenderFunc(o) end
    -- 只在绘制时放大，保持原始缩放、碰撞半径与命中倍率；联机捕获实际绘制尺寸。
    local h,v=o.hscale,o.vscale;o.hscale=h*factor;o.vscale=v*factor
    local ok,result=pcall(DefaultRenderFunc,o)
    o.hscale=h;o.vscale=v
    if not ok then error(result,0) end
    return result
end
local gauge
function D.bind()
    ensure()
    if D.enabled() then Feedback.prepare();gauge=gauge or dofile('THlib/player/bomb_gauge.lua');gauge.prepare() end
end
function D.renderBombGauge(p) if D.enabled() and gauge then gauge.render(p,D.bombState(p)) end end
function D.playerStep(p)
    local s=ensure();if not s then return end
    local c=s.players[D.slot(p)]
    -- 库存无限，始终积累恢复进度；多次恢复仍保留整数余数。
    c.bomb_fraction=c.bomb_fraction+(lstg.var.__fixed_practice and 10000 or c.blue)
    local unit=D.BOMB_FRAMES*10000;local restored=math.floor(c.bomb_fraction/unit)
    c.bombs=c.bombs+restored;c.bomb_fraction=c.bomb_fraction-restored*unit
    if restored>0 then Feedback.play('bomb_ready',p.x) end
    -- 漏油沿用太阳扣条规则；每逻辑帧扣0.1%，自然恢复仍按原速进行。
    if RogueAffixes and RogueAffixes.oil_leak then D.drainBombGauge(p,RogueAffixes.oilRate or 1,1000) end
end
local function spendBomb(p,automatic)
    if not D.enabled() then return false end
    local active=p._original_bomb
    if not automatic and active and IsValid(active) and active.auto_owner==p and active.colli then return false end
    local sealed=RogueAffixes and RogueAffixes.bomb_seal
    if sealed and not RogueAffixes.bomb_unseal then return false end
    local death=p.death or 0
    -- death<50已恢复操作，protect只是无敌计时；不能把复活后的可操作阶段当作死亡演出。
    if p.lock or p.dialog or p.realrealreal_lock or p.hide or p.time_stop
        or not automatic and death>=50 and death<=90 then return false end
    local s=ensure();local c=s.players[D.slot(p)]
    if c.bombs<1 then return false end
    -- 破封之雷允许最后一雷透支双倍费用；库存不能变为负数。
    c.bombs=math.max(0,c.bombs-(sealed and 2 or 1))
    return true
end
function D.bombInput(p,key,previous)
    if not key.spell or previous.spell or not spendBomb(p,false) then return false end
    lstg.system:castCharge4(p)
    if RogueAffixes then RogueAffixes.bombUsed() end
    return true
end
function D.autoBomb(p)
    local run=lstg.var.rogue_run
    if not run or run.finished or not p.__deathbomb_pending or (p.death or 0)>90
        or run.filters and run.filters.rules and run.filters.rules.auto_bomb==false then return false end
    if not spendBomb(p,true) then return false end
    lstg.system:castCharge4(p,true)
    Feedback.play('auto_bomb',p.x)
    if RogueAffixes then RogueAffixes.bombUsed() end
    return true
end
function D.onMiss(p)
    local s=ensure();if not s then return end
    s.players[D.slot(p)].bombs=D.BOMB_INITIAL
end
function D.beginCard(b,card)
    b._drop_awarded=false;b._drop_card_id=card.card_id
    local uses=rawget(b,'_drop_uses') or {};b._drop_uses=uses
    if card.card_id then uses[card.card_id]=(uses[card.card_id] or 0)+1;b._drop_phase=uses[card.card_id] end
end
function D.draw()
    return {1,2,3}
end
function D.award(b)
    if not allowDrops() then return false end
    local run=lstg.var.rogue_run
    -- 六面末卡只产生通关选择；拦截死亡回调，不能等常规奖励入队后再补删。
    if run and run.mode=='staged' and not run.overtime and run.current==run.total then return false end
    local s=ensure()
    if not s or not b.is_combat or b.cannot_kill or b._drop_awarded then return false end
    if not b.current_card or b.current_card.is_combat==false then return false end
    b._drop_awarded=true
    local id,phase=b._drop_card_id,b._drop_phase or 1
    local awards=rawget(b,'_drop_awards') or {}
    if id and (awards[id] or 0)>=phase then return false end
    local function mark(other)
        if not id then return end
        local seen=rawget(other,'_drop_awards') or {};seen[id]=math.max(seen[id] or 0,phase);rawset(other,'_drop_awards',seen)
    end
    mark(b);for _,other in ipairs(b.otherboss or {}) do mark(other) end
    s.count=s.count+1;s.queue[#s.queue+1]={id=s.count,options=D.draw(),age=0,duration=D.TIME,linear=true,colorMask=true,picks={false,false}}
    return true
end
function D.clearPending()
    local s=peek()
    if s then s.active=nil;s.queue={} end
    GameQuiz.clearSelection('drops')
end
function D.apply(slot,option)
    if lstg.var.__fixed_practice then return end
    local s=assert(ensure());local p=s.players[D.slot(slot)]
    for _,op in ipairs(assert(D.colorPool[option])) do
        local value=p[op[1]]
        if op[2]=='add' then value=value+op[3]*(op[1]=='bombs' and 1 or 100) else value=math.floor(value*op[3]/op[4]+0.5) end
        local lower,upper=D.MIN,D.MAX
        if op[1]=='green' then lower,upper=D.HITBOX_MIN,10000 end
        if op[1]=='red' or op[1]=='bombs' then upper=math.huge end
        if op[1]=='bombs' then lower=0 end
        p[op[1]]=math.max(lower,math.min(upper,value))
    end
end
local function players()
    if GameNet and GameNet.host() then return GameNet.players end
    return {player}
end
local function controllable(p)
    return p and IsValid(p) and not p.lock and not p.dialog and not p.realrealreal_lock and not p.hide and (p.death or 0)==0
end
function D.rowY(row) return GameQuiz.CHOICE_Y-GameQuiz.offset(row.age,row.duration or D.TIME,row.linear) end
function D.frame(scene)
    local s=peek()
    if not s or not scene or scene.is_menu then GameQuiz.clearSelection('drops');return false end
    if not allowDrops(scene) then
        -- 当前模式或本局选项关闭强化时，移除选项并清空待发奖励。
        if s.active or #s.queue>0 then s.active=nil;s.queue={} end
        GameQuiz.clearSelection('drops',true);return false
    end
    local ps=players()
    if not s.active and #s.queue>0 then
        -- 死亡、对话或过场仍正常推进，等两位玩家都能移动后再开始下落。
        for i=1,(GameNet and GameNet.host()) and 2 or 1 do if not controllable(ps[i]) then return false end end
        s.active=table.remove(s.queue,1);s.active.previous={}
        for i,p in ipairs(ps) do s.active.previous[i]={x=p.x,y=p.y} end
    end
    local row=s.active;if not row then return false end
    -- 仅击破掉落使用 120 帧；复活答题和原 Special 仍沿用它们自己的时长。
    row.duration=row.duration or D.TIME
    row.previous=row.previous or {}
    local oldAge=row.age;row.age=row.age+1
    local lines={}
    for i,id in ipairs(row.options) do lines[i]=D.optionLines(id) end
    GameQuiz.selection('drops',row,nil,lines)
    local count=(GameNet and GameNet.host()) and 2 or 1;local complete=true
    for i=1,count do
        local p=ps[i]
        if controllable(p) then
            local previous=row.previous[i] or {x=p.x,y=p.y}
            if not row.picks[i] then
                local choice=GameQuiz.contact(previous,p,oldAge,row.age,#row.options,row.duration,row.linear,row.colorMask)
                if choice then
                    row.picks[i]=choice;D.apply(i,row.options[choice]);p.protect=math.max(p.protect or 0,60)
                    D.updateHitbox(p)
                    PlaySound('item00',0.5)
                end
            end
        end
        if p and IsValid(p) then row.previous[i]={x=p.x,y=p.y} end
        if not row.picks[i] then complete=false end
    end
    if complete or row.age>=row.duration then GameQuiz.clearSelection('drops',true);s.active=nil end
    -- 掉落只叠加演出与接取，不接管自机，也不要求调用方停止战斗。
    return false
end
local function number(value)
    return (string.format('%.2f',value):gsub('%.?0+$',''))
end
function D.optionLines(id,owner)
    local out={}
    for _,op in ipairs(D.colorPool[id]) do
        local text=op[2]=='add' and ('+'..number(op[3]/100)) or ('×'..number(op[3]/op[4]))
        if op[1]=='red' and op[2]=='mul' then
            local s=peek();local p=s and s.players[D.slot(owner)]
            local before=p and p.red or 10000
            local after=math.floor(before*op[3]/op[4]+.5)
            text=('+%.1f'):format((after-before)/10000)
        end
        if op[1]=='bombs' then
            out[#out+1]={color='green',text='立即获得Bomb',scale=.5}
            out[#out+1]={color='green',text='+1'}
        else
            local name=op[1]=='red' and '火力' or 'Bomb恢复速度'
            out[#out+1]={color=op[1],text=name,scale=op[1]=='blue' and .5 or .7}
            out[#out+1]={color=op[1],text=text}
        end
    end
    return out
end
function D.render()
    -- 选项由共用 Question / Choice 与中玉实体随 ObjRender 绘制，不再叠加面板。
end
-- 直接裁切同一张绿色大星的纹理；满星与扇形共用尺寸，避开弹图默认的0.5缩放。
function D.renderStar(image,x,y,size,fraction,alpha)
    if fraction<=0 then return end
    if fraction>=1 then
        -- 库存满星使用同一张图的四顶点接口；固定尺寸不吃弹图默认缩放，
        -- 也无需每帧为18个残机/雷图标重复创建顶点表和取UV的闭包。
        local half=size/2
        SetImageState(image,'',Color(alpha,255,255,255))
        Render4V(image,x-half,y+half,.5,x+half,y+half,.5,
            x+half,y-half,.5,x-half,y-half,.5)
        return
    end
    local tex,u,v,w,h=GetImageTextureRegion(image)
    local color=Color(alpha,255,255,255)
    local function vertex(dx,dy)
        return {x+dx*size,y+dy*size,.5,u+(.5+dx)*w,v+(.5-dy)*h,color}
    end
    -- 从正上方顺时针扫过方形，经过每个角补一个三角面，保持原星形轮廓和UV。
    local sweep=fraction*2*math.pi
    local center,previous=vertex(0,0),vertex(0,.5)
    local function edge(angle)
        local dx,dy=math.sin(angle),math.cos(angle)
        local radius=.5/math.max(math.abs(dx),math.abs(dy))
        local nextVertex=vertex(dx*radius,dy*radius)
        RenderTexture(tex,'',center,previous,nextVertex,center)
        previous=nextVertex
    end
    for corner=1,4 do
        local angle=(corner*2-1)*math.pi/4
        if angle>=sweep then break end
        edge(angle)
    end
    edge(sweep)
end
function D.renderBombs(x1,x2,y,alpha,count)
    local stock=D.bombState(1)
    local value=count==2 and ('P1 %d / P2 %d'):format(stock,D.bombState(2)) or ('%d'):format(stock)
    local color=Color(alpha,110,235,145)
    ui:RenderText('title','Bomb',x1,y,.8,color,'left','vcenter')
    ui:RenderText('title',value,x2,y,.8,color,'right','vcenter')
    for slot=1,count do
        local bombs,fraction=D.bombState(slot)
        local left=x1+(count==2 and 26 or 0)
        local cy=y-25-(slot-1)*28
        local size=count==2 and 23 or 26
        if count==2 then ui:RenderText('title','P'..slot,x1,cy-6,.55,Color(alpha,110,235,145),'left','bottom') end
        D.renderInventory('star_big10',bombs,left,x2,cy,size,alpha,{110,235,145},fraction)
    end
end
function D.inventoryLayout(x1,x2,size)
    local step=(x2-x1-40)/D.HUD_SLOTS
    local last=x1+(D.HUD_SLOTS-.5)*step
    return step,last+size/2+3
end
function D.renderInventory(image,stock,x1,x2,y,size,alpha,rgb,fraction)
    local step,overflowX=D.inventoryLayout(x1,x2,size)
    for i=1,D.HUD_SLOTS do
        local x=x1+(i-.5)*step
        D.renderStar(image,x,y,size,1,alpha*(i<=stock and 1 or .18))
        if fraction and i==stock+1 then D.renderStar(image,x,y,size,fraction,alpha) end
    end
    if stock>D.HUD_SLOTS then
        local value='+'..('%d'):format(stock-D.HUD_SLOTS)
        local scale=math.min(.7,(x2-overflowX)/math.max(1,#value*11))
        ui:RenderText('title',value,overflowX,y,scale,Color(alpha,unpack(rgb)),'left','vcenter')
    end
    if image=='star_big10' then Status.inventory(x1,x2,y,size,alpha) end
end
function D.renderHUD(scrr,scrt,alpha)
    if not D.enabled() then return end
    ui.RunHUD.attributes(scrr,scrt,alpha)
end
function D.signature()
    local s=peek();if not s then return 'drops=none' end
    local out={'drops',s.count}
    for _,p in ipairs(s.players) do
        out[#out+1]=table.concat({p.red,p.blue,p.green,p.bombs,p.bomb_fraction},',')
    end
    local function row(r)
        out[#out+1]=table.concat({r.id,r.age,r.options[1],r.options[2],r.options[3],tostring(r.picks[1]),tostring(r.picks[2]),r.duration},',')
        for _,p in ipairs(r.previous or {}) do out[#out+1]=string.format('%.6f,%.6f',p.x,p.y) end
    end
    if s.active then row(s.active) else out[#out+1]='no-active' end
    for _,r in ipairs(s.queue) do row(r) end
    return table.concat(out,';')
end
GameDrops=D
return D
