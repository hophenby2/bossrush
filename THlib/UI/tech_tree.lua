-- 探索树和图鉴显示移用参考项目；科技数据、交互和布局独立。
-- 标题可反复进入，复用已注册的界面类，避免耗尽原生引擎的类编号。
if WarChronicleTree then WarChronicleTree.resetTouches();return WarChronicleTree end
local Tech=WarChronicleTech or dofile('mod/war_chronicle_tech.lua')
local Canvas=dofile('mod/rogue_titles.lua').canvas
local Ref=dofile('THlib/UI/tech_tree_reference.lua')
local U={touchEvents={},touchCaptures={}}
local Geometry=dofile('THlib/UI/tech_tree_layout.lua').build(Tech)
local rect=Ref.rect
local function wrap(value,width,size)
    local rows,line={},''
    for c in value:gmatch('[%z\1-\127\194-\244][\128-\191]*')do
        if c=='\n'then -- 换行不依赖平台字体接口。
            rows[#rows+1]=line;line=''
        else
            local candidate=line..c
            local w=AndroidPlatform and FindResFont('title'):calcSize(candidate).x*.5 or CalcTextSize and CalcTextSize('title',candidate) or #candidate*6
            if w*size>width and line~=''then rows[#rows+1]=line;line=c else line=candidate end
        end
    end
    if line~=''then rows[#rows+1]=line end
    return rows
end
local tree=Class(object,{
    init=function(o,back)
        Ref.prepare();o.group,o.layer,o.bound=GROUP.GHOST,LAYER.TOP,false
        o.alpha,o.locked,o.back=0,true,back;o.selected='n01'
        o.indices,o.buttonIndices,o.detailAlpha={},{},1;o.task={};U.overview(o)
    end,
    frame=function(o)
        task.Do(o)
        o.detailAlpha=math.min(1,o.detailAlpha+1/9)
        for _,n in ipairs(Tech.nodes)do
            local target=n.id==o.selected and 1 or 0
            o.indices[n.id]=(o.indices[n.id]or 0)+(target-(o.indices[n.id]or 0))*.1
        end
        if o.locked or o.alpha==0 then U.clearTouches(o);return end
        menu.Updatekey(o)
        local key=o.key
        if menu.keyNo(o)then PlaySound('cancel00',.3);o.back();return end
        if menu.keyYes(o)then U.purchase(o)end
        if menu.keyLeft(o)then U.navigate(o,-1,0)
        elseif menu.keyRight(o)then U.navigate(o,1,0)
        elseif menu.keyUp(o)then U.navigate(o,0,-1)
        elseif menu.keyDown(o)then U.navigate(o,0,1)end
        if key==KEY.HOME then U.home(o)end
        local portrait=AndroidPortrait and AndroidPortrait.enabled()
        if not portrait and not next(o.touchPoints or {}) then
            local m=ext.mouse
            if m:isDown(1)then U.press(o,m.x,m.y)end
            if m:isPress(1)and o.drag then U.drag(o,m.x,m.y,'moved')end
            if m:isUp(1)and o.drag then U.drag(o,m.x,m.y,'ended')end
            local wheel=m:getWheel()or 0
            if wheel~=0 then U.zoom(o,wheel>0 and 1.2 or 1/1.2)end
        end
    end,
    render=function(o)
        if o.alpha==0 then return end
        Canvas(function()U.render(o)end)
    end,
},true)
function U.layout(o)
    local w,h=screen.width,screen.height
    if h>w then
        return {l=18,r=w-18,b=268,t=h-110,
            panel={l=18,r=w-18,b=90,t=248,header=72}}
    end
    return {l=18,r=w-338,b=68,t=h-94,
        panel={l=w-314,r=w-20,b=h-279,t=h-94,header=80}}
end
function U.point(o,n)
    n=n.id and Geometry.nodes[n.id]or n
    local v=U.layout(o)
    return (v.l+v.r)/2+(n.x-o.panx)*o.zoom,(v.b+v.t)/2-(n.y-o.pany)*o.zoom
end
function U.home(o)
    local v=U.layout(o);local root=Geometry.nodes.n01;o.zoom=.7;o.panx=root.x
    o.pany=root.y+((v.t-v.b)/2-64)/o.zoom
end
function U.overview(o)
    local v=U.layout(o)
    local b=Geometry.bounds
    o.zoom=math.min((v.r-v.l-24)/(b.r-b.l),(v.t-v.b-24)/(b.b-b.t))
    o.panx,o.pany=(b.l+b.r)/2,(b.t+b.b)/2
end
function U.zoom(o,rate)
    o.zoom=math.max(.12,math.min(1.6,o.zoom*rate))
end
function U.focus(o,id)
    if o.selected~=id then o.detailAlpha=0 end
    o.selected=id
    local n=Geometry.nodes[id];local v=U.layout(o);local x,y=U.point(o,n)
    if x<v.l+50 or x>v.r-50 or y<v.b+50 or y>v.t-50 then o.panx,o.pany=n.x,n.y end
end
function U.navigate(o,dx,dy)
    local current=Geometry.nodes[o.selected];local best,score
    for _,n in ipairs(Tech.nodes)do
        local p=Geometry.nodes[n.id]
        local x,y=p.x-current.x,p.y-current.y;local along=x*dx+y*dy
        if along>1 then
            local cross=math.abs(x*dy-y*dx);local rank=math.sqrt(x*x+y*y)+cross*2
            if not score or rank<score then best,score=n.id,rank end
        end
    end
    if best then U.focus(o,best);PlaySound('select00',.2)end
end
function U.pick(o,x,y)
    local best,dist
    for _,n in ipairs(Tech.nodes)do
        local px,py=U.point(o,n);local d=(px-x)^2+(py-y)^2
        if d<=math.max(15,47*Ref.nodeSize(n,o.zoom,o.indices[n.id]))^2 and(not dist or d<dist)then best,dist=n.id,d end
    end
    if best then U.focus(o,best);PlaySound('select00',.2)end
end
function U.purchase(o)
    local ok=Tech.purchase(o.selected)
    PlaySound(ok and 'ok00'or 'cancel00',.3)
end
function U.drag(o,x,y,phase)
    if phase=='began'then o.drag={x=x,y=y,panx=o.panx,pany=o.pany}end
    local d=o.drag;if not d then return end
    local dx,dy=x-d.x,y-d.y
    if dx*dx+dy*dy>100 then d.moved=true end
    if d.moved then
        o.panx=math.max(-150,math.min(2400,d.panx-dx/o.zoom))
        o.pany=math.max(-600,math.min(1450,d.pany+dy/o.zoom))
    end
    if phase=='ended'or phase=='cancelled'then
        if not d.moved and phase=='ended'then U.pick(o,x,y)end
        o.drag=nil
    end
end
function U.clearTouches(o)
    o.touchPoints,o.pinch,o.drag=nil,nil,nil
end
local function beginPinch(o,a,b)
    local v=U.layout(o);local x,y=(a.x+b.x)/2,(a.y+b.y)/2
    o.pinch={a=a,b=b,distance=math.sqrt((a.x-b.x)^2+(a.y-b.y)^2),zoom=o.zoom,
        worldx=o.panx+(x-(v.l+v.r)/2)/o.zoom,worldy=o.pany-(y-(v.b+v.t)/2)/o.zoom}
    o.drag=nil
end
local function movePinch(o)
    local p=o.pinch;local a,b=p.a,p.b
    local distance=math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)
    -- 两指几乎重叠时先重设基准，避免除零或突然放大。
    if p.distance<8 then beginPinch(o,a,b);return end
    local v=U.layout(o);local x,y=(a.x+b.x)/2,(a.y+b.y)/2
    o.zoom=math.max(.12,math.min(1.6,p.zoom*distance/p.distance))
    o.panx=math.max(-150,math.min(2400,p.worldx-(x-(v.l+v.r)/2)/o.zoom))
    o.pany=math.max(-600,math.min(1450,p.worldy+(y-(v.b+v.t)/2)/o.zoom))
end
function U.touch(o,id,x,y,phase)
    o.touchPoints=o.touchPoints or {}
    local points=o.touchPoints
    if phase=='began' then
        if points[id] then return end
        local first=points[next(points)]
        -- 第三指只消费触点，不改变正在进行的双指手势。
        if o.pinch then return end
        local point={x=x,y=y};points[id]=point
        if first then beginPinch(o,first,point) else U.drag(o,x,y,'began') end
        return
    end
    local point=points[id];if not point then return end
    point.x,point.y=x,y
    if o.pinch then
        movePinch(o)
        if phase=='ended' or phase=='cancelled' then
            points[id]=nil;o.pinch=nil
            local other=points[next(points)]
            if other then
                -- 抬起一指后继续单指拖动，不能跳回缩放前的位置或误选节点。
                U.drag(o,other.x,other.y,'began');o.drag.moved=true
            end
        end
    else
        U.drag(o,x,y,phase)
        if phase=='ended' or phase=='cancelled' then points[id]=nil end
    end
end
-- Android横竖屏共用原始触点入口；排队到逻辑帧处理，不借用单点鼠标。
function U.captureTouch(id,x,y,phase)
    local captured=U.touchCaptures[id]
    if phase=='began' then
        local o=U.touchOwner
        if not o or not IsValid(o) or o.locked or o.hide or o.alpha==0
            or U.touchStage~=stage.current_stage then return false end
        if AndroidPortrait and AndroidPortrait.modal and AndroidPortrait.modal~=o then return false end
        local v=U.layout(o)
        if x<v.l or x>v.r or y<v.b or y>v.t then return false end
        captured={owner=o,stage=stage.current_stage};U.touchCaptures[id]=captured
    end
    if not captured then return false end
    U.touchEvents[#U.touchEvents+1]={owner=captured.owner,stage=captured.stage,id=id,x=x,y=y,phase=phase}
    if phase=='ended' or phase=='cancelled' then U.touchCaptures[id]=nil end
    return true
end
function U.dispatchTouches()
    if #U.touchEvents==0 then return end
    local events=U.touchEvents;U.touchEvents={}
    for _,e in ipairs(events)do
        local o=e.owner
        if IsValid(o)then
            if e.stage==stage.current_stage and not o.locked and not o.hide and o.alpha>0
                and (not AndroidPortrait or not AndroidPortrait.modal or AndroidPortrait.modal==o) then
                U.touch(o,e.id,e.x,e.y,e.phase)
            else U.clearTouches(o) end
        end
    end
end
function U.resetTouches()
    for _,capture in pairs(U.touchCaptures)do if IsValid(capture.owner)then U.clearTouches(capture.owner)end end
    if U.touchOwner and IsValid(U.touchOwner)then U.clearTouches(U.touchOwner)end
    U.touchEvents,U.touchCaptures={},{}
    U.touchOwner,U.touchStage=nil,nil
end
function U.buttons(o)
    local v=U.layout(o);local p=v.panel;local n=Tech.byId[o.selected]
    local buttons={}
    local state=Tech.status(n.id)
    if state~='unlocked'then
        local x=(p.l+p.r)/2
        buttons[#buttons+1]={x1=x-96,x2=x+96,y1=p.b-54,y2=p.b-16,
            label='点亮 / -'..n.cost,cost=n.cost,purchase=true,
            enabled=state=='available'and Tech.points()>=n.cost,action=function()U.purchase(o)end}
    end
    buttons[#buttons+1]={x1=18,x2=130,y1=28,y2=64,label='返回',enabled=true,action=o.back}
    local kinds={'overview','minus','plus','home'}
    for i,kind in ipairs(kinds)do
        local actions={function()U.overview(o)end,function()U.zoom(o,1/1.25)end,function()U.zoom(o,1.25)end,function()U.home(o)end}
        buttons[#buttons+1]={x1=v.r-192+(i-1)*50,x2=v.r-150+(i-1)*50,y1=v.t+12,y2=v.t+44,
            kind=kind,enabled=true,action=actions[i]}
    end
    return buttons
end
function U.press(o,x,y)
    for _,b in ipairs(U.buttons(o))do if x>=b.x1 and x<=b.x2 and y>=b.y1 and y<=b.y2 then if b.enabled then b.action()else PlaySound('cancel00',.3)end;return end end
    local v=U.layout(o)
    if x>=v.l and x<=v.r and y>=v.b and y<=v.t then U.drag(o,x,y,'began')end
end
local function describeRows(o,n,width)
    local key=n.id..':'..width
    if o.descriptionCache and o.descriptionCache.key==key then return o.descriptionCache.rows end
    local rows=wrap(n.description,width-24,.725)
    o.descriptionCache={key=key,rows=rows};return rows
end
function U.render(o)
    U.touchOwner,U.touchStage=o,stage.current_stage
    local w,h=screen.width,screen.height;local v=U.layout(o);local d=Tech.data();local A=o.alpha
    rect(0,w,0,h,A*255,{0,0,0})
    SetImageState('war_tech_background','',A*255,70,70,70)
    -- 原探索树背景保持宽高比，竖屏取中央区域。
    local scale=math.max(w/5120,h/2880)
    Render('war_tech_background',w/2,h/2,0,scale)
    SetImageState('war_tech_bar','',A*255,255,255,255)
    RenderRect('war_tech_bar',0,w,h-50,h)
    Ref.points(Tech.points(d),w-22,h-17,A*255)
    SetRenderRect(v.l,v.r,v.b,v.t,v.l,v.r,v.b,v.t)
    local cx,cy=U.point(o,Geometry.center)
    for _,path in ipairs(Geometry.paths)do
        local a,b=Tech.byId[path.a],Tech.byId[path.b]
        local r1,r2=48*Ref.nodeSize(a,o.zoom,o.indices[a.id]),48*Ref.nodeSize(b,o.zoom,o.indices[b.id])
        Ref.route(path,cx,cy,r1,r2,o.zoom,A,d.nodes[a.id]and d.nodes[b.id],a.id==o.selected or b.id==o.selected)
    end
    for _,n in ipairs(Tech.nodes)do
        local x,y=U.point(o,n);local r=64*Ref.nodeSize(n,o.zoom,o.indices[n.id])
        if x+r>=v.l and x-r<=v.r and y+r>=v.b and y-r<=v.t then
            local state=Tech.status(n.id,d)
            Ref.node(n,x,y,o.zoom,o.indices[n.id]or 0,state,A,o.timer)
        end
    end
    SetRenderRect(0,w,0,h,0,w,0,h)
    local n=Tech.byId[o.selected];local state=Tech.status(n.id,d)
    Ref.describe(o,n,v.panel,state,describeRows(o,n,v.panel.r-v.panel.l))
    local portrait=AndroidPortrait and AndroidPortrait.enabled()
    for i,button in ipairs(U.buttons(o))do
        local enabled=button.enabled
        local m=ext.mouse
        local hover=not portrait and m.x>=button.x1 and m.x<=button.x2 and m.y>=button.y1 and m.y<=button.y2
        local k=o.buttonIndices[i]or 0;k=k+((hover and 1 or 0)-k)*.1;o.buttonIndices[i]=k
        Ref.button(button,A,k,enabled)
        if portrait and enabled then AndroidPortrait.bind(o,button.x1,button.x2,button.y1,button.y2,button.action)end
    end
    if portrait then
        AndroidPortrait.menuView=nil;AndroidPortrait.modal=o
        AndroidPortrait.bind(o,v.l,v.r,v.b,v.t,function()end,function(x,y,phase)U.drag(o,x,y,phase)end)
    end
end
function U.new(back) return New(tree,back)end
U.class=tree
WarChronicleTree=U
return U
