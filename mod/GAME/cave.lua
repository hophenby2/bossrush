-- 三个版本使用各自的控制器与素材。原作的任务、弹池和判定均按逻辑帧推进。
local C=dofile('mod/GAME/cave/catalog.lua')
local M=dofile('mod/GAME/cave/model.lua')
local bit=require('bit')
local scale=M.scale
local function drop(o) if o and IsValid(o) then object.RawDel(o) end end
local function image(s,id)
    local name=s.names[id]
    if name then return name end
    local a=s.art
    local r=a[id]
    if not r then return end
    local file=a.files[r[1]]
    local tex='cave_'..file
    name=tex..'_'..s.fight.ver..'_'..id
    local pool=GetResourceStatus()
    SetResourceStatus('stage')
    if not CheckRes('tex',tex) then LoadTexture(tex,'Resources/cave/'..file..'.png') end
    if not CheckRes('img',name) then LoadImage(name,tex,r[2],r[3],r[4],r[5]) end
    SetResourceStatus(pool)
    s.names[id]=name
    return name
end
local function paint(s,r)
    if not r then return end
    local name=s.names[r.id]
    if not name then return end
    local x,y=M.project(r.x,r.y)
    local z=scale/s.art.scale
    local flags=s.vm.W(r.ptr)
    local h=bit.band(flags,0x4000000)~=0 and -z or z
    local v=bit.band(flags,0x8000000)~=0 and -z or z
    local color=s.vm.W(r.ptr+0x30)
    -- 原作的灰度阴影用于乘色，按普通透明图绘制会覆盖整个虫体。
    if bit.band(flags,0x23f0000)==0x2060000 then
        SetImageState(name,'mul+mul',255,255,255,255)
        Render(name,x,y,0,h,v)
        SetImageState(name,'',255,255,255,255)
        return
    end
    local blend=bit.band(flags,0x300000)
    if color==0x808080 and blend==0 then
        Render(name,x,y,0,h,v)
        return
    end
    local function channel(n) return math.min(255,bit.band(bit.rshift(color,n),255)*2) end
    local alpha=blend==0 and 255 or bit.band(bit.rshift(flags,8),255)
    SetImageState(name,blend==0x200000 and 'mul+add' or '',alpha,channel(16),channel(8),channel(0))
    Render(name,x,y,0,h,v)
    SetImageState(name,'',255,255,255,255)
end
local contact={}
function contact.contactTest(o,p)
    local q=o.shot
    local x,y=M.input(p.x,p.y)
    return q.active and not q.dead and math.abs(math.floor(x/65536)-math.floor(q.x/65536))<=1
        and math.abs(math.floor(y/65536)-math.floor(q.y/65536))<=2
end
local Shot=Class(object)
local function sync(o)
    local q=o.shot
    if q.dead or not IsValid(o.owner) then drop(o) return end
    o.x,o.y=M.project(q.x,q.y)
    o.colli=q.active
end
function Shot:init(owner,q)
    self.owner,self.shot,q.object=owner,q,self
    self.group,self.layer=GROUP.ENEMY_BULLET,LAYER.ENEMY_BULLET
    self.bound,self.vx,self.vy=false,0,0
    self.rect,self.a,self.b=true,2*scale,3*scale
    self.native_actor_collision=contact
    sync(self)
end
function Shot:frame() sync(self) end
function Shot:render()
    local s=IsValid(self.owner) and self.owner.cave
    if s and not self.shot.dead then paint(s,self.shot.sprite) end
end
function Shot:del()
    local s=IsValid(self.owner) and self.owner.cave
    local q=self.shot
    if s and not q.dead then s.cancel[q.ptr]=true end
    q.object=nil
end
Shot.kill=Shot.del

local Part=Class(object)
function Part:init(owner)
    self.owner,self.group,self.bound,self.rect=owner,GROUP.ENEMY,false,true
end
function Part:colli(other)
    local a=self.owner
    if not IsValid(a) or not a.cave or other.cave_owner==a and other.cave_frame==a.timer then return end
    other.cave_owner,other.cave_frame=a,a.timer
    a.cave_hit=self.target
    enemybase.colli(a,other)
    a.cave_hit=nil
end
local function clear(a)
    local s=a and IsValid(a) and a.cave
    if not s then return end
    a.cave=nil
    for _,b in pairs(s.shots) do b.dead=true drop(b.object) end
    for _,p in ipairs(s.parts) do drop(p) end
    lstg.var.timeslow=s.previous
end
local function prepare(scene)
    local world=lstg.world
    local l,r,t=world.pl,world.pr,lstg.var.timeslow
    world.pl,world.pr=-120*scale,120*scale
    lstg.var.power=400
    return function()
        clear(scene.caveBoss)
        scene.caveBoss=nil
        world.pl,world.pr,lstg.var.timeslow=l,r,t
    end
end
local function project(a,s)
    for _,r in ipairs(s.body) do image(s,r.id) end
    for _,q in pairs(s.shots) do
        if q.sprite then image(s,q.sprite.id) end
        if not q.object then New(Shot,a,q) end
    end
    for i,q in ipairs(s.targets) do
        local p=s.parts[i] or New(Part,a)
        s.parts[i]=p
        p.target=q
        p.x,p.y=M.project(q.x,q.y)
        p.a,p.b=q.a*scale,q.b*scale
        if i==1 then a.x,a.y=p.x,p.y end
    end
    for i=#s.parts,#s.targets+1,-1 do drop(s.parts[i]) s.parts[i]=nil end
end
local UI=Class(boss.ui)
function UI:render()
    local hp,time=self.drawhp,self.drawtime
    self.drawhp,self.drawtime=false,false
    boss.ui.render(self)
    local s=IsValid(self.boss) and self.boss.cave
    if s and s.health and s.health>0 and s.capacity>0 and not s.done then
        local prev=lstg.viewmode
        SetViewMode('world')
        SetImageState('white','',190,42,18,39)
        RenderRect('white',-164,164,205,208)
        SetImageState('white','',238,251,119,153)
        RenderRect('white',-164,-164+328*math.min(1,s.health/s.capacity),205,208)
        SetImageState('white','',255,255,255,255)
        SetViewMode(prev)
    end
    self.drawhp,self.drawtime=hp,time
end
-- GetDamageHandler 对普通敌人从 class.base 取伤害函数。
local Bridge=Class(boss)
function Bridge:take_damage(dmg)
    local s=self.cave
    if not s or self.protect then return end
    local q=self.cave_hit or s.targets[1]
    if q then M.damage(s,q,math.floor(dmg*self.dmg_factor*self.DMG_factor*self.astral_dmg_factor*1024+.5)) end
end
Bridge.take_damage2=Bridge.take_damage
local function register(f)
    local Actor=Class(Bridge)
    f.actor=Actor
    Actor.StageLevel,Actor.name,Actor.cards=f.level,f.name,{}
    Actor.prepare_practice=prepare
    function Actor:init(cards)
        boss.init(self,0,202,cards,nil,'All',f.name,'img_void')
        self.ui.class=UI
        self.otherboss={}
        self._bosssys.aura.hide=true
    end
    function Actor:render()
        boss.render(self)
        local s=self.cave
        if s and not self.hide then
            for _,r in ipairs(s.body) do paint(s,r) end
        end
    end
    local key='cave_'..f.key
    _editor_boss[key..f.level]=Actor
    -- 整战为一个练习单元，阶段和受弹由原作回调推进，宿主只负责结算。
    local card=boss.card.New('',0,0,3600,1)
    card.phase_name,card.phase_kind=f.name,'boss'
    card.cave_key,card.boss_names=f.key,{f.name}
    function card:init()
        local s=M.new(f,ran:Int(0,0x7fffffff))
        s.art=s.art or dofile('mod/GAME/cave/'..f.ver..'/art.lua')
        s.parts,s.names,s.previous={},{},lstg.var.timeslow
        self.cave=s
        stage.current_stage.caveBoss=self
        self.vx,self.vy=0,0
        self.colli=false SetAttr(self,'colli',false)
    end
    function card:frame()
        local s=self.cave
        if not s then return end
        local valid=player and IsValid(player)
        M.step(s,M.input(valid and player.x or 0,valid and player.y or 0))
        project(self,s)
        lstg.var.timeslow=s.rate
        if s.done then self.hp=0 end
    end
    function card:del()
        clear(self)
        if stage.current_stage and stage.current_stage.caveBoss==self then stage.current_stage.caveBoss=nil end
    end
    boss.card.add({{card,key}},f.level,f.title,924000+(f.level-102)*1000+f.id)
end
local function add(level)
    local group=C.levels[level]
    for _,f in ipairs(group.rows) do
        if not (level==102 and f.id==216) then register(f) end
    end
    if level==102 then return end
    stage.group.New('menu',{},group.group,true,1)
    local scene=stage.group.AddStage(group.group,group.stageName,true)
    scene.level,scene.displayname=level,group.title
    stage_selects[level]={id=level,title=group.title,pulse=0,stage=scene,unlock_way=function() return true end}
    function scene:init()
        local f=assert(C.byKey[lstg.var.cave_key])
        self:Option(nil,nil)
        self.practice_cleanup=prepare(self)
        self:Task(function()
            local a=New(f.actor,f.actor.cards)
            while IsValid(a) do task.Wait(1) end
        end)
        self:Next()
    end
    function scene:del()
        if self.practice_cleanup then self.practice_cleanup() self.practice_cleanup=nil end
    end
end
for level=102,104 do add(level) end
function C.start(key,id)
    local f=assert(C.byKey[key])
    lstg.var.cave_key=key
    return stage.group.PracticeStart(C.levels[f.level].stageName,false,id)
end
C.prepare=prepare
CavePractice=C
