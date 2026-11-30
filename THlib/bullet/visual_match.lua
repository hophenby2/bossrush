-- 原作移植的显示与回收：精灵、调色板和动画取原作 ANM；判定和运动独立维护。
local V = {}
V.is_cancelling=dofile('THlib/bullet/cancel_state.lua')
OriginalCollision=dofile('THlib/bullet/original_collision.lua')
OriginalBalance=OriginalBalance or dofile('mod/GAME/original/low_speed_hp.lua')
if not OriginalANM then dofile('THlib/anm/original.lua') end
if not OriginalStageVisual then dofile('THlib/anm/stage_visual.lua') end
V.profiles = dofile('THlib/bullet/original_profiles.lua')
local A=OriginalANM
local function anm_angle(game,angle)
    -- TH06 BulletManager写入π/2-angle，TH07之后写入π/2+angle；这里angle已是Y向上的运动角。
    return angle+(game==6 and 90 or -90)
end
local function animation_rate(o)
    return o._native_rate_source and o._native_rate_source.fm or o._native_animation_rate
end
local body8={ [0]=0,1,2,3,4,5,6,7,8,9,25,106,107,108,109,110,111,112,113,114,115 }
local body95={ [0]=0,16,32,48,64,80,96,111,127,143,159,175,211,219,227,235,243,283,296,251,259,267,275,191 }
-- TH10.exe 0x72d70 的 27 项脚本表；type24 的脚本48与type1的脚本64不能互换。
local body10={ [0]=0,64,80,96,112,128,144,160,176,192,208,224,275,283,291,299,307,347,373,315,323,331,339,240,48,374,243 }
local small_colors={ [0]=0,1,1,1,1,2,2,2,2,3,3,3,4,4,4,0 }
local medium_colors={ [0]=0,1,1,2,2,3,4,0 }
local function effect_color(v,o)
    local h,col=o.imgclass.native_profile.h,o._native_color
    v.sprite=v.sprite+(h<=16 and small_colors[col] or h<=32 and medium_colors[col] or col)
end
local function release_anm(o,keep)
    local v,body=o._native_anm,o._native_body_anm
    if v~=keep then A.release(v) end
    if body~=v and body~=keep then A.release(body) end
    o._native_anm,o._native_body_anm,o._native_animation_vm=nil,nil,nil
end
local function replace_anm(o,v)
    local old=o._native_anm
    o._native_anm=v
    if old~=v and old~=o._native_body_anm then A.release(old) end
end
local function despawn_vm(o)
    local game,kind=o.imgclass.native_game,o.imgclass.native_type
    if game==95 or game==10 then
        local v=o._native_anm
        A.interrupt(v,1);A.step(v)
        return v
    end
    local archive,id
    if game==6 then archive=kind==9 and 'etama4' or 'etama3';id=kind==9 and 1 or kind==0 and 11 or kind<6 and 12 or 13
    else archive='etama';id=kind==10 and 26 or kind==0 and 15 or o.imgclass.native_profile.h<=16 and 16 or 17 end
    local v=A.new_pooled(game,archive,id)
    effect_color(v,o)
    return v
end
-- 原对象转入无判定消散，仍占弹池槽位；不能另造特效后提前释放原弹槽。
local native_despawn=Class(object,{
    init=function(o,source)
        local angle=anm_angle(source.imgclass.native_game,bullet.GetRenderRotation(source))
        o.x,o.y,o.layer=source.x,source.y,source.layer
        -- 消弹可能来自碰撞回调；此时改group会破坏LuaSTG-x正在遍历的碰撞链表。
        -- 立即关判定即可实现无害消散，分组在下个对象更新时再切换。
        o.bound,o.colli=false,false
        o._native_despawn_group_pending=true
        local vm=despawn_vm(source)
        release_anm(source,vm)
        o.vm=vm
        local vx,vy=source.vx or 0,source.vy or 0
        if source.ex_vx then vx,vy=source.ex_vx,source.ex_vy
        elseif source.tb then vx,vy=source.tb.vx,-source.tb.vy
        elseif vx==0 and vy==0 then vx,vy=source.dx or 0,source.dy or 0 end
        o.vx,o.vy=vx/2,vy/2
        o.angle=angle
        o.omiga,o.ax,o.ay,o.ag=0,0,0,0
        o._original_despawning=true
    end,
    frame=function(o)
        if o._native_despawn_group_pending then
            o.group=GROUP.GHOST;o._native_despawn_group_pending=nil
        end
        A.step(o.vm,animation_rate(o))
        if o.vm.finished then A.release(o.vm);o.vm=nil;object.RawDel(o) end
    end,
    render=function(o) A.draw(o.vm,o.x,o.y,o.angle,nil,nil,nil,nil,nil,o.vm.follow and o.angle or nil) end,
},true)
function V.emit_despawn(o,drop)
    if not o._native_anm then return false end
    if o._native_death_effect or o._original_silent_remove then return true end
    o._native_death_effect=true
    if not o._original_global_cancel then
        object.Preserve(o)
        task.Clear(o)
        o.class=native_despawn
        native_despawn.init(o,o)
    else release_anm(o) end
    if drop then New(item.obj.faith_minor,o.x,o.y) end
    return true
end
-- 变换在ACTIVE更新中触发退场：触发帧仍走完整步，后续帧才走消散半速。
-- 原对象、弹槽和ANM都保留；不能另造特效后RawDel原弹。
function V.transform_despawn(o,dx,dy)
    local x,y=o.x,o.y
    if not V.emit_despawn(o,false) then V.retire(o);return end
    o.x,o.y=x+dx-o.vx,y+dy-o.vy
end
function V.color_count(game,kind)
    if game==6 then return kind==9 and 4 or kind>=6 and 8 or 16 end
    if game==7 then return kind==10 and 4 or kind>=7 and 8 or 16 end
    if game==8 then return kind==10 and 4 or ((kind>=7 and kind<=9) or kind==14 or kind==15 or kind>=18) and 8 or 16 end
    if game==95 and kind==18 then return 2 end -- bullet.anm 296/297是两种有效色，不可夹成296。
    return kind==17 and 4 or (kind==18 or (game==10 and kind==25)) and 1 or kind==23 and 3
        or (kind>=12 and kind<=22) and 8 or 16
end
local function body_vm(game,kind,color)
    local archive=game==6 and (kind==9 and 'etama4' or 'etama3') or ((game==7 or game==8) and 'etama' or 'bullet')
    local id=game==6 and (kind==9 and 0 or kind) or game==7 and (kind==10 and 25 or kind) or game==8 and body8[kind]
        or game==95 and body95[kind]+color or game==10 and body10[kind]+color
    assert(id,'原作弹型缺失')
    local v=A.new_pooled(game,archive,id)
    if game==6 or game==7 or game==8 then
        if not (game==6 and kind==7) then v.sprite=v.sprite+color end
    else A.interrupt(v,2);A.step(v) end
    return v
end
function V.reset_anm(o,game,kind,index)
    release_anm(o)
    OriginalCollision.bullet(o,game,kind)
    o._native_color=(index or 1)-1
    o._native_anm=body_vm(game,kind,o._native_color)
    if game==8 then
        -- TH08主弹VM与出生VM分开保存；冻结/相位指令在出生中也会改主弹VM。
        o._native_body_anm=o._native_anm
        o.ex_phase=o._native_anm.follow and 1 or 0
    end
    o._native_animation_vm=o._native_anm
    o._native_spawn_started=false;o._native_anm_tick=nil
end
function V.transform_sprite(o,style,index)
    bullet.ChangeImage(o,style,index)
    local game=style.native_game
    if game==95 or game==10 then
        -- etSprite只InitializeVm，未设置interrupt2；要保留新脚本自身的显现阶段。
        -- 这两作的运动钩子在bullet.frame之后，本帧末的ExecuteScript在此补上。
        local bases=game==95 and body95 or body10
        replace_anm(o,A.new_pooled(game,'bullet',bases[style.native_type]+o._native_color))
        o._native_animation_vm=o._native_anm
        A.step(o._native_anm)
    end
end
-- EclExIns.cpp:601/669：相位属于主弹VM，换精灵不重启出生动画或运动计时。
function V.reisen_phase(o,phase,fade)
    local v=o._native_body_anm
    local previous=o.ex_phase
    if previous==1 and phase~=1 then v.sprite=v.sprite+16
    elseif previous~=1 and phase==1 then v.sprite=v.sprite-16 end
    o.ex_phase,o.ex_frz=phase,phase~=1
    v.follow=phase~=0 -- 原作type2淡入仍更新朝向；只有type0保留上次绘制的旋转。
    v.blend=phase==1 and '' or 'mul+add'
    if fade==0 then v.alpha[1]=0
    elseif fade then
        v.alpha[1]=0
        v.interps.alpha={time=0,duration=fade,mode=0,from={0},target={255}}
    end
end
-- TH095 ExIns2/3/4重开普通/偏移脚本；ExIns4还在ECL内立即执行一次VM。
function V.photo_phase(o,shifted,immediate)
    local old=o._native_anm
    local v=A.new_pooled(95,'bullet',body95[o.imgclass.native_type]+o._native_color+(shifted and 16 or 0))
    A.interrupt(v,2)
    if shifted then v.rotation[3]=old.rotation[3];v.follow=false end
    if immediate then
        A.step(v)
        v.interps.alpha={time=0,duration=1,mode=0,from={255},target={64}}
    end
    replace_anm(o,v);o._native_animation_vm=v
    o._native_spawn_started=(o.th095_spawn_left or 0)>0
    o.th095_phase_animation=true
end
local function spawn_left(o,game)
    if game==6 then return o.th06_spawn or 0
    elseif game==7 then return o.c_spawn_left or 0
    elseif game==8 then return o.ex_spawn or o.alice_spawn_left or o.spawn_left or o.tf_spawn
        or o.lw209_spawn or o.lw210_spawn or o.lw211_spawn or o.lw212_spawn
        or o.lw213_spawn or o.b_spawn or o.spawn or 0
    elseif game==95 then return o.th095_spawn_left or 0
    elseif game==10 then return o.tb and o.tb.spawn or o.th10_spawn_left or 0 end
    return 0
end
function V.spawn_remaining(o)
    local c=o.imgclass
    return c and c.native_game and spawn_left(o,c.native_game) or 0
end
function V.can_cancel(o,force)
    -- 风神录密集的不可消弹会在Bomb期间反复经过此入口。
    -- 先读实时免疫标记；不缓存结果，仍允许ECL在同一帧更改可消状态。
    if not IsValid(o) then return false end
    local c=o.imgclass
    if not force and c and c.native_game==10 then
        local cancel=o.tb and o.tb.cancel or o.th10_cancel or 0
        if cancel~=0 then return false end
    end
    if V.is_cancelling(o,true) then return false end
    -- 妖妖梦isProjectile敌机仍由EnemyManager管理，不在BulletManager消弹范围。
    -- 此标记的实体由自己的ECL寿命或所属阶段清理，命中/擦过无敌自机也不提前退场。
    if o._original_enemy_projectile then return false end
    if not c or not c.native_game then return true end
    if force then return true end
    local flags=c.native_game==8 and o.ex_flags or c.native_game==7 and o.c_flags or 0
    if math.floor((flags or 0)/4096)%2==1 then return false end
    -- 红/妖的出生分支不执行自机消弹检测；关卡整体清场仍可强制消除。
    if (c.native_game==6 or c.native_game==7) and spawn_left(o,c.native_game)>0 then return false end
    return true
end
function V.cancel_bullet(o,into,force)
    if not V.can_cancel(o,force) then return end
    local c=o.imgclass
    -- 永夜抄在弹雾中只记标志；动画结束时掉落，随后仍进入 FIRED。
    -- BulletManager.cpp:967..980 的 goto activateBullet 会覆盖 DESPAWNING。
    if not force and c and c.native_game==8 and spawn_left(o,8)>0 then
        o._original_cancel_pending=into
        return
    end
    o._original_global_cancel=force
    object[into](o)
end
function V.sync_spawn(o)
    local c=o.imgclass
    if not c.native_game then return false end
    local v=o._native_anm
    local left=spawn_left(o,c.native_game)
    if (o.ex_despawn or 0)>0 then
        if not o._native_despawn_started then
            replace_anm(o,despawn_vm(o));o._native_despawn_started=true
        end
    elseif left>0 and not o._native_spawn_started then
        o._native_spawn_started=true
        if c.native_game==95 or c.native_game==10 then
            local phase=left<=8 and 7 or left<=15 and 8 or 9
            v=A.new_pooled(c.native_game,'bullet',(c.native_game==95 and body95 or body10)[c.native_type]+o._native_color)
            A.interrupt(v,phase);replace_anm(o,v)
        else
            local kind=c.native_type
            local id
            if c.native_game==6 then
                id=kind==9 and 2 or kind>=6 and 20 or (left<=10 and 17 or left<=16 and 18 or 19)
                if kind==0 then id=id-3 end
            else id=kind==(c.native_game==7 and 10 or 10) and 27 or kind>=7 and kind<=9 and 24
                    or (left<=10 and 21 or left<=16 and 22 or 23)
                if kind==0 then id=left<=10 and 18 or left<=16 and 19 or 20 end
                if c.native_game==8 and kind>=14 and (kind==14 or kind==15 or kind>=18) then id=24 end
            end
            v=A.new_pooled(c.native_game,v.data.archive,id)
            effect_color(v,o)
            replace_anm(o,v)
        end
    elseif left==0 and o._native_spawn_started then
        o._native_spawn_started=false
        if c.native_game==95 and o.th095_phase_animation then
            -- 相位回调已重开主弹脚本，出生结束不能再次覆盖它的淡入计时。
        elseif c.native_game==95 or c.native_game==10 then A.interrupt(v,2)
        else
            v=c.native_game==8 and o._native_body_anm or body_vm(c.native_game,c.native_type,o._native_color)
            replace_anm(o,v)
        end
    end
    -- 保存当前动画身份；绘制前的惰性初始化不能代替逻辑帧的 ExecuteScript。
    if o._native_animation_vm~=o._native_anm then
        o._native_animation_vm=o._native_anm
        return true
    end
    return false
end
function V.step_anm(o)
    if o._native_anm_tick==o.ani then return end
    o._native_anm_tick=o.ani
    -- 模板已执行t=0，但BulletManager每次更新仍ExecuteScript一次；
    -- 出生结束的goto activateBullet也会在同帧推进主弹VM。
    V.sync_spawn(o)
    -- TH08的transform在FIRED分支把state设为DESPAWNING；当帧仍更新主弹，
    -- 消散VM要等下一次进入DESPAWNING分支才执行。
    local entering_despawn=o.ex_despawn==(o.imgclass.native_type==10 and 16 or 12)
        and not o._native_despawn_updating
    if not entering_despawn then A.step(o._native_anm,animation_rate(o)) end
    if o._original_cancel_pending and spawn_left(o,o.imgclass.native_game)==0 then
        local into=o._original_cancel_pending
        o._original_cancel_pending=nil
        local sequence=o._sequence_cancel_item
        o._sequence_cancel_item=nil
        if sequence and SequenceResources and SequenceResources.enabled() then
            if sequence.kind then SequenceResources.spawnItem(sequence.kind,o.x,o.y,{auto=true}) end
        elseif into=='Kill' then New(item.obj.faith_minor,o.x,o.y) end
    end
end
function V.render_anm(o)
    if not o._native_anm then return false end
    V.sync_spawn(o) -- 新生成对象本帧可能先 render 后 frame，也必须先画弹雾。
    local v=o._native_anm
    local sprite=v.sprite
    -- ExInsYoumuSetGameSpeed只替换箭头的主弹精灵，不重启ANM或给弹雾换色。
    if o.own_gray and o.imgclass.native_game==7 and sprite>=96 and sprite<=111
            and not o._native_spawn_started then
        v.sprite=111
    elseif o.th08_scaled_color and o.imgclass.native_game==8 and sprite>=96 and sprite<=111
            and not o._native_spawn_started then
        v.sprite=111
    end
    -- 运动角由弹体状态机提供；不能使用引擎自动 navi 去改写 ECL 的逻辑角。
    -- 红魔乡与后续作品采用相反的ANM旋转矩阵，不能对所有作品统一减90度。
    local angle=anm_angle(o.imgclass.native_game,bullet.GetRenderRotation(o))
    -- TH08 BulletManager::Draw把朝向写回当前VM；type0停弹继续使用这个角。
    -- 不能只传一次绘制覆盖值，否则关闭follow后会退回脚本的初始rotation。
    if o.imgclass.native_game==8 and v.follow then v.rotation[3]=-angle*math.pi/180 end
    A.draw(v,o.x,o.y,angle,o.hscale,o.vscale,(o._a or 255)/255,nil,nil,v.follow and angle or nil)
    v.sprite=sprite
    return true
end
local native_styles = {}
function V.retire(o)
    o._original_silent_remove=true
    release_anm(o)
    object.RawDel(o)
end
function V.native_style(game, kind, style)
    native_styles[game] = native_styles[game] or {}
    local bykind = native_styles[game]
    bykind[kind] = bykind[kind] or {}
    if bykind[kind][style] then return bykind[kind][style] end
    local mapped = Class(style, {native_profile=assert(V.profiles[game][kind]), native_game=game,
        -- 原作弹的逐帧速度由ECL负责，不能再被本项目Rank追加一段位移。
        init=function(o,index)
            style.init(o,index);o.rank_speed=false
            V.reset_anm(o,game,kind,index)
        end,
        native_type=kind, visual_style=style.visual_style or style,
        collision_style=style.collision_style or style, size=style.size,
        RenderFunc=style.RenderFunc, SetColorFunc=style.SetColorFunc}, true)
    bykind[kind][style]=mapped
    return mapped
end

-- TH07在折向/反弹期间允许连续出屏128帧；命令结束后倒数已积累的出屏帧。
-- 用原始精灵尺寸检查本帧积分后的坐标，关闭LuaSTG默认边界，避免它提前截断回程。
function V.th07_cull(o, delay, active)
    o.bound=false
    if delay~=0 then return end
    local p=o.imgclass.native_profile or V.profiles[7][o.th07_sprite or 0]
    local x,y=o.x+o.vx,o.y+o.vy
    local outside=x+p.w/2 < -192 or x-p.w/2 > 192 or y+p.h/2 < -224 or y-p.h/2 > 224
    if not outside then o.th07_out=0;return end
    local off=o.th07_out or 0
    if active then
        off=off+1
        if off>=128 then V.retire(o) end
    elseif off==0 then V.retire(o)
    else off=off-1 end
    o.th07_out=off
end
function V.finish_bullet(o)
    local game=o.imgclass.native_game
    local p=o.imgclass.native_profile
    if game==7 and not o.th07_cull_managed then
        V.th07_cull(o,0,false)
    elseif game==95 then
        -- 文花帖的helper用精灵全宽/高作余量，没有TH07的128帧宽限。
        local x,y=o.x+o.vx,o.y+o.vy
        if x+p.w<=-192 or x-p.w>=192 or y+p.h<=-224 or y-p.h>=224 then V.retire(o) end
    elseif game==10 and not o.tb then
        local left=o.th10_cull_delay or 10
        V.th10_cull(o,left,o.x+o.vx,o.y+o.vy)
        o.th10_cull_delay=math.max(0,left-1)
    end
end
function V.th10_cull(o,delay,x,y)
    o.bound=false
    local p=o.imgclass.native_profile
    -- TH10原始g_BulletCullTop=-64，另外三边为-192/192/448。
    if delay<=0 and (x+p.w/2<=-192 or x-p.w/2>=192 or y+p.h/2<=-224 or y-p.h/2>=288) then
        V.retire(o)
        return true
    end
end
local styles = {}
function V.style(original, visual)
    visual = visual.visual_style or visual
    if original == visual then return original end
    styles[original] = styles[original] or {}
    if styles[original][visual] then return styles[original][visual] end
    local mapped = Class(visual, {
        init = function(o, index)
            -- img 赋值会从资源重置判定，所以先取原样式的判定，换图后再恢复。
            local blend = o._blend
            original.init(o, index)
            local a, b = o.a, o.b
            o._blend = blend
            visual.init(o, index)
            o.a, o.b = a, b
        end,
        size = visual.size,
        RenderFunc = visual.RenderFunc,
        SetColorFunc = visual.SetColorFunc,
        visual_style = visual,
        collision_style = original.collision_style or original,
    }, true)
    styles[original][visual] = mapped
    return mapped
end

local lasers = {}
-- 原生 TH06/07/08 在预热/消散阶段把宽度误写入长度，只有中点短段能命中。
-- 参数单独登记，避免把这段判定画成整条有伤害光柱，或直接关掉消散段判定。
function V.native_laser(o, phase, timer, width, hitend, flags, offset, entered)
    -- 原生switch会落入下一状态，但判定盒已在前一分支计算。
    -- STARTING→ACTIVE仍是中点短段；ACTIVE→DESPAWNING已经判过整段。
    if not o._native_laser_box then
        if entered==1 and phase>=2 then phase=1
        elseif entered==2 and phase==3 then phase=2;o.colli=true end
    end
    o._native_laser_geometry = { phase=phase, timer=timer, width=width,
        hitend=hitend or 0, flags=flags or 0, offset=offset or o._native_laser_start or 0 }
end
local function laser_width(o)
    local factor = o._visual_width_factor or 1
    if factor == 2 and o.w0 == 1.2 and o.w == o.w0 then factor = 1 end
    return o.w*factor
end
function V.laser_render_width(o)
    return laser_width(o)*7/16
end
-- TH095 PhotoEffect：弹型选择主VM，颜色同时选择主图和0xc2起的光源VM。
function V.laser_source(o,game,kind,color)
    if game~=95 then return end
    local body=A.new(95,'bullet',assert(body95[kind])+color)
    local cap=A.new(95,'bullet',0xc2+color)
    A.interrupt(body,2);A.step(body)
    A.interrupt(cap,2);A.step(cap)
    body.blend,cap.blend='mul+add','mul+add'
    body.anchor,body.anchor_x,body.anchor_y=nil,nil,nil
    o._native_laser_type,o._native_laser_color=kind,color
    o._native_photo_beam,o._native_photo_cap=body,cap
end
-- 文花帖ExIns10/14/17先生成type0/color0光柱，再用当前enemy ANM覆盖主VM。
function V.laser_enemy_source(o,game,archive,id)
    V.laser_source(o,game,0,0)
    local body=A.new(game,archive,id)
    body.anchor,body.anchor_x,body.anchor_y=nil,nil,nil
    o._native_photo_beam=body
end
function V.step_laser_anm(o)
    local v=o._native_photo_beam
    if not v then return end
    local sprite=v.data.sprites[v.sprite]
    if sprite then v.scale[1],v.scale[2]=laser_width(o)/sprite[4],(o.l1+o.l2+o.l3)/sprite[5] end
    A.step(v)
    if not o.th095_tail or o.th095_tail==0 then A.step(o._native_photo_cap) end
end
function V.render_laser_anm(o)
    if o._native_photo_beam then
        local length=o.l1+o.l2+o.l3
        local v=o._native_photo_beam
        -- PhotoEffect强制bottom锚点，转为居中矩形后保持源点/长度不变。
        v.rotation[3]=-o.rot*math.pi/180+math.pi/2
        A.draw(v,o.x+cos(o.rot)*length/2,o.y+sin(o.rot)*length/2,nil,1,1,o.alpha)
        if not o.th095_tail or o.th095_tail==0 then A.draw(o._native_photo_cap,o.x,o.y,nil,1,1,o.alpha) end
        return true
    end
    local game=o._native_laser_game or ((o.th06_state or o.th06_age) and 6)
    if game~=6 and game~=8 then return false end
    local len=o.l1+o.l2+o.l3
    if len<=0 or o.w<=0 then return true end
    local color=(o.index or 1)-1
    local kind=o.th06_sprite or o._native_laser_type or 0
    local key=game..':'..kind..':'..color
    if o._native_beam_key~=key then
        local archive=game==6 and 'etama3' or 'etama'
        local v=A.new(game,archive,(game==6 and 9 or 10)+kind)
        v.sprite=v.sprite+color;v.follow=true
        o._native_beam,o._native_beam_key=v,key
        local cap=A.new(game,archive,game==6 and 20 or 24)
        local colors={ [0]=0,1,1,1,1,2,2,2,2,3,3,3,4,4,4,0 }
        cap.sprite=(game==6 and 140 or 146)+(colors[color] or 0)
        cap.scale={1,1};cap.alpha={255};cap.interps={};cap.blend='mul+add'
        o._native_beam_cap=cap
    end
    local v=o._native_beam
    local spr=v.data.sprites[v.sprite]
    local width=game==6 and o.w*16/7 or laser_width(o)
    local angle=anm_angle(game,o.rot)
    A.draw(v,o.x+cos(o.rot)*len/2,o.y+sin(o.rot)*len/2,angle,width/spr[4],len/spr[5],o.alpha,nil,nil,v.follow and angle or nil)
    local offset=o.th06_startoff or o._native_laser_start or 0
    local speed=o.th06_speed or o._native_laser_speed or 0
    local phase=o._native_laser_geometry
    local flags=o.th06_flags or phase and phase.flags or 0
    local state=o.th06_draw_state or o.th06_state or phase and phase.phase or 1
    if (offset<16 or speed==0) and not (math.floor(flags/2)%2==1 and state==0) then
        local full=o.th06_width or o._native_laser_phase and o._native_laser_phase[4] or width
        local scale=full/10*(16-offset)/16
        if scale<=0 then scale=full/10 end
        A.draw(o._native_beam_cap,o.x,o.y,0,scale,scale)
    end
    return true
end
function V.laser_collision(o, callback)
    local p = o._native_laser_geometry
    local game = o._native_laser_game
    if not p then
        local phase = o._native_laser_phase
        p = {phase=phase and o[phase[1]] or 2, timer=phase and o[phase[2]] or 0,
            hitend=phase and phase[3] or 0,
            width=phase and phase[4] or laser_width(o),
            offset=o._native_laser_start or 0, flags=0}
        if game == 7 and o.pl_state then
            p.phase,p.timer,p.width,p.hitend = o.pl_state+1,o.pl_t,o.pl_lw,o.pl_hbEnd
        end
    end
    local x,y,l1,l2,l3,w,alpha,colli = o.x,o.y,o.l1,o.l2,o.l3,o.w,o.alpha,o.colli
    local length, start = l1+l2+l3, 0
    local drawWidth = laser_width(o)
    if o._native_laser_box then
        -- Enemy::CheckBulletPlayerCollision 先把敌人接触框除以1.5。
        -- 横斩只是借激光绘制；原生实体结束后没有激光的残留判定。
        start,length = length/6,length*2/3
        o.w,o.colli = p.width*2/3,colli and p.phase~=3
    elseif game == 95 then
        -- PhotoEffect.cpp：两端各去掉8px；直线型另有 width>40 的原生闸门。
        start,length = 8,math.max(0,length-16)
        o.w = drawWidth < 32 and drawWidth/2 or drawWidth-16
        o.colli = colli and length > 0 and (not o._native_laser_straight or drawWidth > 40)
    else
        o.w = p.width/2
        if p.phase ~= 2 and p.flags%2 == 0 then
            local short = math.max(0,drawWidth/2)
            start,length = (length-short)/2,short
        elseif game == 8 and p.offset > 0 then
            start,length = length*0.15,length*0.7
        end
    end
    if not o._native_laser_box and game ~= 95 and p.phase == 3 then o.colli = p.timer < p.hitend end
    if o._native_cancelled then o.colli=false end
    o.x,o.y = x+cos(o.rot)*start,y+sin(o.rot)*start
    o.l1,o.l2,o.l3,o.alpha = 0,length,0,1
    callback(o)
    o.x,o.y,o.l1,o.l2,o.l3,o.w,o.alpha,o.colli = x,y,l1,l2,l3,w,alpha,colli
end
function V.laser(base, game)
    lasers[base] = lasers[base] or {}
    local key = game or 0
    if lasers[base][key] then return lasers[base][key] end
    local function render(o)
        -- laser.render 在画图时读取 laser_render_width；不改写碰撞字段。
        base.render(o)
    end
    local mapped = Class(base, {
        init = function(o, ...)
            base.init(o, ...)
            o._native_laser_game = game
        end,
        render = render,
        frame=function(o)
            if o._native_cancel_scale then o.w=o.w*o._native_cancel_scale end
            base.frame(o)
        end,
        kill = function(o) V.cancel_laser(o,true) end,
        -- 原生状态机计时结束后的RawDel直接释放槽位，不追加THlib的30帧退场。
        del = function() end,
    }, true)
    -- Class 只继承六个回调。CyGrow 等协程入口仍从 class 表显式调用。
    for k,v in pairs(base) do
        if rawget(mapped,k) == nil then mapped[k] = v end
    end
    lasers[base][key] = mapped
    return mapped
end
function V.laser_protected(o)
    if o._source_laser_unremovable then return true end
    local flags=o._native_laser_flags or o._native_laser_geometry and o._native_laser_geometry.flags or 0
    return o._native_laser_box or o._native_laser_game==7 and math.floor((o.pl_flags or 0)/4)%2==1
        or o._native_laser_game==8 and math.floor(flags/4)%2==1
end
function V.laser_drops(o,drop,force)
    if o._native_laser_box then return end -- 借激光接口承载的敌机矩形不属于Laser/BulletManager。
    if not force and V.laser_protected(o) then return end
    if o._source_laser_drops then return o._source_laser_drops(o,drop) end
    local game=o._native_laser_game or o._native_laser_managed
    local phase=o._native_laser_phase
    if (phase and game==8 and o[phase[1]]>=3) or (game==7 and o.pl_state and o.pl_state>=2)
        or (o.th06_state and o.th06_state>=2) or (o.th06_age and o.th06_age>=150) then return end
    local length=o.l1+o.l2+o.l3
    local first,step,last=0,32,length-0.001
    if game==95 or game==10 then first,step,last=6,12,length-6-0.001 end
    for r=first,last,step do
        local x,y=o.x+cos(o.rot)*r,o.y+sin(o.rot)*r
        -- TH10 LaserClear/Type1Clear只在场地外32px内产生道具。
        if game~=10 or (x+32>-192 and x-32<192 and y+32>-224 and y-32<224) then drop(x,y) end
    end
end
-- 原作消激光不拆成缺少寿命的新laser对象。TH08保留原类，直接进入自己的DESPAWNING。
function V.cancel_laser(o,drop,force)
    if o._native_laser_box then object.Preserve(o);return end
    if o._native_cancelled then return end
    -- TH07 RemoveAllBullets保留flags4的光；符卡结算的强制清场另走force。
    if not force and V.laser_protected(o) then object.Preserve(o);return end
    o._native_cancelled=true
    if drop and item and item.obj and item.obj.faith_minor then
        V.laser_drops(o,function(x,y) New(item.obj.faith_minor,x,y) end,force)
    end
    local phase=o._native_laser_phase
    if phase and o._native_laser_game==8 then
        if o[phase[1]]<3 then
            local full=phase[4]/(o._visual_width_factor or 1)
            o._native_cancel_scale=full>0 and math.min(1,o.w/full) or 0
            o[phase[1]],o[phase[2]]=3,0
        end
        o.colli=false
        object.Preserve(o)
    elseif o.th06_state then
        if o.th06_state<2 then
            o.th06_width=o.th06_draw_width or o.th06_width
            o.th06_state,o.th06_timer=2,0
        end
        o.th06_hitend,o.colli=0,false
        object.Preserve(o)
    elseif o.th06_age then
        o.th06_age=math.max(150,o.th06_age)
        o.colli=false
        object.Preserve(o)
    elseif o._source_laser_cancel then
        o._source_laser_cancel(o)
    else
        object.Del(o)
    end
end
OriginalBulletVisual = V
return V
