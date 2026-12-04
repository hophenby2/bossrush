-- TH39 东方幕华祭·永夜篇。练习与顺序模式共用同一份离线展开数据。
local R=dofile('mod/GAME/th39/runtime.lua')
assert(loadfile('mod/GAME/ports/mhj/native_players/night_adapter.lua'))(R)
local D=R.data
local Media=dofile('mod/GAME/th39/media.lua')
local BG=dofile('mod/GAME/th39/background.lua')
local Presentation=dofile('mod/GAME/th39/scenes/presentation.lua')
local Teammates=dofile('mod/GAME/th39/teammates.lua')
local Collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local function collider(o,p) Collision.bind(o,35*2/3,50*2/3,'box',p.size[1]/3,p.size[2]/3,'box',true) end
local LEVEL=37
local C={runtime=R,background=BG,data=D,level=LEVEL,chapters={},cards={},rows={}}
TH39=C
_editor_class.TH39=R.classes
local function valid(o) return o and IsValid(o) end
local function flag(meta,label)
    for _,name in ipairs(meta.flags) do if name==label then return true end end
    return false
end
local function detachRoad(o)
    o.hide=true
    if o.ui then o.ui.hide=true end
    for i=#boss_group,1,-1 do if boss_group[i]==o then table.remove(boss_group,i) end end
end
-- Boss.InitSprite / AnimationMachine：进入、循环、回正均沿用原表，不以待机帧代替转向。
local animationTypes={}
local function clips(actor)
    if animationTypes[actor] then return animationTypes[actor] end
    local out={}
    for name,a in pairs(D.bossTypes[actor].animations) do
        local wrap=a[7]>0 and a[7] or 9999
        local first,count,loopFirst,loopCount,back=a[8],a[9],a[10],a[11],a[12]
        if count<=0 then first,count,loopCount=loopFirst,loopCount,0 end
        local function make(key,start,n,loop,nextClip)
            local frames={}
            for i=0,n-1 do frames[#frames+1]=start+i end
            out[key]={data=a,frames=frames,interval=math.max(1,a[13]),wrap=wrap,loop=loop,nextClip=nextClip}
        end
        make(name,first,count,a[9]<=0,loopCount>0 and name..'(loop)' or nil)
        if loopCount>0 then make(name..'(loop)',loopFirst,loopCount,true) end
        if name=='turnleft' or name=='turnright' then
            local key=name=='turnleft' and 'backleft' or 'backright'
            make(key,loopFirst+loopCount,back,false,'idle')
            if back==0 then
                local frames={};for i=count-1,0,-1 do frames[#frames+1]=first+i end
                out[key].frames=frames
            end
        end
    end
    animationTypes[actor]=out;return out
end
local function animate(o,actor)
    local all=clips(actor)
    local s=o.mhj3_animation
    if not s then s={clip='idle',clock=0,x=o.x,age=0,auraScale=0,auraRotation=0};o.mhj3_animation=s end
    local dx=(o.x-s.x)*1.5;s.x=o.x;s.age=s.age+1
    s.auraRotation=(s.auraRotation+(o.mhj3_spell and 6 or 3))%360
    s.auraScale=s.auraScale+((o.mhj3_spell and .5 or .35)-s.auraScale)/8
    local function play(name) if all[name] then s.clip,s.clock=name,0 end end
    local gather=o.mhj3_gather
    local held=false
    if gather then
        local name=gather.animation
        if gather.pending then
            gather.pending=false
            if name then
                local base=name:gsub('%(pingpong%)$','')
                if all[base] then
                    if base~=name and not all[name] then
                        local original=all[base];local frames={}
                        for i=#original.frames,1,-1 do frames[#frames+1]=original.frames[i] end
                        all[name]={data=original.data,frames=frames,interval=original.interval,wrap=original.wrap,loop=false,nextClip='idle'}
                    end
                    play(base)
                end
            end
        else gather.left=gather.left-1 end
        held=gather.frames>0 and gather.left>0
        if gather.frames>0 and gather.left==0 then
            if name then
                local base=name:gsub('%(pingpong%)$','')
                play(all[base..'(pingpong)'] and base..'(pingpong)' or 'idle')
            end
            if valid(gather.effect) then gather.effect.effect.status,gather.effect.effect.statusFrame=1,0 end
            if gather.sound and gather.sound~='' then R.stopSound(gather.sound) end
        end
    end
    if not held and math.abs(dx)>=.5 and not s.turned then s.turned=true;play(dx>0 and 'turnright' or 'turnleft')
    elseif not held and math.abs(dx)<.5 and s.turned then s.turned=false;play(dx>0 and 'backright' or 'backleft') end
    local c=all[s.clip] or all.idle
    s.clock=s.clock+1
    if not c.loop and s.clock>=#c.frames*c.interval and c.nextClip then play(c.nextClip) end
end
local function drawBoss(o,actor)
    if o.hide or o.mhj3_hidden then return end
    local p=D.bossTypes[actor];local s=o.mhj3_animation or {clip='idle',clock=0,age=0}
    local aura='mhj3_original_aura'
    if not CheckRes('img',aura) then
        local pool=GetResourceStatus();SetResourceStatus('global')
        LoadTexture(aura,'Resources/th39/hud/bosslist.png')
        LoadImage(aura,aura,316,280,640,640);SetImageCenter(aura,320,320)
        SetResourceStatus(pool)
    end
    local size=((s.auraScale or 0)+.05*math.sin(s.age/math.pi/7))*2/3
    SetImageState(aura,'mul+add',204,255,255,255)
    Render(aura,o.x,o.y,-(s.auraRotation or 0),size*1.1,size*1.1)
    Render(aura,o.x,o.y,s.auraRotation or 0,size,size)
    local c=clips(actor)[s.clip];local a=c.data
    local at=math.floor(s.clock/c.interval)
    at=c.loop and at%#c.frames or math.min(#c.frames-1,at)
    local n=c.frames[at+1];local name='mhj3_boss_'..actor..'_'..s.clip..'_'..n
    R.sprite(name,'bosses',a[1]+n%c.wrap*a[3],a[2]+math.floor(n/c.wrap)*a[4],a[3],a[4],a[5],a[6])
    SetImageState(name,'',255,255,255,255)
    Render(name,o.x,o.y,0,p.scale*2/3*(a[14]==1 and -1 or 1),p.scale*2/3)
end
local actorBase=Class(enemy,{take_damage=function(o,dmg) if valid(o.owner) then boss.take_damage(o.owner,dmg) end end})
R.classes.actor=Class(actorBase,{
    init=function(o,b,actor,x,y)
        enemybase.init(o,1e9,false)
        o.owner,o.actor=b,actor;o.x,o.y=x,y
        o.IsBoss,o.is_combat=true,b.is_combat
        local p=D.bossTypes[actor]
        collider(o,p)
        o.bound=false;o.layer=LAYER.ENEMY
    end,
    frame=function(o)
        if not valid(o.owner) then object.Del(o);return end
        local b=o.owner
        o.is_combat=b.is_combat
        -- enemybase 将 colli 赋值截获到 _colli；直接读回会拿到上一帧的引擎值。
        local collidable=b.colli and not o.mhj3_hidden
        o.colli=collidable
        SetAttr(o,'colli',collidable)
        animate(o,o.actor)
    end,
    render=function(o) drawBoss(o,o.actor) end,
    -- 共享血槽的代理只跟随本体结束，不走普通杂鱼的气泡死亡效果。
    del=function(o) object.RawDel(o) end,
    kill=function(o) object.RawDel(o) end,
})
local function entry(host)
    if host.entry==0 then return R.project(336,-150) end
    if host.entry==1 then return R.project(-200,50) end
    if host.entry==2 then return R.project(854,50) end
    return R.project(host.x,host.y)
end
local function specialCue(meta)
    if meta.number==5801 then return 'sakuya' end
    if meta.kind==3 or meta.number==5802 then return 'eirin' end
end

local function setupCard(meta,group,chapter)
    local teammates=Teammates[chapter.script..'/'..meta.number]
    local opening=30+(flag(meta,'DELAY') and 150 or 60)+(flag(meta,'TRANS') and 100 or 0)
    local timeout=opening+meta.seconds*60
    local endurance=flag(meta,'TIME') or flag(meta,'TIMENOTHIDE')
    local feast=flag(meta,'FEAST')
    local immune=endurance and timeout or math.min(timeout,opening+30+meta.immune)
    local card=boss.card.New(meta.kind~=0 and meta.title or '',immune/60,immune/60,timeout/60,meta.hp)
    card.phase_name,card.phase_kind=meta.title,group.role
    card.mhj3_source=meta
    card.boss_names={}
    for _,host in ipairs(group.hosts) do card.boss_names[#card.boss_names+1]=D.actors[host.actor][1] end
    card.phase_source={chapter=chapter.name,kind=group.role,route=chapter.script}
    if meta.kind~=0 then card.own_phase_display=true end
    local function preparePatterns()
        for i=1,#group.hosts do
            for _,phase in ipairs(meta.tracks[tostring(i)] or {}) do R.preparePattern(phase.pattern) end
        end
        R.prepareFamiliars(meta.familiars)
        if teammates then for i=505,508 do R.preparePattern('e'..i) end end
    end
    function card.prepareRogue()
        BG.prepare(R,chapter,group.time,group,meta)
        preparePatterns()
    end
    function card.enterRogue() BG.prepare(R,chapter,group.time,group,meta) end
    function card.createRogueBackground()
        BG.prepare(R,chapter,group.time,group,meta)
        return BG.show(R,chapter,group.time)
    end
    card.nativeBombFactor=group.extraBoss and (meta.kind==0 and .5 or 0) or 1
    local start=60+(flag(meta,'DELAY') and 150 or 0)+(flag(meta,'TRANS') and 100 or 0)
    function card:nativeDamage(timer)
        local damageStart=self.mhj3_card and self.mhj3_card.damageStart or start
        if endurance or timer<=damageStart+meta.immune then return 0 end
        return timer<=damageStart+90 and (timer-damageStart)/180 or 1
    end
    function card:before()
        self.mhj3_card=nil
        preparePatterns()
        BG.show(R,chapter,group.time)
        BG.tick(group.time)
    end
    function card:init()
        local state=NativePlayers and NativePlayers.state()
        if state then state.cardMisses=lstg.var.dead end
        self.mhj3_card={clock=0,actors={},configs={}}
        self.mhj3_hidden=false
        local ctx=self.mhj3_card
        local timing=Presentation.timings[chapter.script][group.index][tostring(meta.number)]
        local practice=ext.sc_pr or RogueEncounter and RogueEncounter.enabled(37)
        ctx.delay=timing[practice and 'practice' or 'sequence']
        ctx.opening=30+ctx.delay+timing.open;ctx.damageStart=60+ctx.delay+timing.open
        ctx.special=meta.kind>=2 and not practice
        local difference=ctx.opening-opening
        if difference~=0 then self.t1,self.t2,self.t3=self.t1+difference,self.t2+difference,self.t3+difference end
        for id,config in pairs(meta.familiars) do ctx.configs[tonumber(id)]=config end
        if teammates then
            local kind=player.mhj_source and player.mhj_source.type
                or (tostring(lstg.var.player_name):lower():find('marisa',1,true) and 2 or 1)
            local binding=teammates[({'灵','魔','早','妹'})[kind]] or teammates['灵']
            ctx.configs[binding[1]]={teammate=binding[2]}
            if not (NativePlayers and NativePlayers.enabled(nil,37)) then ctx.companion=R.teammateEffect(kind,chapter.stage) end
        end
        for i,host in ipairs(group.hosts) do
            local x,y=R.project(host.x,host.y)
            local ox,oy=entry(host)
            local track=meta.tracks[tostring(i)]
            if track then
                local pattern=R.loadPattern(track[1].pattern)
                if pattern.centerAvailable then x,y=R.project(pattern.center[1]-145,pattern.center[2]) end
            end
            local actor=i==1 and self or New(R.classes.actor,self,host.actor,ox,oy)
            local layer=LAYER.ENEMY+(meta.order==1 and i or -i)*.01
            actor.layer=layer
            actor.mhj3_spell=meta.kind~=0
            if actor.native_actor_collision then
                actor.native_actor_collision.noContact=endurance
                actor.native_actor_collision.noDamage=endurance
            end
            if i==1 then
                if self.mhj3_group~=group then self.x,self.y=ox,oy end
                self.mhj3_group=group
            end
            actor.mhj3_hidden=track==nil or flag(meta,'TIME')
            ctx.actors[i]={object=actor,x=x,y=y,track=track,index=1,phaseClock=0}
        end
    end
    function card:frame()
        local ctx=self.mhj3_card;if not ctx then return end
        ctx.clock=ctx.clock+1
        if ctx.special and ctx.clock==1 then
            for _,a in ipairs(ctx.actors) do if valid(a.object) then
                R.gather({host=a.object},nil,'99'..chapter.stage,false,true,'ch000',150)
            end end
            local final=false
            for _,id in ipairs(Presentation.finalLSC) do if id==tostring(chapter.stage)..meta.number then final=true end end
            if not final then ctx.warning=R.spellWarning(self) end
        elseif meta.kind~=0 and not ctx.special and ctx.clock==1+ctx.delay then
            for _,a in ipairs(ctx.actors) do if valid(a.object) then R.gather({host=a.object}) end end
        end
        if ctx.special and ctx.clock%3==0 and ctx.clock<1+ctx.delay and NativePlayers and NativePlayers.enabled(nil,37) then
            local x,y=R.project(ran:Float(136,536),ran:Float(0,200))
            NativePlayers.pickup(x,y,'points',1)
        end
        if meta.kind~=0 and ctx.clock==40+ctx.delay then
            BG.card(chapter,group,meta)
            if not flag(meta,'INFINITE') then
                R.sound('cat',336)
                self._sc_name_obj=New(boss.sc_name,self,meta.title)
                object.Connect(self,self._sc_name_obj,0,true)
            end
        end
        local running=ctx.clock>ctx.opening
        local remaining=feast and meta.seconds or meta.seconds-math.floor((ctx.clock-ctx.opening)/60)
        for _,a in ipairs(ctx.actors) do
            local o=a.object
            if not running then
                o.x,o.y=(o.x*19+a.x)/20,(o.y*19+a.y)/20
            elseif a.track and valid(o) then
                local active=a.track[a.index]
                local following=a.track[a.index+1]
                local slot=following and following.familiar or active.familiar
                local dead=a.controller and slot>0 and a.phaseClock>=30 and (a.controller.deadFamiliars[slot] or 0)>0
                if following and (dead or following.time>0 and remaining<=following.time or following.hp>0 and self.hp<=following.hp) then
                    a.index=a.index+1;a.phaseClock=0
                    a.controller=R.replace(a.controller,o,following.pattern,false,ctx.configs)
                    active=following
                elseif not following and dead and feast then
                    self.hp=0
                end
                if not a.controller then a.controller=R.controller(o,active.pattern,false,ctx.configs) end
                a.phaseClock=a.phaseClock+1
                R.tick(a.controller)
            end
        end
        animate(self,group.hosts[1].actor)
    end
    function card:del()
        BG.endCard(group,meta)
        local ctx=self.mhj3_card
        if ctx then
            if valid(ctx.companion) then Del(ctx.companion) end
            if valid(ctx.warning) then ctx.warning.effect.closing=true end
            for i,a in ipairs(ctx.actors) do
                R.endGather(a.object)
                R.clear(a.controller)
                if NativePlayers and NativePlayers.enabled(nil,37) and self.hp<=0 and not self.timeout then
                    local state=NativePlayers.state()
                    if state and state.cardMisses==lstg.var.dead then
                        NativePlayers.drop(37,a.object.x,a.object.y,group.hosts[i].items,true,meta.kind==0)
                    end
                end
                if i>1 and valid(a.object) then object.Del(a.object) end
            end
        end
        self.mhj3_card=nil;self.mhj3_hidden=nil
    end
    return card
end
local function advance(s,t)
    local jump=s.gotoTick;s.gotoTick=nil
    return jump and (jump>t and jump or jump+1) or t+1
end
local function stageStep(chapter,s,t)
    if not s.preroll then BG.tick(t) end
    local step=chapter.driver[t]
    if step then step(R,s) end
    return advance(s,t)
end
local function roadWait(s)
    if s.pause then
        s.pause=s.pause-1
        if s.pause<=0 then s.pause=nil end
        return true
    end
    if valid(s.waitEnemy) then return true end
    s.waitEnemy=nil
    return false
end
local function register(chapter,card,band,id,title,role,practiceOnly)
    boss.card.add({{card,band}},LEVEL,title,id)
    C.cards[id]=card
    C.rows[#C.rows+1]={id=id,chapter=chapter.name,
        role=role,practiceOnly=practiceOnly}
end
for _,chapter in ipairs(D.chapters) do
    if chapter.difficulty~=9 then C.chapters[chapter.name]=chapter end
    chapter.driver=dofile('mod/GAME/th39/stage_'..chapter.script..'.lua')
    local entries={}
    for _,road in ipairs(chapter.roads) do entries[#entries+1]={tick=road.first,road=road} end
    for _,group in ipairs(chapter.bosses) do entries[#entries+1]={tick=group.time,group=group} end
    table.sort(entries,function(a,b)
        if a.tick==b.tick then return a.group~=nil and b.group==nil end
        return a.tick<b.tick
    end)
    local roadIndex=0
    for _,entry in ipairs(entries) do
        if entry.road then
            roadIndex=roadIndex+1
            local window=entry.road
            local band='mhj3road'..window.id..'a'
            local title='幕华祭永夜篇 '..chapter.name..' 道中 '..window.first..'–'..window.last
            boss.Define(band,title,Media.track(chapter.stage,'road'),nil,{0,300},nil,'Yukari',LEVEL)
            -- 暂停点由敌机死亡或脚本时限控制，不能被静态练习时限提前截断。
            local card=boss.card.New('',1000000,1000000,1000000,1)
            card.phase_name,card.phase_kind=title,'road'
            card.mhj3_source=window
            card.phase_source={chapter=chapter.name,kind='road',road_index=roadIndex,road_count=#chapter.roads}
            function card.createRogueBackground()
                BG.prepare(R,chapter,window.first)
                return BG.show(R,chapter,window.first)
            end
            function card:before()
                self.mhj3_road=nil;detachRoad(self)
                BG.show(R,chapter,window.first)
            end
            function card:init()
                local state=R.stageState(chapter.stage);state.preroll=true
                local t=0
                while t<window.first do t=stageStep(chapter,state,t);state.pause=nil end
                state.preroll=false
                self.mhj3_road={state=state,tick=window.first}
            end
            function card:frame()
                local ctx=self.mhj3_road;if not ctx or roadWait(ctx.state) then return end
                if ctx.tick>=window.last then
                    self.hp=0
                    return
                end
                ctx.tick=stageStep(chapter,ctx.state,ctx.tick)
            end
            function card:del() R.clearAll();self.mhj3_road=nil end
            register(chapter,card,band,window.id,title,'road')
        else
            local group=entry.group
            local band='mhj3boss'..chapter.script..'_'..group.index..'a';group.band=band
            local lead=group.hosts[1]
            local names,seen={},{}
            for _,host in ipairs(group.hosts) do
                local actorName=D.actors[host.actor][1]
                if not seen[actorName] then names[#names+1]=actorName;seen[actorName]=true end
            end
            local name=table.concat(names,' / ')
            local x,y=R.project(lead.x,lead.y)
            local cue=specialCue(group.cards[1]) or (group.role=='mid' and 'road' or 'boss')
            boss.Define(band,name,Media.track(chapter.stage,cue),nil,{x,y},nil,D.actors[lead.actor][2],LEVEL)
            local cls=_editor_boss[band..LEVEL]
            cls.render=function(b)
                if b._bosssys then b._bosssys:render() end
                drawBoss(b,lead.actor)
            end
            local init=cls.init
            cls.init=function(b,...)
                init(b,...)
                local p=D.bossTypes[lead.actor]
                b.no_hp_render=true -- 原作HUD已有血条。
                collider(b,p)
                if b._bosssys.aura then b._bosssys.aura.hide=true end
            end
            for _,meta in ipairs(group.cards) do
                local title='幕华祭永夜篇 '..chapter.name..' '..meta.title
                local practiceOnly=chapter.difficulty==9 or meta.kind==2 and (meta.condition or 0)>0
                local card=setupCard(meta,group,chapter)
                local special=specialCue(meta)
                if special then card.practice_bgm=Media.track(chapter.stage,special) end
                register(chapter,card,band,meta.id,title,group.role,practiceOnly)
            end
        end
    end
end
function C.units()
    local units={}
    for index,unit in ipairs(_sc_pr_table[LEVEL]) do units[unit.sc_group[1].card.card_id]={index=index,unit=unit} end
    for _,row in ipairs(C.rows) do
        local registered=assert(units[row.id],'永夜篇练习卡未注册')
        row.index,row.unit=registered.index,registered.unit
    end
    return C.rows
end
function C.runChapter(scene,chapter)
    local resources=NativePlayers and NativePlayers.state()
    if resources then resources.chapter=chapter.name end
    local meta=chapter.script and chapter or assert(C.chapters[chapter.name])
    local s=R.stageState(meta.stage)
    BG.show(R,meta)
    Media.play(scene,meta.stage,'road')
    local groups={}
    for _,group in ipairs(meta.bosses) do groups[group.time]=group end
    local t=0
    while t<=meta.length and not scene.sequence_finished do
        if lstg.var.sequence_run then lstg.var.sequence_run.road_time=t end
        local group=groups[t]
        if group then
            BG.tick(t)
            local cards={}
            for _,card in ipairs(group.cards) do
                if card.kind~=2 or (card.condition or 0)==0 then cards[#cards+1]=C.cards[card.id] end
            end
            local cue=specialCue(group.cards[1]) or (group.role=='boss' and 'boss')
            if cue then Media.play(scene,meta.stage,cue) end
            local actor=New(_editor_boss[group.band..LEVEL],cards)
            while valid(actor) and not scene.sequence_finished do task.Wait() end
        end
        local nextTick=stageStep(meta,s,t)
        task.Wait()
        while roadWait(s) and not scene.sequence_finished do task.Wait() end
        t=nextTick
    end
    R.clearAll()
end
return C
