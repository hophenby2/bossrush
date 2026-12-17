-- 只导出实际碰撞几何，不作圆化、不计算威胁分。复合激光的所有节点共用父对象ID。
local G={shapes={circle=0,ellipse=1,box=2,taper=3,capsule=4,node=5,swept=6,point=7,summerActor=8,volume=9,mask=10,spark=11,eisLaser=12,forceField=13,annulus=14,volumeContext=15}}
local abs,sqrt,cos,sin=math.abs,math.sqrt,cos,sin
local function on(v) return v and 1 or 0 end
local function attr(o,k) return GetAttr(o,k) end
local function enabled(o) return attr(o,'colli') and o.status~='del' and o.status~='kill' end
-- Sub 的曲线对象是不可写的 userdata。镜像正式 Update 的节点队列，
-- 碰撞、出屏与绘制仍然委托给同一原生对象。每次更新核对原生队列长度。
function G.windowsBent(native)
    local nodes,raw={},{}
    local d={active={},raw=raw,envelope={native:GetEnvelope()}}
    function raw:getNodeCount() return #nodes end
    function raw:getNodePosition(i) return nodes[i] end
    function raw:getNodeWidth(i) return nodes[i].width end
    function d:Update(o,b,c,e,f)
        local x,y,n,width,active
        if type(o)=='number' then x,y,n,width,active=o,b,e,f,true
        else x,y,n,width,active=o.x,o.y,b,c,(e or 0)==0 end
        native:Update(o,b,c,e,f)
        local last=nodes[#nodes]
        local same=last and last.x==x and last.y==y
        while #nodes>=n or #nodes>#native do table.remove(nodes,1);table.remove(self.active,1) end
        if not same then
            if #nodes==#native then table.remove(nodes,1);table.remove(self.active,1) end
            nodes[#nodes+1]={x=x,y=y,width=width}
            self.active[#nodes]=active
        elseif #nodes==1 then last.width=width;self.active[1]=active end
        assert(#nodes==#native,'曲线节点与宿主数量不符')
    end
    function d:SetAllWidth(w)
        native:SetAllWidth(w)
        for _,p in ipairs(nodes)do p.width=w end
    end
    function d:SetEnvelope(...)
        native:SetEnvelope(...)
        self.envelope={native:GetEnvelope()}
    end
    function d:UpdatePositionByList(list,n,w,index,reverse)
        native:UpdatePositionByList(list,n,w,index,reverse)
        while #nodes<#native do table.insert(nodes,1,{});table.insert(self.active,1,false) end
        for i=1,n do
            local at=#nodes-(index or 1)+1+(i-1)*((reverse or 0)==0 and -1 or 1)
            nodes[at]={x=list[i].x,y=list[i].y,width=w};self.active[at]=true
        end
    end
    return setmetatable(d,{__index=function(t,k)
        local method=native[k]
        if not method then return end
        local call=function(_,...)return method(native,...)end
        rawset(t,k,call)
        return call
    end})
end
local captureLevel=tonumber(os.getenv('BOSSRUSH_CAPTURE_LEVEL'))
local function hostAxes(o,a,b)
    -- 祈华梦的镜像特效直接把负的 hscale 乘进 a。Sub 对宿主碰撞半轴取绝对值。
    -- 其他作品的手写判定仍按各自的规则处理非正半轴。
    if G.windows and o.theis_port_object then return math.abs(a),math.abs(b) end
    return a,b
end
local function hostShape(o,group,rect,a,b,rot)
    if rect==true or rect==1 then
        -- 原作碰撞桥按轴对齐框准备普通弹。其余移植用 Sub 实际回调核对过，
        -- 箭弹长边随对象旋转，不能按弹组把它们统一清零。
        if G.windows and captureLevel and captureLevel<=33 and
            (group==GROUP.ENEMY_BULLET or group==GROUP.INDES) then rot=0 end
        return 2,rot
    end
    -- Sub 的 rect=false 同时表示圆和椭圆，必须根据两条半轴区分。
    if rect==2 or rect=='ellipse' or G.windows and a~=b then return 1,rot end
    return 0,rot
end
-- 受弹框与体术框分别采集；这里不修改对象、不创建自机弹或改变Boss血量。
function G.outputTarget(o,emit)
    if o.status=='del' or o.status=='kill' or o.IsBoss and not o.is_combat then return end
    local native=o.native_actor_collision
    local damage=native and native.damage
    local box=o._original_damage_box
    local a,b,shape,rot
    if damage then
        a,b,shape=damage[1],damage[2],damage[3]=='box' and 2 or 1
        rot=native.keepRotation and attr(o,'rot') or 0
    elseif box then a,b,shape,rot=box[1]/2,box[2]/2,2,0
    else
        a,b,rot=attr(o,'a'),attr(o,'b'),attr(o,'rot')
        local rect=attr(o,'rect');shape=(rect==true or rect==1) and 2 or 1
    end
    local active=enabled(o) and not (native and native.noDamage) and type(o.hp)=='number' and o.hp>0
    -- role=5 的 u3 单独标记击破需求。与 Boss 系统的耐久判定一致，
    -- 开场保护、暂时关闭受弹判定都不改变卡片类型。
    local defeat=type(o.t1)=='number' and type(o.t3)=='number' and o.t1<o.t3
    emit(o,32,shape,o.x,o.y,a,b,rot,active,5,nil,0,0,0,on(defeat))
end
-- TH10的NONTJT载体在interaction.frame内另做体术；不能据宿主分组排除这次检查。
-- 必须在frame入口、contact_timer递减前取样，保持Lua双精度AABB比较。
function G.th10Contact(o,emit)
    local target=o.th10_boss or o
    if type(target.hp)~='number' or o.t10_ecl_birth or bit.band(o.t10_flags or 0,18)~=0
        or (o.t10_contact_timer or 0)>0 or target.IsBoss and not target.is_combat then return end
    local box=target._original_contact_box or target._original_damage_box
    if box then emit(target,16,2,target.x,target.y,box[1]/2,box[2]/2,0,true,2,nil,0,0,0,4) end
end
function G.th07Contact(o,emit)
    if o.th07_trail then return end
    local box=o.th07_contact_box
    if box then emit(o,16,2,o.x,o.y,box[1]/3,box[2]/3,0,true,2,nil,0,0,0,4) end
    if o.th07_source_kind=='spirit' then
        local h=o.th07_source_history
        for _,i in ipairs({1,2,8,14}) do
            local p=h and h[i]
            if p then emit(o,i,2,p.x,p.y,8/3,8/3,0,true,2,nil,0,0,0,4) end
        end
    end
end
function G.th07Trail(o,emit,tick)
    local tr=o.th07_trail
    if not tr then return end
    local function node(i)
        local p=tr.history[i]
        if p then emit(o,i,2,p.x,p.y,tr.width/3,tr.height/3,0,true,2,tick,0,0,0,4) end
    end
    node(1)
    for i=2,tr.collision_count,6 do node(i) end
end
-- 只有已经显示的预热线才可读点亮倒计时。实际判定仍由 part=0 记录。
-- time 在 laser.frame 的正式判定入口采集，尚未执行本帧末尾的自增。
function G.visibleBeam(o,emit)
    if o._native_cancelled or not o.th06_draw_width or o.th06_draw_width<=0
        or (o.th06_draw_alpha or 1)<=0 or o.w<=0 then return end
    local x,y,length,full,middle
    if o.th06_draw_length then
        if o.th06_state~=0 or not o.th06_prepare or o.th06_prepare<=0 then return end
        local remaining=o.th06_prepare-o.th06_timer
        if remaining<0 then return end
        length=o.th06_draw_length
        x=o.th06_origin_x+cos(o.rot)*o.th06_draw_start
        y=o.th06_origin_y+sin(o.rot)*o.th06_draw_start
        if o.th06_flags%2==1 then
            -- 淡入型已有全长，只有 alpha>.999 且 colli 时才可接触。
            local opaque=math.floor(.999*o.th06_prepare)+1
            full=math.min(o.th06_prepare,math.max(opaque,o.th06_hitstart))-o.th06_timer
        else
            -- STARTING 转 ACTIVE 当帧仍计算短段，下一帧才判全长。
            full=remaining+1
            middle=math.min(o.th06_hitstart,o.th06_prepare)-o.th06_timer
        end
    elseif o.th06_age and o.th06_start and o.th06_age<=o.th06_start then
        x,y,length=o.th06_x,o.th06_y,o.th06_length
        -- 大卫之星光束在 age=50 开始判定，age>start 才展开。
        full=math.max(50,o.th06_start+1)-o.th06_age
        middle=50-o.th06_age
    end
    if not length or length<=0 or full<=0 then return end
    emit(o,201,3,x,y,0,length,o.rot,false,3,nil,0,o.w,full,1)
    if middle and middle>0 and middle<full then
        -- 用光柱判定宽度包住增宽中的短段，保持中点不动。只增加预警，
        -- 不把全长提前到中点时刻，也不影响实际碰撞。
        local size=math.min(length,o.w)
        local offset=(length-size)/2
        emit(o,203,3,x+cos(o.rot)*offset,y+sin(o.rot)*offset,0,size,o.rot,false,3,nil,0,o.w,middle,1)
    end
end
-- 预热线的相位在实际判定入口读取。转段当帧仍是中点，下一帧才展开。
local function phaseRate(o,phase,g)
    local now=o[phase[2]]
    if now and now>g.timer then return now-g.timer end
    return 1
end
function G.laserWait(o,g)
    local phase=o._native_laser_phase
    local start,hit,age
    local rate=1
    if phase and phase[5] then
        start,hit=phase[5],phase[6] or phase[5]
        age=o[phase[1]]==1 and g.timer or start
        -- 部分原作时钟在回调前已经推进了本帧的实际倍率。慢速时换算到宿主帧；
        -- 尚未自增的时钟按每帧一拍，未来倍率变化等下一次观测再修正。
        if age<start then rate=phaseRate(o,phase,g) end
    elseif o.pl_tStart then
        start,hit=o.pl_tStart,o.pl_hbStart
        age=o.pl_state==0 and o.pl_t-1 or start
    else
        return nil
    end
    local middle=math.max(0,math.ceil((math.min(start,hit)-age)/rate))
    if g.flags%2==1 then return middle end
    return math.max(1,math.ceil((start-age)/rate)+1),middle
end
-- 统一为宿主帧相对时间，返回全长首次失效帧、最后一段也失效的帧。
-- 只读已出现的判定或可见预热线。创建预告、方向提示与装饰淡出没有停判时刻。
local function beamEnds(change,tail,short)
    -- ACTIVE 切到收束时已经检查过全长，下一帧才释放两侧。
    local full=change+1
    local stop=math.max(full,change+tail)
    return short and full or stop,stop
end
function G.beamEnd(o,part,shape,role,tick,kind,firstSubtick)
    if role~=1 and (role~=3 or (kind~=1 and kind~=3)) then return end
    if shape==11 then
        if o.h_beam_carrier then return 180-(role==1 and tick+1 or o.h_t-1) end
        if o.o_color==1 and o.o_t then return 240-o.o_t end
        if o.th08_spark_script==6 and o.sp_t then return 311-o.sp_t end
    elseif shape==12 then
        -- updateState 在当帧碰撞前扣减计时，归零时立即关闭碰撞。
        if o.left_time and o.left_time>0 and not o.turn_off then return o.left_time end
    elseif shape==4 and o.asl then
        local s=o.asl
        if s.beamMode==1 and s.life and s.life>=0 then
            -- 固定激光首次 life<0 的源 tick 收束。任一子帧还在判定，整帧都不能放行。
            return 1+math.floor((s.life+(firstSubtick and 0 or 1))/2)
        end
    elseif shape==1 and o.mhj and role==1 then
        return o.mhj.life-o.mhj.age+1
    elseif shape==3 then
        if o._warningOffAt then return o._warningOffAt-o.timer end
        if o.t10_wait then
            local state,t=o.t10_state,o.t10_age-1
            if state==3 then return o.t10_wait-t+o.t10_grow+o.t10_hold end
            if state==4 then return o.t10_grow-t+o.t10_hold end
            if state==2 then return o.t10_hold-t end
        elseif o.run and (o.mode=='ray' or o.mode=='laser') and o.life and o.life>0 then
            -- cull 在本帧判定后执行，age>life 的首次越界帧仍会判定。
            return o.life-o.age+2
        elseif o.th06_age and o.th06_start then
            local t=o.th06_age
            if t<=o.th06_start and part~=201 then return o.th06_start+1-t end
            if t>150 then return 166-t end
            return 151-t,166-t
        elseif o.th06_active then
            local state,t=o.th06_state,o.th06_timer
            local tail=math.min(o.th06_hitend,o.th06_fade)
            if state==2 then return tail-t end
            local short=o.th06_flags%2==0
            if short and state==0 and part~=201 then return o.th06_prepare-t+1 end
            return beamEnds(o.th06_active-t+(state==0 and o.th06_prepare or 0),tail,short)
        end
        local g,phase=o._native_laser_geometry,o._native_laser_phase
        if not g then return end
        local state,start,duration,rate
        if phase and phase[7] then
            state,start,duration=o[phase[1]],phase[5],phase[7]
            rate=phaseRate(o,phase,g)
        elseif o.pl_dur then
            state,start,duration,rate=o.pl_state+1,o.pl_tStart,o.pl_dur,1
        else return end
        local short=g.flags%2==0
        local tail=g.hitend
        if o.pl_tEnd then tail=math.min(tail,o.pl_tEnd) end
        if g.phase==3 then return math.ceil((tail-g.timer)/rate) end
        if short and g.phase==1 and part~=201 then return (G.laserWait(o,g)) end
        local change=0
        if state==1 then change=math.ceil((start-g.timer)/rate)+math.ceil(duration/rate)
        elseif state==2 then change=math.ceil((duration-g.timer)/rate) end
        return beamEnds(change,math.ceil(tail/rate),short)
    end
end
-- 固定光束开始增宽后仍保留预告，直到全宽判定接手。不能让第一帧的细线覆盖整个未来。
function G.fixedWarning(o,emit)
    local t=o.t10_age-1
    local wait
    if o.t10_state==3 then wait=o.t10_wait-t
    elseif o.t10_state==4 then wait=o.t10_grow-t end
    if wait and wait>0 and o.t10_len>0 and not o.hide then
        local w=o.w0>=32 and o.w0-(o.w0+16)/3 or o.w0/2
        emit(o,201,3,o.x,o.y,0,o.l2,o.rot,false,3,nil,0,w,wait,1)
    end
end
-- 已落位的发射源与随后生成的预热线共用一段时序。移植宿主在创建后一帧
-- 只开中点判定，再下一帧才是已长至 90 px 的光柱。预告本身没有当前判定。
local function risingBeam(o,emit,x,y,angle,wait,tick)
    if wait>=0 then
        emit(o,16,11,x,y,4,4,angle,false,3,tick,0,30,wait+1,13,0,wait+2)
    end
    emit(o,15,11,x,y,45,4,angle,false,3,tick,15,45,wait+2,13,0,wait+42)
end
function G.nativeWarning(o,g,emit)
    if not g or g.phase~=1 or o._native_cancelled or o.hide or (o.pl_alpha or 255)<=0 then return end
    local wait,middle=G.laserWait(o,g)
    if o.l451_ang and wait and wait>0 then
        risingBeam(o,emit,o.x,o.y,o.rot,wait-2)
        return
    end
    local length=o.l1+o.l2+o.l3
    local w=(g.width or o.w)/2
    if length<=0 or w<=0 or wait==0 then return end
    emit(o,201,3,o.x,o.y,o.l1,o.l2,o.rot,false,3,nil,o.l3,w,wait or 0,wait and 1 or 2)
    if middle and middle>0 and middle<wait then
        local size=math.min(length,w)
        local d=(length-size)/2
        emit(o,203,3,o.x+d*cos(o.rot),o.y+d*sin(o.rot),0,size,o.rot,false,3,nil,0,w,middle,1)
    end
end
-- 只登记当前已经出现的火花载体。移动、转向由实时几何更新，不读随后瞄准的自机位置。
local function sparkWarning(o,emit)
    if o._native_cancelled or o.hide then return end
    local x,y,outer,inner,wait
    if o.h_beam_carrier and o.h_t and o.h_t<=60 then
        x,y,outer,inner,wait=o.h_x0,o.h_y0,288,224,61-o.h_t
    elseif o.o_color==1 and o.o_t and o.o_t<120 then
        x,y,outer,inner,wait=o.o_cx,o.o_cy,240,192,120-o.o_t
    elseif o.th08_spark_script==6 and o.sp_t and o.sp_t>=60 and o.sp_t<=120 then
        x,y,outer,inner,wait=o.x-o.sp_dx,o.y-o.sp_dy,160,128,121-o.sp_t
    end
    if wait then
        emit(o,201,11,x+295*cos(o.rot),y+295*sin(o.rot),295,outer/2,o.rot,false,3,nil,inner,0,wait,3)
    end
end
-- ExIns9/25在移动前直接判定：必须在调用处记下真正使用的原点，不能用帧末头位置反推。
function G.spark(o,x,y,outer,inner,timer,emit)
    local angle=o.rot
    emit(o,1,11,x+295*cos(angle),y+295*sin(angle),295,outer/2,angle,true,1,timer,inner)
end
local function springObject(o) return TH37 and TH37.runtime and TH37.runtime.objects[o] end
local floatBox=require('ffi').new('float[1]')
local function f32(x)floatBox[0]=x;return floatBox[0]end
local sourceRadians=f32(.0174532924)
local function springTrig(a)
    local angle=f32(f32(a)*sourceRadians)
    return f32(math.cos(angle)),f32(math.sin(angle))
end
local function masks(o,emit,tick)
    local s=o.mhj;local c=s.controller
    if springObject(o) or not c.emitters then return end
    local M=G.maskModule or dofile('mod/GAME/th39/background_mask.lua');G.maskModule=M
    -- 复用原运行时的收集顺序；此调用只建立每帧缓存，不改变遮罩或弹体。
    M.masked(c,s.layerid,0,0)
    local count=0
    for pass=1,2 do for _,m in ipairs(c.familiarMasks or {})do
        local same=m.parentid==s.layerid
        if count<8 and (pass==1 and not same and m.maskMutex or pass==2 and same)then
            count=count+1
            local kind=same and m.maskType or m.maskType==1 and 2 or 1
            emit(o,100+count,10,(m.x+c.offsetx-481)*2/3,(360-m.y-c.offsety)*2/3,
                m.halfw*2/3,m.halfh*2/3,m.Circle and 0 or -(m.degree or 0),false,4,tick,
                kind,count,m.Circle and 1 or 0)
        end
    end end
end
-- role=3 的 aux3：1 / 3 按判定生效时间封路，2 仅提示，4 在创建时间起给可见范围计费。
-- 单独绘制的提示和真正的攻击对象可有不同编号，不能把显示剩余寿命当成创建时间。
local function lineCue(o,length,width,emit)
    if o.hide or o._native_cancelled or o._directionOnly or length<=0 then return end
    if o._warningCreateAt then
        local wait=o._warningCreateAt-o.timer
        if wait>0 and width>0 then
            emit(o,204,3,o.x,o.y,0,length,o.rot,false,3,nil,0,width,wait,4)
        end
    elseif o.theis_port_object then
        -- 只有增亮到碰撞门限才算真正的预热。半亮、熄灭和残影不能封路。
        if o.colli and o.counter and o.counter>0 and o.da>0 and o.alpha>0 and o.alpha<.9999
            and (o._a or 255)>0 and o.alpha+o.counter*o.da>=.9999 then
            local n=math.ceil((.9999-o.alpha)/o.da)
            emit(o,201,3,o.x,o.y,o.l1,o.l2,o.rot,false,3,nil,o.l3,width,n,1)
        end
    elseif width>0 and not o.turn_off then
        emit(o,0,3,o.x,o.y,o.trail_len or 0,length,o.rot,false,3,nil,o.head_len or 0,width,0,2)
    end
end
function G.object(o,emit,issue,sourceTick,contactPrepared,volumeContext,firstSubtick)
    -- EIS 的 fade_out_init 先关闭碰撞，下一帧才转入 GHOST。原脚本的零时长变速
    -- 可使此时的消弹特效坐标非有限。它已退出判定，不把特效送入弹道外推。
    -- 活动弹或预警的非有限坐标仍由采集器报错。
    if captureLevel==41 and o.fade_out==true and not attr(o,'colli') and not o.IsLaser then
        local x,y=attr(o,'x'),attr(o,'y')
        if x~=x or y~=y or abs(x)==math.huge or abs(y)==math.huge then return end
    end
    -- ObjList包含等待AfterFrame释放的实例；其原作状态可能已归还对象池，已不参与判定。
    if o.status=='del' or o.status=='kill' then
        -- 正式引擎碰撞仍会检查标记删除、尚未AfterFrame释放的普通弹。
        -- 原作状态已退役，不再读控制器；这次检查使用引擎此刻保留的碰撞框。
        local group=attr(o,'group')
        if contactPrepared and group~=GROUP.ENEMY and group~=GROUP.NONTJT and not o.IsLaser then
            local rect=attr(o,'rect')
            local a,b=hostAxes(o,attr(o,'a'),attr(o,'b'))
            local shape,rot=hostShape(o,group,rect,a,b,attr(o,'rot'))
            emit(o,0,shape,attr(o,'x'),attr(o,'y'),a,b,rot,attr(o,'colli'),0,sourceTick)
        end
        return
    end
    -- 自机正式colli在非战斗Boss上直接返回。结卡后后端状态已释放，遗留外接框不再是障碍。
    if o.IsBoss and not o.is_combat then return end
    local group=attr(o,'group')
    local visualSpark=o.th08_spark_script~=nil
    if visualSpark then sparkWarning(o,emit) end
    local role=(group==GROUP.ENEMY or group==GROUP.NONTJT) and 2 or (not visualSpark and (o.IsLaser or group==GROUP.LASER)) and 1 or 0
    local s=o.asl
    if s and s.kind=='field' then
        local F=TH38.runtime.forceField
        -- 此判定为横纵裁剪框与横轴圆的交集，红绿缩放可不同；保留原坐标以还原float32顺序。
        emit(o,0,13,o.x,o.y,s.field.sx,s.field.sy,0,s.alive and not s.c.closed,1,
            sourceTick or s.c.time,F.data.radius,nil,nil,nil,s.x,s.y)
        return
    end
    if s and s.kind=='curve' then
        local r=s.width*(({[3]=.1,[4]=.03,[5]=.06})[s.laserStyle] or .05)*48
        for i=1,#s.path,2 do local p=s.path[i]
            emit(o,i,5,p.x,p.y,r,r,0,s.collision and s.alpha>=100 and not p.dead,1,sourceTick or s.c.time)
        end
        return
    end
    if s and s.kind=='beam' and s.beamMode==1 then
        local F=G.fixedLaser or dofile('mod/GAME/th38/fixed_laser.lua');G.fixedLaser=F
        local a=F.direction(s);local co,si=cos(a),sin(a)
        local ax,ay=(s.x-4.5-.16*co)*48,(s.y+4.8-.16*si)*48
        local length=(s.lineLength*4-.32)*48
        if s.collision and not s.lineActive and s.lineDelay>=0 and s.lineWidthRate>0 and length>0 then
            -- 原作每个宿主帧推进两次，按原来的累加顺序处理半宽门限。
            local w,n=s.lineWidth,0
            repeat w=w+s.lineWidthRate;n=n+1 until w*2>=s.width or n>120
            -- 本宿主帧若还有一次源更新，先扣掉该 tick。当前帧点亮时由实际碰撞行接手。
            local wait=math.ceil((s.lineDelay+n-(firstSubtick and 1 or 0))/2)
            if wait>0 then
                emit(o,201,4,ax,ay,ax-length*co,ay-length*si,0,false,3,sourceTick or s.c.time,
                    s.lineRadius*48,0,wait,3)
            end
        end
        emit(o,0,4,ax,ay,ax-length*co,ay-length*si,0,s.collision and s.lineActive,1,sourceTick or s.c.time,s.lineRadius*48)
        return
    end
    -- 祈华梦原类只有IsLaser标记，但data仍是正式BentLaserData节点；不能套直线长度字段。
    local theisBent=o.theis_port_object and o.IsLaser and o.data and o.data.raw and not o.IsBentLaser
    if (o.IsBentLaser or theisBent) and o.data and o.data.raw then
        local d=o.data;local raw=d.raw;local n=raw:getNodeCount()
        local e=d.envelope or {0,1,0,0}
        local summer=o.run and o.mode=='bend'
        -- 祈华梦的手写入口读取self.colli；宿主曲线类读取_colli，分别保留实际开关。
        local collision=theisBent and o.colli or not theisBent and o._colli~=false
        local active=collision and (summer or (o.alpha or 1)>.999)
        if o.mhj then active=active and not o.mhj.controller.effectLayer and o.mhj.wscale>=.5 and not o.mhj.dis end
        for i=0,n-1 do
            local p=raw:getNodePosition(i+1)
            local width=raw:getNodeWidth(i+1)
            local t=n>1 and i/(n-1) or 0
            local scale=e[1]+e[2]*(1-e[3]*2*(t-.5)^e[4])
            if scale~=scale or scale<0 then scale=0 end
            emit(o,i+1,5,p.x,p.y,abs(width*.5*scale),abs(width*.5*scale),0,
                active and n>1 and d.active[i+1],1,sourceTick,width,t,e[1],e[2],e[3],e[4])
        end
        return
    elseif o.IsBentLaser then
        issue(o,'曲线激光没有可读原生节点')
        return
    end
    local mhj=o.mhj
    -- 永夜篇直线光的原判定为细长椭圆，b.colli=false仅防止宿主重复判定。
    if mhj and role==1 and not o.IsBentLaser then
        local c=mhj.controller
        local spring=springObject(o)
        local live=not c.effectLayer and not mhj.dis and mhj.age<=mhj.life and mhj.wscale>=.5 and mhj.alpha>(spring and 95 or 99) and mhj.rlongs>0
        local dir=mhj.sonspeedd
        local scale=spring and 1 or 2/3
        local x,y;local dc,ds,hc,hs
        if spring then dc,ds=springTrig(dir);hc,hs=springTrig(mhj.head)
        else dc,ds=cos(dir),sin(dir);hc,hs=cos(mhj.head),sin(mhj.head) end
        -- 春雪beam.frame的正式椭圆使用源坐标；positionx/y只平移显示，不进入该判定。
        if spring then x=mhj.fx+mhj.rlongs*dc/2-317;y=227-mhj.fy-mhj.rlongs*ds/2
        else x=(mhj.fx+mhj.rlongs*dc/2-481)*scale;y=(360-mhj.fy-mhj.rlongs*ds/2)*scale end
        emit(o,0,1,x,y,mhj.rlongs*3/8*scale,mhj.wscale*1.5*scale,-mhj.head,live,1,sourceTick or c.time,hc,-hs,0,2)
        return
    end
    if not visualSpark and (o.IsLaser or group==GROUP.LASER) then
        if type(o.len)=='table' and o.base_w0~=nil and o.base_w1~=nil then
                local M=TH43.runtime.env.EISlib.Bullet.Laser
                local rate=M.getDefaultColliWideRate(o._type)/2
                -- EIS激光中段有独立w1，不能用单一宽度梯形代替。
                emit(o,0,12,o.x,o.y,o.len[1],o.len[2],o.rot,enabled(o),1,sourceTick,
                    o.len[3],o.w0*rate,o.w1*rate)
                return
        end
        -- EIS warning_laser是纯预警线，显式colli=false、a=b=0；不是漏掉的攻击激光。
        if o.len and o.wide and not enabled(o) and attr(o,'a')==0 and attr(o,'b')==0 then
            lineCue(o,o.len,o.wide,emit)
            return
        end
        if o.theis_port_object and o.l1 and o.l2 and o.l3 and not (o.colli and o.alpha>=.9999) then
            -- 共用一条载体的虚影不各自预测一束激光。
            local w=o.w
            if o._warningCreateAt and (w<=0 or (o._a or 255)<=0) then
                w=o._warningShown and o.w0 or 0
            end
            lineCue(o,o.l1+o.l2+o.l3,w,emit)
        end
        local function straight(b)
            local l1,l2,l3,w=b.l1,b.l2,b.l3,b.w
            if not (type(l1)=='number' and type(l2)=='number' and type(l3)=='number' and type(w)=='number') then
                issue(o,'直线激光缺少长度/宽度字段');return
            end
            local summer=o.run and (o.mode=='laser' or o.mode=='ray')
            local theis=_editor_class and _editor_class.TH41 and _editor_class.TH41.source
            local dead=o.theis_port_object and theis and o.class==theis.laser_death_ef
            emit(o,0,3,b.x,b.y,l1,l2,b.rot,not dead and b.colli and (summer or (b.alpha or 1)>.999),1,sourceTick,l3,w)
        end
        if o.t10_len then
            local width=o.w0*.5
            if o.w0>=32 then width=o.w0-(o.w0+16)*(o.t10_wait and 1/3 or .5) end
            local offset=o.t10_len*.1
            emit(o,0,3,o.x+cos(o.rot)*offset,o.y+sin(o.rot)*offset,0,o.t10_len*.8,o.rot,
                o.colli and (o.alpha or 1)>.999,1,sourceTick,0,width)
        elseif o._native_laser_game then OriginalBulletVisual.laser_collision(o,straight)
        else straight(o) end
        return
    end
    if o.theis_port_object and type(o.r0)=='number' and type(o.r1)=='number' and o.enemys then
        -- 祈华梦4道中激光圈直接按到圆心距离判定，不受宿主colli开关控制。
        emit(o,0,14,o.x,o.y,o.r0,o.r1,0,o.status~='del' and o.status~='kill',1,sourceTick)
        return
    end
    local trail=o.th07_trail
    local history=trail and trail.history or o.th07_source_kind=='spirit' and o.th07_source_history
    if history then
        local w,h=trail and trail.width or 8,trail and trail.height or 8
        local function node(i)
            local p=history[i]
            if p then emit(o,i,2,p.x,p.y,w/3,h/3,0,true,2,sourceTick,0,0,0,4) end
        end
        node(1)
        for i=2,trail and trail.collision_count or 14,6 do node(i) end
        return
    end
    local a,b=attr(o,'a'),attr(o,'b')
    if type(a)~='number' or type(b)~='number' then issue(o,'引擎未提供判定尺寸');return end
    a,b=hostAxes(o,a,b)
    local x,y,rot=attr(o,'x'),attr(o,'y'),attr(o,'rot')
    local rect=attr(o,'rect')
    local shape
    shape,rot=hostShape(o,group,rect,a,b,rot)
    local active=enabled(o)
    -- 使魔落位后的光柱预告属于已见信息，不能等激光对象出生才让规划器看见。
    -- 使用现有Sub65状态：120帧结束位移、180帧发光；不修改攻击或消费随机数。
    if o.f_lf0 and o.f_color and o.f_t and not o.f_move and o.f_t<=180 and not o.hide then
        risingBeam(o,emit,x,y,-math.deg(o.f_lf0),181-o.f_t,sourceTick)
    end
    if o.th07_doll or o.th07_contact_box then
        -- 人偶可受弹与体术开关独立，不可受弹不等于没有体术。
        local box=o.th07_contact_box
        emit(o,0,2,x,y,box and box[1]/3 or 0,box and box[2]/3 or 0,0,
            box~=nil and o.status~='del' and o.status~='kill',2,sourceTick,0,0,0,4)
        return
    end
    local actor=o._original_actor
    local originalGame=o._original_collision_game or actor and actor.game
    -- 正式调度没有PLAYER--NONTJT，colli只表示可受弹；所有作品都不能把该受弹框当自机障碍。
    if role==2 and group==GROUP.NONTJT then active=false end
    if originalGame then shape,rot=2,0 end
    local manualContact=0
    if role==2 then
        local contact=o.native_actor_collision and o.native_actor_collision.contact
        local box=o._original_contact_box
        local native=o.native_actor_collision
        if native and native.contactTest then
            local summer=o.th38_run and o.th38_run.host or o.run and o.mode=='enemy' and o
            -- 夏夜祭结卡先清owner.th38_run，正式contactTest闭包仍持有末次host。
            -- 读取该闭包实际保留的对象，不能把它误判成未知体术或用外接圆代替。
            if not summer then for i=1,100 do
                local name,value=debug.getupvalue(native.contactTest,i);if not name then break end
                if type(value)=='table' and value.th38_host and value.owner==o then summer=value;break end
            end end
            if not summer then issue(o,'未适配的自定义体术判定');return end
            -- 原 BaseObject.HitCheck 的非等比缩放分支含目标半径，不能只导出外接圆。
            emit(o,0,8,x,y,summer.region*summer.width,summer.region*summer.height,
                summer.follow and summer.direction+summer.angle or summer.angle,
                active and summer.age>=9,role,sourceTick or summer.run.time,summer.width==summer.height and 1 or 0)
            return
        elseif contact then
            a,b,shape,rot=contact[1],contact[2],contact[3]=='box' and 2 or 1,
                o.native_actor_collision.keepRotation and rot or 0
            if o.native_actor_collision.noContact then active=false end
            if not o.native_actor_collision.keepRotation then manualContact=3 end
        elseif box then a,b,shape,rot=box[1]/2,box[2]/2,2,0
        elseif originalGame==6 or originalGame==7 or originalGame==8 then
            local damage=o._original_damage_box
            if damage then a,b=damage[1]/3,damage[2]/3
            elseif not contactPrepared then a,b=a/1.5,b/1.5 end
            -- 正式宿主碰撞入口已经执行OriginalCollision.begin；没有独立damage框时，
            -- 当前a/b正是缩小后的体术框，不能再除一次1.5。
        end
    end
    -- 未挂弹幕控制器的小怪仍有本体与age，不能为读取时钟而要求它必须发弹。
    -- 标准弹的aux空位保存物理速度。位置传送/绕屏不等于沿跳转连线运动。
    local vx,vy,known=0,0,0
    if role==0 and type(o.ex_vx)=='number' and type(o.ex_vy)=='number' then
        vx,vy,known=o.ex_vx,o.ex_vy,1
    elseif role==0 and type(o.th06_vx)=='number' and type(o.th06_vy)=='number' then
        vx,vy,known=attr(o,'vx'),attr(o,'vy'),1
    elseif role==0 and o.tb and type(attr(o,'vx'))=='number' and type(attr(o,'vy'))=='number' then
        -- TH10写回引擎的速度包含本帧出生半速、DECEL及已执行的变换。
        vx,vy,known=attr(o,'vx'),attr(o,'vy'),1
    end
    if role==0 and not o.hide then
        if not active and o._warningActiveAt and o.timer<o._warningActiveAt and (o._a or 255)>0 then
            emit(o,201,2,x,y,o._warningHalfX,o._warningHalfY,rot,false,3,sourceTick,0,0,o._warningActiveAt-o.timer,3)
        elseif o.th43_bullet and o.creatBullet and o.timer>=1 and o.timer<11 and not o.fade_out then
            -- 可见雾化只给出创建点和回调时间，不执行回调，不猜出弹方向或数量。
            emit(o,204,0,x,y,math.min(12,math.max(a,b)),0,0,false,3,sourceTick,0,0,11-o.timer,4)
        elseif not active and s and s.affixLaser and s.alpha>0 and a>0 and b>0 then
            -- 拉伸普通弹绘制的可见光带没有确定生效时点时，只影响可靠区域。
            emit(o,204,shape,x,y,a,b,rot,false,3,sourceTick,0,0,0,2)
        elseif not active and mhj and mhj.affixLaser and not mhj.dis and (mhj.alpha or 100)>0 then
            -- 有些预告的碰撞半径为零，范围取画面上的纹理宽高与缩放。
            local p=TH39.runtime.weaponProfile(mhj)
            if p and p[3]>0 and p[4]>0 and p[16]~='' and mhj.wscale~=0 and mhj.hscale~=0 then
                emit(o,204,2,x,y,p[3]*abs(mhj.wscale)/3,p[4]*abs(mhj.hscale)/3,rot,
                    false,3,sourceTick,0,0,0,2)
            end
        end
    end
    if role==0 and not active and o.run and o.mode=='bullet' and o.mist and o.region and o.region>=0 and o.age and o.age<9
        and not o.hide and a>0 and b>0 then
        -- 夏夜祭普通弹的出生显形期。只在已有弹体和碰撞尺寸时登记。
        emit(o,201,shape,x,y,a,b,rot,false,3,sourceTick,0,0,9-o.age,3)
    end
    -- 普通弹的 aux3 位 16 标记末两列是停判、解停倒计时。停判期间横移由相邻位置观测。
    local clock=o._warningPauseClock
    local stop,resume
    if role==0 and shape==2 and clock and clock.stop and not o.hide and (o.ex_despawn or 0)==0 then
        if active and clock.stop>0 then
            stop,resume=clock.stop,clock.resume
        elseif not active and clock.stop==0 then
            stop,resume=0,clock.resume
            vx,vy,known=o._warningPauseVX or 0,o._warningPauseVY or 0,o._warningPauseVX and 2 or 0
        end
        if stop then
            manualContact=manualContact+16
            -- 负 aux2 仅用于有时钟、有正常速度且已知同向漂移速度的弹。
            if known~=0 and clock.drift and clock.drift>0 then known=-clock.drift end
        end
    end
    emit(o,0,shape,x,y,a,b,rot,active,role,sourceTick or (mhj and (mhj.controller and mhj.controller.time or mhj.age)) or (s and s.c.time),
        vx,vy,known,manualContact,stop,resume)
    if mhj and mhj.is_projectile and role==0 then
        local spring=springObject(o)
        local runtime=spring and TH37.runtime or TH39.runtime
        local profile=runtime.weaponProfile(mhj)
        if not profile then issue(o,'原作弹型判定表缺失');return end
        local c=mhj.controller;local scale=spring and 1 or 2/3
        local px,py,sx,sy=x,y,x,y
        if spring then
            px,py=(mhj.previousX or mhj.fx)-317,227-(mhj.previousY or mhj.fy)
            sx,sy=mhj.fx-317,227-mhj.fy
        else px,py=((mhj.previousX or mhj.fx)-481)*scale,(360-(mhj.previousY or mhj.fy))*scale end
        local heading=spring and (mhj.head or 0) or mhj.Withspeedd and math.deg(math.atan2(mhj.my or 0,mhj.mx or 0))+90 or mhj.head or 0
        local live=not c.effectLayer and not c.friendly and not mhj.dis and mhj.age>(mhj.Mist and 15 or 0)
            and mhj.alpha>(spring and 95 or 99)
            and (not spring or mhj.type>0)
        if spring or profile[7]>0 then
            local armed=spring or c.sweepPlayer~=nil
            local nonzero=spring and mhj.wscale>0 and mhj.hscale>0 or not spring and mhj.wscale~=0 and mhj.hscale~=0
            local endpointRadius=not spring and ((profile[7]+1)*math.max(abs(mhj.wscale),abs(mhj.hscale))+(c.sweepPadding or 0))*scale or 0
            emit(o,1,6,sx,sy,abs((profile[7]+1)*mhj.hscale)*scale,abs((profile[7]+1)*mhj.wscale)*scale,
                -heading,live and armed and nonzero,role,sourceTick or c.time,scale,mhj.type,endpointRadius,not spring and 1 or 0,px,py)
        end
        if not spring and profile[13] and profile[13]>0 and profile[14]>0 then
            local function trunc(v)return v<0 and math.ceil(v) or math.floor(v)end
            local ws,hs=mhj.wscale,mhj.hscale
            local left=trunc((profile[11]+(ws>0 and 0 or profile[13])-profile[5])*ws)
            local top=trunc((profile[12]+(hs>0 and 0 or profile[14])-profile[6])*hs)
            local volumeHeading=mhj.Withspeedd and math.deg(math.atan2(mhj.my or 0,mhj.mx or 0)) or mhj.head or 0
            emit(o,2,9,x,y,left,top,volumeHeading+90,live,role,sourceTick or c.time,
                trunc(profile[13]*abs(ws)),trunc(profile[14]*abs(hs)),profile[15]/100,scale,px,py)
            if volumeContext and player then
                -- 源VolumeJudge还使用上一帧自机位置和实体位移；被推出版边同样致死。
                -- 这是判定上下文，不是新增弹体。13列改存下边界；18/19列存左右边界。
                local w=lstg.world
                emit(o,202,15,player.__collision_previous_x or player.x,player.__collision_previous_y or player.y,
                    mhj.previousX or mhj.fx,mhj.previousY or mhj.fy,mhj.fx,false,4,w.pb+16,
                    mhj.fy,player.native_level==37 and 1 or 0,0,w.pt-32,w.pl+8,w.pr-8)
            end
        end
        masks(o,emit,sourceTick or c.time)
    end
end
return G
