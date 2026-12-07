-- 完整练习生命周期的逐帧观测。原始几何与覆盖审计先保存，缺漏未清零前不评分。
local T={}
function T.install()
    local ffi=require('ffi')
    ffi.cdef[[void* gzopen(const char*,const char*);int gzwrite(void*,const void*,unsigned int);int gzclose(void*);]]
    local zlib=ffi.load('z')
    local _,objectContext,readPointer=lstg.AndroidObjectAccess()
    local readNative=ffi.cast('double(*)(void*,unsigned int,int)',readPointer)
    local function nativeUID(o)return tonumber(readNative(objectContext,rawget(o,2),19))end
    local G=dofile('macos/threat_capture_geometry.lua')
    local P=dofile('mod/original_practice.lua')
    local level=tonumber(assert(os.getenv('BOSSRUSH_CAPTURE_LEVEL')))
    local seed=tonumber(os.getenv('BOSSRUSH_CAPTURE_SEED')) or 20260916
    local probe=tonumber(os.getenv('BOSSRUSH_CAPTURE_PROBE_FRAMES'))
    local fingerprint=assert(os.getenv('BOSSRUSH_CAPTURE_FINGERPRINT'),'缺少采样源码指纹')
    local wanted={};for k in (os.getenv('BOSSRUSH_CAPTURE_KEYS') or ''):gmatch('%d+') do wanted[tonumber(k)]=true end
    local plan,index,runTick={},0,0
    local current,card,oldInit,oldDel,start
    local file,frameFile,eventFile,ids,serial,lastFrame,lastState
    local width,capacity=20,8192
    local buffer=ffi.new('float[?]',width*capacity)
    local count=0
    local originalFrame,originalRender=FrameFunc,RenderFunc
    local mutedClasses=setmetatable({},{__mode='k'})
    local function muteHit(p)
        local cls=p.class
        if not mutedClasses[cls] then
            cls.colli=function()end;cls[5]=cls.colli
            AndroidRegisterClass(cls);mutedClasses[cls]=true
        end
    end
    local function json(path,value) local f=assert(io.open(path,'wb'));f:write(Serialize(value));f:close() end
    local function flush()
        if count>0 then
            local bytes=count*width*4
            assert(zlib.gzwrite(file,buffer,bytes)==bytes,'原始几何压缩写入失败')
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
            local e=sourceInfo(o);e.id,e.frame=serial,f
            eventFile:write(Serialize(e),'\n')
            current.objects=current.objects+1
        end
        return entry.id
    end
    local function emit(o,part,shape,x,y,a,b,rot,active,role,tick,u0,u1,u2,u3,px,py)
        local f=stage.current_stage.timer-start
        if count==capacity then flush() end
        local k=count*width
        local id=identity(o,f)
        local values={f,id,part,shape,x,y,a,b,rot,GetAttr(o,'group'),o._index or o.index or o.t10_color or 0,
            active and 1 or 0,role,tick or -1,u0 or 0,u1 or 0,u2 or 0,u3 or 0,px or x,py or y}
        for i=1,width do
            local v=assert(tonumber(values[i]),'碰撞几何字段不是数值')
            assert(v==v and math.abs(v)<math.huge,'碰撞几何含非有限值')
            buffer[k+i-1]=v
        end
        count=count+1;current.records=current.records+1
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
    local function sample(f)
        if f<0 or f<=lastFrame then return end
        for _,g in ipairs({GROUP.ENEMY_BULLET,GROUP.INDES,GROUP.ENEMY_BULLET2,GROUP.LASER,GROUP.ENEMY,GROUP.NONTJT,GROUP.GHOST}) do
            for _,o in ObjList(g) do
                -- 雪莲华在各自120Hz源tick后另采，不能只留下宿主第二tick。
                local handwritten=o.IsLaser or o.th07_trail or o.th07_source_kind=='spirit'
                    or o.theis_port_object and o.enemys and type(o.r0)=='number' and type(o.r1)=='number'
                if not o.asl and (g~=GROUP.GHOST or handwritten) then G.object(o,emit,issue) end
            end
        end
        local p=IsValid(player) and player
        local line=ffi.new('float[12]',{f,current.records-(current.last_sample_records or 0),current.active,serial,
            p and p.x or 0,p and p.y or 0,p and (p.A or p.a) or 0,p and (p.B or p.b) or 0,
            p and (p.protect or 0) or 0,p and (p.death or 0) or 0,p and p.hit and 1 or 0,runTick-current.start_host_tick})
        frameFile:write(ffi.string(line,48));lastFrame=f
        lastState=line
        current.last_sample_records=current.records
        current.sampled_frames=current.sampled_frames+1
        if f%300==0 then
            flush();json('User/capture-heartbeat.json',{key=current.spec.key,frame=f,records=current.records})
        end
    end
    local function hookSourceTicks()
        local N=_editor_class.TH31 and _editor_class.TH31.th08_native
        if level==29 then assert(N and type(N.spark_hit)=='function','永夜抄火花判定入口未载入') end
        if N and not N._threatCaptureSpark then
            local hit=N.spark_hit;N._threatCaptureSpark=hit
            N.spark_hit=function(o,x,y,outer,inner,timer)
                if current and start then G.spark(o,x,y,outer,inner,timer,emit) end
                return hit(o,x,y,outer,inner,timer)
            end
        end
        local combat=_editor_class.TH31 and _editor_class.TH31.th08_combat
        if combat and not combat._threatCaptureContact then
            local contact=combat.contact_box;combat._threatCaptureContact=contact
            combat.contact_box=function(o,x,y,w,h)
                if current and start then emit(o,0,2,x,y,w/3,h/3,0,true,2) end
                return contact(o,x,y,w,h)
            end
        end
        if TH38 and TH38.runtime and not TH38.runtime._threatCaptureStep then
            local R=TH38.runtime;local step=R.step;R._threatCaptureStep=step
            R.step=function(c,defer)
                -- 仅多投影第一tick的实际属性，物理、发射器和时钟仍由原step推进一次。
                step(c,false)
                if current and start and c and not c.closed then
                    for _,s in ipairs(c.entities) do if s.native and IsValid(s.native) then G.object(s.native,emit,issue,c.time) end end
                    current.sourceTicks=current.sourceTicks+1
                end
            end
        end
    end
    SaveSpellCardData=function()end;ext.Debugging=function()end
    -- 关闭受击处理和命中后自消弹，不伪造protect/death等攻击脚本读取的状态。
    cheat=true
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    GetInput=function()LoadSaveInputState({})end
    PlaySound=function()end;lstg.PlaySound=PlaySound
    local osTime=os.time;os.time=function(v) return v and osTime(v) or seed end
    local function catalogue()
        hookSourceTicks()
        for _,g in ipairs(P.stages) do if g.level==level and g.level~=31 then
            for _,r in ipairs(P.cards(level)) do
                local c=r.unit.sc_group[1].card;local key=level*100000+r.index
                if next(wanted)==nil or wanted[key] then
                    plan[#plan+1]={key=key,level=level,index=r.index,id=c.card_id,name=r.unit.CardName or c.name,
                        work=g.title,role=r.role,chapter=r.chapter,declared_duration=c.t3,spell=c.is_sc==true}
                end
            end
        end end
        assert(#plan>0,'完整采样目录为空')
        json('User/capture-manifest.json',{schema=4,fingerprint=fingerprint,columns={'frame','id','part','shape','x','y','a','b','rot','group','color','active','role','source_tick','aux0','aux1','aux2','aux3','previous_x','previous_y'},
            frame_columns={'frame','host_records','cumulative_active','objects','player_x','player_y','player_a','player_b','protect','death','hit','host_tick'},
            shapes=G.shapes,sample='每宿主碰撞前；雪莲华每120Hz源tick',seed_base=seed,probe_frames=probe or false,cards=plan})
    end
    local function prepare()
        if #plan==0 then catalogue() end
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
            fingerprint=fingerprint,seed=seed,observation_only=true,score_ready=false}
        local geometryPath=assert(os.getenv('BOSSRUSH_MAC_DATA'))..'/bossrush/User/'..spec.key..'.geometry.f32.gz'
        file=zlib.gzopen(geometryPath,'wb3')
        assert(file~=nil,'不能打开原始几何文件：'..geometryPath)
        frameFile=assert(io.open('User/'..spec.key..'.frames.f32','wb'))
        eventFile=assert(io.open('User/'..spec.key..'.objects.jsonl','wb'))
        ids=setmetatable({},{__mode='k'});serial,lastFrame,count,start,lastState=0,-1,0,nil,nil
        card=_sc_pr_table[level][spec.index].sc_group[1].card
        oldInit,oldDel=card.init,card.del
        card.init=function(o,...)
            if not start then
                start=stage.current_stage.timer;current.boss=o;current.start_host_tick=runTick
                current.world={};for k,v in pairs(lstg.world)do if type(v)=='number' then current.world[k]=v end end
                ran:Seed(seed+spec.index*7919);math.randomseed(seed+spec.index*7919);lstg.var.th38_seed=seed+spec.index*7919
            end
            return oldInit(o,...)
        end
        card.del=function(o,...)
            if current and start then current.end_frame=stage.current_stage.timer-start;sample(current.end_frame);current.ended='card_end' end
            if oldDel then return oldDel(o,...) end
        end
        lstg.var.player_name='reimu_player';lstg.var.rep_player='Reimu';lstg.var.sc_group={level,spec.index}
        stage.group.PracticeStart('Spell Practice@Spell Practice',true,'project:'..player_list[1][2])
        current.prepared=runTick
        lstg.SystemLog('THREAT_CAPTURE_START '..spec.key..' '..spec.name)
        return true
    end
    local function finish(reason)
        -- card.del可发生在ObjFrame中途，后续对象仍会完成该帧的手写判定。
        -- 几何已保留，需把这些末帧记录补进同一条帧状态，不能新采一帧或重复枚举弹体。
        local tail=current.records-(current.last_sample_records or 0)
        if lastState and tail>0 then
            lastState[1]=lastState[1]+tail
            lastState[2],lastState[3]=current.active,serial
            assert(frameFile:seek('end',-48));frameFile:write(ffi.string(lastState,48))
            current.last_sample_records=current.records
        end
        flush();assert(zlib.gzclose(file)==0,'关闭几何压缩流失败');frameFile:close();eventFile:close()
        card.init,card.del=oldInit,oldDel
        local issues=0;for _ in pairs(current.issues) do issues=issues+1 end
        current.complete=reason=='card_end' and issues==0
        current.geometry_complete=issues==0
        current.lifecycle_complete=reason=='card_end'
        current.ended=reason;current.last_frame=lastFrame;current.schema=4
        current.boss=nil;current.prepared=nil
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
                player.x,player.y,player.vx,player.vy=0,-176,0,0
                -- 不重设protect/死亡/无敌字段；紫的ECL与多个后端会读取这些状态。
                player.colli=true;SetAttr(player,'colli',true)
            end
            local ok,quit=pcall(originalFrame)
            if not ok then if current then finish('error: '..tostring(quit)) end;return true end
            local scene=stage.current_stage
            if current then
                if current.ended then finish(current.ended)
                elseif start then
                    local f=scene.timer-start
                    local sampled,err=pcall(sample,f)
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
end
return T
