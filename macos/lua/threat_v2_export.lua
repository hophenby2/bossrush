-- V2全目录采样：只观测正式练习，不修改攻击；固定中央，无射击、无受击消弹。
local T={}
function T.install()
    local ffi=require('ffi')
    local P=dofile('mod/original_practice.lua')
    local level=tonumber(assert(os.getenv('BOSSRUSH_THREAT_LEVEL')))
    local seed=tonumber(os.getenv('BOSSRUSH_THREAT_SEED')) or 20260916
    local wanted={}
    for id in (os.getenv('BOSSRUSH_THREAT_CARDS') or ''):gmatch('%d+') do wanted[tonumber(id)]=true end
    local limit=1800
    local audit=os.getenv('BOSSRUSH_THREAT_AUDIT')=='1'
    local plan={}
    local function catalogue()
    for _,g in ipairs(P.stages) do if g.level~=31 and g.level==level then
        for _,r in ipairs(P.cards(g.level)) do
            local c=r.unit.sc_group[1].card
            if next(wanted)==nil or wanted[c.card_id] then
            plan[#plan+1]={key=g.level*100000+r.index,level=g.level,index=r.index,id=c.card_id,
                name=r.unit.CardName or c.name or '非符',work=g.title,role=r.role,chapter=r.chapter,
                spell=c.is_sc==true,duration=c.t3,parts=#r.unit.sc_group}
            end
        end
    end end
    assert(#plan>0,'V2目录为空')
    end
    local function json(path,value)
        local f=assert(io.open(path,'wb'));f:write(Serialize(value));f:close()
    end
    local frame,render=FrameFunc,RenderFunc
    local tick,index=0,0
    local current,start,card,oldInit,file,ids,serial,lastSample
    local buffer=ffi.new('float[?]',1000000)
    local finished={}
    SaveSpellCardData=function()end
    ext.Debugging=function()end
    GetLastKey=function()return KEY.NULL end
    GetMouseState=function()return false end
    GetInput=function()LoadSaveInputState({})end
    PlaySound=function()end;lstg.PlaySound=PlaySound
    local time=os.time
    os.time=function(value)if value then return time(value) end;return seed end
    local function prepare()
        if #plan==0 then catalogue();json('User/threat-manifest.json',plan) end
        index=index+1
        if not plan[index] then return false end
        local spec=plan[index]
        local done=io.open('User/'..spec.key..'.meta.tsv','rb')
        if done then done:close();return prepare() end
        current={spec=spec,records=0,unsupported=0,unknown=0,lasers=0,ended='window',audit={}}
        ids=setmetatable({},{__mode='k'});serial,lastSample,start=0,0,nil
        file=assert(io.open('User/'..spec.key..'.f32','wb'))
        card=_sc_pr_table[level][spec.index].sc_group[1].card;oldInit=card.init
        card.init=function(o,...)
            if not start then
                start=stage.current_stage.timer;ran:Seed(seed+spec.index*7919);math.randomseed(seed+spec.index*7919)
                lstg.var.th38_seed=seed+spec.index*7919
            end
            return oldInit(o,...)
        end
        lstg.var.player_name='reimu_player';lstg.var.rep_player='Reimu';lstg.var.sc_group={level,spec.index}
        stage.group.PracticeStart('Spell Practice@Spell Practice',true,'project:'..player_list[1][2])
        current.prepared=tick
        lstg.SystemLog('THREAT_V2_START '..spec.key..' '..spec.name)
        return true
    end
    local function finish(reason)
        local spec=current.spec
        file:close();card.init=oldInit
        local meta=assert(io.open('User/'..spec.key..'.meta.tsv','wb'))
        local name=spec.name:gsub('[\t\r\n]',' ')
        meta:write(('id\t%d\nindex\t%d\nname\t%s\nspell\t%s\nseconds\t%.3f\nsample\t2\nseed_base\t%d\nlast_frame\t%d\nrecords\t%d\nunknown_radius\t%d\nunsupported_geometry\t%d\nlaser_records\t%d\nended\t%s\n'):format(
            spec.id,spec.index,name,tostring(spec.spell),spec.duration/60,seed,lastSample,current.records,current.unknown,current.unsupported,current.lasers,reason))
        meta:close()
        if audit then json('User/'..spec.key..'.audit.json',current.audit) end
        finished[#finished+1]={key=spec.key,records=current.records,last_frame=lastSample,ended=reason,
            unknown=current.unknown,unsupported=current.unsupported}
        json('User/threat-progress.json',finished)
        lstg.SystemLog('THREAT_V2_DONE '..spec.key..' '..current.records..' '..reason)
        current=nil;file=nil;start=nil
        -- 自然结束会在同一帧弹出练习结算；诊断自动返回，不能留下暂停阻止切场景。
        ext.pause_menu.kill=true;ext.pop_pause_menu=nil;lstg.tmpvar.pause_menu_text=nil
        stage.group.ReturnToTitle(false,0)
    end
    local function sample(f)
        if f<2 or f%2~=0 or f<=lastSample then return end
        local n=0
        local function record(o,x,y,a,b,angle,kind)
            if not ids[o] then serial=serial+1;ids[o]=serial end
            assert(n*10+10<1000000,'V2单帧记录过多')
            local k=n*10
            buffer[k],buffer[k+1],buffer[k+2],buffer[k+3]=f,ids[o],x,y
            buffer[k+4],buffer[k+5],buffer[k+6],buffer[k+7]=a,b,angle,kind
            buffer[k+8],buffer[k+9]=o.group or GROUP.LASER,o._index or o.index or o.t10_color or 0
            n=n+1
        end
        local function straight(o)
            local length=(o.l1 or 0)+(o.l2 or 0)+(o.l3 or 0)
            local width=o.w or 0
            if not o.colli or (o.alpha or 1)<.999 or width<=0 or length<=0 then return end
            if o.t10_len then
                length=o.t10_len*.8;width=o.w0*.5
                if o.w0>=32 then width=o.w0-(o.w0+16)*(o.t10_wait and 1/3 or .5) end
            end
            local offset=o.t10_len and o.t10_len*.5 or length*.5
            local angle=o.rot or 0
            record(o,o.x+math.cos(math.rad(angle))*offset,o.y+math.sin(math.rad(angle))*offset,
                length*.5,width*.5,angle,1)
            current.lasers=current.lasers+1
        end
        for _,group in ipairs({GROUP.ENEMY_BULLET,GROUP.INDES,GROUP.ENEMY_BULLET2,GROUP.LASER}) do
            for _,o in ObjList(group) do
                if o.asl and o.asl.kind=='curve' then
                    local s=o.asl
                    if s.collision and s.alpha>=100 then
                        local r=s.width*(({[3]=.1,[4]=.03,[5]=.06})[s.laserStyle] or .05)*48
                        for i=1,#s.path,2 do local p=s.path[i]
                            if not p.dead then record(p,p.x,p.y,r,r,0,0) end
                        end
                    end
                elseif o.IsBentLaser then
                    if (o._colli~=false or o.colli) and (o.alpha or 1)>.999 then current.unsupported=current.unsupported+1 end
                elseif o.IsLaser or group==GROUP.LASER then
                    if o._native_laser_game then OriginalBulletVisual.laser_collision(o,straight)
                    elseif o.l1~=nil or o.l2~=nil then straight(o)
                    elseif o.colli then current.unsupported=current.unsupported+1 end
                elseif o.colli then
                    local a,b=o.a,o.b
                    if a and b and math.max(a,b)>0 then
                        -- 沿用旧V2的max(a,b)圆近似；矩形方角未覆盖，不按贴图大小推测。
                        local r=math.max(a,b)
                        record(o,o.x,o.y,r,r,o.rot or 0,0)
                    elseif o.imgclass or o.style or o.th43_bullet then
                        current.unknown=current.unknown+1
                        if audit then
                            local fn=o.class.init or o.class.frame
                            local info=type(fn)=='function' and debug.getinfo(fn,'S') or {}
                            local key=(info.source or '')..':'..(info.linedefined or 0)
                            if not current.audit[key] then
                                local fields={a=o.a,b=o.b,rect=o.rect,colli=o.colli,group=o.group,frame=f,x=o.x,y=o.y}
                                fields.engine_a,fields.engine_b,fields.engine_rect=GetAttr(o,'a'),GetAttr(o,'b'),GetAttr(o,'rect')
                                if type(o.style)=='table' then fields.declared_style={unpack(o.style,1,7)} end
                                if type(o.imgclass)=='table' then fields.style_init=debug.getinfo(o.imgclass.init or function()end,'S') end
                                for k,v in pairs(o) do if type(v)=='number' or type(v)=='string' or type(v)=='boolean' then fields[tostring(k)]=v end end
                                current.audit[key]=fields
                            end
                        end
                    end
                end
            end
        end
        file:write(ffi.string(buffer,n*40));current.records=current.records+n;lastSample=f
    end
    function FrameFunc()
        AndroidFocus=function()end
        for _=1,32 do
            tick=tick+1
            AndroidInput.keys={};AndroidInput.toggles={}
            if current and IsValid(player) then
                player.x,player.y,player.vx,player.vy=0,-176,0,0
                player.protect=60000;player.colli=false;SetAttr(player,'colli',false)
            end
            local ok,quit=pcall(frame)
            if not ok then
                if current then finish('error: '..tostring(quit):gsub('[\t\r\n]',' ')) end
                return true
            end
            local scene=stage.current_stage
            if current then
                if start then
                    local age=scene.timer-start
                    sample(age)
                    if age>=math.min(limit,current.spec.duration) then finish('window')
                    elseif scene.stage_name=='menu' or lstg.tmpvar.pause_menu_text then finish('ended') end
                elseif scene.stage_name=='Spell Practice@Spell Practice' and scene.timer>1800 then finish('init_timeout') end
            elseif scene.stage_name=='menu' and scene.timer>15 then
                if not prepare() then json('User/threat-complete.json',{done=true,count=#plan});return true end
            end
            if quit then return true end
        end
    end
    function RenderFunc()
        -- 资源预载的完成通知在绘制回调；不能在加载期间跳过它。
        if not current or (ui.ResourceLoading and ui.ResourceLoading.state)
            or (RogueEncounter and RogueEncounter.preloading()) then return render() end
    end
end
return T
