-- 完整练习生命周期的逐帧观测。原始几何与覆盖审计先保存，缺漏未清零前不评分。
local T={}
function T.install()
    local ffi=require('ffi')
    ffi.cdef[[void* gzopen(const char*,const char*);int gzwrite(void*,const void*,unsigned int);int gzclose(void*);]]
    local windows=ffi.os=='Windows'
    local zlib=ffi.load(windows and 'zlib1' or 'z')
    local nativeUID,AndroidRegisterClass=nil,AndroidRegisterClass
    if windows then
        AndroidInput={}
        AndroidRegisterClass=function(cls) assert(cls[3]==cls.frame and cls[5]==cls.colli) end
        nativeUID=function(o)return rawget(o,2) end
        lstg.MacWindowState=function()return {platform='Windows'} end
    else
        local _,objectContext,readPointer=lstg.AndroidObjectAccess()
        local readNative=ffi.cast('double(*)(void*,unsigned int,int)',readPointer)
        nativeUID=function(o)return tonumber(readNative(objectContext,rawget(o,2),19))end
    end
    local G=dofile('macos/threat_capture_geometry.lua')
    G.windows=windows
    -- 安全区专项在原生调度中实际移动自机，后续狙弹读取新的真实站位。
    -- 只保存路线和事件，避免为同一批次复制数百GB原始弹体轨迹。
    local refugePath=os.getenv('BOSSRUSH_REFUGE_LIBRARY')
    local traceBeam=os.getenv('BOSSRUSH_CAPTURE_TRACE_BEAM')=='1'
    local refuge,refugeNext
    if refugePath then
        ffi.cdef[[void refuge_reset(int);void refuge_observe(const double*,int);
          void refuge_observe_at(const double*,int,double,double,int);
          void refuge_step(double,double,double*);void refuge_finish(const char*);
          void refuge_protect(double);
          void refuge_move_rate(double);
          void refuge_laser_hint(int,double,double,double,double,double,double,double,double,double,int,int);
          void refuge_phase_laser_hint(int,double,double,double,double,double,double,double,double,double,double);
          void refuge_hint(int,double,double,double,double,double,double);
          void refuge_th10_vector_hint(int,double,double,double,double,double,double,double,double,double);]]
        refuge=ffi.load(refugePath);refugeNext=ffi.new('double[2]',{0,-176})
    end
    local P=dofile('mod/original_practice.lua')
    local level=tonumber(assert(os.getenv('BOSSRUSH_CAPTURE_LEVEL')))
    local seed=tonumber(os.getenv('BOSSRUSH_CAPTURE_SEED')) or 20260916
    local probe=tonumber(os.getenv('BOSSRUSH_CAPTURE_PROBE_FRAMES'))
    local fingerprint=assert(os.getenv('BOSSRUSH_CAPTURE_FINGERPRINT'),'缺少采样源码指纹')
    local wanted={};for k in (os.getenv('BOSSRUSH_CAPTURE_KEYS') or ''):gmatch('%d+') do wanted[tonumber(k)]=true end
    local plan,index,runTick={},0,0
    local current,card,oldInit,oldDel,start
    local firing=os.getenv('BOSSRUSH_CAPTURE_SHOOT')=='1'
    local damaged
    if windows and refuge and firing then
        -- 从正式受伤入口观察结果，不主动扣血。部分作品另有手写伤害，故只报告确认值。
        local damage=Damage
        Damage=function(o,dmg)
            local hp=o.hp
            local boss=current and (o==current.boss or o._bosssys)
            local result=damage(o,dmg)
            if current and start and hp and hp>0 and IsValid(o) and o.hp and o.hp<hp then
                if boss then current.boss_damage=current.boss_damage+hp-o.hp
                else
                    if not damaged[o] then
                        damaged[o]=true
                        current.other_damaged=current.other_damaged+1
                    end
                    if o.hp<=0 then current.other_depleted=current.other_depleted+1 end
                end
            end
            return result
        end
    end
    local file,frameFile,eventFile,ids,serial,lastFrame,lastState,lastSampleTick
    local width,capacity=20,8192
    local buffer=ffi.new((refuge and 'double' or 'float')..'[?]',width*capacity)
    local count=0
    local sampledPoint
    local recordObject
    local checkedAt=setmetatable({},{__mode='k'})
    local originalFrame,originalRender=FrameFunc,RenderFunc
    local mutedClasses=setmetatable({},{__mode='k'})
    local function muteHit(p)
        local cls=p.class
        if not mutedClasses[cls] then
            cls.colli=function(p,other)
                if refuge and current and start then
                    if cheat or (p.protect or 0)>0 or (p.death or 0)>0 or p.hit or p.dialog or lstg.var.ON_astral
                        or PlayerRespawn and PlayerRespawn.locked(p) then return end
                    if NativeActorCollision and not NativeActorCollision.contact(p,other) then return end
                    if other.IsBoss and not other.is_combat then return end
                    -- MHJ命中后会自行置dis；先保存接触瞬间，不能等frame返回后只看到失效状态。
                    if other.IsLaser and checkedAt[other]~=runTick then recordObject(other) end
                    if current.last_native_collision_tick~=runTick then
                        current.native_collision_frames=(current.native_collision_frames or 0)+1
                        current.last_native_collision_tick=runTick
                        current.native_collision_ticks=current.native_collision_ticks or {}
                        current.native_collision_ticks[#current.native_collision_ticks+1]=runTick-current.start_host_tick
                        if eventFile and current.native_collision_frames<=32 then
                            local frame=other.class and other.class.frame
                            local source=type(frame)=='function' and debug.getinfo(frame,'S') or {}
                            eventFile:write(Serialize({kind='native_contact',frame=runTick-current.start_host_tick,
                                source_frame=stage.current_stage.timer-start,
                                player={p.x,p.y,p.A,p.B,GetAttr(p,'a'),GetAttr(p,'b'),GetAttr(p,'rect')},
                                other={other.x,other.y,GetAttr(other,'a'),GetAttr(other,'b'),GetAttr(other,'rect'),other.rot,
                                    other.group,other.img,other.colli,other.status},
                                source={source.source,source.linedefined}}),'\n')
                        end
                    end
                end
            end;cls[5]=cls.colli
            AndroidRegisterClass(cls);mutedClasses[cls]=true
        end
    end
    local function json(path,value) local f=assert(io.open(path,'wb'));f:write(Serialize(value));f:close() end
    local function flush()
        if count>0 then
            local bytes=count*width*4
            if refuge then
                if sampledPoint then refuge.refuge_observe_at(buffer,count,sampledPoint[1],sampledPoint[2],sampledPoint[3])
                else refuge.refuge_observe(buffer,count) end
            else assert(zlib.gzwrite(file,buffer,bytes)==bytes,'原始几何压缩写入失败') end
            count=0
        end
    end
    local function sourceInfo(o)
        local info={group=GetAttr(o,'group'),a=GetAttr(o,'a'),b=GetAttr(o,'b'),rect=GetAttr(o,'rect'),image=o.img,callbacks={},native_uid=nativeUID(o)}
        for _,k in ipairs({'init','frame','colli'}) do
            local fn=o.class and (o.class[k] or o.class[({init=1,frame=3,colli=5})[k]])
            if type(fn)=='function' then local d=debug.getinfo(fn,'S');info.callbacks[k]={d.source,d.linedefined} end
        end
        if type(o.style)=='table' then info.style={unpack(o.style,1,7)} end
        if type(o.imgclass)=='table' then
            local fn=o.imgclass.init
            if type(fn)=='function' then local d=debug.getinfo(fn,'S');info.image_class={d.source,d.linedefined} end
        end
        if o.tb then info.game=10;info.type=o.tb.type end
        if o.asl then
            local s=o.asl
            info.backend='th38';info.kind=s.kind;info.pattern=s.c.key
            info.source_state={shape=s.shape,collision=s.collision,alpha=s.alpha,scaleX=s.scaleX,scaleY=s.scaleY,age=s.age}
            info.lua_colli,info.engine_colli=o.colli,GetAttr(o,'colli')
        end
        if o.mhj then info.backend=TH37 and TH37.runtime.objects[o] and 'th37' or 'th39';info.kind=o.mhj.kind;info.type=o.mhj.type end
        if o.native_actor_collision and o.native_actor_collision.contactTest then
            local d=debug.getinfo(o.native_actor_collision.contactTest,'S')
            info.contact_test={d.source,d.linedefined}
        end
        if info.a==0 or info.b==0 then
            info.zero_geometry={}
            for k,v in pairs(o) do if type(v)=='number' or type(v)=='string' or type(v)=='boolean' then info.zero_geometry[tostring(k)]=v end end
        end
        return info
    end
    local function identity(o,f)
        local uid=nativeUID(o)
        local entry=ids[o]
        if not entry or entry.uid~=uid then
            serial=serial+1;entry={id=serial,uid=uid};ids[o]=entry
            if not refuge then
                local e=sourceInfo(o);e.id,e.frame=serial,f
                eventFile:write(Serialize(e),'\n')
            end
            current.objects=current.objects+1
        end
        return entry.id
    end
    local function emit(o,part,shape,x,y,a,b,rot,active,role,tick,u0,u1,u2,u3,px,py,outputWeight)
        local f=stage.current_stage.timer-start
        if count==capacity then flush() end
        local k=count*width
        local id=identity(o,f)
        -- 只额外允许可见预警的亮起时点。直接写缓冲，避免为每个弹体分配临时表。
        buffer[k],buffer[k+1],buffer[k+2],buffer[k+3]=f,id,part,shape
        buffer[k+4],buffer[k+5],buffer[k+6],buffer[k+7],buffer[k+8]=x,y,a,b,rot
        buffer[k+9],buffer[k+10]=GetAttr(o,'group'),tonumber(outputWeight or o._index or o.index or o.t10_color or 0)
        buffer[k+11],buffer[k+12],buffer[k+13]=active and 1 or 0,role,tick or -1
        buffer[k+14],buffer[k+15],buffer[k+16],buffer[k+17]=u0 or 0,u1 or 0,u2 or 0,u3 or 0
        buffer[k+18],buffer[k+19]=px or x,py or y
        for i=k,k+width-1 do
            local v=buffer[i]
            assert(v==v and math.abs(v)<math.huge,'碰撞几何含非有限值')
        end
        count=count+1;current.records=current.records+1
        if traceBeam and active and role==1 and shape==1 and o.mhj and IsValid(player) then
            local ca,sa=math.cos(rot*math.pi/180),math.sin(rot*math.pi/180)
            local dx,dy=player.x-x,player.y-y
            if a>0 and b>0 and ((dx*ca+dy*sa)/a)^2+((-dx*sa+dy*ca)/b)^2<=1 then
                local s=o.mhj;local c=s.controller;local character=player.mhj_source and player.mhj_source.character
                local runtime=TH37 and TH37.runtime.objects[o] and TH37.runtime or TH39.runtime
                local px,py=runtime.player(s)
                eventFile:write(Serialize({kind='beam_geometry_contact',frame=f,
                    player={player.x,player.y,player.protect,player.hit,player.death},target={px,py},cheat=cheat,
                    character=character and {BWudi=character.BWudi,SWudi=character.SWudi,Wudi=character.Wudi},
                    state={s.fx,s.fy,s.sonspeedd,s.head,s.rlongs,s.wscale,s.alpha,s.age,s.life,s.dis},
                    projection={c.positionx,c.positiony},geometry={x,y,a,b,rot},effectLayer=c.effectLayer}),'\n')
            end
        end
        current.shapes[tostring(shape)]=(current.shapes[tostring(shape)] or 0)+1
        if active then current.active=current.active+1 end
        if a==0 and b==0 then current.zero=current.zero+1 end
    end
    local function issue(o,message)
        local f=stage.current_stage.timer-start
        local id=identity(o,f)
        if not current.issues[tostring(id)] then current.issues[tostring(id)]={frame=f,message=message,source=sourceInfo(o)} end
        error('采样遇到未适配几何：'..message,0)
    end
    local classKeys=setmetatable({},{__mode='k'})
    local function auditManual(o,checked)
        local cls=o.class;local key=classKeys[cls]
        if not key then
            local fn=cls.frame or cls[3];local d=type(fn)=='function' and debug.getinfo(fn,'S') or {}
            key=(d.source or '未知手写类')..':'..tostring(d.linedefined or 0);classKeys[cls]=key
        end
        local row=current.manual_classes[key]
        if not row then row={checks=0,unframed_active_records=0};current.manual_classes[key]=row end
        if checked then row.checks=row.checks+1 else row.unframed_active_records=row.unframed_active_records+1 end
    end
    local function beginCheck()
        flush()
        local p=IsValid(player) and player
        sampledPoint=p and {p.x,p.y,(not cheat and (p.protect or 0)<=0 and (p.death or 0)<=0 and not p.hit and not p.dialog
            and not lstg.var.ON_astral and not (PlayerRespawn and PlayerRespawn.locked(p))) and 1 or 0} or nil
    end
    recordObject=function(o,tick)
        if not (refuge and current and start and o and IsValid(o)) then return end
        beginCheck();G.object(o,emit,issue,tick);checkedAt[o]=runTick;auditManual(o,true);flush()
    end
    local function recordNightPart(o,part)
        if not (refuge and current and start and o and IsValid(o)) then return end
        beginCheck()
        local c=o.mhj.controller
        if part==1 and c.sweepPlayer==player then
            sampledPoint[1],sampledPoint[2]=(c.sweepX-481)*2/3,(360-c.sweepY)*2/3
        end
        G.object(o,function(a,p,shape,...)
            if p==part or part==2 and (shape==10 or shape==15) then emit(a,p,shape,...) end
        end,issue,nil,false,part==2)
        flush()
    end
    local function recordStraight(o)
        if not (refuge and current and start) then return end
        beginCheck()
        emit(o,0,3,o.x,o.y,o.l1,o.l2,o.rot,o.colli and (o.alpha or 1)>.999,1,nil,o.l3,o.w)
        -- 红魔乡两种预热光柱的实际判定都可能只有中点短段。
        -- 另存玩家看到的整条线，按进入 ACTIVE 分支的下一帧才投影全长。
        if windows and not o._native_cancelled then
            if o.t10_wait and o.t10_state==3 and o.t10_len>0 then
                local w=o.w0>=32 and o.w0-(o.w0+16)/3 or o.w0/2
                emit(o,201,3,o.x,o.y,0,o.l2,o.rot,false,3,nil,0,w,o.t10_wait-o.t10_age+1,1)
            elseif o.run and o.mode=='ray' and o.age<60 then
                emit(o,201,3,o.x,o.y,0,o.l2,o.rot,false,3,nil,0,o.w,60-o.age,1)
            elseif o.th06_prepare and o.th06_state==0 and o.th06_draw_length then
                local offset=o.th06_draw_start
                local wait=o.th06_prepare-o.th06_timer+1
                if o.th06_flags%2==1 then wait=math.min(o.th06_prepare,o.th06_hitstart)-o.th06_timer end
                if wait>0 then
                    emit(o,201,3,o.th06_origin_x+cos(o.rot)*offset,o.th06_origin_y+sin(o.rot)*offset,
                        0,o.th06_draw_length,o.rot,false,3,nil,0,o.th06_width/2,wait,1)
                end
            elseif o.th06_age and o.th06_start and o.th06_age<=o.th06_start then
                emit(o,201,3,o.th06_x,o.th06_y,0,o.th06_length,o.rot,false,3,nil,0,o.th06_width/2,
                    math.max(50,o.th06_start+1)-o.th06_age,1)
            end
        end
        local m=o._native_laser_managed==10 and o.t10_motion
        if m and o.t10_term==0 and not m.tp[2] then
            local command=m.tp[1]
            local simple=not command or command.k==0x400 or command.k==0x800 or command.k==0x8000000
            local bounce=m.af.bounce and m.st.bounce
            if simple and (not bounce or bounce.max<=1) then
                local angle=-o.t10_ang
                local len=o.t10_len
                refuge.refuge_laser_hint(identity(o,stage.current_stage.timer-start),
                    o.x-math.cos(angle)*len*.1,o.y-math.sin(angle)*len*.1,
                    len,o.t10_max,angle,o.t10_spd,bounce and bounce.v0>=0 and bounce.v0 or o.t10_spd,
                    o.t10_initial,o.w,m.af.bounce or 0,bounce and bounce.max or 0)
            end
        end
        checkedAt[o]=runTick;auditManual(o,true);flush()
    end
    -- 在原生光柱适配器裁成实际判定短段之前，保留玩家已看见的完整预警线。
    -- 该行是预警(role=3)，不参加原生命中核对；旋转预测不能把它永远当作无效弹。
    if refuge then
        local native=OriginalBulletVisual.laser_collision
        OriginalBulletVisual.laser_collision=function(o,callback,...)
            local g=o._native_laser_geometry
            -- TH08 laser198 的既定生命周期参数来自原类：60/120/20，旋转180帧。
            -- 这是判定形状预测适配；不改变原激光、射击或评分权重。
            if current and start and o.l198_state and not o._native_cancelled then
                local age=(o.l198_t or 1)-1
                if o.l198_state==2 then age=age+60
                elseif o.l198_state==3 then age=age+180 end
                refuge.refuge_phase_laser_hint(identity(o,stage.current_stage.timer-start),
                    o.x,o.y,o.rot,o.l1+o.l2+o.l3,16,age,60,120,20,math.max(0,179-age))
            end
            if current and start and g and g.phase==1 and not o._native_cancelled then
                beginCheck()
                local wait
                if windows and o.pl_tStart then
                    wait=o.pl_state==0 and o.pl_tStart-o.pl_t+2 or 1
                    if g.flags%2==1 then wait=math.max(0,math.min(o.pl_hbStart,o.pl_tStart)-o.pl_t+1) end
                elseif windows and o.l198_state then
                    wait=o.l198_state==1 and 62-o.l198_t or 1
                end
                emit(o,201,3,o.x,o.y,o.l1,o.l2,o.rot,false,3,nil,o.l3,(g.width or o.w)/2,wait or 0,wait and 1 or 2)
                flush()
            end
            return native(o,callback,...)
        end
    end
    -- 修改正式判定函数的共享upvalue，派生类里已复制的laser.frame也使用同一个入口。
    if refuge then
        local found=false
        for i=1,100 do
            local name,fn=debug.getupvalue(laser.frame,i)
            if not name then break end
            if name=='checkPlayers' then
                debug.setupvalue(laser.frame,i,function(o)recordStraight(o);return fn(o)end)
                found=true
                break
            end
        end
        assert(found,'安全区采样没有找到正式直线激光判定入口')
        local originalBent=lstg.BentLaserData
        local owners=setmetatable({},{__mode='kv'})
        local function bentFactory(...)
            local data=originalBent(...)
            if windows then data=G.windowsBent(data) end
            local check=assert(data.CollisionCheck)
            data.CollisionCheck=function(d,x,y,...)
                local owner=owners[d]
                if not (owner and IsValid(owner) and owner.data==d) then
                    owner=nil
                    for _,g in ipairs({GROUP.LASER,GROUP.INDES,GROUP.GHOST,GROUP.ENEMY_BULLET}) do
                        for _,o in ObjList(g) do if o.data==d then owner=o;owners[d]=o;break end end
                        if owner then break end
                    end
                end
                if current and start and IsValid(player) and x==player.x and y==player.y then
                    assert(owner,'曲线激光判定没有关联到正式引擎对象')
                    recordObject(owner)
                end
                return check(d,x,y,...)
            end
            return data
        end
        lstg.BentLaserData,BentLaserData=bentFactory,bentFactory
    end
    local function sample(f,stateOnly)
        if f<0 or (refuge and lastSampleTick==runTick) or (not refuge and f<=lastFrame) then return end
        if refuge then beginCheck() end
        if not stateOnly then for _,g in ipairs({GROUP.ENEMY_BULLET,GROUP.INDES,GROUP.ENEMY_BULLET2,GROUP.LASER,GROUP.ENEMY,GROUP.NONTJT,GROUP.GHOST}) do
            for _,o in ObjList(g) do
                -- 雪莲华在各自120Hz源tick后另采，不能只留下宿主第二tick。
                local handwritten=o.IsLaser or o.th07_trail or o.th07_source_kind=='spirit' or o.th07_contact_box
                    or o.theis_port_object and o.enemys and type(o.r0)=='number' and type(o.r1)=='number'
                if refuge then
                    if g~=GROUP.GHOST or handwritten then
                        if o.IsLaser or o.asl and (o.asl.kind=='field' or o.asl.kind=='curve' or o.asl.kind=='beam') then
                            if checkedAt[o]~=runTick then
                                -- 未执行手写判定的新对象只作为已见状态，不能凭帧末字段补一次接触。
                                G.object(o,function(a,b,c,d,e,f,g,h,active,role,tick,u0,u1,u2,u3,px,py)
                                    local area=f>0 and g>0
                                    if c==0 or c==5 then area=f>0
                                    elseif c==3 then area=f+g+(u0 or 0)>0 and (u1 or 0)>0
                                    elseif c==4 then area=(u0 or 0)>0
                                    elseif c==12 then area=f+g+(u0 or 0)>0 and math.max(u1 or 0,u2 or 0)>0
                                    elseif c==14 then area=g>math.max(0,f) end
                                    if active and area then auditManual(a,false) end
                                    emit(a,b,c,d,e,f,g,h,false,role,tick,u0,u1,u2,u3,px,py)
                                end,issue)
                            end
                        elseif o.th07_trail or o.th07_source_kind=='spirit' or o.th07_contact_box then
                            -- 体术/拖尾已经在record_source/record_trail正式入口采到；不把帧末状态补成第二次检查。
                            G.object(o,function(a,b,c,d,e,f,g,h,active,role,...)
                                emit(a,b,c,d,e,f,g,h,false,role,...)
                            end,issue)
                        else
                            local night=o.mhj and not (TH37 and TH37.runtime.objects[o]) and o.mhj.is_projectile
                            G.object(o,function(a,part,shape,...)
                                if not night or part==0 then emit(a,part,shape,...) end
                            end,issue,nil,true)
                        end
                    end
                elseif not o.asl and (g~=GROUP.GHOST or handwritten) then G.object(o,emit,issue) end
            end
        end end
        local p=IsValid(player) and player
        if refuge and not stateOnly then
            if firing then
                for _ in ObjList(GROUP.PLAYER_BULLET) do current.shot_frames=current.shot_frames+1;break end
            end
            -- 两组使用相同的输出对位信息。role=6明确表示已知主炮能力，
            -- 不是已经发出的弹；定义直接来自当前机体实际shoot共用的发射函数。
            local profile=p and p.class.directFireProfile
            assert(profile,'安全区观测缺少当前机体的直射主炮定义')
            profile(p,function(x,y,speed,angle,damage,hx,hy,interval,slot)
                emit(p,256+slot,2,x,y,hx,hy,0,true,6,0,
                    speed*cos(angle),speed*sin(angle),0,0,slot,interval,damage)
            end)
            local target=current.boss
            if target and IsValid(target) then G.outputTarget(target,emit) end
            current.output_observation={kind='known_direct_fire_profile',role=6,
                source='reimu_player.directFireProfile',homing_included=false}
        end
        local line=ffi.new('float[12]',{f,current.records-(current.last_sample_records or 0),current.active,serial,
            p and p.x or 0,p and p.y or 0,p and (p.A or p.a) or 0,p and (p.B or p.b) or 0,
            p and (p.protect or 0) or 0,p and (p.death or 0) or 0,p and p.hit and 1 or 0,runTick-current.start_host_tick})
        frameFile:write(ffi.string(line,48));lastFrame=f;lastSampleTick=runTick
        lastState=line
        current.last_sample_records=current.records
        current.sampled_frames=current.sampled_frames+1
        if refuge then flush() end
        if f%300==0 then
            flush();json('User/capture-heartbeat.json',{key=current.spec.key,frame=f,records=current.records})
        end
    end
    local function hookSourceTicks()
        local th07=OriginalStageVisual and OriginalStageVisual.adapters[7]
        if refuge and th07 and not th07._threatCaptureContact then
            local trail,slot
            for i=1,100 do local name,value=debug.getupvalue(th07.tick,i);if not name then break end
                if name=='record_trail' then trail,slot=value,i;break end
            end
            assert(trail,'TH07拖尾没有正式检查入口')
            local visual
            for i=1,100 do local name,value=debug.getupvalue(trail,i);if not name then break end
                if name=='N' then visual=value;break end
            end
            assert(visual and visual.record_source,'TH07体术没有正式检查入口')
            local record=visual.record_source
            visual.record_source=function(o)
                local result=record(o)
                -- 部分PSCRIPT在RawDel标记后仍执行本帧末次手写检查；源函数没有IsValid(o)门槛。
                if current and start and not o.th07_trail then
                    beginCheck();G.th07Contact(o,emit);flush()
                end
                return result
            end
            debug.setupvalue(th07.tick,slot,function(o)
                local due=o.th07_trail and o.th07_trail.tick~=o.ani
                local result=trail(o)
                if due and current and start then beginCheck();G.th07Trail(o,emit);flush() end
                return result
            end)
            th07._threatCaptureContact=true
        end
        local th10=_editor_class.TH35 and _editor_class.TH35.t10_interaction
        if refuge and th10 and not th10._threatCaptureContact then
            local frame=th10.frame;th10._threatCaptureContact=frame
            th10.frame=function(o)
                if current and start then beginCheck();G.th10Contact(o,emit);flush() end
                return frame(o)
            end
        end
        local theis=_editor_class.TH41 and _editor_class.TH41.source
        if refuge and theis and theis.laser and not theis._threatCaptureStraight then
            local found=false
            for i=1,100 do
                local name,fn=debug.getupvalue(theis.laser.frame,i);if not name then break end
                if name=='colli_player' then
                    debug.setupvalue(theis.laser.frame,i,function(o,p)recordStraight(o);return fn(o,p)end)
                    found=true;break
                end
            end
            assert(found,'祈华梦独立直线激光没有接到正式判定入口')
            theis._threatCaptureStraight=true
        end
        local N=_editor_class.TH31 and _editor_class.TH31.th08_native
        if level==29 then assert(N and type(N.spark_hit)=='function','永夜抄火花判定入口未载入') end
        if N and not N._threatCaptureSpark then
            local hit=N.spark_hit;N._threatCaptureSpark=hit
            N.spark_hit=function(o,x,y,outer,inner,timer)
                if current and start then
                    if refuge then beginCheck() end
                    G.spark(o,x,y,outer,inner,timer,emit)
                    if refuge then flush() end
                end
                return hit(o,x,y,outer,inner,timer)
            end
        end
        local combat=_editor_class.TH31 and _editor_class.TH31.th08_combat
        if combat and not combat._threatCaptureContact then
            local contact=combat.contact_box;combat._threatCaptureContact=contact
            combat.contact_box=function(o,x,y,w,h)
                if current and start then
                    if refuge then beginCheck() end
                    emit(o,0,2,x,y,w/3,h/3,0,true,2)
                    if refuge then flush() end
                end
                return contact(o,x,y,w,h)
            end
        end
        if TH38 and TH38.runtime and not TH38.runtime._threatCaptureStep then
            local R=TH38.runtime;local step=R.step;R._threatCaptureStep=step
            R.step=function(c,defer)
                -- 仅多投影第一tick的实际属性，物理、发射器和时钟仍由原step推进一次。
                if refuge then step(c,defer) else step(c,false) end
                if current and start and c and not c.closed then
                    if not refuge then
                        for _,s in ipairs(c.entities) do if s.native and IsValid(s.native) then G.object(s.native,emit,issue,c.time) end end
                    end
                    current.sourceTicks=current.sourceTicks+1
                end
            end
            if refuge then
                local function up(fn,key)
                    for i=1,100 do local n,v=debug.getupvalue(fn,i);if not n then break end;if n==key then return v end end
                end
                local move=assert(up(step,'move'));local fixed=assert(up(move,'FixedLaser'))
                local collide=fixed.collide
                fixed.collide=function(s,b)recordObject(b,s.c.time);return collide(s,b)end
                local contains=R.forceField.contains
                R.forceField.contains=function(s,p)
                    if current and start and p==player and s.native then
                        beginCheck()
                        emit(s.native,0,13,(s.x-4.5)*48,(s.y+4.8)*48,s.field.sx,s.field.sy,0,
                            s.alive and not s.c.closed,1,s.c.time,R.forceField.data.radius,nil,nil,nil,s.x,s.y)
                        checkedAt[s.native]=runTick;auditManual(s.native,true);flush()
                    end
                    return contains(s,p)
                end
                local frame=R.classes.curve.frame
                R.classes.curve.frame=function(b)frame(b);recordObject(b,b.asl and b.asl.c.time)end
                R.classes.curve[3]=R.classes.curve.frame;AndroidRegisterClass(R.classes.curve)
            end
        end
        if refuge and TH43 and TH43.runtime and TH43.runtime.env and not TH43.runtime._threatCaptureLaser then
            local M=TH43.runtime.env.EISlib.Bullet.Laser;local collide=M.laser.colliPlayer
            M.laser.colliPlayer=function(o,p)recordObject(o);return collide(o,p)end
            TH43.runtime._threatCaptureLaser=true
        end
        if refuge then for _,game in ipairs({TH37,TH39}) do
            if game and game.runtime and not game.runtime._threatCaptureBeam then
                local cls=game.runtime.classes.beam;local frame=cls.frame
                cls.frame=function(b)frame(b);recordObject(b)end
                cls[3]=cls.frame;AndroidRegisterClass(cls);game.runtime._threatCaptureBeam=true
            end
        end end
        if refuge and TH39 and TH39.runtime and not TH39.runtime._threatCaptureChecks then
            local R=TH39.runtime;local sweep,volume=R.checkSweep,R.checkVolume
            R.checkSweep=function(o)recordNightPart(o,1);return sweep(o)end
            R.checkVolume=function(o,p)recordNightPart(o,2);return volume(o,p)end
            R._threatCaptureChecks=true
        end
    end
    SaveSpellCardData=function()end;ext.Debugging=function()end
    -- 关闭受击处理和命中后自消弹，不伪造protect/death等攻击脚本读取的状态。
    -- cheat会让MHJ等后端根本跳过激光/扫掠判定；安全区模式只截断受击处理，不开作弊开关。
    cheat=not refuge
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    GetInput=function()LoadSaveInputState(firing and current and start and {shoot=true} or {})end
    PlaySound=function()end;lstg.PlaySound=PlaySound
    local osTime=os.time;os.time=function(v) return v and osTime(v) or seed end
    local function catalogue()
        hookSourceTicks()
        for _,g in ipairs(P.stages) do if (g.level==level or level==0) and (windows or g.level~=31) then
            for _,r in ipairs(P.cards(g.level)) do
                local c=r.unit.sc_group[1].card;local key=g.level*100000+r.index
                if next(wanted)==nil or wanted[key] then
                    plan[#plan+1]={key=key,level=g.level,index=r.index,id=c.card_id,name=r.unit.CardName or c.name,
                        work=g.title,role=r.role,chapter=r.chapter,declared_duration=c.t3,spell=c.is_sc==true,
                        aggregate=c.phase_source and c.phase_source.aggregate or nil}
                end
            end
        end end
        assert(#plan>0,'完整采样目录为空')
        json('User/capture-manifest.json',{schema=4,fingerprint=fingerprint,columns={'frame','id','part','shape','x','y','a','b','rot','group','color','active','role','source_tick','aux0','aux1','aux2','aux3','previous_x','previous_y'},
            frame_columns={'frame','host_records','cumulative_active','objects','player_x','player_y','player_a','player_b','protect','death','hit','host_tick'},
            shapes=G.shapes,sample='每宿主碰撞前；雪莲华每120Hz源tick',seed_base=seed,probe_frames=probe or false,cards=plan})
    end
    local function prepare()
        if #plan==0 then
            catalogue()
            if os.getenv('BOSSRUSH_CAPTURE_CATALOGUE_ONLY')=='1' then return false end
        end
        index=index+1
        if not plan[index] then return false end
        local spec=plan[index]
        local previous=io.open('User/'..spec.key..'.capture.json','rb')
        if previous then
            local saved=DeSerialize(previous:read('*a'));previous:close()
            assert(saved.schema==4 and saved.fingerprint==fingerprint,'旧采样目录与当前源码不同，请使用新的隔离目录')
            if saved.complete then return prepare() end
        end
        current={spec=spec,records=0,active=0,objects=0,zero=0,sourceTicks=0,shapes={},issues={},sampled_frames=0,
            fingerprint=fingerprint,seed=seed,observation_only=not refuge,score_ready=false,
            kinematics=2,visible_attack_warnings=1,manual_classes={}}
        current.headless=os.getenv('BOSSRUSH_MAC_HEADLESS')=='1'
        damaged=setmetatable({},{__mode='k'})
        current.firing=firing
        current.shot_frames,current.boss_damage,current.other_damaged,current.other_depleted=0,0,0,0
        current.window_state=lstg.MacWindowState()
        if current.headless then
            assert(not current.window_state.visible and not current.window_state.focused and current.window_state.activation_policy==2,'后台采样窗口仍可见或取得焦点')
        end
        local geometryPath=assert(os.getenv('BOSSRUSH_MAC_DATA'))..'/bossrush/User/'..spec.key..'.geometry.f32.gz'
        if refuge then
            refuge.refuge_reset(level);refugeNext[0],refugeNext[1]=0,-176
            current.policy='refuge-online-4';current.feedback=true;current.live_geometry_encoding='float64'
        else
            file=zlib.gzopen(geometryPath,'wb3')
            assert(file~=nil,'不能打开原始几何文件：'..geometryPath)
        end
        frameFile=assert(io.open('User/'..spec.key..'.frames.f32','wb'))
        eventFile=assert(io.open('User/'..spec.key..'.objects.jsonl','wb'))
        ids=setmetatable({},{__mode='k'});serial,lastFrame,count,start,lastState,lastSampleTick=0,-1,0,nil,nil,nil
        card=_sc_pr_table[level][spec.index].sc_group[1].card
        oldInit,oldDel=card.init,card.del
        card.init=function(o,...)
            if not start then
                -- PracticeStart及stage.init会重新读入练习默认无敌，必须在实际开卡处清掉。
                if refuge then cheat=false;lstg.var.cheat=false end
                start=stage.current_stage.timer;current.boss=o;current.start_host_tick=runTick
                current.world={};for k,v in pairs(lstg.world)do if type(v)=='number' then current.world[k]=v end end
                ran:Seed(seed+spec.index*7919);math.randomseed(seed+spec.index*7919);lstg.var.th38_seed=seed+spec.index*7919
            end
            return oldInit(o,...)
        end
        card.del=function(o,...)
            if current and start then
                current.end_frame=stage.current_stage.timer-start
                if not refuge then sample(current.end_frame) end
                current.ended='card_end'
            end
            if oldDel then return oldDel(o,...) end
        end
        lstg.var.player_name='reimu_player';lstg.var.rep_player='Reimu';lstg.var.sc_group={level,spec.index}
        stage.group.PracticeStart('Spell Practice@Spell Practice',true,'project:'..player_list[1][2])
        if refuge then cheat=false;lstg.var.cheat=false end
        current.prepared=runTick
        lstg.SystemLog('THREAT_CAPTURE_START '..spec.key..' '..spec.name)
        return true
    end
    local function finish(reason)
        if current.headless then
            current.final_window_state=lstg.MacWindowState()
            assert(not current.final_window_state.visible and not current.final_window_state.focused and current.final_window_state.activation_policy==2,'后台采样结卡时窗口仍可见或取得焦点')
        end
        -- card.del可发生在ObjFrame中途，后续对象仍会完成该帧的手写判定。
        -- 几何已保留，需把这些末帧记录补进同一条帧状态，不能新采一帧或重复枚举弹体。
        local tail=current.records-(current.last_sample_records or 0)
        if lastState and tail>0 then
            lastState[1]=lastState[1]+tail
            lastState[2],lastState[3]=current.active,serial
            assert(frameFile:seek('end',-48));frameFile:write(ffi.string(lastState,48))
            current.last_sample_records=current.records
        end
        flush()
        if refuge then refuge.refuge_finish(assert(os.getenv('BOSSRUSH_MAC_DATA'))..'/bossrush/User/'..current.spec.key)
        else assert(zlib.gzclose(file)==0,'关闭几何压缩流失败') end
        frameFile:close();eventFile:close()
        card.init,card.del=oldInit,oldDel
        if refuge then for key,row in pairs(current.manual_classes) do
            if row.unframed_active_records>0 and row.checks==0 then
                current.issues['manual:'..key]={message='活动手写激光未接到正式判定时点',source=key,records=row.unframed_active_records}
            end
        end end
        local issues=0;for _ in pairs(current.issues) do issues=issues+1 end
        current.complete=reason=='card_end' and issues==0
        current.geometry_complete=issues==0
        current.lifecycle_complete=reason=='card_end'
        current.ended=reason;current.last_frame=lastFrame;current.schema=4
        current.boss=nil;current.prepared=nil;current.last_native_collision_tick=nil
        current.host_frames=runTick-current.start_host_tick;current.start_host_tick=nil
        json('User/'..current.spec.key..'.capture.json',current)
        lstg.SystemLog('THREAT_CAPTURE_DONE '..current.spec.key..' '..lastFrame..' '..reason..' '..issues)
        current,start,file=nil,nil,nil
        ext.pause_menu.kill=true;ext.pop_pause_menu=nil;lstg.tmpvar.pause_menu_text=nil
        stage.group.ReturnToTitle(false,0)
    end
    -- 在第一组宿主碰撞前观察，避免碰撞/帧末清理后再读到改变了的对象集合。
    local collision=CollisionCheck
    CollisionCheck=function(a,b,...)
        if current and start and a==GROUP.PLAYER and b==GROUP.ENEMY_BULLET then
            sample(stage.current_stage.timer-start)
        end
        return collision(a,b,...)
    end
    function FrameFunc()
        AndroidFocus=function()end
        for _=1,32 do
            runTick=runTick+1;AndroidInput.keys={};AndroidInput.toggles={}
            if current and IsValid(player) then
                muteHit(player)
                player.x,player.y,player.vx,player.vy=refuge and refugeNext[0] or 0,refuge and refugeNext[1] or -176,0,0
                -- 不重设protect/死亡/无敌字段；紫的ECL与多个后端会读取这些状态。
                player.colli=true;SetAttr(player,'colli',true)
            end
            local ok,quit=xpcall(originalFrame,debug.traceback)
            if windows and not ok then error(quit) end
            if not ok then if current then finish('error: '..tostring(quit)) end;return true end
            local scene=stage.current_stage
            if refuge and current and start and IsValid(player) then
                -- 收齐本帧手写/120Hz判定后规划下一帧；不能在碰撞前瞬移躲过本帧的弹。
                -- 卡片在ObjFrame中途结束时只补状态，不能在清弹前凭空追加一次引擎碰撞。
                if current.ended and lastSampleTick~=runTick then sample(current.end_frame,true) end
                flush();refuge.refuge_protect(player.protect or 0)
                refuge.refuge_move_rate((player.th08_move_time_scale or 1)*(player.original_bomb_speed or 1))
                refuge.refuge_step(player.x,player.y,refugeNext)
            end
            if current then
                if current.ended then finish(current.ended)
                elseif start then
                    local f=scene.timer-start
                    -- 正式碰撞入口未执行的宿主帧只记状态，不凭静态属性补造一次碰撞。
                    local sampled,err=pcall(sample,f,refuge~=nil)
                    if not sampled then finish('error: '..tostring(err));return true end
                    if probe and f>=probe then finish('probe_limit')
                    elseif scene.stage_name=='menu' or lstg.tmpvar.pause_menu_text then finish('unexpected_exit') end
                elseif scene.stage_name=='Spell Practice@Spell Practice' and scene.timer>1800 then finish('init_timeout') end
            elseif scene.stage_name=='menu' and scene.timer>15 then
                if not prepare() then json('User/capture-complete.json',{done=true,count=#plan});return true end
            end
            if quit then return true end
        end
    end
    function RenderFunc()
        if not current or ui.ResourceLoading and ui.ResourceLoading.state or RogueEncounter and RogueEncounter.preloading() then return originalRender() end
    end
    if windows then
        local frame=FrameFunc
        FrameFunc=function()
            local ok,res=xpcall(frame,debug.traceback)
            if not ok then
                local f=assert(io.open('capture-error.txt','w'))
                f:write(tostring(res));f:close()
                return true
            end
            return res
        end
    end
end
return T
