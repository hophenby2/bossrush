-- 选关界面右侧的高级选项默认折叠；隐藏时不参与键盘焦点和鼠标命中。
local U={}
local reference=dofile('THlib/UI/tech_tree_reference.lua')
local options={}
local stagedOptions={}
local affixedOptions={}
local works={
    {'TH32','红魔乡'},{'TH34','妖妖梦'},{'TH31','永夜抄'},{'TH35','风神录'},
    {'TH40','夏夜祭'},{'TH38','雪莲华'},{'TH41','祈华梦'},{'TH43','栖霞园'},
    {'TH37','幕华祭春雪篇'},{'TH39','幕华祭永夜篇'},
    {'TH42','Like Dreamer'},
    {'TH44','地灵殿'},{'TH45','星莲船'},{'TH46','天空璋'},
    {'TH47','封魔录'},{'TH48','幻想乡'},{'TH49','怪绮谈'},{'TH50','秋霜玉'},{'TH51','魔宝城'}}
if dofile('mod/GAME/original/hsob/installed.lua') then works[#works+1]={'TH52','真珠岛'} end
if dofile('mod/GAME/original/sp/installed.lua') then works[#works+1]={'TH53','潮圣书'} end
for _,g in ipairs(dofile('mod/GAME/ports/lenen/installed.lua')) do works[#works+1]={g.code,g.title} end
for i,work in ipairs(works) do
    options[#options+1]={group='stages',key=work[1],text=work[2],x=505+((i-1)%4)*106,
        y=376-math.floor((i-1)/4)*22,width=100,height=10}
end
for _,work in ipairs(works) do
    if work[1]~='TH42' then
        local i=#stagedOptions
        stagedOptions[#stagedOptions+1]={group='stages',key=work[1],text=work[2],x=505+(i%4)*106,
            y=376-math.floor(i/4)*22,width=100,height=10}
    end
end
for _,entry in ipairs({
    {group='difficulties',key='lunatic',text='Lunatic / NM',x=505,y=234},
    {group='difficulties',key='extra',text='Extra/Phantasm',x=720,y=234},
    {group='encounters',key='boss',text='Boss',x=505,y=182},
    {group='encounters',key='road',text='道中',x=720,y=182},
    {group='cards',key='survival',text='时符（耐久卡）',x=505,y=98},
    {group='cards',key='nonspell',text='非符',x=505,y=130},
    {group='cards',key='spell',text='符卡',x=720,y=130},
}) do options[#options+1]=entry end
options[#options+1]={group='rules',key='enhanced',text='强化模式',x=720,y=98}
stagedOptions[#stagedOptions+1]={group='rules',key='enhanced',text='强化模式',x=505,y=130}
stagedOptions[#stagedOptions+1]={group='cards',key='survival',text='时符（耐久卡）',x=720,y=130}
U.options=options
U.stagedOptions=stagedOptions
for _,entry in ipairs(stagedOptions) do
    if entry.group~='rules' then affixedOptions[#affixedOptions+1]=entry end
end
affixedOptions[#affixedOptions+1]={group='rules',key='disable_tech',text='不启用科技树强化',x=505,y=130}
affixedOptions[#affixedOptions+1]={group='rules',key='disable_tags',text='禁用 tag',x=720,y=98}
options[#options+1]={group='rules',key='auto_bomb',text='自动雷',x=720,y=66}
stagedOptions[#stagedOptions+1]={group='rules',key='auto_bomb',text='自动雷',x=505,y=98}
affixedOptions[#affixedOptions+1]={group='rules',key='auto_bomb',text='自动雷',x=505,y=98}
U.affixedOptions=affixedOptions
local function progression(o) return o.pool_variant=='staged' or o.pool_variant=='affixed' end
local function entries(o)
    if o.pool_variant=='affixed' then return affixedOptions end
    return o.pool_variant=='staged' and stagedOptions or options
end
U.entries=entries
local function over(mouse,entry)
    return sp.math.PointBoundCheck(mouse.x,mouse.y,entry.x,entry.x+(entry.width or 200),entry.y-(entry.height or 14),entry.y+(entry.height or 14))
end
local function refresh(o) o.pool_status=RogueTen.poolStatus(o.pool_options,nil,o.pool_variant) end
local function notice(o,message)
    o.pool_notice,o.pool_notice_time=message,180;PlaySound('invalid')
end
local function startIndex(o) return o.pool_expanded and #entries(o)+2 or 2 end
local function firstFocus(o) return o.pool_expanded and 2 or startIndex(o) end
local function navigationRows(o)
    -- 标题仅接受鼠标/触屏点击，不参与方向键焦点。
    local rows={}
    if o.pool_expanded then
        local byY={}
        for index,entry in ipairs(entries(o)) do
            local row=byY[entry.y]
            if not row then row={y=entry.y};byY[entry.y]=row;rows[#rows+1]=row end
            row[#row+1]={focus=index+1,x=entry.x}
        end
        table.sort(rows,function(a,b)return a.y>b.y end)
        for _,row in ipairs(rows)do table.sort(row,function(a,b)return a.x<b.x end)end
    end
    rows[#rows+1]={y=45,{focus=startIndex(o),x=505}}
    return rows
end
function U.move(o,direction)
    if o.pool_focus==0 then
        if direction=='left' then o:addpos1(-1)
        elseif direction=='right' then o:addpos1(1)
        else o.pool_focus=direction=='down' and firstFocus(o) or startIndex(o);PlaySound('select00') end
        return
    end
    local rows=navigationRows(o)
    local rowIndex,column
    for i,row in ipairs(rows)do for j,cell in ipairs(row)do
        if cell.focus==o.pool_focus then rowIndex,column=i,j end
    end end
    if not rowIndex then o.pool_focus=firstFocus(o);return end
    local row=rows[rowIndex]
    if direction=='left' or direction=='right' then
        local nextColumn=column+(direction=='left' and -1 or 1)
        if row[nextColumn]then
            o.pool_focus=row[nextColumn].focus;o.pool_nav_x=row[nextColumn].x;PlaySound('select00')
        end
        return
    end
    -- 纵向按实际行移动并记住列坐标，跨两列/三列区域后返回不会漂移。
    local x=o.pool_nav_x or row[column].x;o.pool_nav_x=x
    local nextRow=rowIndex+(direction=='up' and -1 or 1)
    if nextRow<1 or nextRow>#rows then
        if not o.fixed_player then o.pool_focus=0;PlaySound('select00');return end
        nextRow=(nextRow-1)%#rows+1
    end
    local nearest,distance
    for _,cell in ipairs(rows[nextRow])do
        local d=math.abs(cell.x-x)
        if not distance or d<distance then nearest,distance=cell,d end
    end
    o.pool_focus=nearest.focus;PlaySound('select00')
end
function U.fresh(o,mode)
    o.pool_options=nil;o.pool_status=nil;o.pool_notice=nil;o.pool_notice_time=0
    o.pool_expanded=false;o.pool_focus=o.fixed_player and startIndex(o) or 0
    o.pool_nav_x=nil
    o.pool_mouse_down=ext.mouse:isPress(1)
    o.pool_variant=mode=='rogue_affixed' and 'affixed' or mode=='roguelike2' and 'staged' or 'single'
    if mode=='roguelike' or mode=='roguelike2' or mode=='rogue_affixed' then
        o.pool_options=RogueTen.savedFilters(o.pool_variant)
        o.simple_title=RogueTen.modes[o.pool_variant].title..' · 准备';refresh(o)
    end
end
function U.expand(o,pointer)
    o.pool_expanded=not o.pool_expanded
    o.pool_focus=pointer and 1 or firstFocus(o);o.pool_nav_x=nil;PlaySound('select00')
end
function U.toggle(o,index)
    local entry=entries(o)[index];if not entry then return end
    local group=o.pool_options[entry.group]
    group[entry.key]=not group[entry.key]
    local key=o.pool_variant=='affixed' and 'rogue_affixed' or 'rogue2'
    if progression(o) and entry.group=='cards' and entry.key=='survival' then scoredata[key..'_survival_configured']=true end
    if progression(o) then scoredata[key..'_filters']=RogueTen.copyFilters(o.pool_options,o.pool_variant)
    else
        scoredata.rogue10_filters=RogueTen.copyFilters(o.pool_options)
    end
    o.pool_notice=nil;o.pool_notice_time=0;refresh(o);PlaySound('ok00')
end
function U.ready(o)
    if not o.pool_options then return true end
    refresh(o)
    if o.pool_status.valid then return true end
    notice(o,o.pool_status.message);return false
end
function U.frame(o)
    local mouse=ext.mouse
    -- 多个菜单可能刷新同一个 ext.mouse；本界面独立记录按下沿，避免点击被提前消费。
    local down=mouse:isPress(1)
    local clicked=down and not o.pool_mouse_down
    o.pool_mouse_down=down
    if o.pool_notice_time>0 then o.pool_notice_time=o.pool_notice_time-1 end
    o.maxcolindex=o.pool_focus==startIndex(o) and 1 or 0
    -- 鼠标先按实际命中位置分发，不能被当前键盘焦点的确认操作抢先处理。
    if clicked then
        if sp.math.PointBoundCheck(mouse.x,mouse.y,505,920,423,457) then U.expand(o,true);return end
        if o.pool_expanded then
            for index,entry in ipairs(entries(o)) do
                if over(mouse,entry) then o.pool_focus=index+1;o.pool_nav_x=entry.x;U.toggle(o,index);return end
            end
        end
    end
    local key=GetLastKey()
    if key==KEY.F12 then U.expand(o);return end
    if key==KEY.ENTER then o:yes();return end
    if menu:keyYes() or key==KEY.Z or key==setting.keys.shoot then
        if o.pool_expanded and o.pool_focus>=2 and o.pool_focus<=#entries(o)+1 then U.toggle(o,o.pool_focus-1)
        else o:yes() end
        return
    end
    if menu:keyNo() then if o.pool_expanded then U.expand(o) else o:no() end;return end
    if menu:keyUp() then U.move(o,'up')
    elseif menu:keyDown() then U.move(o,'down')
    elseif menu:keyLeft() then U.move(o,'left')
    elseif menu:keyRight() then U.move(o,'right') end
    o.maxcolindex=o.pool_focus==startIndex(o) and 1 or 0
    local r=155+sin(o.timer*3)*2
    if not o.fixed_player and Dist(mouse.x,mouse.y,240,250)<r then
        if mouse._wheel~=0 then o.pool_focus=0;o:addpos1(-sign(mouse._wheel)) end
        if clicked then
            o.pool_focus=0
            local a=(Angle(mouse.x,mouse.y,240,250)-o.orot)%360
            o:addpos1((a>=225 and a<315) and 0 or (a>=135 and a<225) and 1 or (a>=45 and a<135) and 2 or -1)
        end
    elseif sp.math.PointBoundCheck(mouse.x,mouse.y,420,540,30,60) then
        o.maxcolindex=1
        if clicked then o.pool_focus=startIndex(o);o:yes() end
    elseif not o.fixed_player and Dist(mouse.x,mouse.y,240+r+45,250)<30 then
        if clicked then o.pool_focus=0;o:addpos1(1) end
    elseif not o.fixed_player and Dist(mouse.x,mouse.y,240-r-45,250)<30 then
        if clicked then o.pool_focus=0;o:addpos1(-1) end
    end
end
function U.render(o)
    local alpha=o.alpha
    reference.prepareButtons()
    local muted=Color(alpha*255,165,188,200)
    local panel={l=493,r=932,b=progression(o) and 72 or 40,t=459,header=42}
    if o.pool_expanded then reference.panel(panel,alpha) end
    reference.button({x1=505,x2=920,y1=423,y2=457,
        label=(o.pool_expanded and '− ' or '+ ')..'高级选项 [F12]',size=.9},alpha,o.pool_focus==1 and 1 or 0,true)
    if o.pool_expanded then
        local headings=progression(o) and {{'作品',402}} or {{'作品',402},{'难度（NM = Nightmare）',260},{'战斗',207},{'卡片类型',154}}
        for _,heading in ipairs(headings) do
            ui:RenderText('title',heading[1],505,heading[2],.65,muted,'left','vcenter')
        end
        for index,entry in ipairs(entries(o)) do
            local checked=o.pool_options[entry.group][entry.key]
            local focused=o.pool_focus==index+1
            local hovered=over(ext.mouse,entry)
            local right=entry.x+(entry.width or 200)
            reference.button({x1=entry.x,x2=right,y1=entry.y-(entry.height or 14),y2=entry.y+(entry.height or 14),
                label=entry.text,checked=checked,size=entry.group=='stages'and .52 or .65},
                alpha,focused and 1 or hovered and .5 or 0,true)
        end
        reference.panelGlow(panel,alpha,o.timer,{189,252,201})
    end
    -- 筛选可暂时为空，只有点击开始后才显示开局校验结果。
    local message=o.pool_notice_time>0 and o.pool_notice
    if message then
        ui:RenderText('title',message,715,o.pool_expanded and (progression(o) and 77 or 45) or 125,.7,Color(alpha*255,255,170,125),'centerpoint')
    end
end
return U
