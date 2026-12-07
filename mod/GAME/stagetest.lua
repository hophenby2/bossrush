-- 独立原创符卡试验场：只使用项目机体，不注册到原作路线或随机卡池。
local Model=dofile('mod/GAME/stagetest_patterns.lua')
local S={level=100,stageName='stagetest@MathTest',version=Model.VERSION,catalog=Model.catalog,themes=Model.themes,model=Model}
StageTest=S
local function clear(context)
    if not context then return end
    context.active=false
    for b in pairs(context.live) do
        b.math_spec.dead=true
        if IsValid(b) then object.RawDel(b) end
    end
    context.state.pending={}
    context.live={}
end
local MathBullet=Class(bullet)
function MathBullet:init(context,spec)
    local theme=Model.themes[Model.catalog[context.state.index].theme]
    local style=assert(_G[spec.style or 'grain_a'])
    bullet.init(self,style,theme.colors[spec.color],false,true)
    self.class=MathBullet
    self.math_context,self.math_spec=context,spec
    self.bound=false;self.navi=false;self.auto_rotate=false;self._follow_motion=false
    self.vx,self.vy=0,0
    local appearance=Model.appearance(spec)
    self.hscale,self.vscale=appearance.scale,appearance.scale
    self.a,self.b=appearance.a,appearance.b
    self.math_appearance=appearance
    self.rect=false
    self.layer=LAYER.ENEMY_BULLET+appearance.layer
    context.live[self]=true
    MathBullet.update(self)
end
function MathBullet:update()
    local context,spec=self.math_context,self.math_spec
    if not context.active then object.RawDel(self);return end
    local t=context.state.t
    local x,y,active,finished=Model.sample(spec,t)
    if finished then
        spec.dead=true;context.live[self]=nil;object.RawDel(self);return
    end
    local nx,ny=Model.sample(spec,t+1)
    self.x,self.y=x,y
    local dx,dy=nx-x,ny-y
    if dx*dx+dy*dy<1e-12 then dx,dy=spec.vx,spec.vy end
    self.rot=math.deg(math.atan2(dy,dx))
    -- 手动定位，速度属性始终为0，防止引擎在frame后重复推进。
    self.vx,self.vy=0,0
    self.colli=active and t-spec.born>=12
    self._a=math.min(255,100+13*(t-spec.born))
    local margin=self.math_appearance.margin
    if x< -192-margin or x>192+margin or y< -224-margin or y>224+margin then
        spec.dead=true;context.live[self]=nil;object.RawDel(self)
    end
end
function MathBullet:frame() MathBullet.update(self) end
function MathBullet:render() bullet.render(self) end
function MathBullet:del()
    self.math_context.live[self]=nil
    self.math_spec.dead=true
    bullet.del(self)
end
function MathBullet:kill()
    self.math_context.live[self]=nil
    self.math_spec.dead=true
    bullet.kill(self)
end
S.bullet=MathBullet

local Scene=Class(object)
function Scene:init()
    -- 统一底色覆盖通用开卡文字层，不添加题材装饰。
    self.group=GROUP.GHOST;self.layer=LAYER.BG+.9;self.bound=false
end
function Scene:render()
    SetViewMode('world')
    SetImageState('white','',Color(255,6,8,16))
    RenderRect('white',-192,192,-224,224)
    SetImageState('white','',Color(255,255,255,255))
end

local function prepare(scene)
    scene.math_background=New(Scene)
    lstg.var.power=400
    return function()
        clear(scene.math_context)
        scene.math_context,scene.math_boss,scene.math_background=nil,nil,nil
    end
end
local MathUI=Class(boss.ui)
function MathUI:render()
    -- 底部共用血条继续读取drawhp；这里只省去遮挡主体造型的巨大环形血条。
    local hp=self.drawhp;self.drawhp=false
    boss.ui.render(self)
    self.drawhp=hp
end
local Observer=Class(boss)
S.boss=Observer
Observer.StageLevel=S.level
Observer.name='观测者'
Observer.bgm='TH07_1'
Observer.prepare_practice=prepare
function Observer:init(cards)
    stage.current_stage.math_boss=self
    boss.init(self,0,112,cards,nil,'All','观测者','img_void')
    self.otherboss={};self.a,self.b,self.rect=13,13,false
    self._bosssys.aura.hide=true
    self.ui.class=MathUI
end
function Observer:render()
    boss.render(self)
    -- 只标出共同发射源，不画题材图标、轨道、墙线或运动预告。
    if not self.hide then
        SetImageState('ball_mid16','',Color(255,255,255,255))
        Render('ball_mid16',self.x,self.y,0,.65,.65)
    end
end
local function cleanup(b)
    local context=b.math_context
    clear(context)
    local scene=stage.current_stage
    if scene and scene.math_context==context then scene.math_context=nil end
    b.math_context=nil
end
S.cards={}
-- 正常符卡框架负责计时、伤害、收卡和切卡；独立历史槽位不挤占原作记录。
_editor_boss['matha'..S.level]=Observer
Observer.cards={}
for index,def in ipairs(Model.catalog) do
    local chosen=index
    local card=boss.card.New(def.name,2,6,40,500)
    card.math_index=chosen
    card.boss_names={'观测者'}
    function card:before()
        cleanup(self)
        self.x,self.y,self.vx,self.vy=0,112,0,0
        self.colli=false;SetAttr(self,'colli',false)
        task.Wait(45)
    end
    function card:init()
        local context={state=Model.new(chosen),active=true,live={},warmup=0}
        self.math_context=context;stage.current_stage.math_context=context
        self._bosssys:openSCRing(false)
        self.colli=true;SetAttr(self,'colli',true)
    end
    function card:frame()
        local context=self.math_context
        if not context or not context.active then return end
        context.warmup=context.warmup+1
        if context.warmup<=60 then return end
        local px,py=0,-176
        if IsValid(player) then px,py=player.x,player.y end
        Model.step(context.state,px,py,function(spec) New(MathBullet,context,spec) end)
    end
    function card:del() cleanup(self) end
    boss.card.add({{card,'matha'}},S.level,def.name,910000+index)
    S.cards[index]=card
end

function S.start(indices,machine)
    local selected={}
    for _,i in ipairs(indices or {}) do
        assert(type(i)=='number' and i%1==0 and S.cards[i],'无效的数学符卡索引')
        selected[#selected+1]=i
    end
    assert(#selected>0,'至少选择一张数学符卡')
    assert(#selected<=#S.catalog,'选择的符卡数超过目录总数')
    local key=machine or 'project:'..assert(player_list[1])[2]
    lstg.var.math_stage_cards=selected
    lstg.var.__math_stage_version=S.version
    return stage.group.PracticeStart(S.stageName,false,key)
end
local sg=stage.group
sg.New('menu',{},'MathTest',true,1)
local scene=sg.AddStage('MathTest',S.stageName,true)
scene.level=S.level;scene.displayname=Model.TITLE
stage_selects[S.level]={id=S.level,title=scene.displayname,pulse=0,stage=scene,unlock_way=function() return true end}
function scene:init()
    self:Option(nil,'TH07_1')
    self.practice_cleanup=prepare(self)
    self:Task(function()
        task.Wait(60)
        local cards={}
        for _,i in ipairs(assert(lstg.var.math_stage_cards)) do cards[#cards+1]=assert(S.cards[i]) end
        local b=New(Observer,cards)
        self.math_boss=b
        while IsValid(b) do task.Wait(1) end
        task.Wait(90)
    end)
    self:Next()
end
function scene:del()
    if self.practice_cleanup then self.practice_cleanup();self.practice_cleanup=nil end
end
return S
