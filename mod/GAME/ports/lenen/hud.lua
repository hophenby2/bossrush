-- Le01 / Le02 1.20a and Le03 1.21a. Screen-space coordinates use the original 640 x 480
-- render target, origin at the upper left. Never change the simulation world.
local H={}
local floor,min,max,ceil=math.floor,math.min,math.max,math.ceil
local function portrait()
    return AndroidPortrait and AndroidPortrait.enabled()
end
function H.active(scene)
    scene=scene or stage.current_stage
    if not scene or scene.is_menu or not scene.group or scene.group.sequence_native~='lenen' then return end
    local v=lstg.var
    if not v or v.sequence_practice_chapter or not v.sequence_key then return end
    local port=GameContent and GameContent.ports[scene.level]
    if port and port.lenen and port.hudInstalled then return port end
end
local function viewport()
    local z=min(screen.width/640,screen.height/480)
    if portrait() then z=min(1,z) end
    return (screen.width-640*z)/2,(screen.height-480*z)/2,z
end
function H.layout()
    local x,y,z=viewport()
    local w=lstg.world
    w.scrl,w.scrr=x+32*z,x+416*z
    w.scrb,w.scrt=y+16*z,y+464*z
end
local function texture(h,name)
    local tex=h.textures[name]
    if tex and CheckRes('tex',tex) then return tex end
    tex='lenen-panel-'..h.game..'-'..name
    if not CheckRes('tex',tex) then
        LoadTexture(tex,h.root..name..'.png')
    end
    h.textures[name]=tex
    return tex
end
local white=Color(255,255,255,255)
local black=Color(255,0,0,0)
local grey=Color(255,150,150,150)
local life=Color(255,189,45,25)
local bomb=Color(255,144,205,244)
local function rect(x,y,w,h,c)
    if w<=0 or h<=0 then return end
    SetImageState('white','',c)
    RenderRect('white',x,x+w,480-y-h,480-y)
    SetImageState('white','',white)
end
local function sprite(h,name,x,y,w,height,c,u,sw)
    local id=texture(h,name)
    local tw,th=GetTextureSize(id)
    w,height=w or tw,height or th
    c,u,sw=c or white,u or 0,sw or tw
    local top=480-y
    RenderTexture(id,'',{x,top,.5,u,0,c},{x+w,top,.5,u+sw,0,c},
        {x+w,top-height,.5,u+sw,th,c},{x,top-height,.5,u,th,c})
end
local function text(value,x,y,scale,anchor,c)
    ui:RenderText('title',value,x,480-y,scale,c or white,anchor or 'left','vcenter','noclip')
end
local function digit(h,key,d,x,y,scale,color)
    local sw=key=='score' and 18 or 15
    local sh=key=='score' and 23 or key=='clock' and 16 or 19
    local w,ht=sw*scale,sh*scale
    sprite(h,key,x-w/2,y-ht/2,w,ht,color,sw*d,sw)
end
local function number(h,value,key,x,y,n,step,scale,grouped)
    value=max(0,floor(value or 0))
    for i=1,n do
        local d=value%10
        digit(h,key,d,x,y,scale+.1,black)
        digit(h,key,d,x,y,scale,white)
        x=x-step
        if grouped and i<n and i%3==0 then
            rect(x+4,y+7,2,3,white)
            rect(x+3,y+10,2,2,white)
            x=x-5
        end
        value=floor(value/10)
    end
end
local function stars(h,value,y,color)
    value=max(0,floor(value))
    for i=0,8 do
        sprite(h,'star',491+16*i,y,13,13,black)
        if i<value then sprite(h,'star',491+16*i,y,13,13,color) end
    end
    if value>9 then
        rect(597,y-2,38,17,Color(200,0,0,0))
        text('×'..value,633,y+6,.58,'right',color)
    end
end
local function powerBar(h,power)
    local tone=h.game==1 and grey or Color(255,138,152,129)
    rect(498,256,100,20,tone)
    rect(499,257,98,18,black)
    rect(499,257,min(98,floor(power/5)),18,white)
    digit(h,'small',floor(power/100)%10,506,264,1,tone)
    rect(514,271,2,3,tone)
    digit(h,'small',floor(power/10)%10,527,266,.9,tone)
    digit(h,'small',power%10,538,266,.9,tone)
end
local function flower(h,value)
    sprite(h,'flower',470,288)
    for i=0,ceil(value/1000)-1 do
        local name='petal'..i
        sprite(h,name,470,288)
        local alpha=min(205,floor((value-i*1000)*205/1000))
        sprite(h,name,470,288,nil,nil,Color(alpha,180,0,0))
    end
    sprite(h,'heart',486,307)
end
local function panel(h,port)
    local v=lstg.var
    local s=NativePlayers.state()
    local machine=s and s.lenen and NativePlayers.machine(s.level,v.native_player_id)
    local pilot=machine and machine.character or h.entry.character
    local lives,bombs,power,flash,points,total,cloud
    if machine then
        lives,bombs=s.life,s.bombs
        power,flash=s.power,s.flash/(s.flashMax or 6000)
        points,total,cloud=s.points,s.totalPoints,s.flower
    else
        lives=ui.RunHUD.spareLives()
        bombs,flash=GameDrops.bombState()
        power=floor(GameDrops.power()*100+.5)
    end
    sprite(h,'frame'..(h.game==1 and pilot or 0),0,0)
    sprite(h,'labels',0,0)
    local score=v.score or 0
    number(h,max(score,lstg.tmpvar.hiscore or 0,90000),'score',615,47,9,18,.8,true)
    number(h,score,'score',615,82,9,18,.8,true)
    stars(h,lives,105,life)
    stars(h,bombs,134,bomb)
    if machine then
        number(h,total,'small',614,177,8,15,1,true)
        number(h,points,'small',614,206,8,15,1,true)
    else
        text('—',614,177,.6,'right')
        text('—',614,206,.6,'right')
    end
    number(h,v.graze,'small',584,233,6,15,1,false)
    powerBar(h,power)
    rect(9,201,12,258,black)
    local fill=floor(258*min(1,max(0,flash)))
    rect(9,459-fill,12,fill,white)
    local strip=texture(h,'flash')
    RenderTexture(strip,'',{7.5,20,.5,260,15,white},{7.5,280,.5,0,15,white},
        {22.5,280,.5,0,0,white},{22.5,20,.5,260,0,white})
    if h.game==2 then flower(h,min(5000,max(0,cloud or 0))) end
    if h.game==3 and machine then
        sprite(h,'vessel',455,277,149,138)
        local tint=s.bottle>0 and Color(255,255,230,148) or white
        text(tostring(s.souls),530,335,1,'center',tint)
        text(('%.2f'):format(s.reservePower/100),530,367,.72,'center')
    end
    local key='mode'..h.entry.rank
    local w,ht=GetTextureSize(texture(h,key))
    sprite(h,key,530-w/2,440-ht/2)
    local active=port.media.active
    if active and ht<=36 then
        local caption=port.routes[pilot+1]
        if not machine then caption=v.rep_player or caption end
        rect(424,410,210,15,Color(150,0,0,0))
        text(caption,529,417,.69,'center')
    end
    text(('%.2ffps'):format(GetFPS()),638,470,.8,'right')
    local intro=active and active.banner
    if intro and IsValid(intro) and intro.text then
        sprite(h,'border',32,101,384,30,Color(96,255,255,255),33,384)
        rect(427,25,211,444,Color(200,0,0,0))
        Render(intro.text,532.5,233)
    end
    local stats=port.media.stats
    stats.hud=(stats.hud or 0)+1
    stats.hudRank=h.entry.rank
    stats.hudPilot=pilot
    if cloud then stats.hudFlower=max(stats.hudFlower or 0,cloud) end
    stats.hudLayout=portrait() and 'portrait' or 'landscape'
end
local function boss(h,b,port)
    local session=b.lenen
    local row=session.row
    local left=max(0,row.ticks-session.tick)
    -- Le02's final spells start at 120 and 203 seconds. Reserve the third
    -- digit for the entire phase so the HP bar never jumps at 99 seconds.
    local digits=row.ticks>=6000 and 3 or 2
    local span=324-13*(digits-2)
    local width=span*min(1,max(0,b.hp/b.maxhp))
    rect(37,21,span,4,Color(200,24,15,19))
    rect(37,21,width,2,Color(255,255,220,220))
    rect(37,23,width,2,Color(255,255,112,112))
    number(h,floor(left/60),'clock',384,26,digits,13,.9)
    rect(391,32,2,3,white)
    number(h,floor(left%60*100/60),'clock',412,30,2,10,.6)
    if row.effect>0 then
        sprite(h,'spell',170,19,nil,nil,Color(255,165,148,142))
        text(('[ %02d / %02d ]'):format(row.spellNo,row.spellCount),41,39,.72)
        local title=session.title or row.title
        local size=min(.8,284/(16*max(1,select(2,title:gsub('[^\128-\191]','')))))
        text(title,401,39,size,'right')
    end
    sprite(h,'enemy',199+b.x,464)
    local stats=port.media.stats
    stats.hudBoss=(stats.hudBoss or 0)+1
end
function H.frame()
    H.layout()
    SetViewMode('ui')
    RenderClear(black)
    SetViewMode('world')
end
function H.draw(port)
    local scene=stage.current_stage
    local h=scene.lenenPanel
    local key=lstg.var.sequence_key
    if not h or h.key~=key then
        h={game=port.game,key=key,entry=assert(OriginalSequence.catalog.get(key)),
            textures={},root=('Resources/LenEn/Le0%d/hud/'):format(port.game)}
        scene.lenenPanel=h
    end
    local x,y,z=viewport()
    SetViewMode('ui')
    SetRenderRect(0,640,0,480,x,x+640*z,y,y+480*z)
    panel(h,port)
    for _,b in ipairs(boss_group or {}) do
        if IsValid(b) and b.lenen and not b.lenen.row.road and b.maxhp and b.maxhp>0 then
            boss(h,b,port)
        end
    end
    SetViewMode('world')
end
return H
