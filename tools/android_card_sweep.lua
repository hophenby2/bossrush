-- 私有全卡诊断APK载入；正常发行包不安装。保留原作结束条件，不锁血、不跳计时。
local T={}
local clock=lstg.AndroidClock
local ffi=require('ffi')
pcall(ffi.cdef,'int clock_gettime(int clockid, void *tp);')
local cpuTime=ffi.new('int64_t[2]')
local function cpuClock()
    assert(ffi.C.clock_gettime(3,cpuTime)==0)
    return tonumber(cpuTime[0])+tonumber(cpuTime[1])*1e-9
end
local function read(path)
    local f=assert(io.open(path,'rb'));local value=DeSerialize(f:read('*a'));f:close();return value
end
local function write(path,value)
    local f=assert(io.open(path,'wb'));f:write(Serialize(value));f:close()
end
local function stat() return {n=0,total=0,max=0,hist={}} end
local function add(s,n)
    s.n=s.n+1;s.total=s.total+n;s.max=math.max(s.max,n)
    local k=math.min(10000,math.floor(n*10+.5));s.hist[k]=(s.hist[k] or 0)+1
end
local function summary(s)
    local out={count=s.n,mean_ms=s.total/math.max(1,s.n),max_ms=s.max}
    local keys={};for k in pairs(s.hist) do keys[#keys+1]=k end;table.sort(keys)
    for _,q in ipairs({50,95,99}) do
        local n=0;for _,k in ipairs(keys) do n=n+s.hist[k];if n>=s.n*q/100 then out['p'..q..'_ms']=k/10;break end end
    end
    return out
end
function T.start(mode)
    local config=read('User/card-sweep-config.json')
    if config.display_layout and config.display_layout~='preserve' then
        setting.androidPortrait=config.display_layout=='portrait';AndroidPortrait.configure(setting)
    end
    local sourceFile=assert(io.open('User/card-sweep.lua','rb'))
    local probeHash=SaveCodec.sha256(sourceFile:read('*a'));sourceFile:close()
    -- 在同一引擎二进制上只切换缺省字段捷径，便于真实战斗做新旧对照。
    local rawNative
    for i=1,30 do
        local name,value=debug.getupvalue(lstg.GetAttr,i)
        if not name then break end
        if name=='native' then rawNative=value;break end
    end
    assert(rawNative,'缺少原生属性对照入口')
    local _,_,_,_,_,_,_,propertyPointer=rawNative.AndroidObjectAccess()
    if config.fast_nil==false and propertyPointer then
        local native={};for k,v in pairs(rawNative) do native[k]=v end
        native.AndroidObjectAccess=function()
            local a,b,c,d,e,f,g=rawNative.AndroidObjectAccess();return a,b,c,d,e,f,g
        end
        local objects=rawNative.AndroidObjectAccess()
        objects.mt.__index,objects.mt.__newindex=rawNative.GetAttr,rawNative.SetAttr
        dofile('android/object_access.lua')(native,function(k,v) lstg[k]=v;_G[k]=v end)
    end
    local contract=New(object);contract.hide=true;contract.custom=true
    for _,key in ipairs({'class','status','layer','group','a','b','rect','img','world','nopause',
        '_a','custom','_native_absent','_original_despawning','x\0suffix','world\0suffix'}) do
        assert(rawNative.GetAttr(contract,key)==lstg.GetAttr(contract,key),'原生缺省属性口径不同：'..key)
    end
    object.RawDel(contract)
    local sourceTime=os.time
    local caseSeed=config.seed or 20261130
    os.time=function(value) return value and sourceTime(value) or caseSeed end
    scoredata.PlayerBrand='安卓全卡采样';scoredata.version=ui.version
    local manifest,entries={},{}
    local practice=dofile('mod/original_practice.lua')
    local filters=RogueTen.defaultFilters()
    for _,s in ipairs(RogueTen.sources) do filters.stages[s.code]=true end
    filters.difficulties.extra=true;filters.encounters.road=true;filters.cards.survival=true
    filters.rules.enhanced=config.enhanced~=false
    local random={}
    for _,bucket in ipairs(RogueTen.buildPool(filters)) do for _,entry in ipairs(bucket.cards) do random[entry.cardId]=entry end end
    for _,source in ipairs(practice.stages) do
        for _,row in ipairs(practice.cards(source.level)) do
            local c=row.unit.sc_group[1].card
            local data={ordinal=#manifest+1,level=source.level,source=source.code,index=row.index,id=c.card_id,
                title=row.unit.CardName or c.name or '',spell=c.is_sc==true,parts=#row.unit.sc_group,
                nominal_frames=c.t3,kind=c.phase_kind,entry_mode=random[c.card_id] and 'rogue' or 'practice'}
            manifest[#manifest+1]=data;entries[#entries+1]={data=data,random=random[c.card_id]}
        end
    end
    if type(config.ids)=='table' then
        local selected={};for _,id in ipairs(config.ids) do
            local found
            for _,entry in ipairs(entries) do if entry.data.id==id then found=entry;break end end
            selected[#selected+1]=assert(found,'全卡诊断找不到卡：'..id)
        end
        entries=selected
    end
    if config.challenge then
        entries={{data={ordinal=1,id=0,source='CHALLENGE',title='挑战模式38张完整路线／持续中间强化',parts=38}}}
        if config.challenge_variant=='affixed' then entries[1].data.title='挑战模式2完整路线／阶段词条' end
        if (config.challenge_limit or 38)<38 then
            entries[1].data.parts=config.challenge_limit
            entries[1].data.title=(config.challenge_variant=='affixed' and '挑战模式2' or '挑战模式')..'正式路线前'..config.challenge_limit..'张'
        end
    end
    write('User/card-sweep-manifest.json',manifest)
    local index=(config.start or 1)-1
    local current,entry,phase,age,seen,done,displayMode=nil,nil,'menu',0,false,false,'accelerated'
    if config.challenge_variant=='affixed' then
        local sound=PlaySound
        PlaySound=function(name,...)
            if current and type(name)=='string' and name:match('^rogue_tag_le04_note_') then
                local run=lstg.var.rogue_run
                local state=run and run.affixes
                current.tag_sounds=current.tag_sounds or {}
                current.tag_sounds[#current.tag_sounds+1]={name=name,card=run and run.current,age=state and state.age}
            end
            return sound(name,...)
        end
    end
    if config.challenge_variant=='affixed' then
        local immune=RogueAffixes.invulnerable
        RogueAffixes.invulnerable=function(o)
            local result=immune(o)
            if result and current then current.immortal_blocks=(current.immortal_blocks or 0)+1 end
            return result
        end
        if config.affix_scenarios then
            local plans={
                {'black_bullets','delay_barrier','laser_array','reverse_x'},
                {'poor_visibility','bomb_seal','gravity','slow_only'},
                {'extend','antigravity','fast_only','reverse_y'},
                {'player_fast'},
            }
            if config.affix_revisions then plans={
                {'black_bullets','giant_bullets','laser_array'},
                {'oil_leak','high_fire_4','bomb_seal'},
                {'extend','giant_bullets','fast_only'},
                {'player_fast'},
            }end
            local draw=RogueAffixes.draw
            RogueAffixes.draw=function(seed,index,number,entry)
                return plans[index] and {unpack(plans[index])} or draw(seed,index,number,entry)
            end
            entries[1].data.title='挑战模式2四个固定效果场景（不验证随机分布）'
        end
    end
    local steps=0;local startedAt=clock();local frame,render=FrameFunc,RenderFunc
    local timeline=config.timeline and assert(io.open('User/card-sweep-timeline.jsonl','wb'))
    if timeline then timeline:setvbuf('full',262144) end
    local timelineRow,latestLogic,latestLogicCPU,latestLogicPhases,latestFrameOverhead
    local postRenderCPU,postRenderWall
    local frameLogicTotal=0
    if timeline and lstg.AndroidBatchProfile then lstg.AndroidBatchProfile(true) end
    local function flushTimeline()
        if not timelineRow then return end
        local d,v,ms,p95,p99,n=lstg.AndroidDrawStats()
        timelineRow.draws,timelineRow.vertices,timelineRow.submit_ms,timelineRow.submit_frames=d,v,ms,n
        timeline:write(Serialize(timelineRow),'\n');timelineRow=nil
    end
    local keys={};local draw=RogueTen.draw;local stacks={};local sampler;local samplingPaused=false
    if config.challenge then
        local apply=GameDrops.apply
        GameDrops.apply=function(slot,option)
            local row=assert(lstg.var.upgrades.active)
            assert(row.picks[slot]==2 and row.options[2]==option,'挑战巡检没有接触中间强化')
            apply(slot,option)
            if current then
                current.upgrades=current.upgrades or {}
                current.upgrades[#current.upgrades+1]={age=age,choice=2,option=option,power=GameDrops.power(player)}
            end
        end
    end
    local pending={};local buckets={};local serial=0;local previousFrameAt
    local frameWall,lastStallDump=clock(),0
    local lastProgressAt=clock()
    local function event(value)
        lastProgressAt=clock()
        value.tag=config.tag
        local f=assert(io.open('User/card-sweep-events.jsonl','ab'));f:write(Serialize(value),'\n');f:close()
        write('User/card-sweep-progress.json',{tag=config.tag,index=index,total=#entries,phase=phase,
            card=entry and entry.data,age=age,steps=steps,elapsed_s=clock()-startedAt,complete=done})
    end
    local function wrap(key)
        local fn=_G[key];if not fn then return end
        local function finish(at,cpu,...)
            local ms=(clock()-at)*1000;buckets[key]=(buckets[key] or 0)+ms
            local ck=key..'.thread_cpu';buckets[ck]=(buckets[ck] or 0)+(cpuClock()-cpu)*1000
            return ...
        end
        _G[key]=function(...) return finish(clock(),cpuClock(),fn(...)) end
    end
    for _,key in ipairs({'ObjFrame','UpdateXY','BoundCheck','CollisionCheck','AfterFrame','ObjRender'}) do wrap(key) end
    if timeline then
        -- 只在正常速度详测启用细分计时；不包装逐弹入口。
        for _,key in ipairs({'begin','shots','secondary','finish'}) do
            local fn=OriginalCollision[key]
            OriginalCollision[key]=function(...)
                local at=clock();fn(...)
                local name='collision.'..key;buckets[name]=(buckets[name] or 0)+(clock()-at)*1000
            end
        end
        local active={}
        AndroidProfiler={
            begin=function(name)
                local row=active[name]
                if not row then row={depth=0};active[name]=row end
                if row.depth==0 then row.at=clock() end
                row.depth=row.depth+1
            end,
            finish=function(name)
                local row=assert(active[name]);row.depth=row.depth-1
                assert(row.depth>=0,'巡检计时未配对：'..name)
                if row.depth==0 then buckets[name]=(buckets[name] or 0)+(clock()-row.at)*1000 end
            end,
        }
    end
    if config.sampling==true then
        local ok,p=pcall(require,'jit.profile')
        if ok then
            sampler=p
            local cb=function(thread,n,state)
                local now=clock()
                if current and now-frameWall>3 and now-lastStallDump>3 then
                    lastStallDump=now
                    local out=assert(io.open('User/card-sweep-events.jsonl','ab'))
                    out:write(Serialize({event='stall_stack',tag=config.tag,position=index,card=entry.data.id,age=age,
                        display_call_s=now-frameWall,stack=p.dumpstack(thread,'pl;',20)}),'\n');out:close()
                end
                if not current or samplingPaused then return end
                local key=state..' '..p.dumpstack(thread,'pl;',5)
                stacks[key]=(stacks[key] or 0)+n
            end
            jit.off(cb,true)
            -- 行采样会在更多位置插入IR_PROF并刷新JIT代码，只在明确定位时启用。
            p.start(config.sampling_mode=='function' and 'fi20' or 'li20',cb)
        end
    end
    local function selectedInput(key) return keys[key]==true end
    GetKeyState,lstg.GetKeyState=selectedInput,selectedInput
    GetLastKey,lstg.GetLastKey=function() return 0 end,function() return 0 end
    FocusLoseFunc,FocusGainFunc=function() end,function() end
    ext.Debugging=function() end
    local function counts()
        samplingPaused=true
        local out={objects=0,groups={},lua_kb=collectgarbage('count')}
        if config.text_profile and lstg.AndroidTextProfile then
            local lookup,setup,glyph,calls=lstg.AndroidTextProfile(true)
            out.text_time={lookup_ms=lookup*1000,setup_ms=setup*1000,glyph_ms=glyph*1000,calls=calls}
            if current then
                for k,v in pairs(out.text_time) do current.text_time[k]=current.text_time[k]+v end
            end
        end
        if lstg.AndroidTextLayoutStats then
            local requests,rebuilds=lstg.AndroidTextLayoutStats(true)
            out.text_layout={requests=requests,rebuilds=rebuilds}
            if current then
                current.text_layout.requests=current.text_layout.requests+requests
                current.text_layout.rebuilds=current.text_layout.rebuilds+rebuilds
            end
        end
        if lstg.AndroidUniformStats then
            local stats=lstg.AndroidUniformStats(true);out.uniforms=stats
            if current then
                local total=current.uniforms
                for _,key in ipairs({'lookups','hits','created','own_uploads'}) do total[key]=total[key]+stats[key] end
                for _,key in ipairs({'peak_entries','peak_bytes'}) do total[key]=math.max(total[key],stats[key]) end
            end
        end
        if lstg.AndroidInputAssemblerStats then
            local hits,created,peak=lstg.AndroidInputAssemblerStats(true)
            out.input_assemblers={hits=hits,created=created,peak=peak}
            if current then
                local total=current.input_assemblers
                total.hits=total.hits+hits;total.created=total.created+created;total.peak=math.max(total.peak,peak)
            end
        end
        out.bomb_killers=0
        local activeRun=lstg.var.rogue_run
        local source=activeRun and activeRun.encounter and activeRun.encounter.source or entry and entry.data.source
        local summer=source=='TH40' and _editor_class.TH40.native
        local snow=source=='TH38' and TH38 and TH38.runtime
        local tracked
        if summer then
            tracked={};out.orphan_lasers=0;out.source_lasers=0;out.stale_indestructible=0
            for run in pairs(summer.runs) do for _,o in ipairs(run.bullets) do if IsValid(o) then tracked[o]=true end end end
        elseif snow then
            tracked=snow.objects;out.orphan_lasers=0;out.source_lasers=0
        end
        for group=0,15 do
            local n=0
            for _,o in ObjList(group) do
                n=n+1;if o.class==bomb_bullet_killer then out.bomb_killers=out.bomb_killers+1 end
                if tracked and group==GROUP.LASER then
                    local key=tracked[o] and 'source_lasers' or 'orphan_lasers';out[key]=out[key]+1
                end
                if summer and group==GROUP.INDES and o.mode=='bullet' and o.invincible==false then
                    out.stale_indestructible=out.stale_indestructible+1
                end
            end
            out.groups[tostring(group)]=n;out.objects=out.objects+n
        end
        local status=io.open('/proc/self/status','rb')
        if status then local text=status:read('*a');status:close();out.rss_kb=tonumber(text:match('VmRSS:%s*(%d+)')) end
        local b=_boss and IsValid(_boss) and _boss
        out.hp=b and b.hp;out.boss_timer=b and b.timer;out.t3=b and b.t3
        local d=GameDrops and GameDrops.bombState(player);out.bombs=d
        local run=lstg.var.rogue_run
        out.run_card=run and run.encounter and run.encounter.cardId
        out.completed=run and run.completed
        out.power=IsValid(player) and GameDrops.power(player) or nil
        out.hp_factor=GameHPScale and GameHPScale.factor()
        if run and run.mode=='affixed' then
            out.extra_lives=run.extra_lives
            local a=run.affixes
            if a then out.affixes={rows={unpack(a.rows)},age=a.age,active=a.active,calamity=a.calamity,
                bullet=RogueAffixes.bulletRate,player=RogueAffixes.playerRate,power=RogueAffixes.powerRate,hp=RogueAffixes.hpRate,
                gravity=RogueAffixes.gravityRate,focus=RogueAffixes.focus,reverse=RogueAffixes.reverse,bomb_seal=RogueAffixes.bomb_seal,
                barrier=a.barrier and {l=a.barrier.l,r=a.barrier.r,b=a.barrier.b,t=a.barrier.t},clock=run.affix_time} end
        end
        if lstg.AndroidDrawCounts then out.draws,out.vertices=lstg.AndroidDrawCounts() end
        if lstg.AndroidBatchProfile then out.sprite_batches=lstg.AndroidBatchProfile(config.timeline==true) end
        -- counts按120帧取样；900帧条件会漏掉1500等密集阶段，逐窗口保留轨迹证据。
        if config.checksum and age%120==0 then
            local rows={}
            for _,group in ipairs({1,2,3,4,5,7,10,12}) do for _,o in ObjList(group) do
                rows[#rows+1]=('%d,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%.9g,%d,%s,%.9g'):format(
                    group,o.x,o.y,o.vx,o.vy,o.rot,o.a,o.b,o.timer,tostring(o.colli),type(o.hp)=='number' and o.hp or 0)
            end end
            table.sort(rows);out.state_sha256=SaveCodec.sha256(table.concat(rows,'\n'))
        end
        samplingPaused=false
        return out
    end
    local function resourceCounts()
        local out={global={},stage={},global_total=0,stage_total=0}
        for kind=1,9 do
            local global,stage=lstg.EnumRes(kind)
            local a,b=#(global or {}),#(stage or {})
            out.global[tostring(kind)],out.stage[tostring(kind)]=a,b
            out.global_total,out.stage_total=out.global_total+a,out.stage_total+b
        end
        return out
    end
    local function complete(status,trace)
        if not current then return end
        if timeline then timeline:flush() end
        current.status=status;current.trace=trace;current.logic_frames=age;current.elapsed_s=clock()-current.started_s
        current.started_s=nil;current.metrics={}
        for k,v in pairs(current.stats) do current.metrics[k]=summary(v) end;current.stats=nil
        local top={};for k,n in pairs(stacks) do top[#top+1]={stack=k,samples=n} end
        table.sort(top,function(a,b) return a.samples>b.samples end);while #top>35 do top[#top]=nil end
        current.stacks=top;current.final_counts=counts()
        if timeline then current.final_resources=resourceCounts() end
        if lstg.AndroidJitMcodeStats then current.jit_mcode=lstg.AndroidJitMcodeStats() end
        event({event='result',result=current});current=nil;phase='return'
        ext.pop_pause_menu=false;ext.pause_menu:init()
        stage.group.ReturnToTitle(false,0)
    end
    local function start()
        index=index+1;entry=entries[index]
        if not entry or index>(config.stop or #entries) then
            done=true;phase='done';event({event='complete',total=#entries,index=index-1});return
        end
        age,seen,stacks=0,false,{};serial=serial+1
        caseSeed=(config.seed or 20261130)+entry.data.ordinal
        if config.challenge and config.challenge_card then
            local found=false
            for seed=caseSeed,caseSeed+10000 do
                -- 正式stage.Set在ext_replay.lua中把os.time转换为这个录像种子。
                local routeSeed=((seed%65536)*877)%65536
                for _,card in ipairs(RogueTen.drawStages(routeSeed,filters)) do
                    if card.cardId==config.challenge_card then caseSeed=seed;found=true;break end
                end
                if found then break end
            end
            assert(found,'正式挑战路线种子搜索未找到目标卡')
        end
        if config.challenge_calamities then
            local found=false
            for candidate=caseSeed,caseSeed+1000 do
                local routeSeed=((candidate%65536)*877)%65536
                local kinds={}
                for i=30,38 do for _,id in ipairs(RogueAffixes.draw(routeSeed,i,6)) do kinds[id]=true end end
                if kinds.slippery and kinds.immortal then caseSeed=candidate;found=true;break end
            end
            assert(found,'未找到同时包含两种灾厄的正式路线种子')
        end
        current={position=index,card=entry.data,probe_version=2,probe_sha256=probeHash,
            started_s=clock(),stats={},windows={},bombs={},accelerated_steps=0,normal_steps=0}
        current.speed=config.speed or 12
        current.sampling_mode=config.sampling==true and (config.sampling_mode or 'line') or 'off'
        current.normal_window_policy={regular=config.normal_frames or 36,bomb=config.normal_bomb_frames or 18,entry=config.normal_entry_frames or 24}
        current.invulnerability=(config.invulnerability~='protect' or entry.data.id==3440) and 'cheat' or 'protect'
        current.fast_nil=propertyPointer~=nil and config.fast_nil~=false
        current.base_apk_sha256=config.base_apk_sha256
        current.game_patch_sha256=config.game_patch_sha256
        current.seed=caseSeed
        local optimized=not config.optimization_sequence or config.optimization_sequence[index]~='off'
        local queries=_editor_class.TH41 and _editor_class.TH41.markerQueries
        if config.require_optimized_runtime then assert(queries and queries.setEnabled and rawNative.AndroidIndexedObjList,'诊断包缺少优化入口') end
        if queries then queries.setEnabled(optimized) end
        local nativeIteration=config.native_iteration=='on' or config.native_iteration~='off' and optimized
        if rawNative.AndroidIndexedObjList then rawNative.AndroidIndexedObjList(nativeIteration) end
        local fastList=config.fast_obj_list=='on' or config.fast_obj_list~='off' and optimized
        local batchRemoval=config.batch_removal=='on' or config.batch_removal~='off' and optimized
        if lstg.AndroidFastObjList then lstg.AndroidFastObjList(fastList) end
        local summer=_editor_class.TH40 and _editor_class.TH40.native
        if config.require_optimized_runtime then
            assert(lstg.AndroidFastObjList and summer and summer.useBatchRemoval~=nil,'诊断包缺少本轮FFI遍历/夏夜祭清理入口')
        end
        if summer then summer.useBatchRemoval=batchRemoval end
        local sweep=TH39 and TH39.runtime
        if sweep and sweep.sweepBoundsVersion then sweep.useSweepBounds=optimized end
        current.performance_optimizations={marker_index=queries and optimized or false,
            native_iteration=rawNative.AndroidIndexedObjList and nativeIteration or false,
            sweep_bounds=sweep and sweep.sweepBoundsVersion and optimized or false,
            fast_obj_list=lstg.AndroidFastObjList and fastList or false,batch_removal=summer and batchRemoval or false}
        current.native_submit={frames=0,total_ms=0,maximum_window_p95_ms=0,maximum_window_p99_ms=0}
        local ia=config.input_assembler or {'on'}
        local reuseIA=(ia[index] or ia[1])=='on'
        if config.require_optimized_runtime then assert(lstg.AndroidReuseInputAssemblers,'诊断包缺少输入装配器复用入口') end
        if lstg.AndroidReuseInputAssemblers then
            lstg.AndroidReuseInputAssemblers(reuseIA);lstg.AndroidInputAssemblerStats(true)
        end
        current.performance_optimizations.input_assembler=reuseIA
        current.input_assemblers={hits=0,created=0,peak=0}
        local sharing=config.shared_uniforms or {'on'}
        local shareUniforms=(sharing[index] or sharing[1])=='on'
        if config.require_optimized_runtime then assert(lstg.AndroidSharedUniforms,'诊断包缺少UBO快照共享入口') end
        if lstg.AndroidSharedUniforms then
            lstg.AndroidSharedUniforms(shareUniforms);lstg.AndroidUniformStats(true)
        end
        current.performance_optimizations.shared_uniforms=shareUniforms
        current.uniforms={lookups=0,hits=0,created=0,own_uploads=0,peak_entries=0,peak_bytes=0}
        local textLayout=config.stable_text_layout or {'on'}
        local stableText=(textLayout[index] or textLayout[1])=='on'
        if lstg.AndroidStableTextLayout then
            lstg.AndroidStableTextLayout(stableText);lstg.AndroidTextLayoutStats(true)
        elseif config.stable_text_layout then error('诊断包缺少文字对齐同步入口') end
        current.performance_optimizations.stable_text_layout=stableText
        current.text_layout={requests=0,rebuilds=0}
        current.text_time={lookup_ms=0,setup_ms=0,glyph_ms=0,calls=0}
        if lstg.AndroidTextProfile then lstg.AndroidTextProfile(config.text_profile==true) end
        if timeline then current.initial_resources=resourceCounts() end
        lstg.AndroidDrawStats()
        local marisa=config.player=='marisa'
        lstg.var.player_name,lstg.var.rep_player=marisa and 'marisa_player' or 'reimu_player',marisa and 'Marisa' or 'Reimu'
        lstg.var.current_system='';lstg.var.timeslow=1
        local useRogue=config.challenge or entry.random and config.entry~='practice'
        if config.challenge then
            RogueTen.draw=draw
            assert(RogueTen.start(config.challenge_variant or 'staged',filters))
        elseif useRogue then
            RogueTen.draw=function() return {entry.random} end
            assert(RogueTen.start('single',filters))
        else
            RogueTen.draw=draw
            lstg.var.sc_group={entry.data.level,entry.data.index}
            assert(stage.group.PracticeStart('Spell Practice@Spell Practice',true,'project:reimu_player')~=false)
        end
        current.entry_mode=config.challenge and RogueTen.modes[config.challenge_variant or 'staged'].battle or useRogue and 'RogueTen@RogueTen' or 'Spell Practice@Spell Practice'
        phase='battle';event({event='begin',card=entry.data,entry_mode=current.entry_mode})
    end
    local function take(name,value)
        if not current then return end
        local key=name..'.'..displayMode
        local s=current.stats[key];if not s then s=stat();current.stats[key]=s end;add(s,value)
    end
    local function step()
        steps=steps+1;keys={}
        local scene=stage.current_stage
        if AndroidFocus then AndroidFocus=function() end end
        if AndroidInput then AndroidInput.keys={};AndroidInput.toggles={} end
        if current and scene and scene.stage_name==current.entry_mode then
            age=age+1
            if config.challenge and not current.challenge_plan then
                local run=assert(lstg.var.rogue_run)
                current.route_seed,current.route_filters=run.seed,run.filters
                current.challenge_plan={}
                local targetFound=not config.challenge_card
                for i,card in ipairs(run.cards) do
                    current.challenge_plan[i]={id=card.cardId,source=card.source,stage=card.stage,spell=card.spell}
                    if card.cardId==config.challenge_card then targetFound=true end
                end
                assert(targetFound,'正式挑战抽卡与诊断种子搜索不一致')
            end
            if IsValid(player) then
                cheat=current.invulnerability=='cheat'
                lstg.var.cheat=cheat -- 正式stage.group.frame每帧从此处恢复调试开关。
                if not cheat then player.protect=600 end
                if config.challenge then
                    local run=lstg.var.rogue_run
                    local state=lstg.var.upgrades
                    local reward=state and state.active
                    if reward and not reward.picks[1] then player.x=0;player.y=GameDrops.rowY(reward)
                    elseif not (run and run.mode=='affixed' and (RogueAffixes.slippery or config.affix_scenarios
                        and (RogueAffixes.reverse or RogueAffixes.gravityRate~=0))) then player.x,player.y=0,-176 end
                end
                keys[setting.keys.right]=nil
                if current.slip_start and RogueAffixes.slippery then
                    local elapsed=age-current.slip_start
                    keys[setting.keys.right]=elapsed>=60 and elapsed<90 or nil
                end
                if config.affix_scenarios and RogueAffixes.reverse=='x' and current.motion_start then
                    local elapsed=age-current.motion_start;keys[setting.keys.right]=elapsed>=60 and elapsed<90 or nil
                end
                if config.affix_scenarios then
                    local run=lstg.var.rogue_run
                    if run.current>=2 and run.affixes and (run.affixes.combatAge or 0)>180 then player.x,player.y=0,-176 end
                end
                keys[setting.keys.shoot]=config.shoot~=false
                keys[setting.keys.slow]=age%480<240
                -- 库存、恢复和释放条件沿用实际系统，不注入雷。
                local run=lstg.var.rogue_run
                local bombAttempt=config.affix_scenarios and run.current==2 and run.affixes and run.affixes.combatAge==90
                if bombAttempt or not config.affix_scenarios and age%(config.bomb_interval or 900)==0 then
                    local before=GameDrops.bombState(player)
                    local fired=GameDrops.bombInput(player,{spell=true},{spell=false})
                    if fired then current.last_bomb_age=age end
                    current.bombs[#current.bombs+1]={age=age,before=before,fired=fired}
                end
            end
            local b=_boss and IsValid(_boss) and _boss
            if b and b.current_card then seen=true end
            if age>(config.watchdog_frames or (config.challenge and 60*3600 or 60*600)) then complete('watchdog','超过诊断逻辑时限，未按固定帧数强杀');return end
            if current.entry_mode=='RogueTen@RogueTen' or current.entry_mode=='RogueTwo@RogueTwo' or current.entry_mode=='RogueAffixed@RogueAffixed' then
                local run=lstg.var.rogue_run
                if run and run.completed>=(config.challenge and (config.challenge_limit or 38) or 1) then complete('completed');return end
            elseif seen and (ext.pop_pause_menu or not ext.pause_menu:IsKilled())
                and not (_boss and IsValid(_boss)) then complete('completed');return end
        end
        local at,cpu=clock(),cpuClock();buckets={};local quit=frame();local ms=(clock()-at)*1000
        latestLogic,latestLogicCPU=ms,(cpuClock()-cpu)*1000
        frameLogicTotal=frameLogicTotal+ms
        latestLogicPhases=buckets
        take('logic.thread_cpu',latestLogicCPU)
        take('logic',ms);for k,v in pairs(buckets) do take(k,v) end
        if current then
            local run=lstg.var.rogue_run
            if run and run.mode=='affixed' and run.affixes and run.affixes.active and current.last_affix~=run.current then
                current.last_affix=run.current;current.affix_history=current.affix_history or {}
                current.affix_history[#current.affix_history+1]={index=run.current,age=age,rows={unpack(run.affixes.rows)},
                    calamity=run.affixes.calamity,state=counts()}
                current.slip_start=RogueAffixes.slippery and age or nil
                current.motion_start=age
            end
            if config.affix_scenarios and run and run.affixes and run.affixes.active then
                local t=run.affixes.combatAge
                if t==20 or t==40 or t==90 or t==100 or t==110 then
                    current.motion_trace=current.motion_trace or {}
                    current.motion_trace[#current.motion_trace+1]={index=run.current,t=t,x=player.x,y=player.y,slow=player.slow,
                        misses=lstg.var.dead,penalty=run.affix_life_penalty,bombs={GameDrops.bombState(player)}}
                end
                if config.affix_revisions and run.current==2 and t==90 then
                    -- 私有场景显式触发一次完整决死窗口，封雷后应提交lv4的五残消耗。
                    player.death=98;player.__deathbomb_pending=true
                end
                if t==180 then
                    if not plus.DirectoryExists('snapshot')then plus.CreateDirectory('snapshot')end
                    Snapshot('snapshot/affix-effect-'..run.current..'.png')
                end
            end
            if run and run.mode=='affixed' and run.affixes and not run.affixes.active then
                local a=run.affixes
                if config.affix_scenarios and (run.current==1 or run.current==3)
                    and (a.age==40 or a.age==80 or a.age==141 or a.age==162 or a.age==270 or a.age==306)then
                    if not plus.DirectoryExists('snapshot')then plus.CreateDirectory('snapshot')end
                    Snapshot(('snapshot/tag-%d-%d.png'):format(run.current,a.age))
                end
                if a.age==(#a.rows-1)*30+60 then
                    local kind=a.calamity and 'calamity' or #a.rows>1 and 'negative' or 'positive'
                    current.affix_snapshots=current.affix_snapshots or {}
                    if not current.affix_snapshots[kind] then
                        current.affix_snapshots[kind]=true
                        if not plus.DirectoryExists('snapshot') then plus.CreateDirectory('snapshot') end
                        Snapshot('snapshot/affixes-'..kind..'.png')
                    end
                end
            end
            if current.slip_start then
                local elapsed=age-current.slip_start
                if elapsed==90 or elapsed==100 or elapsed==110 then
                    current.slip_trace=current.slip_trace or {}
                    current.slip_trace[#current.slip_trace+1]={index=run.current,elapsed=elapsed,x=player.x,y=player.y}
                end
            end
            if timeline and config.challenge and run and run.current and run.encounter and not run.preparing and current.last_resource_card~=run.current then
                current.last_resource_card=run.current
                current.resource_history=current.resource_history or {}
                current.resource_history[#current.resource_history+1]={age=age,index=run.current,
                    card=run.encounter and run.encounter.cardId,resources=resourceCounts(),state=counts()}
            end
            local combat=seen and not (run and run.preparing)
            take(combat and 'logic.combat' or 'logic.entry',ms)
            if combat then take(current.last_bomb_age and age-current.last_bomb_age<360 and 'logic.bomb' or 'logic.no_bomb',ms) end
        end
        if current then
            current[displayMode=='normal' and 'normal_steps' or 'accelerated_steps']=current[displayMode=='normal' and 'normal_steps' or 'accelerated_steps']+1
            if age>0 and age%120==0 then
                local row=counts();row.age=age;row.logic_ms=ms;row.mode=displayMode
                local draws,vertices,submit,p95,p99,n=lstg.AndroidDrawStats()
                row.draws,row.vertices=draws,vertices
                row.submit_ms,row.submit_p95_ms,row.submit_p99_ms,row.submit_frames=submit,p95,p99,n
                local g=current.native_submit
                g.frames=g.frames+n;g.total_ms=g.total_ms+submit*n
                g.maximum_window_p95_ms=math.max(g.maximum_window_p95_ms,p95)
                g.maximum_window_p99_ms=math.max(g.maximum_window_p99_ms,p99)
                current.windows[#current.windows+1]=row
                -- 常速详测可能遇到几百毫秒慢帧，增加心跳频率，避免把仍在推进的场景误判为卡死。
                if config.timeline or #current.windows%5==0 then event({event='progress',card=entry.data.id,age=age,objects=row.objects,logic_ms=ms}) end
            end
            -- 极慢路径可能120帧需数分钟，实际仍有推进；墙钟心跳不能依赖采样帧数。
            if clock()-lastProgressAt>5 then event({event='heartbeat',card=entry.data.id,age=age,logic_ms=ms}) end
        end
        scene=stage.current_stage
        if current and scene and scene.stage_name~=current.entry_mode then
            local run=lstg.var.rogue_run
            if run and run.finished and not run.won then
                complete('unexpected_gameover','诊断路线进入失败结算：'..tostring(scene.stage_name));return false
            end
        end
        if scene and scene.stage_name=='menu' and scene.timer>=20 and (phase=='menu' or phase=='return') then start() end
        return quit
    end
    local function normalAge()
        local run=lstg.var.rogue_run
        if config.challenge_variant=='affixed' and run and run.affixes and not run.affixes.active then return true end
        return not current or config.speed==1 or age<(config.normal_entry_frames or 24)
            or (age+450)%900<(config.normal_frames or 36) or age%900<(config.normal_bomb_frames or 18)
    end
    FrameFunc=function()
        local frameStarted=clock();frameWall=frameStarted;frameLogicTotal=0
        if timelineRow and postRenderCPU then
            timelineRow.post_render_cpu_ms=(cpuClock()-postRenderCPU)*1000
            timelineRow.post_render_wall_ms=(frameStarted-postRenderWall)*1000
        end
        if timeline then flushTimeline() end
        if done then if timeline then timeline:close();timeline=nil end;return true end
        -- 常规窗口与900帧扔雷周期错开，另保留18帧雷窗，防止所有正常速度样本都采到雷。
        displayMode=normalAge() and 'normal' or 'accelerated'
        local count=displayMode=='normal' and 1 or config.speed or 12
        local ok,result=xpcall(function()
            for _=1,count do
                if step() or done then return true end
                if displayMode=='accelerated' and normalAge() then break end
            end
            return false
        end,debug.traceback)
        if not ok then
            if current then complete('error',result) else event({event='fatal',trace=result});done=true end
        end
        if done and timeline then flushTimeline();timeline:close();timeline=nil end
        latestFrameOverhead=math.max(0,(clock()-frameStarted)*1000-frameLogicTotal)
        return done or result
    end
    RenderFunc=function()
        if done then return end
        local at,cpu=clock(),cpuClock();buckets={}
        local ok,err=xpcall(render,debug.traceback)
        local now=clock();take('render',1000*(now-at))
        local renderCPU=(cpuClock()-cpu)*1000
        take('render.thread_cpu',renderCPU)
        if timeline and current then
            local run=lstg.var.rogue_run
            local boss=_boss and IsValid(_boss) and _boss
            local bomb=IsValid(player) and player._original_bomb
            timelineRow={position=index,card=entry.data.id,age=age,mode=displayMode,
                logic_ms=latestLogic,logic_cpu_ms=latestLogicCPU,render_ms=1000*(now-at),render_cpu_ms=renderCPU,
                logic_phases=latestLogicPhases,render_phases=buckets,
                probe_and_input_overhead_ms=latestFrameOverhead,
                interval_ms=previousFrameAt and (now-previousFrameAt)*1000,
                bomb_age=current.last_bomb_age and age-current.last_bomb_age,wall_s=now-startedAt,
                run_card=run and run.encounter and run.encounter.cardId,run_index=run and run.current,completed=run and run.completed,
                power=IsValid(player) and GameDrops.power(player) or nil,
                preparing=run and run.preparing==true,combat=seen and not (run and run.preparing),
                boss_hp=boss and boss.hp,boss_timer=boss and boss.timer,
                bomb_active=bomb and IsValid(bomb) and bomb.colli~=false or false}
        end
        if current and seen then take(current.last_bomb_age and age-current.last_bomb_age<360 and 'render.bomb' or 'render.no_bomb',1000*(now-at)) end
        if previousFrameAt and pending.previousMode==displayMode then take('display_interval',1000*(now-previousFrameAt)) end
        previousFrameAt=now;pending.previousMode=displayMode
        for k,v in pairs(buckets) do take(k,v) end
        if not ok then if current then complete('render_error',err) else event({event='fatal',trace=err});done=true end end
        if timelineRow then postRenderCPU,postRenderWall=cpuClock(),clock() end
    end
    write('User/card-sweep-progress.json',{tag=config.tag,total=#entries,index=index,phase=phase})
    event({event='ready',total=#entries,version=ui.version,gpu=lstg.AndroidRendererInfo(),configuration=config,
        probe_version=2,probe_sha256=probeHash,normal_windows={regular=config.normal_frames or 36,bomb=config.normal_bomb_frames or 18,entry=config.normal_entry_frames or 24}})
end
function T.install(mode)
    local frame=FrameFunc
    FrameFunc=function()
        local quit=frame()
        local scene=stage.current_stage
        if scene and scene.stage_name=='menu' and scene.timer>=45 then
            FrameFunc=frame;T.start(mode)
        end
        return quit
    end
end
return T
