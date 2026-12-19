-- Xbox 360 版 Arcade / Ver 1.5 / Ultra 五面关底。整战与单管共用相同的控制器。
local Model=dofile('mod/GAME/futari15/model.lua')
local Art=dofile('mod/GAME/futari15/art.lua')(Model)
local slow=dofile('mod/GAME/cave/slow.lua')
local weights
local U,scale=Model.math.unit,Art.scale
local function remove(o)
    if o and IsValid(o) then object.RawDel(o) end
end

-- 8814ba58 从 8830ec20 选择 Ultra 的机体表。四种机体判定半宽 1、半高 2。
-- 项目机体以判定点为中心，不套用原机体相对行走图的正负 1 像素偏移。
local function contact(o,p)
    local x,y=Art.input(p.x,p.y)
    local b=o.futari_shot
    return not b.dead and math.abs(math.floor(x/U)-math.floor(b.x/U))<=1
        and math.abs(math.floor(y/U)-math.floor(b.y/U))<=2
end
local bulletContact={contactTest=contact}
local Shot=Class(object)
local function sync(o)
    local b=o.futari_shot
    if b.dead then
        b.object=nil
        object.RawDel(o)
        return
    end
    o.x,o.y=Art.project(b.x,b.y)
end
function Shot:init(b)
    self.futari_shot,b.object=b,self
    self.group,self.layer=GROUP.ENEMY_BULLET,LAYER.ENEMY_BULLET+b.z*.001
    self.bound,self.vx,self.vy=false,0,0
    -- 两个坐标分别向下取整，粗筛每边多留一个源像素。精判见 88154e50。
    self.a,self.b,self.rect=2*scale,3*scale,true
    self.native_actor_collision=bulletContact
    self.colli=b.kind~=135 and b.kind~=136
    sync(self)
end
function Shot:frame() sync(self) end
function Shot:render() Art.bullet(self.futari_shot,self.x,self.y) end
function Shot:del()
    local b=self.futari_shot
    b.dead,b.object=true,nil
end
Shot.kill=Shot.del
local function spawn(b) New(Shot,b) end

local Actor=Class(boss)
local Part=Class(object)
function Actor:colli(other)
    -- 相邻受弹框重叠时，同一个穿透弹每帧只结算一次。
    if other.futari_target==self and other.futari_frame==self.timer then return end
    other.futari_target,other.futari_frame=self,self.timer
    enemybase.colli(self,other)
end
function Part:init(owner,a,b)
    self.owner,self.bound,self.group=owner,false,GROUP.ENEMY
    self.rect,self.a,self.b=true,a*scale,b*scale
    self.colli=false
end
function Part:colli(other)
    if IsValid(self.owner) then Actor.colli(self.owner,other) end
end
local function solid(o,on)
    o.colli=on
    SetAttr(o,'colli',on)
end
local function position(o,s)
    -- 88256e20 两个长方形共用锚点。眼部随第三管的第二个控制器开关。
    local x=s.x+2*U
    local y=s.y+Model.math.trunc(s.oy[1]/10)
    o.x,o.y=Art.project(x,y-28*U)
    o.a,o.b,o.rect=56*scale,49*scale,true
    s.upper.x,s.upper.y=Art.project(x,y+48*U)
    s.eyePart.x,s.eyePart.y=Art.project(s.eyeX,s.eyeY)
    solid(o,true)
    solid(s.upper,true)
    solid(s.eyePart,s.eyeBox==true)
end
local function clear(s)
    if not s then return end
    for _,b in ipairs(s.live) do
        remove(b.object)
        b.dead,b.object=true,nil
    end
    s.live,s.queue={},{}
    remove(s.upper)
    remove(s.eyePart)
    s.upper,s.eyePart=nil,nil
end
local function prepare(scene)
    Art.load()
    local w=lstg.world
    local l,r,previous=w.pl,w.pr,lstg.var.timeslow
    if not weights then weights=dofile('mod/GAME/cave/v15/data.lua').weights[10] end
    w.pl,w.pr=-120*scale,120*scale
    lstg.var.power=400
    return function()
        clear(scene.futari)
        scene.futari=nil
        w.pl,w.pr=l,r
        lstg.var.timeslow=previous
    end
end

-- 项目机体使用独立的伤害单位，保留原始三段 HP 以便校正单位。
local damageUnit=1024
local function makeCard(bar,name)
    local card=boss.card.New('',0,0,300,Model.hp[bar]/damageUnit)
    card.phase_name,card.phase_kind=name,'boss'
    card.futari_bar,card.boss_names=bar,{Actor.name}
    function card:before()
        solid(self,false)
        if not self.futari_previous then return end
        Model.transition(self.futari_previous,function(s)
            self.x,self.y=Art.project(s.x+2*U,s.y-28*U)
            task.Wait(1)
        end)
    end
    function card:init()
        local old=self.futari_previous
        local seed=old and old.seed or ran:Int(0,0x7fffffff)
        local s=Model.new(bar,seed,spawn,old)
        self.futari,stage.current_stage.futari=s,s
        self.futari_previous=nil
        self.vx,self.vy=0,0
        s.upper,s.eyePart=New(Part,self,104,32),New(Part,self,16,16)
        position(self,s)
    end
    function card:frame()
        local s=self.futari
        if not s then return end
        local valid=player and IsValid(player)
        local x,y=Art.input(valid and player.x or 0,valid and player.y or 0)
        Model.step(s,x,y,not valid or player.death>0)
        if lstg.var.__cave_version then
            local n=#s.live
            lstg.var.timeslow=slow.futari(weights,n,n+#Model.tables.layouts[s.arms and 2 or s.bar],0)
        end
        position(self,s)
    end
    function card:del()
        if lstg.var.__cave_version then lstg.var.timeslow=1 end
        solid(self,false)
        clear(self.futari)
        self.futari_previous,self.futari=self.futari,nil
        stage.current_stage.futari=nil
    end
    return card
end
local UI=Class(boss.ui)
function UI:render()
    local hp=self.drawhp
    self.drawhp=false
    boss.ui.render(self)
    self.drawhp=hp
end
Actor.StageLevel,Actor.name,Actor.cards=102,'五面关底',{}
Actor.prepare_practice=prepare
function Actor:init(cards)
    boss.init(self,0,0,cards,nil,'All',Actor.name,'img_void')
    self.ui.class=UI
    self.otherboss={}
    self._bosssys.aura.hide=true
end
function Actor:render()
    boss.render(self)
    local s=self.futari or self.futari_previous
    if s and not self.hide then Art.body(s) end
end
_editor_boss.futari15102=Actor
for bar=1,3 do
    local label='第五面关底 · Ultra · 第 '..bar..' 管'
    boss.card.add({{makeCard(bar,label),'futari15'}},102,label,923000+bar)
end

stage.group.New('menu',{},'Futari15',true,1)
local scene=stage.group.AddStage('Futari15','futari15@Futari15',true)
scene.level,scene.displayname=102,'虫姬双人 1.5'
stage_selects[102]={id=102,title=scene.displayname,pulse=0,stage=scene,preview=Art.preview,unlock_way=function() return true end}
function scene:init()
    self:Option(nil,nil)
    local f=CavePractice and CavePractice.byKey[lstg.var.cave_key]
    local selected=f and f.actor or Actor
    self.practice_cleanup=selected.prepare_practice(self)
    self:Task(function()
        local b=New(selected,selected.cards)
        while IsValid(b) do task.Wait(1) end
    end)
    self:Next()
end
function scene:del()
    if self.practice_cleanup then self.practice_cleanup();self.practice_cleanup=nil end
end
