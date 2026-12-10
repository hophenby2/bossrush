local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH11对象/弹幕与真实LuaSTG引擎之间的载体；原作坐标只在本层转换。
-- 具体自机、音效、背景/HUD和特殊回调由作品入口提供，不能用默认机体填补。
local bit=require('bit')
local S=dofile('mod/GAME/original/11/scene.lua')
local B=dofile('mod/GAME/original/11/bullets.lua')
local L=dofile('mod/GAME/original/11/lasers.lua')
local Stage=dofile('mod/GAME/original/11/stage.lua')
local Audio=dofile('mod/GAME/original/11/audio.lua')
local Practice=dofile('mod/GAME/original/11/practice.lua')
local Mesh=dofile('mod/GAME/original/11/mesh.lua')
local Spell=dofile('mod/GAME/original/11/spell.lua')
local Screen=dofile('mod/GAME/original/11/screen_effects.lua')
local E={}
local ActorBase=Class(enemybase)
function ActorBase:take_damage(damage)
    local a=self.original11_actor
    if a and not a.done then a.pending_damage=(a.pending_damage or 0)+damage end
end
local Actor=Class(ActorBase)
function Actor:init(owner,a)
    enemybase.init(self,math.max(1,a.life))
    self.owner,self.original11_actor=owner,a;a.carrier=self
    self.bound,self.hide=false,true
    Actor.sync(self)
end
function Actor.sync(o)
    local a=o.original11_actor;local p=a.world.position
    o.x,o.y,o.vx,o.vy=p[1],224-p[2],0,0
    o.IsBoss=bit.band(a.flags,0x80000)~=0
    o.hp,o.maxhp=a.life,a.total_life
    local contact=bit.band(a.flags,0x22)==0 and a.contact_delay<=0
    local accepts=bit.band(a.flags,0x21)==0 and bit.band(a.flags,0x10)==0 and a.invulnerability<=0
    o.group=contact and GROUP.ENEMY or GROUP.NONTJT
    o._colli=contact or accepts;SetAttr(o,'colli',o._colli)
    local collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
    local profile=collision.bind(o,a.extent[1]*.5,a.extent[2]*.5,'box',a.extent[3]*.5,a.extent[3]*.5,'ellipse')
    profile.noDamage,profile.noContact=not accepts,not contact
end
function Actor:frame()
    if not IsValid(self.owner)or self.original11_actor.done then object.RawDel(self);return end
    Actor.sync(self)
end
function Actor:render()end
function Actor:kill()
    local a=self.original11_actor
    if not a.done then object.Preserve(self)end
end
function Actor:del()end
local Bullet=Class(object)
function Bullet:init(owner,b)
    self.owner,self.original11_bullet=owner,b;b.carrier=self
    self._sourcePoolBody=true -- 显示/碰撞坐标归原生弹池；通用混沌不能再次移动隐藏载体。
    self.group,self.layer=GROUP.ENEMY_BULLET,LAYER.ENEMY_BULLET
    self.bound,self.hide,self.colli=false,true,false
    self.x,self.y=b.x,224-b.y
end
function Bullet:frame()
    local b=self.original11_bullet
    if not IsValid(self.owner)or b.state==0 then object.RawDel(self);return end
    self.x,self.y,self.vx,self.vy=b.x,224-b.y,0,0
end
function Bullet:kill()
    if IsValid(self.owner)then B.clear_one(self.owner.scene.bullets,self.original11_bullet);object.Preserve(self)end
end
function Bullet:del()end
function Bullet:render()end
local BulletLayer=Class(object)
function BulletLayer:init(owner)self.owner=owner;self.layer=LAYER.ENEMY_BULLET;self.group=GROUP.GHOST;self.colli=false;self.bound=false end
function BulletLayer:frame()if not IsValid(self.owner)then object.RawDel(self)end end
function BulletLayer:render()if IsValid(self.owner)then SetViewMode('world');L.draw(self.owner.scene.lasers);B.draw(self.owner.scene.bullets)end end
local Root=Class(object)
local FieldCapture=Class(object,{
    init=function(o,owner)o.owner=owner;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.BG-.5,false,false end,
    frame=function(o)if not IsValid(o.owner)then object.RawDel(o)end end,
    render=function(o)
        local owner=o.owner;local live=false
        for a in pairs(owner.scene.actors)do if a.mesh then live=true;break end end
        if not live then return end
        local target='original11_field_capture'
        if not CheckRes('tex',target)then CreateRenderTarget(target)end
        PushRenderTarget(target);RenderClear(Color(0));owner.field_capture=target
    end,
},true)
local FieldDraw=Class(object,{
    init=function(o,owner)o.owner=owner;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET+.5,false,false end,
    frame=function(o)if not IsValid(o.owner)then object.RawDel(o)end end,
    render=function(o)
        local owner=o.owner;local texture=owner.field_capture;if not texture then return end
        PopRenderTarget();owner.field_capture=nil;SetViewMode('world')
        local function vertex(x,y)local u,v=WorldToScreen(x,y);return{x,y,0,u,v,Color(0xffffffff)}end
        RenderTexture(texture,'',vertex(-192,224),vertex(192,224),vertex(192,-224),vertex(-192,-224))
        for a in pairs(owner.scene.actors)do if a.mesh and a.mesh.vertices then Mesh.draw(a.mesh,texture)end end
    end,
},true)
local StageLayer=Class(object)
function StageLayer:init(owner)self.owner=owner;self.layer=LAYER.BG;self.group=GROUP.GHOST;self.colli=false;self.bound=false end
function StageLayer:frame()if not IsValid(self.owner)then object.RawDel(self)end end
function StageLayer:render()
    local owner=self.owner;local scene=owner.scene
    -- SpellStage在第60原作时钟关闭Stage.flags2ff0的位1；结束343重新打开。
    if scene.spell_active and scene.spell_age>=60 then
        SetViewMode('world');local fog=owner.background.fog;RenderClearViewMode(Color(fog[4],fog[1],fog[2],fog[3]))
    else Stage.render(owner.background)end
    SetViewMode('world');Spell.draw(scene);owner.background_draws=(owner.background_draws or 0)+1
end
function Root:init(file,entry,options)
    self.options=options
    self.preparing=options.phase~=nil
    self.audio=options.audio and Audio.new()or nil
    self.group,self.layer,self.colli,self.bound=GROUP.GHOST,LAYER.ENEMY,false,false
    self.draws,self.ticks,self.max_bullets=0,0,0
    local function callback(name,...)
        if self.audio then
            if name=='sound'then local a,id=...;Audio.queue(self.audio,id)
            elseif name=='bullet_sound'or name=='laser_sound'then local id=...;Audio.queue(self.audio,id)end
        end
        if name=='spawn'then if not self.preparing then New(Actor,self,...)end;return true end
        if name=='remove'then local a=...;if a.carrier and IsValid(a.carrier)then object.RawDel(a.carrier)end;return true end
        if name=='bullet_spawn'then if not self.preparing then New(Bullet,self,...)end;return true end
        if name=='bullet_delete'then local b=...;if b.carrier and IsValid(b.carrier)then object.RawDel(b.carrier)end;return true end
        if name=='bullet_update'then
            local b=...;local o=b.carrier
            if o and IsValid(o)then o.x,o.y=b.x,224-b.y end
            return true
        end
        if name=='after_update'then
            local a=...;if a.carrier and IsValid(a.carrier)then Actor.sync(a.carrier)end
            if options.actor_updated then options.actor_updated(a)end
            return true
        end
        if name=='stage_label'and self.background then local a,label=...;Stage.signal(self.background,label)end
        return assert(options.event,'TH11作品外部事件未绑定：'..name)(name,self,...)
    end
    self.scene=S.new(file,{event=callback,player=assert(options.player),collision=assert(options.collision),damage=assert(options.damage),
        gauge=options.gauge,character=options.character,read_global=options.read_global,write_global=options.write_global,
        actor_callback=options.actor_callback,laser_collision=options.laser_collision,laser_probe=options.laser_probe,move_player=options.move_player,
        sample_damage=options.sample_damage,dialogue_active=options.dialogue_active,special_active=options.special_active},options)
    if options.background then
        self.background=Stage.new(file,{random=self.scene.scene_random,random32=function()return self.scene.text_random:U32()end})
        self.background_layer=New(StageLayer,self)
    end
    self.root=S.spawn(self.scene,entry,options.spawn)
    self.bullet_layer=New(BulletLayer,self)
    self.field_capture_layer,self.field_draw_layer=New(FieldCapture,self),New(FieldDraw,self)
    if self.audio then
        local chapter=assert(tonumber(file:match('^stage(%d+)$')),'TH11音频缺少舞台归属')
        Audio.play(self.audio,chapter,entry:match('^Boss')~=nil)
        if chapter==6 and entry=='main'then PauseMusic(self.audio.music);self.audio_resume=300 end
    end
end
function Root:frame()
    if self.stopping then return end
    Affix.before(11)
    self.scene.scale=self.scene.actor_host.scale or 1
    if self.background then Stage.update(self.background,self.scene.scale)end
    if self.options.hud_frame then self.options.hud_frame(self)end
    Screen.update(self.scene,self.scene.scale)
    Spell.update(self.scene,self.scene.scale)
    if self.options.before_frame then self.options.before_frame(self)end
    S.update(self.scene);self.ticks=self.ticks+1;self.max_bullets=math.max(self.max_bullets,self.scene.bullets.count)
    if self.options.after_frame then self.options.after_frame(self)end
    if self.audio then
        if self.ticks==self.audio_resume then ResumeMusic(self.audio.music);self.audio_resume=nil end
        if self.preparing then self.audio.queue,self.audio.by_id={},{}else Audio.flush(self.audio)end
    end
end
function Root:render()
    if self.stopping then return end
    SetViewMode('world');S.drawActors(self.scene);self.draws=self.draws+1
end
function Root:del()
    if self.audio then Audio.stop(self.audio)end
    if self.background_layer and IsValid(self.background_layer)then object.RawDel(self.background_layer)end
    if self.bullet_layer and IsValid(self.bullet_layer)then object.RawDel(self.bullet_layer)end
    if self.item_layer and IsValid(self.item_layer)then object.RawDel(self.item_layer)end
    if self.field_capture_layer and IsValid(self.field_capture_layer)then object.RawDel(self.field_capture_layer)end
    if self.field_draw_layer and IsValid(self.field_draw_layer)then object.RawDel(self.field_draw_layer)end
    for a in pairs(self.scene.actors)do if a.carrier and IsValid(a.carrier)then object.RawDel(a.carrier)end end
    for _,b in pairs(self.scene.bullets.slots)do if b.carrier and IsValid(b.carrier)then object.RawDel(b.carrier)end end
end
-- 此模块也会在标题加载完成后由独立练习载入，不能等待下一次全局InitAllClass。
Actor=Class(ActorBase,Actor,true);Bullet=Class(object,Bullet,true)
BulletLayer=Class(object,BulletLayer,true);StageLayer=Class(object,StageLayer,true)
Root=Class(object,Root,true)
function E.create(file,entry,options)
    local root=New(Root,file,entry,assert(options))
    if options.phase then
        Practice.prepare(root,options.phase,Root.frame)
        for a in pairs(root.scene.actors)do if not a.done and not a.carrier then New(Actor,root,a)end end
        for _,b in pairs(root.scene.bullets.slots)do if b.state~=0 and not b.carrier then New(Bullet,root,b)end end
    end
    return root
end
function E.step(root)return Root.frame(root)end
function E.sound(root,id,x)if root and root.audio and not root.preparing then Audio.queue(root.audio,id,x)end end
function E.pulse(root)if root and root.audio and not root.preparing then Audio.pulse(root.audio)end end
return E
