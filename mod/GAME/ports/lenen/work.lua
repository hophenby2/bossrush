-- All coordinates in the source VM use (0,0) at the top left of the 384 x 448 field.
local api=dofile('mod/GAME/ports/lenen/api.lua')
local function cleared(o)
    local s=o.session
    if s and s.vm and not o.expired then api.remove(s.vm,o.slot,o.age) end
end
local Shot=Class(object,{
    init=function(o,s,slot)
        o.session,o.slot=s,slot
        o.layer,o.bound=LAYER.ENEMY_BULLET,false
    end,
    del=cleared,kill=cleared,
    render=function(o)
        o.media.draw(o)
    end
})
local Laser=Class(object,{
    init=function(o)
        o.layer,o.bound,o.group,o.rect=LAYER.ENEMY_BULLET,false,GROUP.INDES,true
    end,
    render=function(o)
        SetImageState(o.sprite,'mul+add',Color(o.opacity,255,255,255))
        Render4V(o.sprite,o.x0,o.y0,.5,o.x1,o.y1,.5,o.x2,o.y2,.5,o.x3,o.y3,.5)
        SetImageState(o.sprite,'',Color(255,255,255,255))
        o.media.stats.lasers=o.media.stats.lasers+1
    end
})
local function retire(list,tick)
    for index,o in pairs(list) do
        if not IsValid(o) or o.stamp~=tick then
            if IsValid(o) then o.expired=true;object.RawDel(o) end
            list[index]=nil
        end
    end
end
local function laser(s,b,tick)
    local o=s.lasers[b.slot]
    if not (o and IsValid(o)) then
        o=New(Laser)
        s.lasers[b.slot]=o
        if s.pilot then
            o.group,o.layer,o.killflag=GROUP.PLAYER_BULLET,LAYER.PLAYER_BULLET,true
            o.lenenGun=s
        end
    end
    o.media=s.media
    o.sprite=s.media.image('b',b.kind,math.max(b.color,0))
    o.opacity=math.max(0,math.min(255,b.alpha))
    if s.pilot then o.dmg=b.damage*s.media.damageUnit end
    local v=b.corners
    o.x0,o.y0,o.x1,o.y1=v[0]-192,224-v[1],v[2]-192,224-v[3]
    o.x2,o.y2,o.x3,o.y3=v[4]-192,224-v[5],v[6]-192,224-v[7]
    o.x,o.y=(o.x0+o.x2)*.5,(o.y0+o.y2)*.5
    local dx,dy=o.x1-o.x0,o.y1-o.y0
    o.rot=math.deg(math.atan2(dy,dx))
    o.a,o.b=math.sqrt(dx*dx+dy*dy)*.5,math.sqrt((o.x2-o.x1)^2+(o.y2-o.y1)^2)*.5
    o.colli,o.stamp=b.active~=0 and o.a>0 and o.b>0 and (not s.pilot or o.dmg>0),tick
end
local function flashAction(f,x,y,r)
    if not f then return end
    local dx,dy=x-f.x,y-f.y
    if f.kind==0 then return dx*dx+dy*dy<=(50+r)^2 end
    if f.kind==1 then return math.min(math.abs(dx),math.abs(dy))<=15-f.tick*(7/15)+r end
    if f.kind==2 and f.tick==1 and math.abs(dx)<=100+r and dy>=50-r and dy<=300+r then return 'reverse' end
end
local function sync(s,frame)
    local tick=frame.tick
    s.media.sounds(frame)
    if s.row.changes then s.title=s.row.changes[frame.titleIndex] or s.row.title end
    local gun=player and player.lenenGun
    for i=0,frame.count-1 do
        local b=frame.shots[i]
        local slot=b.slot
        local o=s.bullets[slot]
        if not (o and IsValid(o)) then
            o=New(Shot,s,slot)
            s.bullets[slot]=o
        end
        o.stamp,o.age=tick,b.age
        o.x,o.y=b.x-192,224-b.y
        o.group=b.flags%2==1 and GROUP.INDES or GROUP.ENEMY_BULLET
        o.colli=b.flags>=2 and b.radius>0
        o.a,o.b=b.radius,b.radius
        s.media.shot(o,b)
        if gun then
            local cancel=gun.normal or flashAction(gun.flash,o.x,o.y,b.radius)
            if cancel then
                local reverse=cancel=='reverse'
                if api.cancel(s.vm,gun.vm,slot,reverse) then
                    o.expired=true;object.RawDel(o);s.bullets[slot]=nil
                end
            end
        end
    end
    if not (gun and gun.normal) then
        for i=0,frame.beams-1 do laser(s,frame.lasers[i],tick) end
    end
    retire(s.bullets,tick)
    retire(s.lasers,tick)
    s.tick,s.count,s.beams,s.invalid=tick,frame.count,frame.beams,frame.invalid
end
-- The second body shares the first body's HP. Le01 4cff8c / 4d0145 and
-- Le02 4c4fc0 / 4c5177 apply bullet and beam strikes to the first body.
-- Forward only collisions. Screen-wide Bomb damage already reaches the boss.
local SecondBody=Class(object,{
    init=function(o,host)
        o.host,o.bound,o.hide=host,false,true
        o.group,o.layer=GROUP.ENEMY,LAYER.ENEMY
        o.a,o.b=host.a,host.b
    end,
    colli=function(o,other)
        local host=o.host
        if not IsValid(host) or not host.colli then return end
        local s=host.lenen
        if not s or s.target~=o or not s.vm or not IsValid(other) then return end
        local before=host.hp
        enemybase.colli(host,other)
        if host.hp<before then s.secondHits=(s.secondHits or 0)+1 end
    end
})
local function stop(s)
    if not s or not s.vm then return end
    if s.field and IsValid(s.field) then object.RawDel(s.field) end
    api.close(s.vm)
    s.vm=nil
    retire(s.bullets,-1)
    retire(s.lasers,-1)
    if s.mobs then retire(s.mobs,-1) end
    if s.pickups then retire(s.pickups,-1) end
    if s.media.active==s then s.media.active=nil end
    if s.target and IsValid(s.target) then object.RawDel(s.target) end
    s.target=nil
    if s.banner and IsValid(s.banner) then object.RawDel(s.banner) end
end

local Mob=Class(enemy,{
    init=function(o,s,v)
        enemy.init(o,v.kind+1,v.hp*s.media.damageUnit,false,false,false)
        o.session,o.slot=s,v.slot
        o.a,o.b=v.radius,v.radius
        o._original_death_effect=function() s.media.sound(s.media.enemyDeath,255) end
    end,
    render=function(o)
        Render(o.sprite,o.x,o.y,o.rotation,o.size,o.size)
        local stats=o.session.media.stats
        stats.mobs=stats.mobs+1
    end,
    kill=function(o)
        local s=o.session
        if s and s.vm and not o.expired then
            local gun=player and IsValid(player) and player.lenenGun
            if gun and gun.vm and o.hp<=0 then api.drop(gun.vm,s.vm,o.slot) end
            api.defeat(s.vm,o.slot)
        end
        enemy.kill(o)
    end,
    del=function(o)
        local s=o.session
        if s and s.vm and not o.expired then api.defeat(s.vm,o.slot) end
    end
})
local function art(number,name)
    local key=('lenen%d-%s'):format(number,name)
    if not CheckRes('img',key) then
        LoadImageFromFile(key,('Resources/LenEn/Le%02d/%s.png'):format(number,name))
    end
    return key
end
-- Use the loose title plates only while no spawn or projectile has appeared.
local Banner=Class(object,{
    init=function(o,s,number)
        o.bound,o.colli,o.layer,o.group=false,false,LAYER.ENEMY,GROUP.GHOST
        o.session=s
        if s.row.road then
            o.title=art(number,'stage-'..s.row.stage..'-0')
            o.subtitle=art(number,'stage-'..s.row.stage..'-1')
            o.text=art(number,'prologue-'..s.row.stage)
        else o.nameplate=art(number,'name-'..s.row.nameplate) end
    end,
    frame=function(o)
        local s=o.session
        if not s.vm or (s.activated or 0)>0 or (s.count or 0)+(s.beams or 0)>0 then object.RawDel(o) end
    end,
    render=function(o)
        SetImageState('white','',Color(155,5,7,19))
        if o.text and ui.OriginalHUD and ui.OriginalHUD.lenen.active() then
            RenderRect('white',-145,131,-18,18)
            SetImageState('white','',Color(255,255,255,255))
            Render(o.timer<90 and o.title or o.subtitle,-7,0,0,.7)
            return
        end
        if o.nameplate then RenderRect('white',-138,138,-52,52)
        else RenderRect('white',-182,182,-96,184) end
        SetImageState('white','',Color(255,255,255,255))
        if o.nameplate then Render(o.nameplate,0,0,0,.8)
        else
            Render(o.title,0,147,0,.9)
            Render(o.subtitle,0,92,0,.9)
            Render(o.text,0,-122,0,.82)
        end
    end
})
local function roadCard(number,row,media)
    local duration=row.ticks/60
    local card=boss.card.New('',0,0,duration,1)
    card.t3=row.ticks
    card.phase_kind,card.phase_name,card.own_phase_display='road',row.title,true
    card.lenen=row
    card.phase_source={chapter=row.chapter,kind='road',source=('Le%02d.exe/scene/%d'):format(number,row.road)}
    function card:init()
        self.x,self.y=0,500
        self.bound,self._colli,self.colli=false,false,false
        self.hide=true
        self._sequence_road_carrier=true
        if self.ui then self.ui.hide=true end
        if self._bosssys and IsValid(self._bosssys.aura) then self._bosssys.aura.hide=true end
        self.lenen={media=media,field=media.field(row),bullets={},lasers={},mobs={},tick=0,row=row,vm=api.road(number,row,ran:Int(1,2147483646))}
        media.active=self.lenen
        if row.start==0 then self.lenen.banner=New(Banner,self.lenen,number) end
    end
    function card:frame()
        local s=self.lenen
        if not s or not s.vm or s.tick>=row.ticks then return end
        local a=api.step(s.vm,player.x+192,224-player.y,0)
        sync(s,a)
        s.tick,s.activated,s.live=a.tick-row.start,a.activated,a.live
        for i=0,a.live-1 do
            local v=a.enemies[i]
            local o=s.mobs[v.slot]
            if not (o and IsValid(o)) then
                o=New(Mob,s,v)
                s.mobs[v.slot]=o
            end
            media.mob(o,v)
            o.x,o.y=v.x-192,224-v.y
            o.stamp=a.tick
        end
        retire(s.mobs,a.tick)
    end
    function card:del()
        stop(self.lenen)
        self.lenen=nil
    end
    return card
end

return function(number)
    local game
    for _,item in ipairs(dofile('mod/GAME/ports/lenen/installed.lua')) do
        if item.game==number then game=item end
    end
    assert(game,'连缘运行库与目录未安装')
    local W={lenen=true,code=game.code,level=game.level,rows={},cards={},game=number}
    _G[game.code],_editor_class[game.code],GameContent.ports[game.level]=W,W,W
    local media=dofile('mod/GAME/ports/lenen/media.lua')(game)
    W.media=media
    W.routes=game.routes
    W.hudInstalled=FileExist(('Resources/LenEn/Le0%d/hud/ready.lua'):format(number))
    -- Sequence exit, chapter restart and normal completion can call stop twice.
    function W.stop()
        stop(media.active)
        if player and IsValid(player) and player.native_level==game.level then
            stop(player.lenenGun)
            if player.lenenStory then player.lenenStory,player.dialog=nil,false end
        end
    end
    W.story=dofile('mod/GAME/ports/lenen/story.lua')(game,media)
    dofile('mod/GAME/ports/lenen/pilot.lua')(game,api,laser,retire,art,media)
    local rows=dofile(game.path)
    local rewards=dofile(game.rewards)
    local bands={}
    local spellGroups={}
    for _,row in ipairs(rows) do
        if not row.road and row.effect>0 then
            local group=(row.character*7+row.rank)*10+row.stage
            local list=spellGroups[group] or {}
            spellGroups[group]=list
            list[#list+1]=row
            row.spellNo=#list
        end
    end
    for _,list in pairs(spellGroups) do
        for _,row in ipairs(list) do row.spellCount=#list end
    end
    local function register(row)
        local chapter=row.stage==8 and 'EX+α' or row.stage==7 and 'EX' or tostring(row.stage)
        local band=('le%d_%d_%s'):format(number,row.stage,row.road and 'r' or row.mid and 'm' or 'b')
        if not bands[band] then
            boss.Define(band,game.title..(row.road and ' · 道中' or row.mid and ' · 中首领' or ' · 首领'),nil,nil,{0,112},nil,'img_void',game.level)
            bands[band]=true
        end
        row.chapter=chapter
        if row.road then
            row.role='road'
            local card=roadCard(number,row,media)
            local label=('%s · %s · %s面 %s'):format(game.ranks[row.rank+1],game.routes[row.character+1],chapter,row.title)
            boss.card.add({{card,band}},game.level,label,row.id)
            W.cards[row.id]=card
            return
        end
        -- The source treats timeouts as captures only in boss state 2. Le01
        -- sets it in 42fe10, Le02 at 428f4b, 4640a2 and 460937.
        row.survival=number==1 and row.stage==7 and (row.slot==18 or row.slot==19)
            or number==2 and (row.extension or row.stage==7 and (row.slot==2 or row.slot==19))
            or number==3 and row.stage==7 and row.slot==19 -- 471889 sets state 2 on the first tick.
        local duration=row.ticks/60
        local protected=row.survival and duration or 0
        -- check_balance.py replays the common first pilot's focused full-power fire.
        -- Only the project HP unit changes. step() feeds the raw health fraction back.
        local projectHP=row.hp*media.damageUnit
        local card=boss.card.New(row.title,protected,protected,duration,projectHP)
        row.role=card.is_sc and 'spell' or 'nonspell'
        row.chapter=chapter
        card.lenen=row
        card.phase_source={chapter=chapter,kind=row.role,source=('Le%02d.exe/%x'):format(number,row.routine)}
        function card:init()
            local s={bullets={},lasers={},tick=0,row=row,vm=api.open(number,row,ran:Int(1,2147483646))}
            s.media,s.field=media,media.field(row)
            self.lenenAward=nil
            s.actor=media.boss(row,false)
            if number==2 and row.stage==5 or number==3 and row.stage==4 then s.extra=media.boss(row,true) end
            self.lenen=s
            media.active=s
            if row.nameplate then s.banner=New(Banner,s,number) end
            self.x,self.y=0,124
            self.a,self.b=25,25
            self.bound=false
            self._colli,self.colli=true,true
        end
        function card:frame()
            local s=self.lenen
            if not s or not s.vm or s.tick>=row.ticks then return end
            local a=api.step(s.vm,player.x+192,224-player.y,math.ceil(row.hp*self.hp/self.maxhp))
            self.x,self.y=a.x-192,224-a.y
            s.second=a.second>0
            s.x2,s.y2=a.x2-192,224-a.y2
            if a.second==1 then
                if not (s.target and IsValid(s.target)) then s.target=New(SecondBody,self) end
                s.target.x,s.target.y,s.target.colli=s.x2,s.y2,self.colli
            elseif s.target then
                if IsValid(s.target) then object.RawDel(s.target) end
                s.target=nil
            end
            sync(s,a)
        end
        function card:render()
            local s=self.lenen
            if not s then return end
            local frame=math.floor(s.tick/10)%4
            Render(media.image('boss',s.actor,frame),self.x,self.y)
            if s.second then Render(media.image('boss',s.extra or s.actor,frame),s.x2,s.y2) end
            media.stats.bosses=media.stats.bosses+1
        end
        function card:del()
            local s=self.lenen
            local gun=player and IsValid(player) and player.lenenGun
            if s and s.vm and gun and gun.vm and s.tick>0
                and (self.hp<=0 or self.timeout or s.tick>=row.ticks) then
                local captured=self.chip_bonus and self.bombchip_bonus and self.sc_bonus
                    and (row.survival or not self.timeout)
                local base=row.effect>0 and assert(rewards[row.id]) or 0
                local result=api.finish(gun.vm,s.vm,base,captured,row.survival)
                gun:award(result,NativePlayers.state())
                s.bonus=result.bonus
                self.lenenAward=result.bonus
                if self.sc_bonus then self.sc_bonus=result.bonus end
            end
            stop(s)
            self.lenen=nil
        end
        local label=('%s · %s · %s面 %s %02d · %s'):format(game.ranks[row.rank+1],
            game.routes[row.character+1],chapter,row.mid and '中首领' or '首领',row.slot+1,
            card.is_sc and row.title or '非符')
        boss.card.add({{card,band}},game.level,label,row.id)
        W.cards[row.id]=card
    end
    -- Preserve old spell list indices even after installing the road data.
    local function attach(row)
        register(row)
        local list=_sc_pr_table[game.level]
        row.index=#list
    end
    for _,row in ipairs(rows) do if not row.road then attach(row) end end
    for _,row in ipairs(rows) do if row.road then attach(row) end end
    for _,row in ipairs(rows) do
        W.rows[#W.rows+1]={id=row.id,index=row.index,unit=_sc_pr_table[game.level][row.index],
            chapter=row.chapter,role=row.role,stage=row.stage,difficulty=row.rank,
            character=row.character,extension=row.extension,waitBefore=row.waitBefore}
    end
    function W.finalSpell(row)
        -- Only a completed non-continued native route reaches this point.
        -- Le02 4c6957 checks stage 6, the continue flag and 3000 cloud flowers.
        local gun=player and IsValid(player) and player.lenenGun
        if number~=2 or row.stage~=6 or not gun or not gun.vm then return end
        local run=lstg.var.sequence_run
        if (run.continues or 0)>0 or run.lenenExtension then return end
        local state=NativePlayers.state()
        run.lenenFlower=state.flower
        if not api.exchange(gun.vm) then return end
        for _,unit in ipairs(W.rows) do
            if unit.extension and unit.character==row.character and unit.difficulty==row.rank then
                run.lenenExtension=unit.id
                return unit
            end
        end
        error('Missing Le02 stage 6 extension')
    end
    function W.units() return W.rows end
    W.validation_manifest={game='le0'..number,complete=false,cases=rows}
    return W
end
