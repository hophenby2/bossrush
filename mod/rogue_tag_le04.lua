-- Le04 1.20f副事件框：逐行30帧错位、50帧减速滑入、上下裁切。
-- 词条始终使用实时文本，素材与音效来源见Resources/UI/le04_tags/sources.json。
local T={DURATION=307,INTERVAL=30}
function T.duration(count)
    -- 每少一行，省去30帧入场错位与10帧反向退场错位，末行停留时长不变。
    return T.DURATION-(4-count)*(T.INTERVAL+10)
end
local Titles=dofile('mod/rogue_titles.lua')
local path='Resources/UI/le04_tags/'
local fx,target='rogue_tag_le04_clip','rogue_tag_le04_layer'
local textTarget=target..'_text'
local ready=false
function T.prepare()
    if ready then return end
    local previous=GetResourceStatus();SetResourceStatus('global')
    LoadTexture('rogue_tag_le04_frame_1',path..'sub_event_waku_01.png')
    for i=0,3 do LoadSound('rogue_tag_le04_note_'..i,path..('sub_event_%02d.wav'):format(i)) end
    CreateRenderTarget(target);CreateRenderTarget(textTarget);LoadFX(fx,'shader/le04_tag_clip.hlsl')
    SetResourceStatus(previous);ready=true
end
function T.frame(s)
    local row=(s.age-51)/30
    if row>=0 and row==math.floor(row) and row<#s.rows and row+1>(s.tag_sound_index or 0) then
        PlaySound('rogue_tag_le04_note_'..row,1,0)
        s.tag_sound_index=row+1
    end
end
function T.sourceX(age,row)
    -- 原程序0x4174a5与0x41801f：速度5起步，50帧内每帧减0.096，再以0.2缓移。
    local t=math.max(0,age-row*30);local n=math.min(50,t)
    local exit=math.max(0,age-350)
    return 50+row*6+5*n-.096*n*(n+1)/2+math.max(0,t-50)*.2+.16*exit*(exit+1)/2
end
function T.layout(s,terms,colors)
    local rows={};local presentation=Titles.presentationLayout(#s.rows)
    local scale=presentation.tagScale
    local exitAge=s.age+T.DURATION-T.duration(#s.rows)
    for i,id in ipairs(s.rows)do
        local slot=i-1;local age=s.age-slot*30;local term=terms[id]
        -- 原绘制0x40cdcd/0x40ce22；原场地上沿偏移20，文字比底框中心低5像素。
        local clip=math.min(25,age<100 and 4*age-170 or 25,
            exitAge>=250 and (346-exitAge)*5-225-slot*50 or 25)
        local text=term.text:upper()
        rows[i]={text=text,color=colors[term.kind],slot=slot,
            x=presentation.centerX+(T.sourceX(s.age,slot)-200)*scale,
            y=presentation.tagY+((#s.rows-1)*25-slot*50)*scale,
            size=scale*math.min(2,280/math.max(1,Titles.textWidth(text))),
            scale=scale,clip=clip,alpha=clip>-25 and 255 or 0}
    end
    return rows
end
function T.render(s,terms,colors)
    T.prepare()
    local rows=T.layout(s,terms,colors)
    Titles.canvas(function()
        PushRenderTarget(target);RenderClear(Color(0,0,0,0))
        local bounds={}
        for i=1,4 do bounds[i]={1,1,0,0} end
        for i,r in ipairs(rows)do if r.alpha>0 then
            local l,rr,t,b=r.x-150*r.scale,r.x+150*r.scale,r.y+25*r.scale,r.y-25*r.scale
            local v=r.slot*50;local white=Color(255,255,255,255)
            RenderTexture('rogue_tag_le04_frame_1','',
                {l,t,.5,0,v,white},{rr,t,.5,300,v,white},
                {rr,b,.5,300,v+50,white},{l,b,.5,0,v+50,white})
            -- 外框先于ObjRender绘制；合成时裁到战斗视口，避免词条跨到外框上。
            local w=lstg.world
            bounds[i]={math.max(l,w.scrl)/screen.width,math.max(r.y-r.clip*r.scale,w.scrb)/screen.height,
                math.min(rr,w.scrr)/screen.width,math.min(t,w.scrt)/screen.height}
        end end
        PopRenderTarget(target)
        -- 文字单独捕获，保持白字黑边；只给共用底图染色，仍在一次后处理中合成。
        PushRenderTarget(textTarget);RenderClear(Color(0,0,0,0))
        for _,r in ipairs(rows) do if r.alpha>0 then
            ui:RenderText('title',r.text,r.x,r.y-5*r.scale,r.size,Color(255,255,255,255),'centerpoint')
        end end
        PopRenderTarget(textTarget)
        for i=1,4 do
            local color=rows[i] and rows[i].color or {255,255,255}
            -- Mac的Metal纹理UV从上向下，GLES纹理从下向上；w仅供GLSL换算裁切坐标。
            bounds[i+4]={color[1]/255,color[2]/255,color[3]/255,AndroidPlatform and BossRushDesktop and 1 or 0}
        end
        -- 四行共用裁切和底图染色，文字无需烘焙成图片。
        PostEffect(fx,target,6,'',bounds,{{textTarget,6}})
    end)
end
return T
