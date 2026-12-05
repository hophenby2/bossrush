-- 按TH07/08原作VM规则检查妖梦白箭头和铃仙停弹朝向，不改运动状态。
arg[1] = 'bullet-visuals'
local f = assert(io.open('tools/check_stage.lua', 'rb')); local setup = f:read('*a'); f:close()
assert(loadstring(setup:sub(1, assert(setup:find('if path == "--all" then', 1, true)) - 1)))()
AfterFrame=function() end
-- 原作音效现为按需载入；本组检查只验证逻辑/绘制。
LoadSound=function() end
local resources, textures, calls = {}, {}, {}
local function pngsize(path)
    local f = assert(io.open(path:gsub('\\', '/'), 'rb')); local h = f:read(24); f:close()
    local function n(i) local a,b,c,d = h:byte(i,i+3); return ((a*256+b)*256+c)*256+d end
    return n(17), n(21)
end
LoadTexture = function(name, path) textures[name] = { pngsize(path) } end
LoadImage = function(name, _, _, _, w, h, a, b, rect)
    resources[name] = { w=w, h=h, a=a or 0, b=b or a or 0, rect=rect or false, scale=1 }
end
LoadImageGroup = function(prefix, tex, x, y, w, h, cols, rows, a, b, rect)
    for i=1,cols*rows do LoadImage(prefix..i,tex,x,y,w,h,a,b,rect) end
end
LoadImageGroupFromFile = function(prefix, path, mip, cols, rows, a, b, rect)
    LoadTexture(prefix,path); local z=textures[prefix]
    LoadImageGroup(prefix,prefix,0,0,z[1]/cols,z[2]/rows,cols,rows,a,b,rect)
end
CopyImage = function(name, other)
    local copy={};for k,v in pairs(assert(resources[other],other)) do copy[k]=v end;resources[name]=copy
end
EnumRes2 = function(kind) local out={};if kind=='img' then for k,v in pairs(resources) do if not v.animation then out[#out+1]=k end end end;return out end
SetImageCenter = function() end
SetAnimationCenter = function() end
SetAnimationState = function() end
SetImageScale = function(name, scale) assert(resources[name],name).scale=scale end
SetAnimationScale = SetImageScale
LoadAnimation = function(name,tex,x,y,w,h,cols,rows,interval,a,b,rect)
    LoadImage(name,tex,x,y,w,h,a,b,rect); resources[name].animation=true
end
Render = function(name,x,y,rot,h,v) calls[#calls+1]={name=name,x=x,y=y,rot=rot,h=h or 1,v=v or h or 1} end
RenderAnimation = function(name,ani,x,y,rot,h,v)
    assert(type(ani)=='number','动画弹与灰色拖影需要有效动画帧号')
    Render(name,x,y,rot,h,v)
end
CheckRes = function(kind,name) return kind=='img' and resources[name]~=nil end
local fields={class=true,img=true,x=true,y=true,rot=true,hscale=true,vscale=true,a=true,b=true,rect=true,vx=true,vy=true,dx=true,dy=true,ani=true,timer=true,omiga=true}
local collecting
New = function(class,...)
    local attrs={class=class,x=0,y=0,rot=0,hscale=1,vscale=1,a=0,b=0,rect=false,vx=0,vy=0,dx=0,dy=0,timer=0,ani=0,omiga=0}
    local o=setmetatable({_live=true},{
        __index=function(_,k) if fields[k] then return attrs[k] end end,
        __newindex=function(t,k,v)
            if fields[k] then
                attrs[k]=v
                if k=='img' then local r=assert(resources[v],v);attrs.a,attrs.b,attrs.rect=r.a,r.b,r.rect end
            else rawset(t,k,v) end
        end,
    })
    class.init(o,...)
    if collecting then collecting[#collecting+1]=o end
    return o
end
IsValid=function(o) return o~=nil and rawget(o,'_live')~=false end
object.RawDel=function(o) o._live=false end
Include=function() end
dofile('THlib/lib/Ltask.lua'); dofile('THlib/bullet/bullet.lua'); dofile('THlib/bullet/bulletStyle.lua')
dofile('THlib/bullet/visual_match.lua'); dofile('THlib/laser/laser.lua')
local checks=0
local function check(v,label) assert(v,label); checks=checks+1 end
local function near(a,b) return math.abs(a-b)<1e-7 end
local visual=OriginalBulletVisual
local slowArrow=NewSimpleBullet(visual.native_style(7,6,arrow_big_c),2,0,0,2,0,false,0,false)
local arrowVM,arrowSprite=slowArrow._native_anm,slowArrow._native_anm.sprite
slowArrow.own_gray=true;visual.render_anm(slowArrow)
check(calls[#calls].name==arrowVM.data.sprites[arrowSprite-slowArrow._native_color+15].img,
    '妖梦缓时使用原作白色箭头精灵')
check(slowArrow._native_anm==arrowVM and arrowVM.sprite==arrowSprite,'缓时换色不重开动画或污染弹型状态')
slowArrow.own_gray=false;visual.render_anm(slowArrow)
check(calls[#calls].name==arrowVM.data.sprites[arrowSprite].img,'恢复速度同时恢复原箭头颜色')
-- 原作按sprite96..111筛选，不能把type4的小箭头误认成type6箭头。
local smallArrow=NewSimpleBullet(visual.native_style(7,4,arrow_small),2,0,0,2,37,false,0,false)
smallArrow.own_gray=true;visual.render_anm(smallArrow)
check(calls[#calls].name==smallArrow._native_anm.data.sprites[smallArrow._native_anm.sprite].img,
    '妖梦变白不改sprite64..79的小箭头')
slowArrow.own_gray=true;slowArrow.c_spawn_left=10;visual.render_anm(slowArrow)
check(calls[#calls].name==slowArrow._native_anm.data.sprites[slowArrow._native_anm.sprite].img,
    '缓时期间出生动画保持原色')
slowArrow.c_spawn_left=0;visual.render_anm(slowArrow)
check(calls[#calls].name==slowArrow._native_anm.data.sprites[111].img,
    '缓时指令命中出生中的主弹，出生结束仍显示白箭头')
slowArrow.own_gray=false;visual.render_anm(slowArrow)
check(calls[#calls].name==slowArrow._native_anm.data.sprites[arrowSprite].img,
    '出生期间换白也能恢复进入缓时前的颜色')
-- TH08 Draw会保存上次写入VM的朝向；停弹、隐藏和淡入不能丢rot。
for _,angle in ipairs({-147,0,37,165}) do
    local reisen=NewSimpleBullet(visual.native_style(8,6,arrow_big_c),3,0,0,2,angle,false,0,false)
    reisen.ex_angle=math.rad(angle)
    visual.render_anm(reisen)
    local before=calls[#calls].rot
    visual.reisen_phase(reisen,0)
    reisen.ex_vx,reisen.ex_vy,reisen.vx,reisen.vy=0,0,0,0
    reisen.dx,reisen.dy=0,0
    for frame=1,3 do
        reisen.ani=frame;visual.step_anm(reisen);visual.render_anm(reisen)
        check(near(calls[#calls].rot,before),'铃仙type0停弹保留冻结前的VM旋转：'..angle)
    end
    visual.reisen_phase(reisen,2,15);reisen.ex_angle=math.rad(angle+13);visual.render_anm(reisen)
    check(near(calls[#calls].rot,angle+13-90),'铃仙type2淡入按原作继续更新朝向')
    visual.reisen_phase(reisen,1);visual.render_anm(reisen)
    check(near(calls[#calls].rot,angle+13-90),'铃仙恢复实体时朝向连续')
end
-- 使用TH34的真实ExIns入口，验证一念无量劫factor=1也换白。
dofile('mod/GAME/th34.lua')
local C=_editor_class.TH34
local pool
for i=1,20 do
    local name,value=debug.getupvalue(C.th07_set_speed,i)
    if name=='pool4' then pool=value;break end
end
check(pool~=nil,'缓时入口使用本关真实弹池')
local existing=NewSimpleBullet(visual.native_style(7,6,arrow_big_c),5,0,0,2,37,false,0,false)
local small=NewSimpleBullet(visual.native_style(7,4,arrow_small),5,0,0,2,37,false,0,false)
existing.th07_sprite,small.th07_sprite=6,4
pool[#pool+1],pool[#pool+2]=existing,small
ObjList=function() return function() end end
local owner={};lstg.var.timeslow=1
local vx,vy,rot=existing.vx,existing.vy,existing.rot
C.th07_set_speed(owner,1)
visual.render_anm(existing)
check(lstg.var.timeslow==1 and existing.own_gray and not small.own_gray,
    '一念无量劫ExIns10(1)只给既存type6箭头换白')
check(calls[#calls].name==existing._native_anm.data.sprites[111].img,
    '不减速变白实际绘制原作sprite111')
local later=NewSimpleBullet(visual.native_style(7,6,arrow_big_c),5,0,0,2,37,false,0,false)
check(not later.own_gray,'指令后新生子弹不受之前的换白影响')
C.th07_restore_speed(owner)
check(lstg.var.timeslow==1 and not existing.own_gray and existing.vx==vx and existing.vy==vy and existing.rot==rot,
    '一念无量劫恢复颜色，全程保持弹速和逻辑朝向')
lstg.var.timeslow=4;C.th07_set_speed(owner,3)
check(lstg.var.timeslow==3 and existing.own_gray and existing.vx==vx and existing.vy==vy,
    '普通缓时换白，不重复缩小原有速度')
C.th07_restore_speed(owner)
check(lstg.var.timeslow==4 and not existing.own_gray,'缓时结束恢复之前的时间倍率和箭头颜色')
-- 出生弹雾与主弹分开保存，退役动画只能在宿主帧结束后供其他作品使用。
local pooled=NewSimpleBullet(visual.native_style(8,6,arrow_big_c),3,0,0,2,37,false,0,false)
local body=pooled._native_body_anm
pooled.ex_spawn=10;visual.sync_spawn(pooled)
local mist=pooled._native_anm
check(mist~=body and pooled._native_body_anm==body,'永夜抄出生动画不得回收仍在使用的主弹VM')
AfterFrame()
check(body.data~=nil and mist.data~=nil,'活跃的主弹与弹雾不能被归还')
pooled.ex_spawn=0;visual.sync_spawn(pooled)
check(pooled._native_anm==body,'出生结束恢复原主弹VM')
AfterFrame()
check(mist.data==nil and body.data~=nil,'只回收脱离对象的弹雾')
visual.retire(pooled);AfterFrame()
check(body.data==nil and pooled._native_anm==nil and pooled._native_body_anm==nil,'静默退役解除所有动画引用')
local replacement=NewSimpleBullet(visual.native_style(10,1,arrow_small),2,0,0,2,0,false,0,false)
local oldVM=replacement._native_anm
replacement._original_global_cancel=true
visual.emit_despawn(replacement,false);AfterFrame()
check(oldVM.data==nil and replacement._native_anm==nil,'全屏消弹不遗留动画状态')
for _,game in ipairs({6,7,8,95,10}) do
    local dying=NewSimpleBullet(visual.native_style(game,1,arrow_small),2,0,0,2,0,false,0,false)
    local previous=dying._native_anm
    visual.emit_despawn(dying,false)
    local effect=dying.vm
    check(effect~=nil and dying._native_anm==nil,'退场动画接管后解除主弹引用：'..game)
    AfterFrame()
    check(effect.data~=nil,'退场动画仍在播放时不能回收：'..game)
    if effect~=previous then check(previous.data==nil,'新退场VM接管后归还旧主弹：'..game) end
    for tick=1,60 do
        if not IsValid(dying) then break end
        dying.class.frame(dying);AfterFrame()
    end
    check(not IsValid(dying) and effect.data==nil,'退场结束后归还动画：'..game)
end
-- 运行五处真实铃仙EX指令，覆盖消弹接管后仍有效的特效引用。
-- 原作EclExIns.cpp:611/677跳过UNUSED；移植特效的IsValid不等于仍占用逻辑弹槽。
local phaseSource=assert(io.open('mod/GAME/th31.lua','rb'))
local phaseText=phaseSource:read('*a');phaseSource:close()
local markerCommands=0
for command in phaseText:gmatch('(local function reisen_ex1[24]%b().-\nend)') do
    markerCommands=markerCommands+1
    local name=assert(command:match('local function ([%w_]+)'))
    local active=NewSimpleBullet(visual.native_style(8,6,arrow_big_c),3,0,0,2,37,false,0,false)
    local fading=NewSimpleBullet(visual.native_style(8,6,arrow_big_c),3,0,0,2,37,false,0,false)
    active.ex_flags,active.ex_angle,active.ex_speed=1,math.rad(37),2
    fading.ex_flags,fading.ex_angle,fading.ex_speed=1,math.rad(37),2
    visual.emit_despawn(fading,false);AfterFrame()
    check(IsValid(fading) and fading._native_body_anm==nil and fading.colli==false,
        '回收主弹VM后特效仍有效，复现铃仙旧池引用：'..markerCommands)
    local env=setmetatable({EX={pool={active,fading},fm=1},FREEZE_SPEED=.6,FREEZE_DIR_TH08=0,
        OriginalBulletVisual=visual,has_bit=function(v,m) return math.floor(v/m)%2==1 end},{__index=_G})
    local chunk=assert(loadstring(command..'\nreturn '..name));setfenv(chunk,env)
    local run=chunk();run(1,0,.6)
    check(active.ex_phase==0 and active.colli==false,'仍在逻辑弹池的子弹正常冻结：'..markerCommands)
    check(fading._native_body_anm==nil and fading.colli==false and fading.ex_phase==1,
        '铃仙不再修改已退场特效或恢复其碰撞：'..markerCommands)
    -- 原生DESPAWNING仍保留主弹VM，区别于已经转换为独立特效的对象。
    active.ex_despawn=12;run(1,0,.6)
    check(active._native_body_anm~=nil and active.ex_phase~=0,
        '保留原作仍占槽消散态的相位更新：'..markerCommands)
end
check(markerCommands==5,'铃仙五处全池相位指令均执行回收回归场景')
local lwCommand=assert(phaseText:match('(local function advance_phase%b().-\nend)'))
local lwLive=NewSimpleBullet(visual.native_style(8,6,arrow_big_c),3,0,0,2,0,false,0,false)
local lwDead=NewSimpleBullet(visual.native_style(8,6,arrow_big_c),3,0,0,2,0,false,0,false)
for _,o in ipairs({lwLive,lwDead}) do o.lw208_flags,o.lw208_type,o.lw208_angle,o.lw208_speed=1,1,0,2 end
visual.emit_despawn(lwDead,false);AfterFrame()
local lwEnv=setmetatable({pool={lwLive,lwDead},GHOST_BLEND='mul+add',HIDDEN_SPEED=.6,
    flag_hit=function(a,b) return math.floor(a/b)%2==1 end},{__index=_G})
local lwChunk=assert(loadstring(lwCommand..'\nreturn advance_phase'));setfenv(lwChunk,lwEnv)
local lwRun=lwChunk();lwRun(1);check(lwLive.lw208_type==0,'疯狂红眼的实体仍进入隐身相位')
lwRun(1);check(lwLive.lw208_type==2,'疯狂红眼的实体仍进入淡入相位')
lwRun(1);check(lwLive.lw208_type==1 and lwLive.colli,'疯狂红眼的实体仍恢复碰撞')
check(lwDead._native_anm==nil and lwDead.lw208_type==1 and lwDead.colli==false,
    '疯狂红眼三段相位不再访问已回收特效或恢复其碰撞')
local photoFile=assert(io.open('mod/GAME/th33_native.lua','rb'))
local photoText=photoFile:read('*a');photoFile:close()
local photoStart=assert(photoText:find('local pool,stamp,scene,used=',1,true))
local photoPool=assert(loadstring('local N={};'..photoText:sub(photoStart)))()
local photoLive=NewSimpleBullet(visual.native_style(95,1,arrow_small),2,0,0,2,37,false,0,false)
local photoDead=NewSimpleBullet(visual.native_style(95,1,arrow_small),2,0,0,2,37,false,0,false)
for i,o in ipairs({photoLive,photoDead}) do
    photoPool.bullet_slots=photoPool.bullet_slots or {};photoPool.bullet_pending=photoPool.bullet_pending or {}
    photoPool.begin(o,0,nil,i);o.sg_tag=7
end
visual.emit_despawn(photoDead,false);AfterFrame()
local tail,tailVX=photoDead.vm,photoDead.vx
for _,mode in ipairs({2,4}) do
    photoPool.capture_tag(mode,7,90,3);photoPool.fade_tag(7);photoPool.restore_motion();photoPool.reset_owned(7)
end
local visited=0;photoPool.for_bullets(function(o) visited=visited+1;assert(o==photoLive) end)
check(visited==1 and photoLive._native_anm~=nil,'文花帖实体仍执行拍摄、恢复与运动回调')
check(photoDead.vm==tail and photoDead._native_anm==nil and not photoDead.colli and photoDead.vx==tailVX,
    '文花帖所有全池回调均跳过已转入消弹特效的引用')
photoLive.th095_despawn_age=3
photoPool.capture_tag(2,7,90,3);photoPool.fade_tag(7);photoPool.restore_motion()
check(photoLive._native_anm~=nil and not photoLive.colli,
    '文花帖原生拍摄退场仍持有主弹VM，照常接受回调但不恢复碰撞')
-- 妖梦缓时后的切割扫描会遇到上帧已经回收的弹槽，不能先取ANM再查IsValid。
do
    local slots,cursor=C.th07_slots,C.th07_slot_cursor
    local scene=stage.current_stage
    stage.current_stage={timer=0}
    C.th07_slots,C.th07_slot_cursor={},1
    local function add(kind,x,y)
        local style=visual.native_style(7,kind,kind==10 and ball_huge or ball_small)
        local o=New(C.TH34_cmdbullet,style,2,x,y,0,0,{type=0})
        pool[#pool+1]=o
        return o
    end
    local big,edge,small=add(10,2,47.9),add(10,3,48),add(0,4,0)
    local function unreadable(fields)
        return setmetatable(fields,{__index=function(_,key) error('invalid lstg object: '..key) end})
    end
    C.th07_slots[1000]=unreadable({_live=false})
    C.th07_slots[1001]=unreadable({_live=true,status='del'})
    C.th07_slots[1002]=unreadable({_live=true,status='kill'})
    local cutOwner={x=0,y=0}
    local count,shots=C.th07_cut_bullets(cutOwner,0,false,3)
    check(count==1 and shots==25 and not IsValid(big) and IsValid(edge) and IsValid(small),
        '切割跳过失效和待删除弹槽，保留严格48px范围、尺寸筛选与25发散射')
    local second,extra=C.th07_cut_bullets(cutOwner,1,true,3)
    check(second==1 and extra==15 and not IsValid(edge) and IsValid(small),
        '同帧第二次切割不重复处理退役大玉，180px范围仍生成15发')
    local repeated,more=C.th07_cut_bullets(cutOwner,0,true,3)
    check(repeated==0 and more==0,'只有失效弹槽和小弹时切割正常结束')
    C.th07_slots,C.th07_slot_cursor=slots,cursor
    stage.current_stage=scene
end
print('铃仙停弹/淡入、妖梦缓时/切割、白箭头与跨作品动画池检查通过：'..checks)
