-- 加载页只负责显示：底图、遮罩、标题、说明、署名、提示、读条和状态互相独立。
local M={config=dofile('THlib/UI/loading_config.lua')}
local C=M.config
local imageWidth,imageHeight,cache
local function measure(font,text)
    if AndroidPlatform then return FindResFont(font):calcSize(text).x*.5 end
    if CalcTextSize then return (CalcTextSize(font,text)) end
    -- Sub 的TTF绘制固定乘半倍缩放，测量也使用同一口径。
    local renderer=lstg.FontRenderer
    renderer.SetFontProvider(font);renderer.SetScale(.5,.5)
    return (renderer.MeasureTextAdvance(text))
end
local function color(value) return Color(unpack(value)) end
local function lerpColor(a,b,t)
    return Color(a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t,a[3]+(b[3]-a[3])*t,a[4]+(b[4]-a[4])*t)
end
function M.prepare()
    if imageWidth then return end
    LoadImageFromFile('loading',C.background.file)
    imageWidth,imageHeight=GetTextureSize('loading')
    assert(imageWidth>0 and imageHeight>0,'加载底图尺寸无效')
end
function M.invalidate() cache=nil end
function M.backgroundScale(width,height,iw,ih,portrait)
    return math.max(width/iw,height/ih)*(portrait and C.background.portraitScale or C.background.landscapeScale)
end
function M.wrap(text,font,size,width)
    local lines,line={},''
    for char in text:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        if char=='\n' then lines[#lines+1]=line;line=''
        elseif char~='\r' then
            if line~='' and measure(font,line..char)*size>width then
                lines[#lines+1]=line;line=char
            else line=line..char end
        end
    end
    lines[#lines+1]=line
    return lines
end
local function block(style,text,width,portrait,fit)
    local size=(portrait and style.portraitSize or style.landscapeSize)*(fit or 1)
    local lines=M.wrap(text,style.font,size,width)
    return {style=style,lines=lines,size=size,step=style.lineHeight*size,height=#lines*style.lineHeight*size}
end
local function reserveTips(tip,width,portrait,fit)
    local height=tip.height
    for _,text in ipairs(C.tips) do
        height=math.max(height,block(C.tip,C.tip.prefix..text,width,portrait,fit).height)
    end
    return math.max(height,block(C.tip,C.tip.prefix..C.battleTip,width,portrait,fit).height)
end
function M.layout(state,portrait,width,height)
    M.prepare()
    if cache and cache.width==width and cache.height==height and cache.portrait==portrait
        and cache.tipText==state.text and cache.maximum==state.maxindex then return cache end
    local p={width=width,height=height,portrait=portrait,tipText=state.text,maximum=state.maxindex}
    p.imageScale=M.backgroundScale(width,height,imageWidth,imageHeight,portrait)
    local template=portrait and C.portrait or C.landscape
    local textWidth=width-2*template.margin
    local function blocks(fit)
        p.title=block(C.title,C.title.text,textWidth,portrait,fit)
        p.description=block(C.description,C.description.text,portrait and textWidth or C.landscape.descriptionWidth*width/960,portrait,fit)
        p.credits=block(C.credits,C.credits.text,textWidth,portrait,fit)
        p.tip=block(C.tip,C.tip.prefix..state.text,portrait and textWidth or C.landscape.tipWidth*width/960,portrait,fit)
        p.tipHeight=reserveTips(p.tip,portrait and textWidth or C.landscape.tipWidth*width/960,portrait,fit)
        p.status=block(C.status,C.status.text..string.rep('.',C.status.maxDots),textWidth,portrait,fit)
        p.progress=block(C.progress,C.progress.format:format(100,state.maxindex,state.maxindex),
            portrait and textWidth-8 or C.landscape.barWidth*width/960-8,portrait,fit)
    end
    if portrait then
        local function total(fit)
            blocks(fit)
            return p.title.height+p.description.height+p.credits.height+p.tipHeight+C.progress.height*fit+p.status.height
                +(template.titleGap+template.descriptionGap+template.creditsGap+template.tipGap+template.barGap+2*template.padding)*fit
        end
        local full=total(1)
        local fit=math.min(1,(height-2*template.margin)/full)
        full=total(fit)
        local top=height*template.centerY+full/2
        p.panelTop=top
        local cursor=top-template.padding*fit
        local function place(row,gap)
            row.y=cursor-row.height/2;cursor=cursor-row.height-gap*fit
        end
        place(p.title,template.titleGap);place(p.description,template.descriptionGap);place(p.credits,template.creditsGap)
        -- 固定整组提示高度，随机提示换行数不同也不挪动其余组件。
        p.tip.y=cursor-p.tipHeight/2;cursor=cursor-p.tipHeight
        p.panelBottom=cursor-template.padding*fit
        cursor=p.panelBottom-template.tipGap*fit
        p.barHeight=C.progress.height*fit;p.barY=cursor-p.barHeight/2
        p.status.y=p.barY-p.barHeight/2-template.barGap*fit-p.status.height/2
        p.left,p.right=template.margin,width-template.margin
    else
        blocks(1)
        local scale=height/540
        p.title.y,p.description.y,p.credits.y=template.titleY*scale,template.descriptionY*scale,template.creditsY*scale
        p.tip.y,p.barY,p.status.y=template.tipY*scale,template.barY*scale,template.statusY*scale
        p.panelTop,p.panelBottom=template.panelTop*scale,template.panelBottom*scale
        p.barHeight=C.progress.height
        p.left,p.right=(width-template.barWidth*width/960)/2,(width+template.barWidth*width/960)/2
    end
    cache=p;return p
end
local function drawText(row,center,override)
    local style=row.style
    for i,text in ipairs(row.lines) do
        local y=row.y+(#row.lines-1)*row.step/2-(i-1)*row.step
        if style.shadow then
            local s=style.shadow
            ui:RenderText(style.font,text,center+s.x,y+s.y,row.size,color(s.color),'centerpoint')
        end
        ui:RenderText(style.font,text,center,y,row.size,override or color(style.color),'centerpoint')
    end
end
function M.render(state,portrait)
    local width,height=screen.width,screen.height
    local p=M.layout(state,portrait,width,height)
    local center=width/2
    SetImageState('white','',Color(255,0,0,0));RenderRect('white',0,width,0,height)
    SetImageState('loading','',Color(255,255,255,255));Render('loading',center,height/2,0,p.imageScale,p.imageScale)
    SetImageState('white','',color(C.panel.color));RenderRect('white',0,width,p.panelBottom,p.panelTop)
    drawText(p.title,center);drawText(p.description,center);drawText(p.credits,center)
    local tipColor=C.tip.color
    drawText(p.tip,center,Color(tipColor[1],tipColor[2],tipColor[3],tipColor[4]+C.tip.blinkBlue*sin(state.timer*2)))
    local fraction=math.max(0,math.min(state.index/state.maxindex,1))
    local half=p.barHeight/2;local inset=C.progress.border
    SetImageState('white','',color(C.progress.borderColor));RenderRect('white',p.left,p.right,p.barY-half,p.barY+half)
    SetImageState('white','',color(C.progress.backgroundColor));RenderRect('white',p.left+inset,p.right-inset,p.barY-half+inset,p.barY+half-inset)
    SetImageState('white','',lerpColor(C.progress.fillStart,C.progress.fillEnd,fraction))
    RenderRect('white',p.left+inset,p.left+inset+fraction*(p.right-p.left-2*inset),p.barY-half+inset,p.barY+half-inset)
    ui:RenderText(C.progress.font,C.progress.format:format(fraction*100,math.min(state.index,state.maxindex),state.maxindex),
        center,p.barY,p.progress.size,lerpColor(C.progress.textStart,C.progress.textEnd,fraction),'centerpoint')
    local dots=math.floor(state.timer/C.status.dotFrames)%C.status.maxDots+1
    ui:RenderText(C.status.font,C.status.text..string.rep('.',dots),center,p.status.y,p.status.size,color(C.status.color),'centerpoint')
end
return M
