-- 只导出实际碰撞几何，不作圆化、不计算威胁分。复合激光的所有节点共用父对象ID。
local G={shapes={circle=0,ellipse=1,box=2,taper=3,capsule=4,node=5,swept=6,point=7,summerActor=8,volume=9,mask=10,spark=11,eisLaser=12,forceField=13,annulus=14}}
local abs,sqrt,cos,sin=math.abs,math.sqrt,cos,sin
local function on(v) return v and 1 or 0 end
local function attr(o,k) return GetAttr(o,k) end
local function enabled(o) return attr(o,'colli') and o.status~='del' and o.status~='kill' end
-- ExIns9/25在移动前直接判定：必须在调用处记下真正使用的原点，不能用帧末头位置反推。
function G.spark(o,x,y,outer,inner,timer,emit)
    local angle=o.rot
    emit(o,1,11,x+295*cos(angle),y+295*sin(angle),295,outer/2,angle,true,1,timer,inner)
end
local function springObject(o) return TH37 and TH37.runtime and TH37.runtime.objects[o] end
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
function G.object(o,emit,issue,sourceTick)
    -- ObjList包含等待AfterFrame释放的实例；其原作状态可能已归还对象池，已不参与判定。
    if o.status=='del' or o.status=='kill' then return end
    local group=attr(o,'group')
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
        local x,y
        if spring then x=mhj.fx+mhj.rlongs*cos(dir)/2+(c.positionx or 0)-317;y=227-mhj.fy-mhj.rlongs*sin(dir)/2-(c.positiony or 0)
        else x=(mhj.fx+mhj.rlongs*cos(dir)/2-481)*scale;y=(360-mhj.fy-mhj.rlongs*sin(dir)/2)*scale end
        emit(o,0,1,x,y,mhj.rlongs*3/8*scale,mhj.wscale*1.5*scale,-mhj.head,live,1,sourceTick or c.time)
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
            emit(o,0,3,b.x,b.y,l1,l2,b.rot,b.colli and (summer or (b.alpha or 1)>.999),1,sourceTick,l3,w)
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
            if p then emit(o,i,2,p.x,p.y,w/3,h/3,0,true,2,sourceTick) end
        end
        node(1)
        for i=2,trail and trail.collision_count or 14,6 do node(i) end
        return
    end
    local a,b=attr(o,'a'),attr(o,'b')
    if type(a)~='number' or type(b)~='number' then issue(o,'引擎未提供判定尺寸');return end
    local x,y,rot=attr(o,'x'),attr(o,'y'),attr(o,'rot')
    local rect=attr(o,'rect')
    local shape=(rect==true or rect==1) and 2 or (rect==2 or rect=='ellipse') and 1 or 0
    local active=enabled(o)
    if o.th07_doll then
        -- 人偶可受弹与体术开关独立，不可受弹不等于没有体术。
        local box=o.th07_contact_box
        emit(o,0,2,x,y,box and box[1]/3 or 0,box and box[2]/3 or 0,0,
            box~=nil and o.status~='del' and o.status~='kill',2,sourceTick)
        return
    end
    local actor=o._original_actor
    local originalGame=o._original_collision_game or actor and actor.game
    if originalGame then shape,rot=2,0 end
    if role==2 then
        local contact=o.native_actor_collision and o.native_actor_collision.contact
        local box=o._original_contact_box
        local native=o.native_actor_collision
        if native and native.contactTest then
            local summer=o.th38_run and o.th38_run.host or o.run and o.mode=='enemy' and o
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
        elseif box then a,b,shape,rot=box[1]/2,box[2]/2,2,0
        elseif originalGame==6 or originalGame==7 or originalGame==8 then
            local damage=o._original_damage_box
            a,b=(damage and damage[1]/2 or a)/1.5,(damage and damage[2]/2 or b)/1.5
        end
    end
    -- 未挂弹幕控制器的小怪仍有本体与age，不能为读取时钟而要求它必须发弹。
    emit(o,0,shape,x,y,a,b,rot,active,role,sourceTick or (mhj and (mhj.controller and mhj.controller.time or mhj.age)) or (s and s.c.time))
    if mhj and mhj.is_projectile and role==0 then
        local spring=springObject(o)
        local runtime=spring and TH37.runtime or TH39.runtime
        local profile=runtime.weaponProfile(mhj)
        if not profile then issue(o,'原作弹型判定表缺失');return end
        local c=mhj.controller;local scale=spring and 1 or 2/3
        local px,py
        if spring then
            px,py=(mhj.previousX or mhj.fx)+(c.positionx or 0)-317,227-(mhj.previousY or mhj.fy)-(c.positiony or 0)
        else px,py=((mhj.previousX or mhj.fx)-481)*scale,(360-(mhj.previousY or mhj.fy))*scale end
        local heading=spring and (mhj.head or 0) or mhj.Withspeedd and math.deg(math.atan2(mhj.my or 0,mhj.mx or 0))+90 or mhj.head or 0
        local live=not c.effectLayer and not c.friendly and not mhj.dis and mhj.age>(mhj.Mist and 15 or 0)
            and mhj.alpha>(spring and 95 or 99)
            and (not spring or mhj.type>0)
        if spring or profile[7]>0 then
            emit(o,1,6,x,y,abs((profile[7]+1)*mhj.hscale)*scale,abs((profile[7]+1)*mhj.wscale)*scale,
                -heading,live and mhj.wscale>0 and mhj.hscale>0,role,sourceTick or c.time,scale,mhj.type,nil,nil,px,py)
        end
        if not spring and profile[13] and profile[13]>0 and profile[14]>0 then
            local function trunc(v)return v<0 and math.ceil(v) or math.floor(v)end
            local ws,hs=mhj.wscale,mhj.hscale
            local left=trunc((profile[11]+(ws>0 and 0 or profile[13])-profile[5])*ws)
            local top=trunc((profile[12]+(hs>0 and 0 or profile[14])-profile[6])*hs)
            emit(o,2,9,x,y,left,top,heading+90,live,role,sourceTick or c.time,
                trunc(profile[13]*abs(ws)),trunc(profile[14]*abs(hs)),profile[15]/100,scale,px,py)
        end
        masks(o,emit,sourceTick or c.time)
    end
end
return G
