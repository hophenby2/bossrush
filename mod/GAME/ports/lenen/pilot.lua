-- Original player emitters and movement constants. The shared player controller
-- owns input, spell use, lives and respawn. The VM retains the original shot slots.
return function(game,api,laser,retire,art,media)
    local PilotShot=Class(object)
    function PilotShot:init(owner,slot)
        self.layer,self.group=LAYER.PLAYER_BULLET,GROUP.PLAYER_BULLET
        self.bound,self.session,self.slot=false,owner,slot
        self.lenenGun=owner
    end
    function PilotShot:kill()
        local s=self.session
        if not self.expired and s.vm then api.remove(s.vm,self.slot,self.age) end
    end
    PilotShot.del=PilotShot.kill
    function PilotShot:render()
        media.draw(self)
    end
    local Pickup=Class(object,{
        init=function(o)
            o.group,o.bound,o.colli,o.layer=GROUP.GHOST,false,false,LAYER.ITEM
        end,
        render=function(o)
            Render(o.image,o.x,o.y,o.rotation)
            media.stats.items=media.stats.items+1
        end
    })
    local team=game.game==3
    -- Le03 4dfdd1..4dff57, ordered by team and member.
    local velocity={3.5,5,4.5,4,4,3.5,3,3}
    local circle={16.5,17,17,17,21,17,17,17}
    local machines={}
    -- 4c54f3, 4c5511, 4c5530 / 4b955e, 4b957c, 4b959a. Focus halves the velocity.
    local speed=game.game==1 and {3.5,5,4} or {3.5,5,4,4}
    local graze=game.game==1 and {16.5,17,17} or {16.5,17,21,17}
    for i,name in ipairs(game.routes) do
        if team then speed[i],graze[i]=velocity[2*i-1],circle[2*i-1] end
        machines[i]={id=('le%02d_p%d'):format(game.game,i-1),name=name..' · 原作射击',
            fast=speed[i],slow=speed[i]*.5,character=i-1,radius=i==1 and 2.5 or 3,
            graze=graze[i],art='reimu'}
    end
    local A={spawn=NativePlayers.spawnStandard,respawnY=-208,lateFrame=true,ownBomb=true}
    function A.images(p,m)
        local a={}
        for i=1,24 do a[i]=media.image('pilot',media.portrait(m.character),i-1) end
        return a
    end
    local stocks=team and {3,4,2,5} or game.game==1 and {4,2,5} or {4,2,3,5}
    local function member(p,front)
        local id=p.machine.character*2+front
        local artID=math.min(id,6)
        local s=p.lenenGun
        s.member=front
        s.standby=math.min(p.machine.character*2+1-front,6)
        local images={}
        for i=1,24 do images[i]=media.image('pilot',artID,i-1) end
        p.imgs=images
        p.hspeed,p.lspeed=velocity[id+1],velocity[id+1]*.5
        p.A,p.B,p.grazeRadius=id==0 and 2.5 or 3,id==0 and 2.5 or 3,circle[id+1]
        if artID<6 then
            s.bombPlate=art(3,'bom-'..artID)
            s.flashPlate=art(3,'flash-'..artID)
        end
    end
    function A.reset(s,v)
        local m=NativePlayers.machine(game.level,v.native_player_id)
        local run=v.sequence_key and not v.sc_group and not v.sequence_practice_chapter
        local normal=run and OriginalSequence.catalog.get(v.sequence_key)
        -- 4c50b2 / 4b8fbc: +0x19 is independent of the Extra flag at +0x14.
        -- The standard game starts at zero. Chapter and spell practice use full power.
        local power=normal and 0 or 500
        local rank=normal and normal.rank
        local lives=(rank==0 or rank==1 or rank==4) and 3 or 2
        s.life,s.bombs,s.power=lives,stocks[m.character+1],power
        s.startPower=power
        if team then s.souls,s.reservePower,s.bottle,s.flashMax=0,power,0,4000 end
        s.lenen,s.flash,s.flower,s.points,s.totalPoints=true,0,0,0,0
        v.lifeleft,v.bomb,v.bomb_used,v.graze=s.life,s.bombs,0,0
    end
    function A.miss(p,s)
        local gun=p.lenenGun
        s.power=api.miss(gun.vm,p.x+192,224-p.y,s.power)
        s.bombs=stocks[p.machine.character+1]
        -- The shared death controller deducts the life and starts respawn.
    end
    local function award(s,a,state)
        state.bombs=state.bombs+a.bombPickups-s.addedBombs
        state.life=state.life+a.lives-s.addedLives
        state.points,state.totalPoints,state.flower=a.points,a.totalPoints,a.flower
        if team then
            state.souls,state.reservePower,state.bottle,state.flash=a.souls,a.reservePower,a.bottle,a.flashCharge
            s.reserveX,s.reserveY=a.reserveX-192,224-a.reserveY
        end
        s.score,s.addedBombs,s.addedLives=a.score,a.bombPickups,a.lives
        s.collected,s.drops,s.kills=a.collected,a.drops,a.kills
        s.phaseDrops,s.cancelDrops,s.hits=a.phaseDrops,a.cancelDrops,a.hits
        s.captures=a.captures
        lstg.var.lifeleft,lstg.var.bomb,lstg.var.score=state.life,state.bombs,s.score
    end
    local function shotHit(s)
        if not s.vm then return end
        local delta=api.hit(s.vm)
        s.score=s.score+delta
        lstg.var.score=s.score
    end
    function A.init(p)
        p.A,p.B,p.grazeRadius=p.machine.radius,p.machine.radius,p.machine.graze
        p.lenenGun={pilot=true,media=media,pickups={},score=0,addedBombs=0,addedLives=0,award=award,shotHit=shotHit,vm=api.pilot(game.game,p.machine.character,ran:Int(1,2147483646)),bullets={},lasers={}}
        if team then member(p,0)
        elseif p.machine.character<#machines-1 then
            p.lenenGun.bombPlate=art(game.game,'bom-'..p.machine.character)
            p.lenenGun.flashPlate=art(game.game,'flash-'..p.machine.character)
        end
    end
    function A.shoot(p) p.lenenShoot=true end
    -- 4cd1ca / 4c204a. Suzumi charges half as fast. Kuroji gets another 50.
    function A.graze()
        local state=NativePlayers.state()
        if team then
            if player and player.lenenGun and player.lenenGun.vm then state.flash=api.graze(player.lenenGun.vm) end
            return
        end
        local pilot=NativePlayers.machine(game.level,lstg.var.native_player_id).character
        local gain=pilot==#machines-1 and 75 or pilot==2 and 200 or 150
        state.flash=math.min(6000,state.flash+gain)
    end
    local function rank()
        local v=lstg.var
        if v.sc_group then
            return _sc_pr_table[game.level][v.sc_group[2]].sc_group[1].card.lenen.rank
        end
        return assert(OriginalSequence.catalog.get(v.sequence_key)).rank
    end
    function A.beforeHit(p,other,s)
        if team and s.bottle>0 and s.bombs>0 then return A.bomb(p,s,true) end
    end
    function A.bomb(p,s,automatic)
        local gun=p.lenenGun
        if not gun.vm or gun.flash or gun.normal then return false end
        if p.slow==1 or p.hit or team and automatic==true then
            if s.bombs<1 then return false end
            local duration=api.bomb(gun.vm,rank(),s.bombs)
            s.bombs=s.bombs-1
            gun.normal=duration+1
            p.bombTime=duration+1
            p.protect=math.max(p.protect,duration+50)
            lstg.var.bomb_used=(lstg.var.bomb_used or 0)+1
        else
            if s.flash<(s.flashMax or 6000) then return false end
            if team then member(p,api.flash(gun.vm)) end
            local c=p.machine.character
            local kind=c==#machines-1 and 3 or c
            gun.flash={kind=kind,x=p.x,y=p.y,tick=0}
            s.flash=kind==3 and 3600 or 0
            p.bombTime=1
        end
        return true
    end
    function A.render(p)
        media.stats.players=media.stats.players+1
        local gun=p.lenenGun
        if team and gun.reserveX then
            local image=media.image('pilot',gun.standby,math.floor(gun.tick/10)%8)
            SetImageState(image,'',Color(170,255,255,255))
            Render(image,gun.reserveX,math.max(-217,gun.reserveY),0,.65)
            SetImageState(image,'',Color(255,255,255,255))
        end
        local f=gun.flash
        if not f then return end
        SetImageState('white','',Color(88,123,214,255))
        if f.kind==0 then misc.SectorRender(f.x,f.y,47,50,0,360,48,0)
        elseif f.kind==1 then
            local r=15-f.tick*7/15
            RenderRect('white',f.x-r,f.x+r,-224,224)
            RenderRect('white',-192,192,f.y-r,f.y+r)
        elseif f.kind==2 then RenderRect('white',f.x-100,f.x+100,f.y+50,f.y+300) end
        SetImageState('white','',Color(255,255,255,255))
    end
    function A.frame(p,state)
        local s=p.lenenGun
        if not s.vm then return end
        local a=api.shoot(s.vm,p.x+192,224-p.y,state.power,p.lenenShoot,p.slow==1)
        media.sounds(a)
        if team and a.member~=s.member then member(p,a.member) end
        state.power=a.power
        award(s,a,state)
        for i=0,a.pickupCount-1 do
            local b=a.pickups[i]
            local o=s.pickups[b.slot]
            if not (o and IsValid(o)) then
                o=New(Pickup)
                s.pickups[b.slot]=o
            end
            o.x,o.y=b.x-192,224-b.y
            o.stamp,o.rotation=a.tick,-math.deg(b.angle)
            o.image=media.image('item',b.kind)
        end
        retire(s.pickups,a.tick)
        p.lenenShoot=false
        s.tick,s.count,s.beams=a.tick,a.count,a.beams
        for i=0,a.count-1 do
            local b=a.shots[i]
            local o=s.bullets[b.slot]
            if not (o and IsValid(o)) then o=New(PilotShot,s,b.slot);s.bullets[b.slot]=o end
            o.stamp,o.age=a.tick,b.age
            o.x,o.y=b.x-192,224-b.y
            media.shot(o,b)
            o.a,o.b=b.radius,b.radius
            -- On hit the original pool tests core+0x4c before releasing a slot.
            -- Preserve piercing shots, including Suzumi's, until the VM retires them.
            o.killflag=b.flags%2==1
            o.colli=b.damage>0 and b.radius>0
            o.dmg=b.damage*media.damageUnit
        end
        for i=0,a.beams-1 do laser(s,a.lasers[i],a.tick) end
        retire(s.bullets,a.tick)
        retire(s.lasers,a.tick)
        if a.bombDamage>0 then
            object.EnemyNontjtDo(function(o)
                if o.colli and not o.protect then Damage(o,a.bombDamage*media.damageUnit) end
            end)
        end
        if s.normal then
            s.normal=s.normal-1
            if s.normal<=0 then s.normal=nil end
        end
        local f=s.flash
        if f then
            f.tick=f.tick+1
            if f.kind==3 then
                if not p._playersys.keyState.spell or state.flash<=0 then s.flash=nil
                else state.flash=math.max(0,state.flash-60);p.protect=math.max(p.protect,1) end
            elseif f.tick>({50,30,20})[f.kind+1] then s.flash=nil end
        end
        lstg.var.lifeleft,lstg.var.bomb=state.life,state.bombs
    end
    NativePlayers.register(game.level,game.code..'@BossRush',machines,A)
end
