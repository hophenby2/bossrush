-- 道具列表的彩色描边、图标和详情风格；树形布局与连接独立于屏幕朝向。
local Tech=WarChronicleTech or dofile('mod/war_chronicle_tech.lua')
local Canvas=dofile('mod/rogue_titles.lua').canvas
local U={};local ready=false
local iconSize={life=256,power=276,recovery=488,start=235,guard=256,bomb=256,circle=512,glow=304}
local function prepare()
    if ready then return end
    local pool=GetResourceStatus();SetResourceStatus('global')
    for key in pairs(iconSize)do LoadImageFromFile('war_tech_'..key,'Resources/UI/tech_tree/'..key..'.png',true)end
    SetResourceStatus(pool);ready=true
end
local function rect(l,r,b,t,a,c)
    SetImageState('white','',Color(a,unpack(c)));RenderRect('white',l,r,b,t)
end
local function text(s,x,y,size,c,...)
    ui:RenderText('title',s,x,y,size,Color(255,unpack(c or {230,239,246})),unpack(select('#',...)>0 and {...}or {'centerpoint'}))
end
local function line(x,y,xx,yy,width,c,alpha)
    local d=math.sqrt((xx-x)^2+(yy-y)^2)
    SetImageState('white','',Color(alpha or 255,unpack(c)))
    Render('white',(x+xx)/2,(y+yy)/2,math.deg(math.atan2(yy-y,xx-x)),d/16,width/16)
end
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
        prepare();o.group,o.layer,o.bound=GROUP.GHOST,LAYER.TOP,false
        o.alpha,o.locked,o.back=0,true,back;o.selected='n01';o.zoom=.7;o.panx,o.pany=1120,193
        o.task={}
    end,
    frame=function(o)
        task.Do(o);if o.locked or o.alpha==0 then return end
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
        if not portrait then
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
    local detail=h>w and 215 or 140
    return {l=18,r=w-18,b=detail+26,t=h-(h>w and 160 or 126),detail=detail}
end
function U.point(o,n)
    local v=U.layout(o)
    return screen.width/2+(n.x-o.panx)*o.zoom,v.t-42-(n.y-o.pany)*o.zoom
end
function U.home(o) o.panx,o.pany,o.zoom=1120,193,.7 end
function U.overview(o)
    local v=U.layout(o)
    o.zoom=math.min((v.r-v.l-50)/2200,(v.t-v.b-70)/1120)
    o.panx,o.pany=1120,140
end
function U.zoom(o,rate)
    local v=U.layout(o);local cy=o.pany+(v.t-v.b-84)/2/o.zoom
    o.zoom=math.max(.14,math.min(1.6,o.zoom*rate));o.pany=cy-(v.t-v.b-84)/2/o.zoom
end
function U.focus(o,id)
    o.selected=id
    local n=Tech.byId[id];local v=U.layout(o);local x,y=U.point(o,n)
    if x<v.l+50 or x>v.r-50 or y<v.b+50 or y>v.t-50 then
        o.panx=n.x;o.pany=n.y-(v.t-v.b-84)/2/o.zoom
    end
end
function U.navigate(o,dx,dy)
    local current=Tech.byId[o.selected];local best,score
    for _,n in ipairs(Tech.nodes)do
        local x,y=n.x-current.x,n.y-current.y;local along=x*dx+y*dy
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
        if d<=math.max(15,(n.big and 47 or 32)*o.zoom)^2 and(not dist or d<dist)then best,dist=n.id,d end
    end
    if best then U.focus(o,best);PlaySound('select00',.2)end
end
function U.purchase(o)
    local ok,message=Tech.purchase(o.selected)
    o.message,o.messageUntil=message,o.timer+150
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
function U.buttons(o)
    local v=U.layout(o);local w=screen.width
    return {
        {x1=w-158,x2=w-28,y1=30,y2=72,label='点亮节点',action=function()U.purchase(o)end},
        {x1=28,x2=126,y1=30,y2=72,label='返回',action=o.back},
        {x1=v.r-282,x2=v.r-198,y1=v.t+10,y2=v.t+46,label='全图',action=function()U.overview(o)end},
        {x1=v.r-188,x2=v.r-146,y1=v.t+10,y2=v.t+46,label='－',action=function()U.zoom(o,1/1.25)end},
        {x1=v.r-136,x2=v.r-94,y1=v.t+10,y2=v.t+46,label='＋',action=function()U.zoom(o,1.25)end},
        {x1=v.r-84,x2=v.r,y1=v.t+10,y2=v.t+46,label='起点',action=function()U.home(o)end},
    }
end
function U.press(o,x,y)
    for _,b in ipairs(U.buttons(o))do if x>=b.x1 and x<=b.x2 and y>=b.y1 and y<=b.y2 then b.action();return end end
    local v=U.layout(o)
    if x>=v.l and x<=v.r and y>=v.b and y<=v.t then U.drag(o,x,y,'began')end
end
function U.render(o)
    local w,h=screen.width,screen.height;local v=U.layout(o);local d=Tech.data()
    rect(0,w,0,h,255*o.alpha,{8,13,23})
    text('战记 · 科技树',w/2,h-32,1.15)
    if h>w then
        text(('科技点 %d · 累计通过 %d 关'):format(Tech.points(d),d.clears),w/2,h-65,.68,{155,224,219})
        text(('再通过 %d 关获得 1 科技点'):format(5-d.clears%5),w/2,h-90,.58,{155,224,219})
    else
        text(('科技点 %d   累计通过 %d 关   距下点 %d 关'):format(Tech.points(d),d.clears,5-d.clears%5),w/2,h-67,.64,{155,224,219})
    end
    rect(v.l,v.r,v.b,v.t,180,{10,10,10})
    SetImageState('white','',Color(255,125,153,177));misc.RenderOutLine('white',v.l,v.r,v.b,v.t,0,1)
    SetRenderRect(v.l,v.r,v.b,v.t,v.l,v.r,v.b,v.t)
    for _,e in ipairs(Tech.edges)do
        local a,b=Tech.byId[e[1]],Tech.byId[e[2]];local x,y=U.point(o,a);local xx,yy=U.point(o,b)
        local unlocked=d.nodes[a.id]and d.nodes[b.id]
        local c=unlocked and {94,213,183}or {80,94,113}
        if a.id=='n41'and(b.id=='n14'or b.id=='n29')or a.id=='n54'and b.id=='n55' then
            -- 附图的大弧线，等间距采样二次曲线。
            local cx,cy=(x+xx)/2,math.min(y,yy)-100*o.zoom
            local px,py=x,y
            for i=1,24 do local t=i/24;local u=1-t
                local qx,qy=u*u*x+2*u*t*cx+t*t*xx,u*u*y+2*u*t*cy+t*t*yy
                line(px,py,qx,qy,math.max(1,7*o.zoom),c);px,py=qx,qy
            end
        else line(x,y,xx,yy,math.max(1,7*o.zoom),c)end
    end
    for _,n in ipairs(Tech.nodes)do
        local x,y=U.point(o,n);local r=(n.big and 47 or 32)*o.zoom
        if x+r>=v.l and x-r<=v.r and y+r>=v.b and y-r<=v.t then
            local state=Tech.status(n.id,d);local selected=n.id==o.selected
            local c=state=='unlocked'and {110,235,145}or state=='available'and {120,205,255}or {80,91,108}
            local a=state=='locked'and 100 or 255
            if selected or state=='available'then
                SetImageState('war_tech_glow','mul+add',Color((80+math.sin(o.timer*.06)*35)*o.alpha,unpack(c)))
                Render('war_tech_glow',x,y,0,r*2.9/304)
            end
            rect(x-r*.72,x+r*.72,y-r*.72,y+r*.72,50,c)
            SetImageState('war_tech_circle','',Color(a,unpack(c)));Render('war_tech_circle',x,y,0,r*2/512)
            SetImageState('war_tech_'..n.icon,'',Color(a,255,255,255))
            Render('war_tech_'..n.icon,x,y,0,r*1.35/iconSize[n.icon])
            if selected then
                SetImageState('white','',Color(255,255,227,132));misc.RenderOutLine('white',x-r-4,x+r+4,y-r-4,y+r+4,0,1.5)
            end
            local size=math.min(.63,.84*o.zoom)
            -- 全图倍率下只标注可点/选中节点；缩放后恢复全部标签，避免提交数百个极小文字。
            if o.zoom>=.4 or selected or state=='available'then
                text(n.name,x,y-r-10*o.zoom,size,c)
                text(state=='unlocked'and '✓'or tostring(n.cost),x+r*.74,y+r*.65,math.min(.7,.9*o.zoom),c)
            end
        end
    end
    SetRenderRect(0,w,0,h,0,w,0,h)
    local n=Tech.byId[o.selected];local state=Tech.status(n.id,d)
    local color=state=='unlocked'and {110,235,145}or {120,205,255}
    local l,r,b,t=18,w-18,84,v.detail+12
    rect(l,r,b,t,180,{10,10,10});SetImageState('white','',Color(255,unpack(color)))
    misc.RenderOutLine('white',l,r,b,t,0,1.3)
    SetImageState('war_tech_'..n.icon,'',Color(255,255,255,255));Render('war_tech_'..n.icon,l+39,t-35,0,55/iconSize[n.icon])
    text(n.name,l+78,t-24,.8,color,'left','vcenter')
    text((state=='unlocked'and '已点亮'or state=='available'and '可点亮'or '需相邻节点点亮')..' · 消耗 '..n.cost..' 点',r-14,t-24,.62,color,'right','vcenter')
    local cached=o.descriptionCache
    if not cached or cached.id~=n.id or cached.width~=r-l then
        cached={id=n.id,width=r-l,lines=wrap(n.description..'  仅在战记模式生效。',r-l-96,.63)}
        o.descriptionCache=cached
    end
    local lines=cached.lines
    for i,row in ipairs(lines)do text(row,l+78,t-52-(i-1)*25,.63,nil,'left','vcenter')end
    local hint=o.messageUntil and o.timer<o.messageUntil and o.message or '拖动浏览 · 滚轮/＋－缩放 · 方向键选择 · Z/Enter点亮'
    text(hint,w/2,16,.51,{169,185,200})
    local portrait=AndroidPortrait and AndroidPortrait.enabled()
    for _,button in ipairs(U.buttons(o))do
        local enabled=button.label~='点亮节点'or state=='available'and Tech.points(d)>=n.cost
        rect(button.x1,button.x2,button.y1,button.y2,255,enabled and {29,65,81}or {35,40,48})
        text(button.label,(button.x1+button.x2)/2,(button.y1+button.y2)/2,.67,enabled and {224,240,249}or {100,110,125})
        if portrait then AndroidPortrait.bind(o,button.x1,button.x2,button.y1,button.y2,button.action)end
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
