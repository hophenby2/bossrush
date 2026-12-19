-- 独立单 Boss 战。整场与单卡共用注册卡片，阶段状态只保存在当前对象上。
local S=dofile('mod/GAME/solo/catalog.lua')
local Model=dofile('mod/GAME/solo/patterns.lua')
local Art=dofile('mod/GAME/solo/art.lua')
SoloBoss=S

local Shot=Class(bullet)
local function sync(o)
    local b=o.solo_shot
    if b.dead then b.object=nil;object.RawDel(o);return end
    o.x,o.y=b.x,b.y
    o.rot=b.spin and b.age*b.spin or b.a
    if b.fall then
        o.rot=math.deg(math.atan2(b.v*sin(b.a)-b.fall,b.v*cos(b.a)))
    end
    o.colli=b.age>=12
    o._a=math.min(255,80+b.age*15)
end
function Shot:init(b)
    local style=assert(_G[b.style])
    -- 墨弹用同尺寸的白色弹作描边，保证深色山影上的轮廓也清楚。
    bullet.init(self,style,b.color==15 and 16 or b.color,false,true)
    self.class,self.solo_shot=Shot,b
    self.vx,self.vy,self.bound=0,0,false
    self.navi,self.auto_rotate,self._follow_motion=false,false,false
    self.rect=false
    -- 保留弹型注册的判定轴。
    self.layer=LAYER.ENEMY_BULLET-style.size*.001
    if b.style=='star_small' or b.style=='star_big' then b.spin=b.color==12 and 2 or -2 end
    b.object=self
    sync(self)
end
function Shot:frame() sync(self) end
function Shot:render()
    if self.solo_shot.tile then
        Art.tile(self.x,self.y,self.solo_shot.color,self._a)
        return
    end
    if self.solo_shot.style=='square' then
        Art.ice(self.x,self.y,self.rot,self._a,self.solo_shot.color)
        return
    end
    bullet.render(self)
    if self.solo_shot.color==15 then
        SetImageState(self.img,'',self._a,15,13,25)
        Render(self.img,self.x,self.y,self.rot,.76,.76)
        SetImageState(self.img,'',255,255,255,255)
    end
end
function Shot:kill()
    self.solo_shot.dead,self.solo_shot.object=true,nil
    bullet.kill(self)
end
function Shot:del()
    self.solo_shot.dead,self.solo_shot.object=true,nil
    bullet.del(self)
end

local Backdrop=Class(object)
function Backdrop:init(key)
    self.key=key
    self.group,self.layer,self.bound=GROUP.GHOST,LAYER.BG+.9,false
end
function Backdrop:render()
    SetViewMode('world')
    Art.background(self.key,self.timer,self.final,stage.current_stage.solo_state)
end
local function clear(scene)
    local s=scene.solo_state
    if not s then return end
    for _,b in ipairs(s.live) do
        b.dead=true
        if b.object and IsValid(b.object) then object.RawDel(b.object) end
        b.object=nil
    end
    s.live={}
    scene.solo_state=nil
end
local function prepare(scene,fight)
    scene.solo_bg=New(Backdrop,fight.key)
    lstg.var.power=400
    return function()
        clear(scene)
        if IsValid(scene.solo_bg) then object.RawDel(scene.solo_bg) end
        scene.solo_bg=nil
    end
end

local function makeCard(fight,def,final)
    -- t1、t2 和 t3 相同会走框架原生的耐久结算，整战与单卡规则一致。
    local immune=def.survival and def.seconds
    local card=boss.card.New(def.normal and '' or def.name,immune or 1.5,immune or 4,def.seconds,def.hp)
    card.phase_name,card.phase_kind=def.name,'boss'
    card.solo_key,card.boss_names=fight.key,{fight.name}
    function card:before()
        self.solo_state=nil
        self.colli=false;SetAttr(self,'colli',false)
        self.vx,self.vy=0,0
        local x,y=self.x,self.y
        for i=1,42 do
            local f=(1-i/42)^3
            self.x,self.y=x*f,116+(y-116)*f
            task.Wait(1)
        end
    end
    function card:init()
        local scene=stage.current_stage
        local state=Model.new(def)
        self.solo_state,scene.solo_state=state,state
        scene.solo_bg.final=final
        self.solo_delay=def.normal and 30 or 60
        local solid=not fight.bodiless
        self.colli=solid;SetAttr(self,'colli',solid)
    end
    function card:frame()
        local s=self.solo_state
        if not s then return end
        if self.solo_delay>0 then self.solo_delay=self.solo_delay-1;return end
        local px,py=0,-176
        if IsValid(player) then px,py=player.x,player.y end
        local count=Model.step(s,px,py)
        self.x,self.y=s.x,s.y
        for i=#s.live-count+1,#s.live do New(Shot,s.live[i]) end
        if count>0 and s.t>=(s.next_sound or 0) then
            PlaySound(count>=16 and 'tan01' or 'tan00',.25,self.x/256)
            s.next_sound=s.t+8
        end
    end
    function card:del()
        clear(stage.current_stage)
        self.solo_state=nil
    end
    return card
end

-- 场地底部已经有血条，省去盖住翼尖、触须和星轨的圆环。
local SoloUI=Class(boss.ui)
function SoloUI:render()
    local hp=self.drawhp
    self.drawhp=false
    boss.ui.render(self)
    self.drawhp=hp
end
local function register(fight)
    local Actor=Class(boss)
    Actor.StageLevel,Actor.name,Actor.bgm=S.level,fight.name,fight.music
    Actor.cards={}
    Actor.prepare_practice=function(scene) return prepare(scene,fight) end
    function Actor:init(cards)
        boss.init(self,0,202,cards,nil,'All',fight.name,'img_void')
        self.ui.class=SoloUI
        self.otherboss={}
        self.a,self.b,self.rect=14,14,false
        self._bosssys.aura.hide=true
        if fight.bodiless then
            -- 只保留耐久计时和结算。月轮由独立子弹围成，圆内没有体术判定。
            self.colli=false;SetAttr(self,'colli',false)
            self.ui.no_pointer,self.ui.drawname=true,false
            self.no_killeff=true
        end
    end
    function Actor:render()
        if fight.bodiless then return end
        boss.render(self)
        if not self.hide then Art.boss(fight.key,self.x,self.y,self.ani,self.dmgt>0) end
    end
    local key='solo_'..fight.key
    _editor_boss[key..S.level]=Actor
    for i,def in ipairs(fight.phases) do
        local card=makeCard(fight,def,i==#fight.phases)
        boss.card.add({{card,key}},S.level,def.name,def.id)
    end
    fight.actor=Actor
end
for _,fight in ipairs(S.fights) do register(fight) end

function S.start(key,machine)
    assert(S.byKey[key],'未知单 Boss 战')
    lstg.var.solo_key=key
    return stage.group.PracticeStart(S.stageName,false,machine)
end
stage.group.New('menu',{},'SoloBoss',true,1)
local scene=stage.group.AddStage('SoloBoss',S.stageName,true)
scene.level,scene.displayname=S.level,S.title
stage_selects[S.level]={id=S.level,title=S.title,pulse=0,stage=scene,preview=Art.preview,unlock_way=function() return true end}
function scene:init()
    local fight=assert(S.byKey[lstg.var.solo_key])
    self:Option(nil,fight.music)
    self.practice_cleanup=prepare(self,fight)
    self:Task(function()
        task.Wait(45)
        local b=New(fight.actor,fight.actor.cards)
        while IsValid(b) do task.Wait(1) end
        task.Wait(90)
    end)
    self:Next()
end
function scene:del()
    if self.practice_cleanup then self.practice_cleanup();self.practice_cleanup=nil end
end
return S
