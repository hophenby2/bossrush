-- 只移用 Touhou Roguelike v1.3.7 的显示层，不引入其道具、成就或存档逻辑。
-- 节点圆框按用户附图的多层同心断弧绘制；详情与按钮沿用参考项目。
local R={}
local textWidth=dofile('mod/rogue_titles.lua').textWidth
local sizes={life=32,power=32,bomb=32,bulb=256}
local ready=false
function R.prepare()
    if ready then return end
    local pool=GetResourceStatus();SetResourceStatus('global')
    for _,key in ipairs({'bulb','frame_small','frame_big','button','background','bar'})do
        LoadImageFromFile('war_tech_'..key,'Resources/UI/tech_tree/'..key..'.png',true)
    end
    -- 项目原生P/1up/S道具图标使用独立前缀，避免依赖关卡资源池或其他作品的同名图片。
    LoadTexture('war_tech_pickups','THlib/item/item.png',true)
    LoadImage('war_tech_power','war_tech_pickups',32,64,32,32)
    LoadImage('war_tech_life','war_tech_pickups',0,96,32,32)
    LoadImage('war_tech_bomb','war_tech_pickups',32,128,32,32)
    SetResourceStatus(pool);ready=true
end
function R.rect(l,r,b,t,a,c)
    SetImageState('white','',a,unpack(c));RenderRect('white',l,r,b,t)
end
function R.text(s,x,y,size,c,a,font,...)
    ui:RenderText(font or 'title',s,x,y,size,Color(a or 255,unpack(c or {230,230,230})),
        unpack(select('#',...)>0 and {...}or {'centerpoint'}))
end
local function brightOutline(x1,x2,y1,y2,ws,a,c)
    -- 原版 misc.RenderBrightOutline；先使宿主图片状态缓存失效，再设置顶点渐变。
    local c1,c2=Color(0,unpack(c)),Color(a,unpack(c))
    SetImageState('white','mul+add',666,0,0,0)
    OriginalSetImageState('white','mul+add',c1,c1,c2,c2)
    RenderRect('white',x1,x2,y1,y1+ws);RenderRect('white',x1,x2,y2,y2-ws)
    OriginalSetImageState('white','mul+add',c2,c1,c1,c2)
    RenderRect('white',x1,x1+ws,y1,y2);RenderRect('white',x2,x2-ws,y1,y2)
end
function R.color(state)
    return state=='locked'and {170,170,170}or {189,252,201}
end
function R.nodeSize(n,zoom,index)
    return ((n.big and .9 or .65)+(index or 0)*.1)*zoom
end
-- 圆弧用环扇形直接填充，不再拼接旋转矩形线段。
function R.arc(x,y,r,start,sweep,width,a,c)
    if r<=0 or sweep==0 then return end
    if sweep<0 then start,sweep=start+sweep,-sweep end
    local count=math.max(3,math.ceil(math.rad(sweep)*r/3))
    SetImageState('white','',a,unpack(c))
    misc.SectorRender(x,y,math.max(0,r-width/2),r+width/2,start,start+sweep,count)
end
-- 裁切只发生在整条路径的首尾，转接点继续沿同一个圆心的圆弧/半径走。
function R.route(path,cx,cy,r1,r2,zoom,a,opened,selected)
    local first,last=r1/zoom,path.length-r2/zoom
    local at=0
    for _,part in ipairs(path.parts)do
        local lo,hi=math.max(at,first),math.min(at+part.length,last)
        if hi>lo then
            local from=(lo-at)/part.length;local to=(hi-at)/part.length
            local p=part.from+(part.to-part.from)*from
            local q=part.from+(part.to-part.from)*to
            if part.kind=='arc'then
                local c=opened and {40,205,185}or {210,215,220}
                R.arc(cx,cy,part.radius*zoom,-p,p-q,math.max(1,5*zoom),a*(opened and 220 or selected and 160 or 100),c)
            else
                R.radial(cx,cy,part.angle,p,q,zoom,a,opened,selected)
            end
        end
        at=at+part.length
    end
end
function R.radial(cx,cy,angle,from,to,zoom,a,opened,selected)
    local radians=math.rad(angle);local dx,dy=math.cos(radians),-math.sin(radians)
    local sx,sy,ex,ey=cx+dx*from*zoom,cy+dy*from*zoom,cx+dx*to*zoom,cy+dy*to*zoom
    local half=math.max(1,5*zoom)/2
    local c=opened and {40,205,185}or {210,215,220}
    SetImageState('white','',a*(opened and 220 or selected and 160 or 100),unpack(c))
    Render4V('white',sx-dy*half,sy+dx*half,.5,ex-dy*half,ey+dx*half,.5,
        ex+dy*half,ey-dx*half,.5,sx+dy*half,sy-dx*half,.5)
end
function R.node(n,x,y,zoom,index,state,a,timer)
    local k=R.nodeSize(n,zoom,index);local r=47*k
    local c=state=='locked'and {160,160,160}or state=='unlocked'and {189,252,201}or {225,240,250}
    local alpha=math.min(255,(state=='locked'and 130 or 215)+index*40)
    local frame=n.big and 'war_tech_frame_big'or 'war_tech_frame_small'
    -- 完整圆形底、细同心断弧；大节点另有点阵外环，不使用粗光晕或方形框。
    SetImageState(frame,'',a*alpha,unpack(c));Render(frame,x,y,0,r/190)
    SetImageState('war_tech_'..n.icon,'',a*math.min(255,(state=='locked'and 105 or 230)+index*25),255,255,255)
    Render('war_tech_'..n.icon,x,y,0,k*.25*256/sizes[n.icon])
end
-- 闪电直接画成符号，避免各平台字体缺少 emoji 字形。
function R.lightning(x,y,size,a,c)
    SetImageState('white','',a,unpack(c))
    local function triangle(ax,ay,bx,by,cx,cy)
        Render4V('white',x+ax*size,y+ay*size,.5,x+bx*size,y+by*size,.5,
            x+cx*size,y+cy*size,.5,x+cx*size,y+cy*size,.5)
    end
    triangle(3,10,-6,-1,1,-1);triangle(-1,1,6,1,-3,-10)
end
function R.points(points,x,y,a)
    local value='× '..points
    local width=textWidth(value)*.8
    R.lightning(x-width-15,y,.8,a,{255,227,132})
    R.text(value,x,y,.8,{255,227,132},a,'title','right','vcenter')
end
local function controlIcon(kind,x,y,a,c)
    local function bar(l,r,b,t)R.rect(x+l,x+r,y+b,y+t,a,c)end
    if kind=='minus'or kind=='plus'then
        bar(-6,6,-.8,.8)
        if kind=='plus'then bar(-.8,.8,-6,6)end
    elseif kind=='overview'then
        R.arc(x,y,6,0,360,1,a,c)
        R.arc(x,y,10,15,60,1,a,c);R.arc(x,y,10,105,60,1,a,c)
        R.arc(x,y,10,195,60,1,a,c);R.arc(x,y,10,285,60,1,a,c)
    elseif kind=='home'then
        R.arc(x,y,8,35,285,1.2,a,c)
        SetImageState('white','',a,unpack(c))
        Render4V('white',x+8,y+7,.5,x+1,y+8,.5,x+7,y+1,.5,x+7,y+1,.5)
    end
end
function R.button(b,a,index,enabled)
    local x,y=(b.x1+b.x2)/2,(b.y1+b.y2)/2
    local k=index or 0;local s=1+k*.01
    local alpha=a*(enabled and 200 or 70)
    local c={200-k*10,200+k*40,200-k*10}
    SetImageState('war_tech_button','',alpha,200-k*50,200,200-k*50)
    Render('war_tech_button',x,y,0,s*(b.x2-b.x1)/487,s*(b.y2-b.y1)/124)
    if b.kind then controlIcon(b.kind,x,y,alpha,c)
    elseif b.cost then
        R.text(b.label,x-8,y+.5,.65+k*.03,c,alpha,'title')
        local width=textWidth(b.label)*(.65+k*.03)
        R.lightning(x-8+width/2+11,y,.55,alpha,c)
    else R.text(b.label,x,y+.5,.65+k*.03,c,alpha,'title')end
end
function R.describe(o,n,box,state,rows)
    local x1,x2,y1,y2=box.l,box.r,box.b,box.t
    local ky=box.header;local a1,a2=o.alpha,o.alpha*o.detailAlpha
    local c=R.color(state)
    -- 保留参考面板的图像/标题分栏，正文只显示科技效果。
    R.rect(x1,x2,y1,y2,a1*180,{10,10,10})
    SetImageState('white','',a1*255,255,255,255)
    misc.RenderOutLine('white',x1,x2,y2,y1,0,1.3)
    RenderRect('white',x1,x2,y2-ky-.7,y2-ky+.7)
    RenderRect('white',x1+ky-.7,x1+ky+.7,y2-ky,y2)
    SetImageState('war_tech_'..n.icon,'',a2*255,255,255,255)
    Render('war_tech_'..n.icon,x1+ky/2,y2-ky/2,0,(ky-6)/sizes[n.icon])
    R.text(n.name,(x1+ky+x2)/2,y2-ky/2,.40,c,a2*255,'big_text')
    SetRenderRect(x1,x2,y1,y2-ky-1,x1,x2,y1,y2-ky-1)
    for i,row in ipairs(rows)do
        R.text(row,x1+12,y2-ky-12-(i-1)*20,.725,{230,230,230},a2*230,'title','left','top')
    end
    SetRenderRect(0,screen.width,0,screen.height,0,screen.width,0,screen.height)
    brightOutline(x1,x2,y1,y2,18,a2*(sin(o.timer*3)*20+40),c)
end
return R
