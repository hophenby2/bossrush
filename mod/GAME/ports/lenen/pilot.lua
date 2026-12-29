-- Original player emitters and movement constants. The shared player controller
-- owns input, spell use, lives and respawn. The VM retains the original shot slots.
return function(game,api,laser,retire,art)
    local PilotShot=Class(object)
    function PilotShot:init(owner,slot)
        self.layer,self.group=LAYER.PLAYER_BULLET,GROUP.PLAYER_BULLET
        self.bound,self.session,self.slot=false,owner,slot
    end
    function PilotShot:kill()
        local s=self.session
        if not self.expired and s.vm then api.remove(s.vm,self.slot,self.age) end
    end
    PilotShot.del=PilotShot.kill
    function PilotShot:render()
        Render('reimu_bullet_blue',self.x,self.y,self.rot)
    end
    local machines={}
    -- 4c54f3, 4c5511, 4c5530 / 4b955e, 4b957c, 4b959a. Focus halves the velocity.
    local speed=game.game==1 and {3.5,5,4} or {3.5,5,4,4}
    local graze=game.game==1 and {16.5,17,17} or {16.5,17,21,17}
    for i,name in ipairs(game.routes) do
        machines[i]={id=('le%02d_p%d'):format(game.game,i-1),name=name..' · 原作射击',
            fast=speed[i],slow=speed[i]*.5,character=i-1,radius=i==1 and 2.5 or 3,
            graze=graze[i],art='reimu'}
    end
    local A={spawn=NativePlayers.spawnStandard,respawnY=-208,lateFrame=true,ownBomb=true}
    function A.images()
        local a={}
        for i=1,24 do a[i]='reimu_player'..i end
        return a
    end
    function A.reset(s,v)
        local m=NativePlayers.machine(game.level,v.native_player_id)
        local stocks=game.game==1 and {4,2,5} or {4,2,3,5}
        s.life,s.bombs,s.power=2,stocks[m.character+1],500
        s.lenen,s.flash=true,0
        v.lifeleft,v.bomb,v.bomb_used,v.graze=s.life,s.bombs,0,0
    end
    function A.init(p)
        p.A,p.B,p.grazeRadius=p.machine.radius,p.machine.radius,p.machine.graze
        p.lenenGun={pilot=true,vm=api.pilot(game.game,p.machine.character,ran:Int(1,2147483646)),bullets={},lasers={}}
        if p.machine.character<#machines-1 then
            p.lenenGun.bombPlate=art(game.game,'bom-'..p.machine.character)
            p.lenenGun.flashPlate=art(game.game,'flash-'..p.machine.character)
        end
    end
    function A.shoot(p) p.lenenShoot=true end
    -- 4cd1ca / 4c204a. Suzumi charges half as fast. Kuroji gets another 50.
    function A.graze()
        local state=NativePlayers.state()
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
    function A.bomb(p,s)
        local gun=p.lenenGun
        if gun.flash or gun.normal then return false end
        if p.slow==1 or p.hit then
            if s.bombs<1 then return false end
            local duration=api.bomb(gun.vm,rank(),s.bombs)
            s.bombs=s.bombs-1
            gun.normal=duration+1
            p.bombTime=duration+1
            p.protect=math.max(p.protect,duration+50)
            lstg.var.bomb_used=(lstg.var.bomb_used or 0)+1
        else
            if s.flash<6000 then return false end
            local c=p.machine.character
            local kind=c==#machines-1 and 3 or c
            gun.flash={kind=kind,x=p.x,y=p.y,tick=0}
            s.flash=kind==3 and 3600 or 0
            p.bombTime=1
        end
        PlaySound('nep00',.5)
        return true
    end
    function A.render(p)
        local f=p.lenenGun.flash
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
        local a=api.shoot(s.vm,p.x+192,224-p.y,state.power,p.lenenShoot,p.slow==1)
        p.lenenShoot=false
        s.tick,s.count,s.beams=a.tick,a.count,a.beams
        for i=0,a.count-1 do
            local b=a.shots[i]
            local o=s.bullets[b.slot]
            if not (o and IsValid(o)) then o=New(PilotShot,s,b.slot);s.bullets[b.slot]=o end
            o.stamp,o.age=a.tick,b.age
            o.x,o.y=b.x-192,224-b.y
            o.rot=-math.deg(b.angle)-90
            o.a,o.b=b.radius,b.radius
            -- On hit the original pool tests core+0x4c before releasing a slot.
            -- Preserve piercing shots, including Suzumi's, until the VM retires them.
            o.killflag=b.flags%2==1
            o.colli=b.damage>0 and b.radius>0
            o.dmg=b.damage*115.5/9300
            o.hide=b.alpha<=0 or b.scale==0
        end
        for i=0,a.beams-1 do laser(s,a.lasers[i],a.tick) end
        retire(s.bullets,a.tick)
        retire(s.lasers,a.tick)
        if a.bombDamage>0 then
            object.EnemyNontjtDo(function(o)
                if o.colli and not o.protect then Damage(o,a.bombDamage*115.5/9300) end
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
