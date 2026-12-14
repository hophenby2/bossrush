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
-- 仅用于已经显示的预热光柱。没有已知时点就返回 nil，由求解器记软费用。
function G.laserWait(o,g)
    if o.lw209_state then
        -- th31.lua 的 lw209 在 t=110 转段，转段当帧仍判中点短段。
        -- 采样时 timer 已自增，下个宿主帧才按整条激光判定。
        return o.lw209_state==1 and 112-o.lw209_timer or 1
    elseif G.windows and o.pl_tStart then
        if g.flags%2==1 then return math.max(0,math.min(o.pl_hbStart,o.pl_tStart)-o.pl_t+1) end
        return o.pl_state==0 and o.pl_tStart-o.pl_t+2 or 1
    elseif G.windows and o.l198_state then
        return o.l198_state==1 and 62-o.l198_t or 1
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
function G.object(o,emit,issue,sourceTick,contactPrepared,volumeContext)
    -- EIS 的 fade_out_init 先关闭碰撞，下一帧才转入 GHOST。原脚本的零时长变速
    -- 可使此时的消弹特效坐标非有限。它已退出判定，不把特效送入弹道外推。
    -- 活动弹或预警的非有限坐标仍由采集器报错。
    if G.windows and captureLevel==41 and o.fade_out==true and not attr(o,'colli') and not o.IsLaser then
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
    -- 二重火花的 Sub57 已完成 60 帧展开，当前光柱就是将生效的矩形。
    -- sp_t 已自增，首次 spark_hit 使用 t=120。另用预警分部，不覆盖正式回调。
    if o.th08_spark_script==6 and o.sp_t and o.sp_t>=60 and o.sp_t<=120 then
        local a=o.rot
        emit(o,201,11,o.x-o.sp_dx+295*cos(a),o.y-o.sp_dy+295*sin(a),
            295,80,a,false,3,nil,128,0,121-o.sp_t,3)
    end
    local visualSpark=o.th08_spark_script~=nil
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
        if G.windows and s.collision and not s.lineActive and s.lineDelay>=0 and s.lineWidthRate>0 and length>0 then
            -- 原作每个宿主帧推进两次，按原来的累加顺序处理半宽门限。
            local w,n=s.lineWidth,0
            repeat w=w+s.lineWidthRate;n=n+1 until w*2>=s.width or n>120
            emit(o,201,4,ax,ay,ax-length*co,ay-length*si,0,false,3,sourceTick or s.c.time,
                s.lineRadius*48,0,math.ceil((s.lineDelay+n)/2),3)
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
            emit(o,0,3,o.x,o.y,o.trail_len or 0,o.len,o.rot,false,3,sourceTick,o.head_len or 0,o.wide)
            return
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
    if o.f_lf0 and o.f_color and o.f_t and not o.f_move and o.f_t<=180 then
        emit(o,15,3,x,y,0,2400,-math.deg(o.f_lf0),false,3,sourceTick,
            0,8,math.max(0,(G.windows and 181 or 180)-o.f_t),1)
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
    if G.windows and role==0 and not active and o.run and o.region and o.region>=0 and o.age and o.age<9
        and not o.hide and a>0 and b>0 then
        -- 夏夜祭普通弹的出生显形期。只在已有弹体和碰撞尺寸时登记。
        emit(o,201,shape,x,y,a,b,rot,false,3,sourceTick,0,0,9-o.age,3)
    end
    emit(o,0,shape,x,y,a,b,rot,active,role,sourceTick or (mhj and (mhj.controller and mhj.controller.time or mhj.age)) or (s and s.c.time),
        vx,vy,known,manualContact)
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
