-- Text-only interludes from the supplied release. Only full sequences invoke them.
local function text(value,x,y,size,color,anchor)
    ui:RenderText('title',value,x,y,size,color,anchor,'vcenter','noclip')
end
local function split(row)
    local lines={}
    for i=2,#row do
        local line,amount='',0
        for char in row[i]:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
            local size=#char==1 and 1 or 2
            if amount+size>41 then lines[#lines+1]=line;line,amount='',0 end
            line,amount=line..char,amount+size
        end
        if line~='' then lines[#lines+1]=line end
    end
    return lines
end
local Panel=Class(object,{
    init=function(o,media,row)
        o.layer,o.group,o.bound,o.colli=LAYER.TOP,GROUP.GHOST,false,false
        o.stats=media.stats
        o.actor=media.image('boss',media.boss(row,false),0)
        o.pilot=media.image('pilot',media.portrait(row.character),0)
    end,
    render=function(o)
        if not o.lines then return end
        o.stats.storyDraws=(o.stats.storyDraws or 0)+1
        local function rect(x1,x2,y1,y2,c)
            SetImageState('white','',c)
            RenderRect('white',x1,x2,y1,y2)
        end
        local pale=Color(255,255,250,239)
        local accent=Color(255,170,219,251)
        local height=math.max(2,#o.lines)*22
        rect(-192,192,-224,224,Color(90,5,8,21))
        rect(-186,186,-194,-118+height,Color(231,8,12,24))
        rect(-186,186,-120+height,-118+height,accent)
        SetImageState('white','',Color(255,255,255,255))
        Render(o.pilot,-96,4,0,1.6)
        Render(o.actor,92,92,0,1.4)
        text(o.speaker,-173,-136+height,.78,accent,'left')
        text(o.counter,173,-136+height,.62,accent,'right')
        for i,line in ipairs(o.lines)do text(line,-173,-140+height-22*i,.66,pale,'left')end
        if o.ending then text(o.ending,0,190,.72,pale,'center') end
        text('射击继续    低速＋射击跳过',0,-210,.62,pale,'center')
    end
})
return function(game,media)
    local scripts={}
    return function(row,part,ending,locked)
        local route=row.character
        if not scripts[route] then
            scripts[route]=dofile(('Resources/LenEn/Le%02d/story-%d.lua'):format(game.game,route))
        end
        local chapter=assert(scripts[route][ending and 99 or row.stage])
        local index,held=1,0
        local panel=New(Panel,media,row)
        local field=media.field({stage=row.stage})
        local p=player
        local was=p.dialog
        p.dialog,p.lenenStory=true,true
        media.stats.dialogues=(media.stats.dialogues or 0)+1
        while IsValid(panel) and not stage.current_stage.sequence_finished do
            local scene=assert(chapter[part])
            local line=scene[index]
            if not line then break end
            panel.speaker=line[1]
            panel.counter=('%d / %d'):format(index,#scene)
            panel.lines=split(line)
            if ending then
                local label=({'ALL CLEAR','Bad End','ALL CLEAR II'})[part+1]
                panel.ending=locked and label or '◀  '..label..'  ▶'
            end
            task.Wait()
            local fire=KeyIsDown('shoot')
            held=fire and held+1 or 0
            if held>=24 and KeyIsDown('slow') then break end
            if ending and not locked and (KeyIsPressed('left') or KeyIsPressed('right')) then
                part=(part+(KeyIsPressed('left') and -1 or 1))%math.min(game.game+1,3)
                index=1
            elseif KeyIsPressed('shoot') or held>=30 and held%8==0 then index=index+1 end
        end
        if IsValid(p) then p.dialog,p.lenenStory=was,nil end
        if IsValid(field) then object.RawDel(field) end
        if IsValid(panel) then object.RawDel(panel) end
    end
end
