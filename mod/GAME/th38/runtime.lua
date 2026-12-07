-- 雪莲华的原生对象后端。原作120Hz；每个LuaSTG帧推进两个原作tick。
-- Unity坐标中心(4.5,-4.8)，每单位48px；弹图按原100px/单位缩放。
-- 离线数值表来自Basic/Basic_zi/Bulletmove；游戏内不依赖Unity或外部txt。
local R={classes={},patterns={},objects=setmetatable({},{__mode='k'}),controllers=setmetatable({},{__mode='k'}),bulletCount=0,bulletLimit=1500}
local Time=NativeTime or dofile('THlib/native_time.lua')
local FixedLaser=dofile('mod/GAME/th38/fixed_laser.lua')
local MovingLaser=dofile('mod/GAME/th38/moving_laser.lua')
local Presentation=dofile('mod/GAME/th38/presentation.lua')
local ForceField=dofile('mod/GAME/th38/force_field.lua')
local Mist=dofile('mod/GAME/th38/mist.lua')
local Pool=dofile('mod/GAME/ports/object_pool.lua')
local bulletPool=Pool.new(1500,256)
local Effects=dofile('mod/GAME/th38/bullet_effects.lua')
local affixLaser=dofile('mod/GAME/th38/affix_visuals.lua')
Effects.bindPool(bulletPool)
R.effects=Effects
local hostBindings=setmetatable({},{__mode='k'})
R.statePoolStats=bulletPool.stats
R.presentation=Presentation
R.forceField=ForceField
-- 共用单精度暂存格；逐弹、逐tick舍入不再反复创建标量cdata。
local floatBox=require('ffi').new('float[1]')
local function f32(x) floatBox[0]=x;return tonumber(floatBox[0]) end
R.data=dofile('mod/GAME/th38/catalogue.lua')
local abs,min,max,floor=math.abs,math.min,math.max,math.floor
local function valid(o) return o and IsValid(o) end
local function rnd(x) return x~=0 and ran:Float(-x,x) or 0 end
local function trunc(x) return x<0 and math.ceil(x) or floor(x) end
local function angle(x,y,tx,ty) return math.deg(math.atan2(ty-y,tx-x)) end
local function project(x,y) return (x-4.5)*48,(y+4.8)*48 end
R.project=project
-- Basic/Basic_zi 用 a4_14 选择 danmu1/2/3；同层激光的 sortingOrder 为 -10。
local function danmakuLayer(s,order)
    -- 同层反色刀芯覆盖普通红色底刀，保留原材质分组的叠放关系。
    return LAYER.ENEMY_BULLET+s.drawLayer*.1+order*.001+(order==0 and s.drawMaterial==2 and .0001 or 0)
end
function R.player() return valid(player) and player.x/48+4.5 or 4.5,valid(player) and player.y/48-4.8 or -8.5 end
local function aim(s,x) if x==-99999 then local px,py=R.player();return angle(s.x,s.y,px,py) end;return x end
local function copy(d,c)
    local s={};for k,v in pairs(d) do s[k]=v end
    s.c=c;s.limits={};s.changes={};s.vars=c.vars;s.birth=0;s.count=0;s.age=0;s.alive=true;s.djX,s.djY=0,0
    return s
end
local function globalResource(fn)
    local old=lstg.GetResourceStatus and lstg.GetResourceStatus()
    if lstg.SetResourceStatus then lstg.SetResourceStatus('global') end
    fn()
    if old and lstg.SetResourceStatus then lstg.SetResourceStatus(old) end
end
local assets=false
function R.loadAssets()
    if assets then return end
    Presentation.prepare()
    Mist.prepare()
    Effects.prepare()
    globalResource(function()
        LoadTexture('asl_bullet','Resources/th38/bullet.png')
        LoadTexture('asl_bullet_inverse','Resources/th38/bullet_inverse.png')
        if RogueEncounter then RogueEncounter.checkpoint() end
        for n,r in pairs(R.data.sprites) do
            LoadImage('asl_b'..n,'asl_bullet',unpack(r))
            LoadImage('asl_inv_b'..n,'asl_bullet_inverse',unpack(r))
            if RogueEncounter then RogueEncounter.checkpoint() end
        end
        for key,r in pairs(R.data.customs) do
            if not CheckRes('tex','asl_'..r.file) then
                LoadTexture('asl_'..r.file,'Resources/th38/'..r.file)
                LoadImage('asl_'..r.file,'asl_'..r.file,0,0,r.w,r.h)
            end
            if RogueEncounter then RogueEncounter.checkpoint() end
        end
    end)
    assets=true
end
local radius={.05,-1,.04,.05,.05,.05,.045,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.05,.15,.24,.05,.06,.06,.24}
local function image(s)
    local v=NativePlayers and NativePlayers.visual
    if v then
        local key=s.shape==27 and 'yandan'..s.color or s.shape==26 and 'yinfu'..s.color or s.shape==28 and 'xuehua'
        local clip=key and v.data.unity.bulletclips[key]
        local id=clip and v.clipSprite(clip,s.age/120)
        if id then return id end
    end
    local custom=s.custom and R.data.customs[s.custom]
    if s.customOn==1 and custom then return 'asl_'..custom.file end
    return (s.drawMaterial==2 and 'asl_inv_b' or 'asl_b')..(R.data.sprites[s.shape*16+s.color] and s.shape*16+s.color or 444)
end
local function drawSprite(c,img,blend,x,y,rot,sx,sy,a,r,g,b)
    if lstg.AndroidRenderSprite and FindResSprite then
        c.drawSprites=c.drawSprites or {}
        local resource=c.drawSprites[img]
        if not resource then resource=assert(FindResSprite(img));c.drawSprites[img]=resource end
        lstg.AndroidRenderSprite(resource,blend,x,y,rot,sx,sy,a,r,g,b)
    else SetImageState(img,blend,a,r,g,b);Render(img,x,y,rot,sx,sy) end
end
local function release(s)
    if s.pooled then R.bulletCount=R.bulletCount-1;s.pooled=false end
end
local function clean(b)
    local live=valid(b)
    local s=b.asl;if s then
        if s.field then ForceField.clear(s) end
        release(s)
        s.alive=false;s.native=nil
        local bindings=hostBindings[s]
        if bindings then for _,hosts in ipairs(bindings) do hosts[s]=nil end;hostBindings[s]=nil end
        if bulletPool.owns(s) then
            b.asl=nil
            if live then b.hide,b.colli,b.class=true,false,object;bulletPool.retireObject(b)
            else b._sourcePoolOwner=nil end
            bulletPool.retire(s)
        else bulletPool.unpin(s.parent);s.parent=nil end
    end
    R.objects[b]=nil;if live then object.RawDel(b) end
end
bulletPool.onRecycle=function(s) bulletPool.unpin(s.parent) end
local enemyDeath
function R.enemyDeathEffect(b)
    enemyDeath=enemyDeath or dofile('mod/GAME/th38/enemy_death.lua')
    return enemyDeath.spawn(b,b.asl.enemyType)
end
local function sync(b,s)
    if s.kind=='bullet' then
        local layer=danmakuLayer(s,0)
        if s.projectLayer~=layer then b.layer=layer;s.projectLayer=layer end
    end
    if lstg.AndroidProjectBullet and s.kind=='bullet' then
        local x,y=project(s.x,s.y)
        local r=s.customOn==1 and s.customRadius*.01 or (radius[s.shape+1] or .05)
        local collidable=s.collision and s.alpha>75 and r>0 and s.scaleX~=0 and s.scaleY~=0
        local img=image(s)
        -- 保留首次绑定和动画换图；同图逐 tick 投影无需退回 Lua C 入口。
        lstg.AndroidProjectBullet(b,s.projectImage~=img and img or nil,x,y,s.rotation-90,s.scaleX*.48,s.scaleY*.48,
            max(0,r*48*abs(s.scaleX)),max(0,r*48*abs(s.scaleY)),b.layer,
            s.invincible==1 and GROUP.INDES or GROUP.ENEMY_BULLET,collidable)
        s.projectImage=img
        return
    end
    b.x,b.y=project(s.x,s.y);b.vx,b.vy=0,0
    if s.kind=='field' then b.colli,b.protect=false,true;return end
    if s.kind=='curve' then b.x,b.y=project(s.x,s.y);b.vx,b.vy=0,0;return end
    if s.kind=='beam' then
        if s.beamMode==1 then
            b.rot=FixedLaser.direction(s)+180
            b.l2=max(0,(s.lineLength*4-.32)*48)
            b.w0=s.lineRadius*96;b.w=b.w0
            b.alpha=min(1,max(0,s.alpha/100));b.colli=s.collision and s.lineActive
            return
        end
        b.rot=MovingLaser.direction(s)+180;b.w0=max(0,s.lineRadius*96);b.l2=max(0,(s.lineLength*4-.16*s.width)*48)
        b.w=b.w0;b.alpha=min(1,max(0,s.alpha/100));b.colli=s.collision and s.alive
        return
    end
    if s.kind=='enemy' then
        b.colli=s.collision and s.age>=s.immune
        local collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
        collision.bind(b,s.hit*48,s.hit*48,'ellipse',(s.contact or s.hit)*48,(s.contact or s.hit)*48,'ellipse')
        b.protect=s.age<s.immune;SetAttr(b,'colli',b.colli)
        return
    end
    local img=image(s)
    if b.img~=img then b.img=img end
    b.rot=s.rotation-90
    b.hscale,b.vscale=s.scaleX*.48,s.scaleY*.48
    local r=s.customOn==1 and s.customRadius*.01 or (radius[s.shape+1] or .05)
    b.a,b.b=max(0,r*48*abs(s.scaleX)),max(0,r*48*abs(s.scaleY));b.rect=false
    b.group=s.invincible==1 and GROUP.INDES or GROUP.ENEMY_BULLET
    b.colli=s.collision and s.alpha>75 and r>0 and s.scaleX~=0 and s.scaleY~=0
end
R.classes.projectile=Class(bullet,{
    init=function(b,s)
        R.loadAssets();b.asl=s;s.native=b;R.objects[b]=true;b.bound=false
        s.projectImage=nil
        b.group=GROUP.ENEMY_BULLET;b.layer=danmakuLayer(s,0);b.vx,b.vy=0,0;sync(b,s)
    end,
    frame=function(b) if not b.asl.alive or b.asl.c.closed then clean(b) end end,
    render=function(b)
        local s=b.asl
        -- 原作反色材质直接输出纹理反色及原Alpha，不乘SpriteRenderer颜色。
        if s.drawMaterial==2 then
            drawSprite(s.c,b.img,'',b.x,b.y,b.rot,b.hscale,b.vscale,255,255,255,255)
        else
            drawSprite(s.c,b.img,s.drawMaterial==1 and 'mul+screen' or '',b.x,b.y,b.rot,b.hscale,b.vscale,
                max(0,min(255,s.alpha*2.55)),s.red*2.55,s.green*2.55,s.blue*2.55)
        end
    end,
    del=function(b) if b.asl then Effects.endBullet(b.asl) end;clean(b) end,
    kill=function(b) if b.asl then Effects.endBullet(b.asl) end;clean(b) end,
})
R.classes.fairy=Class(enemy,{
    init=function(b,s)
        b.asl=s;s.native=b
        enemy.init(b,s.enemyStyle or 1,max(1,s.life),false,false,false)
        b.bound=false;b.group=GROUP.ENEMY;b.layer=LAYER.ENEMY
        b.vx,b.vy=0,0;b.maxhp,b.hp=s.life,s.life;b.dmg_factor=1;b.drop={0,0,0};R.objects[b]=true;sync(b,s)
    end,
    frame=function(b)
        if b.hp<=0 then Kill(b);return end
        enemy.frame(b)
        if not b.asl.alive or b.asl.c.closed then clean(b) end
    end,
    render=function(b)
        local v=NativePlayers and NativePlayers.visual
        local nodes=v and v.data.unity.enemies[b.asl.enemyType]
        if not nodes then enemy.render(b);return end
        for _,n in ipairs(nodes) do
            local img,scale
            if n.clip then img,scale=v.clipSprite(n.clip,b.asl.age/120) else img,scale=v.sprite(n.sprite) end
            if img then
                SetImageState(img,'',b.asl.alpha*2.55,b.asl.red*2.55,b.asl.green*2.55,b.asl.blue*2.55)
                Render(img,b.x,b.y,b.asl.rotation-90,n.sx*scale*b.asl.scaleX,n.sy*scale*b.asl.scaleY)
            end
        end
    end,
    del=function(b) clean(b) end,kill=function(b) R.enemyDeathEffect(b);clean(b) end,
})
R.classes.forceField=Class(object,{
    init=function(b,s)
        b.asl=s;s.native=b;R.objects[b]=true
        b.bound,b.colli,b.protect=false,false,true
        b.group,b.layer=GROUP.GHOST,LAYER.ENEMY+.05
        ForceField.init(s);sync(b,s)
    end,
    frame=function(b) if not b.asl.alive or b.asl.c.closed then clean(b) end end,
    render=function(b) if b.asl.alive then ForceField.draw(b.asl,1) end end,
    del=function(b) clean(b) end,kill=function(b) clean(b) end,
})
local function sourceLaserCircle(b,x,y,r,force)
    R.clearLaserCircle(b,x,y,r,false,force)
end
R.classes.curve=Class(object,{
    init=function(b,s)
        b.x,b.y=project(s.x,s.y)
        b.group,b.layer,b.bound,b.colli=GROUP.LASER,danmakuLayer(s,-10),false,false
        b.IsLaser,b.IsBentLaser=true,true
        b._source_laser_circle=sourceLaserCircle
        b.asl=s;s.native=b;s.path={};R.objects[b]=true;b.vx,b.vy=0,0
    end,
    frame=function(b)
        local s=b.asl
        if not s.alive or s.c.closed then clean(b);return end
        local p=player
        if not valid(p) or not s.collision or s.alpha<100 then return end
        local r=s.width*(({[3]=.1,[4]=.03,[5]=.06})[s.laserStyle] or .05)*48
        for i=1,#s.path,2 do
            local n=s.path[i]
            if not n.dead then
                local d=Dist(n.x,n.y,p.x,p.y)
                if d<r+p.A then p.class.colli(p,b) end
                if not n.grazed and valid(p.grazer) and d<r+p.grazer.a then
                    n.grazed=true;p.grazer.class.colli(p.grazer,b,true)
                end
            end
        end
    end,
    render=function(b)
        local s=b.asl;local v=NativePlayers and NativePlayers.visual;if not v then return end
        local style=s.laserStyle or 0
        local key=v.data.unity.lasers[({[0]='laser1',[1]='laser2',[2]='laser0',[3]='laser3',[4]='laser_light'..s.color,[5]='laser_ice'..s.color})[style]]
        if not key then return end
        local size=v.data.images[key];local tex=v.texture(key);local row=style<4 and size[2]/16 or size[2]
        local y=style<4 and s.color*row or 0
        local half=s.width*(style>=4 and .64 or .32)*48/2
        local color=Color(s.alpha*2.55,s.red*2.55,s.green*2.55,s.blue*2.55)
        if lstg.AndroidRenderSourceCurve then
            local textures=s.c.curveTextures
            if not textures then textures={};s.c.curveTextures=textures end
            local resource=textures[tex]
            if not resource then resource=assert(FindResTexture(tex));textures[tex]=resource end
            local w=lstg.world
            lstg.AndroidRenderSourceCurve(resource,s.blend==1 and 'mul+screen' or '',s.path,half,s.tailTicks,size[1],y,row,color,
                w and w.l,w and w.r,w and w.b,w and w.t)
            return
        end
        -- 绘制调用同步消费顶点表；整条曲线复用四个顶点，不为每段产生四张临时表。
        local q=b.renderQuad
        if not q then q={{},{},{},{}};b.renderQuad=q end
        local w=lstg.world
        for i=1,#s.path-1 do
            local a,c=s.path[i],s.path[i+1]
            if not a.dead and not c.dead then
                local dx,dy=c.x-a.x,c.y-a.y;local length=math.sqrt(dx*dx+dy*dy)
                if length>0 then
                    local nx,ny=-dy/length*half,dx/length*half
                    local u1,u2=(i-1)/s.tailTicks*size[1],i/s.tailTicks*size[1]
                    if not w or max(a.x,c.x)+abs(nx)>=w.l-1 and min(a.x,c.x)-abs(nx)<=w.r+1
                            and max(a.y,c.y)+abs(ny)>=w.b-1 and min(a.y,c.y)-abs(ny)<=w.t+1 then
                        q[1][1],q[1][2],q[2][1],q[2][2]=a.x+nx,a.y+ny,c.x+nx,c.y+ny
                        q[3][1],q[3][2],q[4][1],q[4][2]=c.x-nx,c.y-ny,a.x-nx,a.y-ny
                        for j=1,4 do
                            local v=q[j];v[3],v[6]=.5,color
                            if j==1 or j==4 then v[4]=u1 else v[4]=u2 end
                            v[5]=j<=2 and y or y+row
                        end
                        RenderTexture(tex,s.blend==1 and 'mul+screen' or '',q[1],q[2],q[3],q[4])
                    end
                end
            end
        end
    end,
    del=function(b) clean(b) end,kill=function(b) clean(b) end,
})
R.classes.partner=Class(enemy,{
    init=function(b,s)
        b.asl=s;s.native=b;enemybase.init(b,s.c.linked and s.life or 100000,false)
        if s.c.linked then b.maxhp=s.life;b.owner=s.c.host;b.IsBoss=true;b.is_combat=true end
        b.img='ball_mid8';b.bound=false;b.vx,b.vy=0,0;b.a,b.b=18,18;R.objects[b]=true
        b.x,b.y=project(s.x,s.y);SetAttr(b,'colli',true)
    end,
    frame=function(b)
        local s=b.asl
        if not s.alive or s.c.closed then clean(b);return end
        if s.c.linked then
            local owner=s.c.host
            if valid(owner) then
                b.dmg_factor,b.DMG_factor,b.astral_dmg_factor=owner.dmg_factor,owner.DMG_factor,owner.astral_dmg_factor
                b.is_combat,b.protect=owner.is_combat,s.c.hostAppearance.protect
                b.countdown,b.__is_waiting,b.__hpbar_timer=owner.countdown,owner.__is_waiting,owner.__hpbar_timer
                b.time_sc=owner.time_sc
            end
        else
            if valid(s.c.host) then s.c.host.hp=max(0,s.c.host.hp-(100000-b.hp)) end
            b.hp=100000
        end
        b.x,b.y=project(s.x,s.y);b.vx,b.vy=0,0
    end,
    render=function(b) if R.actor then R.actor.render(b) end end,
    del=function(b) clean(b) end,kill=function(b) clean(b) end,
})
R.classes.beam=Class(laser,{
    init=function(b,s)
        local x,y=project(s.x,s.y)
        laser.init(b,({2,4,6,10,12,14,16,8})[floor(s.color/2)%8+1],x,y,s.direction,0,max(1,s.length*48),0,max(1,s.width*4.8),0,0)
        b._source_laser_no_contact_cut=true -- 原作激光不使用宿主的无敌接触切割。
        b._source_laser_circle=sourceLaserCircle
        b.layer=danmakuLayer(s,-10)
        b.asl=s;s.native=b;R.objects[b]=true;b.bound=false;b.vx,b.vy=0,0;sync(b,s)
    end,
    frame=function(b)
        if not b.asl.alive or b.asl.c.closed then clean(b);return end
        sync(b,b.asl)
        -- 固定激光的判定与擦弹按原作 120Hz 更新，不再叠加宿主激光判定。
        if b.asl.beamMode~=1 then laser.frame(b) end
    end,
    render=function(b)
        local s=b.asl;local v=NativePlayers and NativePlayers.visual
        local keys=v and v.data.unity.beams and v.data.unity.beams[s.laserStyle or 0]
        local img,scale
        -- and 表达式只保留第一个返回值；必须直接接收原图及其缩放。
        if keys then img,scale=v.sprite(keys[s.color+1]) end
        if img then
            SetImageState(img,s.blend==1 and 'mul+screen' or '',s.alpha*2.55,s.red*2.55,s.green*2.55,s.blue*2.55)
            if s.beamMode==1 then
                Render(img,b.x,b.y,FixedLaser.direction(s)-90,max(0,s.lineWidth)*scale,s.lineLength*scale)
            else Render(img,b.x,b.y,MovingLaser.direction(s)-90,s.lineWidth*scale,s.lineLength*scale) end
        else laser.render(b) end
        Mist.drawLaserHead(s)
    end,
    del=function(b) clean(b) end,kill=function(b) clean(b) end,
})
local emitterFields={'a2_1','a2_3','a3_2','a3_3','a4_1','a4_5','a4_10','a4_3','a4_7','a4_9','a4_12','a4_13','a4_15','a4_16','a8_1','a8_3','a8_5','a8_7','a6_6','a6_4','a6_5','a6_7','a6_8','a6_10','a6_11','a6_12','a6_13','a9_4','a9_5','a7_1','a7_3','a7_5','a7_7','a9_7','a9_9','a9_11'}
local entityFields={[0]='x','y','speed','direction','accel','accelDirection','rotation','life','shape','color','scaleX','scaleY','exit','invincible','dispel','blend','invert','red','green','blue','alpha','hue','saturation','value'}
local integerFields={a4_3=true,a4_9=true,a4_12=true,a6_6=true,a6_4=true,a6_5=true,shape=true,color=true,life=true}
local function get(s,target,son)
    local key=son and entityFields[target] or emitterFields[target]
    if son and s.kind=='boss' and target==14 then key='act' end
    -- Bulletmove 用出生时的caizhi参与运算，材质事件只替换当前材质。
    if son and s.kind=='bullet' and (target==15 or target==16) then
        return s.sourceMaterial==target-14 and 1 or 0,key
    end
    local base=son and 24 or 37
    if target>=base and target<base+4 then
        if son and s.beamMode==1 then return s.c.vars[target-base+1] or 0,'global'..(target-base+1) end
        return s.vars[target-base+1] or 0,'var'..(target-base+1)
    end
    -- Laser_move_line 不接受普通弹的速度、加速度、转向、弹型及宽高事件。
    if son and s.beamMode==1 and (target>=2 and target<=6 or target>=8 and target<=12 or target==14) then return 0,nil end
    if son and (s.kind=='beam' or s.kind=='curve') and target==10 then key='width' elseif son and (s.kind=='beam' or s.kind=='curve') and target==11 then key='length' end
    return key and s[key] or 0,key
end
local function assign(s,key,value)
    if not key then return end
    if key:sub(1,3)=='var' then s.vars[tonumber(key:sub(4))]=value;return end
    if key:sub(1,6)=='global' then s.c.vars[tonumber(key:sub(7))]=value;return end
    if integerFields[key] then value=trunc(value) end
    if s.kind=='beam' and key=='life' then value=max(0,value) end
    if key=='a4_3' or key=='a4_12' then value=max(1,value) end
    if key=='shape' then value=max(0,min(25,value)) end
    if key=='shape' and s.kind=='bullet' then s.dispelSize=Effects.baseSize(value) end
    if key=='color' then value=max(0,min(15,value)) end
    if s.kind=='bullet' and (key=='blend' or key=='invert') then
        s.drawMaterial=trunc(value)~=0 and (key=='invert' and 2 or 1) or 0
    end
    s[key]=value
end
local variableIndices={[89999]=1,[89998]=2,[-89999]=3,[-89998]=4}
local function variable(s,v,son)
    local index=variableIndices[v]
    return index and ((son and s.vars or s.c.vars)[index] or 0) or v
end
local function compare(a,op,b) return op==0 and a>=b or op==1 and abs(a-b)<=.07 or op==2 and a<b end
local function condition(s,kind,op,value,repeats,period,t,son,slot)
    value=variable(s,value,son)
    if kind==0 then return true end
    if kind==1 or kind==2 then
        local clock=kind==1 and t or s.c.time
        return clock>=0 and clock<repeats*period and compare(clock,op,value+floor(clock/period)*period)
    elseif kind==3 or kind==4 then
        if (s.limits[slot] or 0)>=repeats then return false end
        local px,py=R.player();local target=value==-99999 and (kind==3 and px or py) or value*.01+(kind==3 and .5 or -9.5)
        return compare(kind==3 and s.x or s.y,op,target)
    elseif kind==5 then
        local a=son and s.direction or s.a4_10
        local b=aim(s,value)%360;local old=s['angle'..slot] or b;s['angle'..slot]=b
        if op~=1 then return compare(a%360,op,b) end
        local d=(b-old+180)%360-180;local da=(a-old+180)%360-180
        return abs(da)<.3 or (d>0 and da>0 and da<=d) or (d<0 and da<0 and da>=d)
    elseif kind>=6 and kind<=9 then return compare((son and s.beamMode~=1 and s.vars or s.c.vars)[kind-5] or 0,op,value)
    elseif kind==10 then return valid(player) and (player.death or 0)>0
    elseif kind==11 then return valid(player) and (player.nextspell or 0)>0 end
    return false
end
local function change(s,e,value,son)
    local target,op,mode,duration=e[9],e[10],e[12],e[13]
    if not son and target==0 then s.extra=true;return end
    local old,key=get(s,target,son);if not key then return end
    value=variable(s,value,son)
    if value==-99999 then
        local px,py=R.player()
        if key=='x' or key=='a2_1' then value=(px-.5)*100
        elseif key=='y' or key=='a2_3' then value=(py+9.5)*100 else value=aim(s,value) end
    end
    value=value+rnd(e[16])
    if key=='rotation' and op==1 then value=value+90 end
    if key=='x' or key=='a2_1' then value=value*.01+(op==1 and .5 or 0)
    elseif key=='y' or key=='a2_3' then value=value*.01+(op==1 and -9.5 or 0) end
    if mode==3 and ran:Float(0,100)>duration then return end
    if son and target>=12 and target<=16 or not son and target>=24 and target<=29 then duration=1 end
    if duration<=1 or mode==3 then
        local result=op==1 and value or old+(op==0 and value or -value)
        if key=='direction' and s.parent and s.kind=='bullet' then result=result-s.parent.rotation end
        assign(s,key,result)
        return
    end
    local delta=op==1 and value-old or value
    if op==1 and (key=='direction' or key=='rotation' or key=='a3_3' or key=='a4_5' or key=='a4_10' or key=='a8_5' or key=='a8_7') then delta=(delta+180)%360-180 end
    s.changes[#s.changes+1]={key=key,value=delta,sign=op==2 and -1 or 1,mode=mode,total=duration,age=0}
end
local function events(s,rows,t,son)
    for i,e in ipairs(rows) do
        local yes=condition(s,e[1],e[2],e[3],e[14],e[15],t,son,i)
        if e[4]==1 then
            local other=condition(s,e[6],e[7],e[8],e[14],e[15],t,son,-i)
            yes=e[5]==1 and (yes or other) or (yes and other)
        end
        if yes then
            if e[1]==3 or e[1]==4 then s.limits[i]=(s.limits[i] or 0)+1 end
            change(s,e,e[11],son)
        end
    end
    for i=#s.changes,1,-1 do
        local c=s.changes[i];local a,b=c.age/c.total,(c.age+1)/c.total
        local f=c.mode==1 and (sin(b*90)-sin(a*90)) or c.mode==2 and (cos(a*90)-cos(b*90)) or 1/c.total
        local old
        if c.key:sub(1,3)=='var' then old=s.vars[tonumber(c.key:sub(4))]
        elseif c.key:sub(1,6)=='global' then old=s.c.vars[tonumber(c.key:sub(7))] else old=s[c.key] end
        assign(s,c.key,(old or 0)+c.sign*c.value*f);c.age=c.age+1
        if c.age>=c.total then table.remove(s.changes,i) end
    end
end
R.events=events
local attach,emit
local function template(d,c)
    local s=copy(d,c);s.isEmitter=true;s.vars=c.vars
    s.a2_1=s.a2_1==-99999 and -99999 or s.a2_1*.01+.5
    s.a2_3=s.a2_3==-99999 and -99999 or s.a2_3*.01-9.5
    -- 只有共享绑定的根发射器需要宿主表，深绑定副本不分配空弱表。
    s.x,s.y=s.a2_1,s.a2_3;s.boundHosts=nil
    return s
end
local function spawn(e,x,y,direction,speed)
    local c=e.c
    -- Loading0/Sincos原作普通弹对象池固定1500；耗尽时Ins_danmaku直接丢弃该发。
    if e.a47==0 and R.bulletCount>=R.bulletLimit then c.dropped=(c.dropped or 0)+1;return end
    if e.a47==4 then return end -- 特效由 fan 的专用路径创建，不占判定弹对象池。
    local s,scratch
    if e.a47==0 and R.useStatePool~=false then s,scratch=bulletPool.take() else s={} end
    s.c,s.birth,s.age,s.alive=c,c.time+1,0,true
    s.affixLaser=affixLaser(e)
    s.x,s.y,s.speed,s.direction,s.rotation=x,y,speed,direction,direction+e.a8_7
    s.accel,s.accelDirection,s.djX,s.djY=e.a8_3+rnd(e.a8_4),e.a8_5+rnd(e.a8_6),0,0
    s.life,s.shape,s.color=e.a6_6,e.a6_4,e.a6_5
    s.drawLayer=e.a4_14
    s.scaleX,s.scaleY=e.a6_9==1 and e.a6_8 or e.a6_7,e.a6_8
    s.customOn,s.custom,s.customRadius=e.a6_1,e.custom,e.a6_3
    s.red,s.green,s.blue,s.alpha=e.a7_1+rnd(e.a7_2),e.a7_3+rnd(e.a7_4),e.a7_5+rnd(e.a7_6),e.a7_7+rnd(e.a7_8)
    s.exit,s.delayExit,s.outTime,s.mist=e.a6_10,e.a6_14,0,e.a6_11
    s.invincible,s.dispel,s.blend=e.a6_12,e.a6_13,e.a9_4
    s.invert=e.a9_5
    s.sourceMaterial=s.invert==1 and 2 or s.blend==1 and 1 or 0;s.drawMaterial=s.sourceMaterial
    s.dispelSize=Effects.baseSize(s.shape,e.sourceZi)
    s.collision,s.events=e.a5_2==0,e.sonEvents
    s.limits,s.changes=scratch and scratch.limits or {},scratch and scratch.changes or {}
    -- Sincos.Zidan_fuzhi 在出生时复制全局变量，子弹事件之后读取自己的快照。
    s.vars=scratch and scratch.vars or {};for i=1,4 do s.vars[i]=c.vars[i] end
    s.kind=e.a47==1 and 'enemy' or e.a47==3 and (e.a54_1>=2 and 'curve' or 'beam') or 'bullet'
    s.enemyType,s.enemyStyle=e.a48_1,1+(e.a48_1*2+e.a48_2)%9
    s.laserStyle,s.beamMode=e.a54_4 or 0,e.a47==3 and e.a54_1 or nil
    s.tailTicks,s.contact,s.hit=max(5,floor((e.a54_2 or 5)/5)*5),e.a48_4*.01,e.a48_5*.01
    s.immune,s.followSpeed,s.length,s.width=e.a48_6,e.a8_9==1,e.a54_2 and e.a54_2*.01 or 1,e.a54_3 or 1
    if s.beamMode==1 then FixedLaser.init(s,e) end
    if s.beamMode==0 then MovingLaser.init(s,e) end
    if s.kind=='enemy' and s.enemyType==21 then
        -- Enemy_chuliluo 的 life 是持续tick、pdbj是时间倍率；没有敌机贴图和碰撞。
        s.kind='time';s.slowLeft=s.life;s.slowScale=f32(e.a48_4*f32(.01))
        c.entities[#c.entities+1]=s;attach(e,s);return s
    end
    if s.kind=='enemy' and s.enemyType==20 then
        -- Basic 用零旋转实例化 emy41，Enemymove 不把朝向跟随速度。
        s.kind,s.rotation,s.followSpeed='field',90,false
    end
    local cls=s.kind=='field' and R.classes.forceField or s.kind=='enemy' and R.classes.fairy or s.kind=='curve' and R.classes.curve or s.kind=='beam' and R.classes.beam or R.classes.projectile
    if s.kind=='enemy' or s.kind=='field' then s.vars=c.vars end
    if s.kind=='bullet' then s.pooled=true;R.bulletCount=R.bulletCount+1 end
    local b=bulletPool.owns(s) and bulletPool.newObject(cls,s) or New(cls,s);c.entities[#c.entities+1]=s
    if e.a9_1==1 and e.emitHost then
        s.parent=e.emitHost;s.lastParentX,s.lastParentY,s.parentRotation=e.emitHost.x,e.emitHost.y,e.emitHost.rotation
        bulletPool.pin(s.parent)
    end
    if s.kind=='beam' then Mist.laserHead(s,e) end
    attach(e,s)
    return b
end
attach=function(e,p)
    for _,link in ipairs(e.links or {}) do
        local target=e.c.byName[link.name]
        if target then
            if link.kind==1 or link.kind==4 then
                target.boundHosts[p]=link.kind
                local bindings=hostBindings[p]
                if not bindings then bindings={};hostBindings[p]=bindings end
                bindings[#bindings+1]=target.boundHosts
            elseif link.kind==2 or link.kind==5 then
                local child=template(target,e.c);child.host=p;child.relative=link.kind==5;child.birth=e.c.time+1;child.sourceZi=true
                bulletPool.pin(p)
                child.skip=false;child.deep=false;child.bound=false;e.c.emitters[#e.c.emitters+1]=child
            end
        end
    end
end
local function fan(e,x,y,host,relative)
    if e.a47==4 then
        -- Basic/Basic_zi 的特效分支只读条数，在宿主中心播放；不套普通弹扇形和半径。
        for _=1,max(0,trunc(e.a4_3)) do Effects.emission(e,x,y,host) end
        return
    end
    if e.a5_3==1 then local px,py=R.player();if (x-px)^2+(y-py)^2<1.44 then return end end
    local count=max(1,trunc(e.a4_3));local spread=(e.a4_7+rnd(e.a4_8))/count
    local radiusNow=(e.a4_1+rnd(e.a4_2))*.01
    local dummy={x=x,y=y};local head=aim(dummy,e.a4_10)+rnd(e.a4_11)
    local radial=aim(dummy,e.a4_5)+rnd(e.a4_6)
    local v=e.a8_1+rnd(e.a8_2)
    for k=0,max(1,trunc(e.a4_12))-1 do
        for j=0,count-1 do
            local offset=(j-(count-1)/2)*spread
            local ra=(e.a5_4==1 and head or radial)+offset
            local xx,yy=x+radiusNow*cos(ra),y+radiusNow*sin(ra)
            local d=head+offset
            if e.a4_10==-99999 and radiusNow~=0 then d=angle(xx,yy,R.player())+offset+rnd(e.a4_11) end
            if relative and host then d=d+host.rotation end
            local velocity=v-k*e.a4_13
            if e.a4_15~=1 or e.a4_16~=1 then
                local localDir=e.a5_5==1 and d-head or d
                local vx,vy=velocity*cos(localDir)*e.a4_16,velocity*sin(localDir)*e.a4_15
                velocity=(vx*vx+vy*vy)^.5;d=math.deg(math.atan2(vy,vx))+(e.a5_5==1 and head or 0)
            end
            e.emitHost=host;spawn(e,xx,yy,d,velocity)
            if radiusNow~=0 then Mist.spawn(e,xx,yy) end
        end
    end
    if radiusNow==0 then Mist.spawn(e,x,y) end
    e.emitHost=nil
end
emit=function(e)
    local c=e.c;local t=c.time-e.birth-e.a2_7
    if e.host and not e.host.alive then bulletPool.unpin(e.host);e.host=nil;e.alive=false;return end
    -- Basic/Basic_zi 在结束 tick 调用 Destroy 后仍会完成当次 FixedUpdate。
    -- 不能提前跳过这一拍：a2_8=1、a5_1=0 的单发器恰好在此时发射。
    if t>e.a2_8 then if e.host then bulletPool.unpin(e.host);e.host=nil end;e.alive=false;return end
    if t<0 then return end
    if e.host then e.x,e.y=e.host.x,e.host.y
    else
        if e.a3_1==1 then
            e.djX=e.djX+e.a3_4*.01*cos(e.a3_5);e.djY=e.djY+e.a3_4*.01*sin(e.a3_5)
            e.a2_1=e.a2_1+e.a3_2*.01*cos(e.a3_3)+e.djX;e.a2_3=e.a2_3+e.a3_2*.01*sin(e.a3_3)+e.djY
        end
        local px,py=R.player()
        e.x=(e.a2_1==-99999 and px or e.a2_1)+rnd(e.a2_2*.01)
        e.y=(e.a2_3==-99999 and py or e.a2_3)+rnd(e.a2_4*.01)
    end
    events(e,e.events,t,false)
    if not e.extra and (e.count>=e.a4_4 or t%max(1,e.a4_9)~=0 or t==0 and e.a5_1==0) then return end
    e.extra=false
    if e.a47==2 then return end
    if e.bound then
        for host,kind in pairs(e.boundHosts) do if host.alive then fan(e,host.x,host.y,host,kind==4);Presentation.shot(e,host.x);e.count=e.count+1 else e.boundHosts[host]=nil end end
    else fan(e,e.x,e.y,e.host,e.relative);Presentation.shot(e,e.x);e.count=e.count+1 end
end
local function bossMotion(s)
    local e=s.settings
    -- Basic 的 a51_4 是向弹幕表坐标校准，不是出生时瞬移。
    -- 起点来自 Boss_in / Bossmove 的逐阶段位置，主副体各自保存。
    local entry=s.entryMotion
    if entry then
        local t=entry.time
        s.direction=entry.angle
        s.speed=entry.distance*math.pi*.00417*sin(math.deg(.0261694659*t))*100
        entry.time=t+1
        if entry.time==121 then s.entryMotion=nil;s.moveClock=0 end
        return
    end
    if e.a51_5~=1 and e.a51_6~=1 then return end
    local period=max(1,e.a4_9)
    -- Bossmove：复活时停住下一次移动的等待时间，已经开始的移动继续完成。
    if s.moveClock>=period or not s.c.linkReviving then s.moveClock=s.moveClock+1 end
    if s.moveClock<period then return end
    if not s.destination then
        local tx,ty,d
        for _=1,256 do
            tx=e.a2_1+rnd(e.a51_7*.005);ty=e.a2_3+rnd(e.a51_8*.005)
            d=((tx-s.x)^2+(ty-s.y)^2)^.5
            if d<=e.a51_9*.01 and d>=e.a51_10*.01 then break end
        end
        s.destination={distance=d,angle=angle(s.x,s.y,tx,ty)}
    end
    local t=s.moveClock-period;local a=s.destination
    s.speed=-a.distance*8.23e-6*t*(t-90)*100;s.direction=a.angle
    if t>=90 then s.moveClock=0;s.destination=nil;s.speed=0 end
end
local function followParent(s,parent)
    local turn=parent.rotation-s.parentRotation
    local x,y=s.x-s.lastParentX,s.y-s.lastParentY
    local cosTurn,sinTurn=cos(turn),sin(turn)
    s.x,s.y=parent.x+x*cosTurn-y*sinTurn,parent.y+x*sinTurn+y*cosTurn
    s.lastParentX,s.lastParentY,s.parentRotation=parent.x,parent.y,parent.rotation
end
local function move(s,deferBulletProjection)
    local c=s.c;s.age=c.time-s.birth
    if s.age<0 then return end
    if s.native and not valid(s.native) then clean(s.native);return end
    if s.kind=='enemy' and s.native then s.life=s.native.hp end
    if s.kind=='boss' then
        if c.linked and valid(s.native) then s.life=s.native.hp
        elseif s.main and valid(c.host) then s.life=c.host.hp end
    end
    if s.kind=='boss' then bossMotion(s) end
    local parent=s.parent
    if parent and not parent.alive then
        if s.kind~='bullet' then s.alive=false;return end
        -- Sincos.Yundong_delete：普通子弹保留父对象最后一拍的世界坐标，
        -- 解除运动绑定后加上父对象的速度方向，继续自身寿命和事件；不是一并删弹。
        followParent(s,parent)
        s.direction=s.direction+parent.direction
        bulletPool.unpin(parent)
        s.parent=nil;parent=nil
    end
    local boundBullet=parent and s.kind=='bullet'
    if boundBullet then followParent(s,parent) end
    if s.head then
        local h=s.head
        if parent then
            local turn=parent.rotation-h.parentRotation
            followParent(h,parent);h.rotation=h.rotation+turn
        end
        h.rotation=h.rotation+73 -- dam_wuhua_laser_zhi 的 Tongyong_xuanzhuan，每原作tick旋转73度。
    end
    if s.kind~='boss' or not c.linkReviving then events(s,s.events,s.age,true) end
    if s.beamMode==1 then
        if parent then followParent(s,parent) end
        FixedLaser.step(s)
        if valid(s.native) then
            if s.alive then sync(s.native,s);FixedLaser.collide(s,s.native) else clean(s.native) end
        end
        return
    end
    if s.beamMode==0 then
        if parent then followParent(s,parent) end
        MovingLaser.step(s)
        if valid(s.native) then
            if s.alive then sync(s.native,s) else clean(s.native) end
        end
        return
    end
    if s.kind=='time' then
        if s.slowLeft>0 then
            Time.set(c,s.slowScale);s.slowLeft=s.slowLeft-1
        elseif Time.scale<1 then
            Time.set(c,f32(Time.scale+f32(.01)))
        else Time.reset(c);s.alive=false end
        return
    end
    if s.kind=='enemy' and valid(s.native) then s.native.hp=s.life end
    if s.kind=='boss' then
        if c.linked and valid(s.native) then s.native.hp=s.life
        elseif s.main and valid(c.host) then c.host.hp=s.life end
    end
    local dx,dy
    if boundBullet then
        -- 原作的运动绑定以父对象的朝向为角度零点，静止时也更新朝向。
        s.rotation=s.direction+parent.rotation
        dx,dy=s.speed*.01*cos(s.rotation),s.speed*.01*sin(s.rotation)
    else
        if s.accel~=0 then local d=aim(s,s.accelDirection);s.djX=s.djX+s.accel*.01*cos(d);s.djY=s.djY+s.accel*.01*sin(d) end
        dx,dy=s.speed*.01*cos(s.direction)+s.djX,s.speed*.01*sin(s.direction)+s.djY
        if s.followSpeed then
            -- Bulletmove：没有加速度分量时直接用速度方向，速度为0也保留自机狙朝向。
            s.rotation=s.djX==0 and s.djY==0 and s.direction or math.deg(math.atan2(dy,dx))
        end
    end
    -- 弹型1是原作近乎透明、无判定的运动母体；词条只改变实际弹体的位移。
    -- 母体的转向/发射仍按原作tick推进，单独缩放它的位移会把闭合六边形拉歪。
    local controller=s.kind=='bullet' and s.shape==1 and s.customOn~=1
    local rate=not controller and RogueAffixes and RogueAffixes.bulletRate or 1
    if not controller and RogueAffixes and RogueAffixes.barrier then rate=RogueAffixes.motionRate(s,(s.x-4.5)*48,(s.y+4.8)*48,s.kind~='bullet') end
    if s.kind=='bullet' or s.kind=='curve' then dx,dy=dx*rate,dy*rate end
    s.x,s.y=s.x+dx,s.y+dy
    if s.kind=='field' then ForceField.step(s) end
    if s.kind=='curve' and s.path then
        local x,y=project(s.x,s.y);table.insert(s.path,1,{x=x,y=y})
        if #s.path>s.tailTicks then table.remove(s.path) end
    end
    if parent and not boundBullet then followParent(s,parent) end
    if s.kind=='boss' then
        local host=s.native or s.main and c.host
        if valid(host) then
            host.x,host.y=project(s.x,s.y);host.vx,host.vy=0,0
            if c.linked and s.main and valid(c.host) then c.host.x,c.host.y=host.x,host.y end
            if R.actor then R.actor.tick(host,s) end
        end
    else
        if s.kind~='enemy' and s.kind~='field' then s.life=s.life-1 end
        local out
        if s.kind=='field' then out=ForceField.outside(s)
        else out=s.x<0 or s.x>9.2 or s.y< -10 or s.y>.5 end
        s.outTime=out and s.outTime+1 or 0
        local exited=s.age>0 and (s.exit==1 and out and (s.kind~='curve' or s.outTime>s.tailTicks) or s.delayExit==1 and s.outTime>50)
        if exited then s.alive=false
        elseif s.life<0 then Effects.endBullet(s);s.alive=false end
        if valid(s.native) then
            if not s.alive then clean(s.native)
            elseif not deferBulletProjection or s.kind~='bullet' then sync(s.native,s) end
        end
    end
end
local function load(key)
    if not R.patterns[key] then R.patterns[key]=dofile('mod/GAME/th38/patterns/'..key:gsub('/','_')..'.lua') end
    return R.patterns[key]
end
function R.preparePattern(key)
    local pat=load(key)
    for _,e in ipairs(pat.items) do if e.a47==1 and e.a48_1==20 then ForceField.prepare();break end end
    return pat
end
function R.controller(host,key,first,retainedPositions)
    local c={host=host,time=first or 0,emitters={},entities={},byName={},vars={0,0,0,0},closed=false,key=key};R.controllers[c]=true
    local phase=R.actor and R.actor.data.phases[key]
    c.linked=phase and phase.linked
    if c.linked and valid(host) then
        c.hostAppearance={hide=host.hide,colli=host._colli,protect=host.protect,group=host.group,no_hp_render=host.no_hp_render}
        -- 宿主只管理倒计时和结算；雷的全组伤害也只能伤到两个真实身体。
        host.hide,host._colli,host.protect,host.group=true,false,true,GROUP.GHOST;SetAttr(host,'colli',false)
        host.no_hp_render=true
    end
    local pat=load(key)
    for _,d in ipairs(pat.items) do
        local e=template(d,c);c.emitters[#c.emitters+1]=e;c.byName[d.name]=e
        -- 固定激光可在半帧内触发自机死亡及消弹，必须保留当时的普通弹坐标。
        if e.a47==3 and e.a54_1==1 then c.syncEveryTick=true end
    end
    for _,e in ipairs(c.emitters) do for _,link in ipairs(e.links) do
        local target=c.byName[link.name]
        if target then
            if link.kind==1 or link.kind==4 then
                target.bound=true;target.boundHosts=target.boundHosts or setmetatable({},{__mode='k'})
            elseif link.kind==2 or link.kind==5 then target.deep=true end
        end
    end end
    local bosses={}
    for _,e in ipairs(c.emitters) do if e.a47==2 then bosses[#bosses+1]=e end end
    for bossIndex,e in ipairs(bosses) do
        local s={c=c,x=e.a2_1,y=e.a2_3,speed=0,direction=0,rotation=90,accel=0,accelDirection=0,djX=0,djY=0,
            alive=true,kind='boss',birth=0,events=e.sonEvents,vars=c.vars,limits={},changes={},life=e.a6_6,settings=e,moveClock=0}
        s.main=bossIndex==1
        local position=retainedPositions and retainedPositions[bossIndex]
            or R.actor and R.actor.position(key,bossIndex)
        if position then s.x,s.y=position[1],position[2] end
        if not retainedPositions and e.a51_4==1 then
            local px,py=R.player()
            local tx,ty=e.a2_1==-99999 and px or e.a2_1,e.a2_3==-99999 and py or e.a2_3
            s.entryMotion={distance=((tx-s.x)^2+(ty-s.y)^2)^.5,angle=angle(s.x,s.y,tx,ty),time=0}
        end
        if s.main and valid(host) then host.x,host.y=project(s.x,s.y);host.vx,host.vy=0,0 end
        if c.linked or not s.main then New(R.classes.partner,s) end
        local target=s.native or s.main and host
        if R.actor then R.actor.bind(target,key,bossIndex) end
        local collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
        if target then collision.bind(target,e.a51_2*.48,e.a51_2*.48,'ellipse',e.a51_1*.48,e.a51_1*.48,'ellipse') end
        c.entities[#c.entities+1]=s;attach(e,s);e.skip=true
    end
    return c
end
-- Boss4link / Bossmove.boss4_fuhuotime，单位为原作120Hz tick。
local function linkedBosses(c)
    if not c.linked then return end
    local bodies,total,down={},0,0
    for _,s in ipairs(c.entities) do if s.kind=='boss' and valid(s.native) then
        bodies[#bodies+1]=s
        s.life=max(0,s.native.hp);s.native.hp=s.life
        total=total+s.life
        if s.life<=0 then down=down+1 end
    end end
    for _,s in ipairs(bodies) do
        if s.life<=0 then
            s.reviveTick=(s.reviveTick or 0)+1
            local t=s.reviveTick
            if t==2 then Effects.linked(c,'death',s) end
            if t==100 then
                for _,other in ipairs(bodies) do if other~=s then Effects.linked(c,'link',s,other) end end
            end
            if t==310 then Effects.linked(c,'charge',s) end
            if t==400 then
                Effects.linked(c,'revive',s)
                s.life,s.native.hp,s.reviveTick=4500,4500,0
                s.native.protect=false
                total=total+4500;down=down-1
            end
        end
        -- 原作主Boss先推进自己的复活，再检查双体击破；保留第400tick的严格边界。
        if s.main and s.life<=0 and down==#bodies then
            c.linkReviving,c.linkDefeated=false,true
            if valid(c.host) then c.host.hp=0 end
            return
        end
    end
    c.linkReviving=down>0
    if valid(c.host) then c.host.hp=max(1,total) end
end
function R.step(c,deferBulletProjection)
    if not c or c.closed or c.linkDefeated then return end
    do
        Mist.tick(c)
        Effects.tick(c)
        linkedBosses(c)
        -- 新对象下一tick开始积分；所有对象仍是引擎内的子弹/敌机/激光实体。
        local n=#c.entities
        for i=1,n do local s=c.entities[i];if s.alive then move(s,deferBulletProjection) end end
        local ecount=#c.emitters
        if not c.linkReviving and not c.linkDefeated then
            for i=1,ecount do local e=c.emitters[i];if e.alive and not e.skip and not e.deep then emit(e) end end
        end
        local j=1
        for i=1,#c.entities do local s=c.entities[i];if s.alive then c.entities[j]=s;j=j+1 elseif valid(s.native) then clean(s.native) end end
        for i=#c.entities,j,-1 do c.entities[i]=nil end
        j=1
        for i=1,#c.emitters do local e=c.emitters[i];if e.alive then c.emitters[j]=e;j=j+1 end end
        for i=#c.emitters,j,-1 do c.emitters[i]=nil end
        bulletPool.advance()
        c.time=c.time+1
    end
end
function R.tick(c)
    if not c or c.closed then return end
    -- 两个原作 tick 都保留；普通弹在宿主碰撞、绘制前同步最终状态即可。
    -- 激光的逐 tick 判定、敌机和 Boss 的更新仍按原路径执行。
    R.step(c,not c.syncEveryTick);R.step(c)
end
-- 转阶段替换发射器；保留同一卡的倒计时和血量。清弹标记来自Boss_zhuanjieduan。
function R.transition(c,key,reset,clear)
    if clear then Time.reset(c) end
    local positions={}
    for _,s in ipairs(c.entities) do if s.kind=='boss' then positions[#positions+1]={s.x,s.y} end end
    local old=c.entities;local keep={}
    for _,e in ipairs(c.emitters) do if e.host then bulletPool.unpin(e.host);e.host=nil end end
    for _,s in ipairs(old) do
        if clear or s.kind=='boss' then
            if s.native then clean(s.native) else release(s);bulletPool.retire(s) end
            s.alive=false
        elseif s.alive then keep[#keep+1]=s end
    end
    local nextState=R.controller(c.host,key,reset and 0 or c.time,positions)
    c.syncEveryTick=nextState.syncEveryTick or not clear and c.syncEveryTick
    c.time,c.key,c.emitters,c.byName=nextState.time,key,nextState.emitters,nextState.byName
    for _,e in ipairs(c.emitters) do e.c=c;e.vars=c.vars end
    local index=0
    for _,s in ipairs(nextState.entities) do
        s.c=c
        if s.kind=='boss' then
            index=index+1;s.vars=c.vars
            if positions[index] then s.x,s.y=unpack(positions[index]) end
        end
        keep[#keep+1]=s
    end
    c.entities=keep;R.controllers[nextState]=nil
end
function R.clear(c)
    if not c then return end
    Time.reset(c)
    Mist.clear(c)
    Effects.clear(c)
    c.closed=true
    if c.hostAppearance and valid(c.host) then
        c.host.hide,c.host._colli=c.hostAppearance.hide,c.hostAppearance.colli
        c.host.protect=c.hostAppearance.protect
        c.host.group=c.hostAppearance.group
        c.host.no_hp_render=c.hostAppearance.no_hp_render
        SetAttr(c.host,'colli',c.host._colli)
    end
    for _,s in ipairs(c.entities) do
        if s.native then clean(s.native) else release(s);bulletPool.retire(s) end
        s.alive=false
    end
    for _,e in ipairs(c.emitters) do if e.host then bulletPool.unpin(e.host);e.host=nil end end
    c.emitters,c.entities,c.byName={},{},{};R.controllers[c]=nil
    local pending
    repeat pending=bulletPool.stats().pending;bulletPool.advance() until bulletPool.stats().pending==pending
    bulletPool.clearBodies()
end
function R.clearAll() for c in pairs(R.controllers) do R.clear(c) end;R.bulletCount=0;Mist.reset() end
-- 原作移动/固定激光缩短纵轴，曲线逐历史点消除；宿主圆形消弹也必须走同一入口。
function R.clearLaserCircle(b,x,y,r,outside,force)
    local s=b.asl
    if not valid(b) or not s or not s.alive or s.invincible==1 and not force then return end
    if s.kind=='beam' then
        if s.beamMode==1 then
            if s.lineActive then
                local distance=FixedLaser.distance(s,x,y,outside)
                while (outside and distance>r+s.lineRadius*48 or not outside and distance<r+s.lineRadius*48) and FixedLaser.shrink(s) do
                    sync(b,s);distance=FixedLaser.distance(s,x,y,outside)
                end
            end
        else
            local direction=MovingLaser.direction(s)
            local co,si=cos(direction),sin(direction)
            local function distance()
                local dx,dy=x-b.x,y-b.y;local along=math.max(0,math.min(b.l2,-dx*co-dy*si))
                return math.sqrt((dx+along*co)^2+(dy+along*si)^2)
            end
            while (outside and distance()>r or not outside and distance()<r+(b.w or 0)/2) and MovingLaser.shrink(s) do
                sync(b,s)
            end
        end
    elseif s.kind=='curve' then
        for _,n in ipairs(s.path) do
            if outside and Dist(x,y,n.x,n.y)>r or not outside and Dist(x,y,n.x,n.y)<r then n.dead=true end
        end
    end
end
function R.deathClear(x,y,r,outside,dropKind)
    for b in pairs(R.objects) do
        local s=b.asl
        if valid(b) and s and s.alive then
            if s.kind=='field' then
                -- 原作 Enemy_lichang 强制无敌/关闭体术，不参与雷和死亡的普通消弹。
            elseif s.kind=='enemy' or s.kind=='boss' then
                if not outside and s.invincible~=1 and not b.protect and Dist(x,y,b.x,b.y)<r then
                    if s.kind=='enemy' then b.hp=b.hp-40
                    elseif s.c.linked then Damage(b,40)
                    elseif valid(s.c.host) then Damage(s.c.host,40) end
                end
            elseif s.kind=='beam' or s.kind=='curve' then
                R.clearLaserCircle(b,x,y,r,outside)
            elseif s.invincible~=1 and (outside and Dist(x,y,b.x,b.y)>r or not outside and Dist(x,y,b.x,b.y)<r) then
                if dropKind then NativePlayers.pickup(b.x,b.y,dropKind,1) end
                Del(b)
            end
        end
    end
end
return R
