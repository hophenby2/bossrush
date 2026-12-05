-- 随机模式的阶段提示与卡名共用屏幕坐标，不受世界相机和竖屏场地裁切影响。
local T={STAGE_IN=6,STAGE_HOLD=18,STAGE_OUT=48,NAME_IN=6,NAME_HOLD=24,NAME_MOVE=30}
T.STAGE_DURATION=T.STAGE_IN+T.STAGE_HOLD+T.STAGE_OUT
T.NAME_DURATION=T.NAME_IN+T.NAME_HOLD+T.NAME_MOVE
local Names=dofile('THlib/enemy/boss_names.lua')
local function clamp(v) return math.max(0,math.min(1,v)) end
local function units(text)
    local n=0
    for char in text:gmatch('[%z\1-\127\194-\244][\128-\191]*') do n=n+(#char>1 and 1 or .5) end
    return n
end
local function textWidth(text,font)
    font=font or 'title'
    if AndroidPlatform then return FindResFont(font):calcSize(text).x*.5 end
    if CalcTextSize then return (CalcTextSize(font,text)) end
    local renderer=lstg.FontRenderer
    if renderer then
        assert(renderer.SetFontProvider(font),'报幕字体未加载：'..font)
        renderer.SetScale(1,1)
        return renderer.MeasureTextAdvance(text)*.5
    end
    return units(text)*(font=='sc_menu' and 13 or font=='boss_name' and 10 or 16)
end
T.textWidth=textWidth
local function canvas(draw,battle)
    local previous,scale=lstg.viewmode,GetImageScale and GetImageScale()
    SetViewMode('ui')
    if battle and not (AndroidPortrait and AndroidPortrait.enabled()) then
        -- 保留UI坐标，只裁到战斗区域；入场、常驻和退场不能跨到边框及侧栏。
        local w=lstg.world
        SetRenderRect(w.scrl,w.scrr,w.scrb,w.scrt,w.scrl,w.scrr,w.scrb,w.scrt)
    else
        SetRenderRect(0,screen.width,0,screen.height,0,screen.width,0,screen.height)
    end
    if scale then SetImageScale(1) end
    draw()
    if previous then SetViewMode(previous) end
    if scale then SetImageScale(scale) end
end
T.canvas=canvas
function T.battleCanvas(draw) return canvas(draw,true) end
local function center()
    local w=lstg.world
    if w and w.scrl and not (AndroidPortrait and AndroidPortrait.enabled()) then
        return (w.scrl+w.scrr)/2,(w.scrb+w.scrt)/2
    end
    return screen.width/2,screen.height/2
end
function T.presentationLayout(count)
    -- 阶段、卡名、词条共用纵向分区；按整组外框和文字高度留白，避免各自居中后叠字。
    count=math.max(1,math.min(4,count))
    local tagScale=math.min(1.8,(screen.width-48)/400)
    local landscape=screen.width>screen.height
    if landscape then tagScale=tagScale*.75 end
    local nameSize,stageSize,bossSize,gap=3.2,3.2,2,14
    local w=lstg.world or {}
    local width=math.min(screen.width-48,(w.scrr or screen.width)-(w.scrl or 0)-24)
    tagScale=math.min(tagScale,width/300)
    local top=math.min(screen.height-48,(w.scrt or screen.height)-42)
    local bottom=math.max(24,(w.scrb or 0)+12)
    local cx,cy=center()
    if landscape then
        -- 横屏整组向上收拢；四行时先缩放，底部保留约五分之一场地，不能贴着下沿排满。
        local height=(w.scrt or screen.height)-(w.scrb or 0)
        top=math.min(screen.height-24,(w.scrt or screen.height)-24)
        bottom=math.max(48,(w.scrb or 0)+math.max(48,height*.2))
    end
    local full=count*50*tagScale+22*(nameSize+stageSize+bossSize)+gap*3
    local fit=math.min(1,math.max(1,top-bottom)/full)
    tagScale,nameSize,stageSize,bossSize,gap=tagScale*fit,nameSize*fit,stageSize*fit,bossSize*fit,gap*fit
    local half=count*25*tagScale
    local tagY=math.max(bottom+half,math.min(landscape and cy-32 or screen.height/2-64,top-half-22*(nameSize+stageSize+bossSize)-3*gap))
    local nameY=tagY+half+gap+11*nameSize
    local bossY=nameY+11*nameSize+gap+11*bossSize
    local stageY=bossY+11*bossSize+gap+11*stageSize
    return {centerX=cx,tagScale=tagScale,tagY=tagY,tagTop=tagY+half,tagBottom=tagY-half,
        nameY=nameY,nameSize=nameSize,bossY=bossY,bossSize=bossSize,stageY=stageY,stageSize=stageSize,top=top,bottom=bottom,width=width}
end
function T.stageLayout(a)
    a.width=a.width or textWidth(a.text:upper())
    local presentation=a.preview_rows and T.presentationLayout(a.preview_rows)
    local cx,cy=center()
    local w=lstg.world
    local width=presentation and presentation.width or math.min(screen.width-48,w.scrr-w.scrl-24)
    return {x=cx,y=presentation and presentation.stageY or cy,
        alpha=255*math.min(clamp(a.age/T.STAGE_IN),clamp((T.STAGE_DURATION-a.age)/T.STAGE_OUT)),
        size=math.min(presentation and presentation.stageSize or 3.2,width/math.max(1,a.width))}
end
function T.stage(a)
    local p=T.stageLayout(a)
    local rgb=a.stage==6 and {255,75,85} or {255,255,255}
    T.battleCanvas(function()
        ui:RenderText('title',a.text:upper(),p.x,p.y,p.size,Color(p.alpha,unpack(rgb)),'centerpoint')
    end)
end
function T.announce(run,first,second)
    local names={first.title}
    local bossNames,seen={},{}
    Names.append(bossNames,seen,Names.entry(first))
    if second then Names.append(bossNames,seen,Names.entry(second)) end
    if second then names[2]=second.title end
    local a=run.card_title
    if a and a.preview and #a.names==#names and a.names[1]==names[1] and a.names[2]==names[2] then
        -- 只提前显现；原有停留、飞行和倍率的时钟仍从Boss入场开始。
        a.preview=false;a.boss_names=bossNames
    else
        run.card_title={names=names,boss_names=bossNames,age=0}
    end
    if GameHPScale and GameHPScale.announceTitle then GameHPScale.announceTitle(run) end
end
function T.preview(run,entry)
    run.card_title={names={entry.title},boss_names=Names.entry(entry),age=0,preview=true,reveal_age=0,
        preview_rows=#run.affixes.rows}
end
local function syncBossNames(run,a)
    if a.preview or not (RogueBossHUD and RogueBossHUD.names) then return end
    if RogueBossHUD.prepareRender then RogueBossHUD.prepareRender() end
    -- 与左上角读取同一场、同一份实时名单，换名、减少人数和空名单也必须同步。
    a.boss_names=run.encounter and RogueBossHUD.entry==run.encounter and RogueBossHUD.names() or {}
end
function T.frame(run)
    if run.suspended then return end
    local a=run.card_title
    if a and not run.preparing and (a.preview or not run.stage_banner) then
        if a.preview then a.reveal_age=a.reveal_age+1 else
            a.age=a.age+1
            syncBossNames(run,a)
        end
    end
    if RogueBossHUD then RogueBossHUD.updateHeaders(run,true) end
end
function T.headerLayout(slot,score)
    if AndroidPortrait and AndroidPortrait.enabled() then return AndroidPortrait.cardHeader(slot) end
    local w=lstg.world
    local run=lstg.var and lstg.var.rogue_run
    local names=run and run.card_title and run.card_title.boss_names or {}
    if not (run and run.card_title) then
        local seen={}
        for _,b in ipairs(boss_group or {}) do
            if IsValid(b) and b.ui and b.ui.drawname then Names.append(names,seen,Names.actor(b)) end
        end
    end
    local right=w.scrr-12
    -- 顶部先留完整Boss名单，随后每张卡占两行：卡名在上，倒计时在下。
    local y=w.scrt-14-math.max(1,#names)*22-((slot or 1)-1)*(score and 82 or 56)
    return {right=right,nameRight=right,nameWidth=w.scrr-w.scrl-24,y=y,timerY=y-26}
end
function T.flightLayout(text,age,x,y,small,widthLimit,initialSize,startY)
    local width=textWidth(text,'sc_menu')
    local size=math.min(initialSize or 3.2,(widthLimit or screen.width-48)/math.max(1,width))
    local p=clamp((age-T.NAME_IN-T.NAME_HOLD)/T.NAME_MOVE)
    local move=p*p*(3-2*p)
    local cx,cy=center()
    cx,cy=cx+width*size/2,startY or cy
    return {text=text,x=cx+(x-cx)*move,y=cy+(y-cy)*move,size=size+(small-size)*move,
        alpha=255*clamp(age/T.NAME_IN),vcenter=true,background=false}
end
function T.captionStartY(layout)
    return (layout.startY or screen.height/2)-(layout.count-1)*layout.size*11-(#layout.groups-1)*layout.size*5-layout.size*32
end
function T.nameLayout(run)
    local a=run.card_title
    if not a or run.stage_banner and not a.preview or run.preparing or run.finished or run.suspended then return end
    local w=lstg.world
    local presentation=a.preview_rows and T.presentationLayout(a.preview_rows)
    local width=presentation and presentation.width or math.min(screen.width-48,w.scrr-w.scrl-24)
    local cornerWidth=w.scrr-w.scrl-24
    local header=T.headerLayout()
    cornerWidth=header.nameWidth
    local height=math.min(screen.height-80,w.scrt-w.scrb-80)
    local layout=a.layout
    if not layout or layout.width~=width or layout.height~=height or layout.cornerWidth~=cornerWidth then
        local groups,count,widest={},0,1
        for _,name in ipairs(a.names) do
            local text=name:gsub('[\r\n]+',' ')
            local length=textWidth(text,'sc_menu')
            groups[#groups+1]={{text=text,width=length}};count=count+1
            widest=math.max(widest,length)
        end
        local size=math.min(3.2,width/widest,height/math.max(1,count*22+(#groups-1)*10))
        if presentation then size=math.min(size,presentation.nameSize) end
        layout={groups=groups,count=count,size=size,small=math.min(1,cornerWidth/widest),
            width=width,height=height,cornerWidth=cornerWidth};a.layout=layout
    end
    local groups,count,size=layout.groups,layout.count,layout.size
    local p=clamp((a.age-T.NAME_IN-T.NAME_HOLD)/T.NAME_MOVE)
    local move=p*p*(3-2*p)
    local small=layout.small
    local current=size+(small-size)*move
    local centerX,centerY=center()
    centerY=presentation and presentation.nameY or centerY
    layout.startY=centerY
    local y=centerY+(count-1)*size*22/2+(#groups-1)*size*5
    local rows={}
    for index,group in ipairs(groups) do
        local target=T.headerLayout(index)
        for _,line in ipairs(group) do
            local x=centerX+line.width*size/2
            rows[#rows+1]={text=line.text,x=x+(target.nameRight-x)*move,y=y+(target.y-y)*move,
                size=current,alpha=255*clamp((a.reveal_age or a.age)/T.NAME_IN),vcenter=true,background=false}
            y=y-size*22
        end
        y=y-size*10
    end
    return rows
end
function T.bossLayout(run)
    local a=run.card_title
    if not a or run.preparing or run.finished or run.suspended or run.stage_banner and not a.preview then return end
    syncBossNames(run,a)
    local names=a.boss_names or {}
    if #names==0 then return end
    local presentation=a.preview_rows and T.presentationLayout(a.preview_rows)
    local w=lstg.world
    local width=presentation and presentation.width or math.min(screen.width-48,w.scrr-w.scrl-24)
    local gap=14
    local lengths,total={},0
    for i,name in ipairs(names) do lengths[i]=textWidth(name,'boss_name');total=total+lengths[i] end
    local size=math.min(presentation and presentation.bossSize or 2,(width-gap*(#names-1))/math.max(1,total))
    local full=total*size+gap*(#names-1)
    local cx,cy=center()
    local x=cx-full/2
    if not a.layout then T.nameLayout(run) end
    cy=presentation and presentation.bossY or (a.layout and a.layout.startY or cy)+(#a.names*22+10)*((a.layout and a.layout.size) or 1)/2+11*size+14
    local move=clamp((a.age-T.NAME_IN-T.NAME_HOLD)/T.NAME_MOVE);move=move*move*(3-2*move)
    local rows={}
    for i,name in ipairs(names) do
        local target=Names.header(i)
        local right=x+lengths[i]*size
        rows[i]={text=name,font='boss_name',x=right+(target.x+lengths[i]*target.size-right)*move,
            y=cy+(target.y-10*target.size-cy)*move,size=size+(target.size-size)*move,
            alpha=255*clamp((a.reveal_age or a.age)/T.NAME_IN),vcenter=true,background=false}
        x=right+gap
    end
    return rows
end
function T.render(run)
    if run.suspended then return end
    local rows=T.nameLayout(run)
    if run.preparing or run.finished then return end
    T.battleCanvas(function()
        local settled=rows and run.card_title.age>=T.NAME_DURATION
        local bossRows=T.bossLayout(run)
        if bossRows and not settled then
            for _,p in ipairs(bossRows) do
                ui:RenderText('boss_name',p.text,p.x,p.y,p.size,Color(p.alpha,255,255,255),'right','vcenter')
            end
        end
        if rows and not settled then
            for _,p in ipairs(rows) do boss.sc_name.renderLabel(p.text,p) end
        end
        if RogueBossHUD then RogueBossHUD.renderHeaders(run,rows or {},settled,T.headerLayout) end
    end)
end
return T
