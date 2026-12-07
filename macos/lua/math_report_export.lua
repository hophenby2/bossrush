-- 数学报告的只读观测：正式单卡练习，固定站位，不射击，不让受击消弹干扰点集。
-- 只在显式 math-report 模式运行；User/ 必须由宿主隔离到临时目录。
local T={}
function T.install()
    local cases={
        {key='alice',level=32,id=4437,first=660,last=1030,step=10,station={0,-176}},
        {key='hina',level=33,id=3646,first=180,last=500,step=10,station={0,-176}},
        {key='vampire',level=30,id=3808,first=280,last=550,step=10,station={0,-176}},
        {key='apollo',level=29,id=417,first=420,last=630,step=10,station={-88,-185}},
        {key='rising',level=29,id=419,first=600,last=1040,step=10,station={84,-176}},
        {key='water',level=39,id=70604,first=440,last=710,step=10,station={0,-176}},
    }
    local only=os.getenv('BOSSRUSH_MATH_CASE')
    if only then
        local selected={}
        for _,spec in ipairs(cases)do if spec.key==only then selected[1]=spec end end
        assert(#selected==1,'未知数学报告案例：'..only)
        cases=selected
    end
    local seed=138417
    local report={schema='bullet-math-runtime-v2',seed=seed,platform='macOS Metal / LuaJIT 5.1',images={},
        coordinates='游戏坐标，x向右，y向上；场地[-192,192]×[-224,224]',
        velocity='相邻两次逻辑帧结束时的实测位置差；首帧没有位移样本',
        observation='固定自机位置、不射击、关闭自机碰撞；弹体自身判定开关保留',
        columns={'id','birth','x','y','dx','dy','a','b','rot','rect','colli','kind','color','awake'},cases={}}
    local frame=FrameFunc
    local current,index,boss,start,age,originalInit,card,serial,previous,emitterObjects
    local imageKeys={}
    local function image_id(path,x,y,w,h)
        local key=table.concat({path,x,y,w,h},':')
        if not imageKeys[key] then
            report.images[#report.images+1]={path=path,rect={x,y,w,h}}
            imageKeys[key]=#report.images
        end
        return imageKeys[key]
    end
    local function visual(o)
        local v=o._native_anm
        if v then
            if not v.visible or not v.sprite then return false end
            local s=assert(v.data.sprites[v.sprite])
            local game=v.data.game
            local direction=bullet.GetRenderRotation(o)+(game==6 and 90 or -90)
            local rot=v.follow and direction or (game==6 and 1 or -1)*v.rotation[3]*180/math.pi
            local sx,sy=o.hscale*v.scale[1]*math.cos(v.rotation[2]),o.vscale*v.scale[2]*math.cos(v.rotation[1])
            local x,y=o.x+v.position[1],o.y-v.position[2]
            if v.anchor==1 then x=x+s[4]*sx/2;y=y-s[5]*sy/2 end
            if v.anchor_x==1 then x=x+s[4]*sx/2 elseif v.anchor_x==2 then x=x-s[4]*sx/2 end
            if v.anchor_y==1 then y=y-s[5]*sy/2 elseif v.anchor_y==2 then y=y+s[5]*sy/2 end
            local alpha=(v.secondary and v.alpha2[1] or v.alpha[1])*(o._a or 255)/255
            local color=v.secondary and v.color2 or v.color
            return {image_id(s.path,s[2],s[3],s[4],s[5]),x,y,rot,sx,sy,alpha,color[1],color[2],color[3],o.layer,v.blend}
        end
        -- 祈华梦DefaultRenderFunc使用原高清切片与全局0.5缩放。
        local kind=type(o.style)=='table' and o.style[1]
        local slot=o.index or 1
        if kind=='ball_mid_c' then
            return {image_id('Resources/ports/theis/res/bullet/bullet_1024.png',234,36*(slot-1),50,36),
                o.x,o.y,o.rot,o.hscale*.5,o.vscale*.5,o._a or 255,o._r or 255,o._g or 255,o._b or 255,o.layer,o._blend or ''}
        elseif kind=='grain_b' then
            return {image_id('Resources/ports/theis/res/bullet/bullet_512_2.png',224,32*(slot-1),32,32),
                o.x,o.y,o.rot,o.hscale*.5,o.vscale*.5,o._a or 255,o._r or 255,o._g or 255,o._b or 255,o.layer,o._blend or ''}
        end
        error('报告未登记实际贴图：'..tostring(o.img))
    end
    SaveSpellCardData=function()end
    ext.Debugging=function()end
    GetLastKey=function()return KEY.NULL end
    GetMouseState=function()return false end
    GetInput=function()LoadSaveInputState({})end
    PlaySound=function()end;lstg.PlaySound=PlaySound
    local function prepare(n)
        index=n
        local spec=cases[n]
        local row
        for i,u in ipairs(_sc_pr_table[spec.level])do
            if u.sc_group[1].card.card_id==spec.id then row=i;card=u.sc_group[1].card;break end
        end
        assert(row,'报告缺少练习卡：'..spec.id)
        current={key=spec.key,id=spec.id,level=spec.level,name=card.name,station=spec.station,
            snapshots={},metrics={},first_bullet=false,births={},emitters={},emissions={}}
        report.cases[#report.cases+1]=current
        serial,previous,boss,start,age=0,setmetatable({},{__mode='k'}),nil,nil,0
        emitterObjects=setmetatable({},{__mode='k'})
        originalInit=card.init
        card.init=function(o,...)
            boss=o;start=stage.current_stage.timer
            ran:Seed(seed) -- 每个案例从同一明确种子开始；不强改任何随机结果。
            return originalInit(o,...)
        end
        lstg.var.player_name='reimu_player';lstg.var.rep_player='Reimu';lstg.var.sc_group={spec.level,row}
        stage.group.PracticeStart('Spell Practice@Spell Practice',true,'project:'..player_list[1][2])
        lstg.SystemLog('MATH_REPORT_START: '..spec.key)
    end
    local function sample()
        local rows,counts,visuals={},{},{}
        local total,active,near,closest=0,0,0,1e30
        local spec=cases[index]
        local emitters={}
        if spec.key=='hina' then
            for _,o in ObjList(GROUP.ENEMY)do
                local e=o.ecs
                if e and e.base.circle and math.abs(e.base.spd-.05236)<.00001 and (o.I0==2 or o.I0==6) then
                    local id=emitterObjects[o]
                    if not id then id=o.I0..':'..age;emitterObjects[o]=id end
                    local row={id=id,x=o.x,y=o.y,vx=e.vx,vy=-e.vy,phase=-e.base.ang,radius=e.base.r,
                        cx=e.off.x+e.base.vx,cy=224-e.off.y-e.base.vy,color=o.I0+1}
                    emitters[#emitters+1]=row
                end
            end
            if #emitters>0 then current.emitters[#current.emitters+1]={t=age,points=emitters} end
        end
        for _,group in ipairs({GROUP.ENEMY_BULLET,GROUP.INDES,GROUP.ENEMY_BULLET2})do
            for _,o in ObjList(group)do
                if (o.imgclass or type(o.style)=='table') and not o.hide then
                    local old=previous[o]
                    if not old then
                        serial=serial+1
                        local style=o.imgclass
                        local kind=o.th06_sprite or o.t10_type or style and style.native_type or type(o.style)=='table' and o.style[1] or 'unknown'
                        old={id=serial,birth=age,x=o.x,y=o.y,kind=kind,color=o._index or o.index or 0}
                        previous[o]=old
                        current.births[#current.births+1]={serial,age,o.x,o.y,kind,old.color}
                        if spec.key=='hina' and o.tb then
                            for _,e in ipairs(emitters)do if old.color==e.color then
                                current.emissions[tostring(serial)]={emitter=e.id,t=age,x=e.x,y=e.y,
                                    phase=e.phase,vx=o.tb.vx,vy=-o.tb.vy}
                            end end
                        end
                        if not current.first_bullet then current.first_bullet=age end
                    end
                    local dx,dy=o.x-old.x,o.y-old.y
                    local d2=(o.x-spec.station[1])^2+(o.y-spec.station[2])^2
                    local inside=o.x>=-192 and o.x<=192 and o.y>=-224 and o.y<=224
                    local live=GetAttr(o,'colli')
                    if inside then
                        total=total+1
                        if live then
                            active=active+1
                            closest=math.min(closest,math.sqrt(d2))
                            if d2<=32^2 then near=near+1 end
                        end
                    end
                    counts[tostring(old.kind)]=(counts[tostring(old.kind)] or 0)+1
                    if age>=spec.first and age%spec.step==0 then
                        rows[#rows+1]={old.id,old.birth,o.x,o.y,age>old.birth and dx or false,age>old.birth and dy or false,
                            o.a,o.b,o.rot,o.rect,live,old.kind,o._index or o.index or old.color,o.th06_awake or false}
                        visuals[tostring(old.id)]=visual(o)
                    end
                    old.x,old.y=o.x,o.y
                end
            end
        end
        current.metrics[#current.metrics+1]={age,total,active,near,closest<1e20 and closest or false}
        if age>=spec.first and age%spec.step==0 then
            current.snapshots[#current.snapshots+1]={t=age,points=rows,kinds=counts,visuals=visuals,
                boss=IsValid(boss) and {boss.x,boss.y} or false}
        end
    end
    function FrameFunc()
        AndroidFocus=function()end
        for _=1,8 do
            AndroidInput.keys={};AndroidInput.toggles={}
            if current and IsValid(player)then
                local pos=cases[index].station
                player.x,player.y,player.vx,player.vy=pos[1],pos[2],0,0
                player.protect=60000;player.colli=false;SetAttr(player,'colli',false)
            end
            local quit=frame()
            local scene=stage.current_stage
            if current and start and scene.stage_name=='Spell Practice@Spell Practice' then
                age=scene.timer-start
                sample()
                if age>=cases[index].last then
                    card.init=originalInit
                    lstg.SystemLog(('MATH_REPORT_DONE: %s bullets=%d'):format(current.key,serial))
                    current=nil;stage.group.ReturnToTitle(false,0)
                end
            elseif not current and scene.stage_name=='menu' and scene.timer>90 then
                if not index or index<#cases then prepare((index or 0)+1)
                else
                    local out=assert(io.open('User/math-report.json','wb'))
                    out:write(Serialize(report));out:close()
                    lstg.SystemLog(('MATH_REPORT: %d组实际坐标与逐帧位移已导出'):format(#report.cases))
                    return true
                end
            end
            if quit then return quit end
        end
    end
end
return T
