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
function M.wrap(text,font,size,width,keepGroups)
    local tokens,word={},''
    local function flush()
        if word~='' then tokens[#tokens+1]=word;word='' end
    end
    local closing={['，']=true,['。']=true,['；']=true,['：']=true,['！']=true,['？']=true,['）']=true,['》']=true}
    for char in text:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        if char=='\r' then
        elseif char=='\n' or char==' ' or char=='\t' or char=='　' then
            flush();tokens[#tokens+1]=char=='\n' and char or ' '
        elseif keepGroups or #char==1 and char:match("^[%w_'-]$") then word=word..char
        else
            flush()
            if closing[char] and tokens[#tokens] and tokens[#tokens]~=' ' and tokens[#tokens]~='\n' then
                tokens[#tokens]=tokens[#tokens]..char
            else tokens[#tokens+1]=char end
        end
    end
    flush()
    local lines,line={},''
    local function newline() lines[#lines+1]=line:gsub(' +$','');line='' end
    for _,token in ipairs(tokens) do
        if token=='\n' then newline()
        elseif token==' ' then
            if line~='' and line:sub(-1)~=' ' then line=line..' ' end
        else
            if line~='' and measure(font,line..token)*size>width then newline() end
            if measure(font,token)*size<=width then line=line..token
            else
                -- 单个词组超过整行时才退回逐字换行，普通英文和来源名称保持完整。
                for char in token:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
                    if line~='' and measure(font,line..char)*size>width then newline() end
                    line=line..char
                end
            end
        end
    end
    newline()
    return lines
end
local function block(style,text,width,portrait,fit)
    local size=(portrait and style.portraitSize or style.landscapeSize)*(fit or 1)
    if style.singleLine then
        local longest=0
        for line in (text..'\n'):gmatch('(.-)\n') do longest=math.max(longest,measure(style.font,line)) end
        if longest>0 then size=math.min(size,width/longest) end
    end
    local lines=M.wrap(text,style.font,size,width,style.keepGroups)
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
    local available=width-2*template.margin
    local function span(value) return math.min(available,value) end
    local textWidth=span(template.textWidth)
    local function blocks(fit)
        p.title=block(C.title,C.title.text,textWidth,portrait,fit)
        p.subtitle=block(C.subtitle,C.subtitle.text,textWidth,portrait,fit)
        p.description=block(C.description,C.description.text,span(template.descriptionWidth),portrait,fit)
        p.credits=block(C.credits,C.credits.text,span(template.creditsWidth),portrait,fit)
        p.tip=block(C.tip,C.tip.prefix..state.text,span(template.tipWidth),portrait,fit)
        p.tipHeight=reserveTips(p.tip,span(template.tipWidth),portrait,fit)
        p.status=block(C.status,C.status.text..string.rep('.',C.status.maxDots),textWidth,portrait,fit)
        p.progress=block(C.progress,C.progress.format:format(100,state.maxindex,state.maxindex),
            span(template.barWidth)-8,portrait,fit)
    end
    local function total(fit)
        blocks(fit)
        return p.title.height+p.subtitle.height+p.description.height+p.credits.height+p.tipHeight+C.progress.height*fit+p.status.height
            +(template.titleGap+template.subtitleGap+template.descriptionGap+template.creditsGap+template.tipGap+template.barGap+2*template.padding)*fit
    end
    local full=total(1)
    local fit=1
    if full>height-2*template.margin then
        -- 主标题可能先按宽度缩小，不能把所有组件高度视为线性变化。
        local lower,upper=0,1
        for _=1,10 do
            local middle=(lower+upper)/2
            if total(middle)<=height-2*template.margin then lower=middle else upper=middle end
        end
        fit=lower;full=total(fit)
    end
    local center=math.max(full/2+template.margin,math.min(height-full/2-template.margin,height*template.centerY))
    p.panelTop=center+full/2
    local cursor=p.panelTop-template.padding*fit
    local function place(row,gap)
        row.y=cursor-row.height/2;cursor=cursor-row.height-gap*fit
    end
    place(p.title,template.titleGap);place(p.subtitle,template.subtitleGap)
    place(p.description,template.descriptionGap);place(p.credits,template.creditsGap)
    -- 固定整组提示高度，随机提示换行数不同也不挪动其余组件。
    p.tip.y=cursor-p.tipHeight/2;cursor=cursor-p.tipHeight
    p.panelBottom=cursor-template.padding*fit
    cursor=p.panelBottom-template.tipGap*fit
    p.barHeight=C.progress.height*fit;p.barY=cursor-p.barHeight/2
    p.status.y=p.barY-p.barHeight/2-template.barGap*fit-p.status.height/2
    local barWidth=span(template.barWidth)
    p.left,p.right=(width-barWidth)/2,(width+barWidth)/2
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
    drawText(p.title,center);drawText(p.subtitle,center);drawText(p.description,center);drawText(p.credits,center)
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
