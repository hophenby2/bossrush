-- 三端竖屏只改变显示和输入映射，世界坐标、弹速、判定与录像输入保持原值。
-- 菜单复用横屏绘制，只移动和缩放组件；触区使用同一份坐标变换。
local Status=AffixStatus or dofile('THlib/UI/affix_status.lua')
local P={controls={},touches={},pending={},TOP_INSET=46,BOSS_BOTTOM_INSET=32,worldViews=setmetatable({},{__mode='k'})}
local WIDTH=540
function P.enabled()
    local selected=setting and (P.desktop and setting.desktopPortrait or not P.desktop and setting.androidPortrait)
    return selected==true and setting.resy>setting.resx and (not P.desktop or setting.mod~='launcher')
end
function P.cardHeader(slot)
    local w=lstg.world
    local right=w.scrr-12
    return {right=right,nameRight=right-52,nameWidth=w.scrr-w.scrl-76,
        y=w.scrt-68-((slot or 1)-1)*26,timerWidth=44}
end
function P.configure(s)
    if P.desktop then return DesktopPortrait.configure(s) end
    local enabled=s.androidPortrait~=false
    if P.requested==enabled then return end
    local ok,result,message=pcall(function()
        return require('cocos.cocos2d.luaj').callStaticMethod('org/bossrush/hd/BossRushActivity',
            'configurePortrait',{enabled},'(Z)V')
    end)
    if ok and result then P.requested=enabled
    else lstg.SystemLog('BOSSRUSH_ORIENTATION: '..tostring(message or result)) end
end
-- 新六作中，整张原生界面与场地使用同一缩放，保留右侧原作HUD及其资源计数。
-- PC-98像素上传已自行缩放；TH12/16的屏幕层则在applyMenuView中映射原始640画布。
local function lenenPanel()
    local h=ui and ui.OriginalHUD and ui.OriginalHUD.lenen
    return h and h.active()
end
function P.originalCanvas()
    if not P.enabled() then return end
    if lenenPanel() then return 480,32 end
    for _,row in ipairs({{TH47,400,2},{TH48,400,4},{TH49,400,5},{TH45,480,12},{TH46,480,16}}) do
        local game,height,id=row[1],row[2],row[3]
        if game and game.hud and game.hud.active() then
            return height,id==16 and P.originalLeft or 32
        end
    end
end
function P.layoutOriginal(left,height)
    local scale=math.min(1,screen.width/640,screen.height/height)
    local ox,top=(screen.width-640*scale)/2,(screen.height+height*scale)/2
    local w=lstg.world
    w.scrl,w.scrr=ox+left*scale,ox+(left+384)*scale
    w.scrb,w.scrt=top-(height-16)*scale,top-16*scale
end
function P.layoutWorld()
    local w=lstg.world
    if not w then return end
    if not P.worldViews[w] then
        P.worldViews[w]={w.scrl,w.scrr,w.scrb,w.scrt}
    end
    local height,left=P.originalCanvas()
    if height then P.layoutOriginal(left or 32,height);return end
    local panel=SequenceResources and SequenceResources.state() and ui and ui.OriginalHUD and ui.OriginalHUD.portraitHeight() or 0
    if NativePlayers and NativePlayers.enabled() and ui and ui.NativeHUD then panel=ui.NativeHUD.compact.height() end
    local width=panel>0 and math.min(WIDTH,(screen.height-panel-40)*(w.r-w.l)/(w.t-w.b)) or WIDTH
    local height=width*(w.t-w.b)/(w.r-w.l)
    w.scrl,w.scrr=(WIDTH-width)/2,(WIDTH+width)/2
    w.scrt=math.min((screen.height+height)/2,screen.height-panel)
    w.scrb=w.scrt-height
end
function P.restoreWorld()
    local w=lstg.world;local view=w and P.worldViews[w]
    if view then w.scrl,w.scrr,w.scrb,w.scrt=unpack(view);P.worldViews[w]=nil end
end
function P.resetScreen()
    if not P.enabled() then return false end
    local s=screen
    s.width,s.height=WIDTH,WIDTH*setting.resy/setting.resx
    s.scale,s.dx,s.dy=setting.resx/WIDTH,0,0
    s.hScale,s.vScale,s.resScale=s.scale,s.scale,setting.resx/setting.resy
    lstg.scale_3d=.007*s.scale
    ResetWorld();ResetWorldOffset();P.layoutWorld()
    return true
end
local function available(o)
    return not o.locked and not o.lock and not o.dk and o.alpha~=0
        and (not o.lockUntil or o.timer>=o.lockUntil)
end
function P.beginRender()
    P.controls={};P.modal=nil
end
function P.clearInput()
    for _,t in pairs(P.touches) do
        local o=t.hit and t.hit.owner
        if o and o.scrollTouch then o.scrollTouch=nil;o.scrollVelocity=0 end
    end
    P.controls,P.touches,P.pending={},{},{}
    P.modal,P.menuView,P.rendering,P.owner,P.closeAction=nil,nil,nil,nil,nil
end
local function control(o,x1,x2,y1,y2,action,drag,swipe)
    P.controls[#P.controls+1]={owner=o,stage=stage.current_stage,x1=x1,x2=x2,y1=y1,y2=y2,action=action,drag=drag,swipe=swipe}
end
local function contains(c,x,y) return x>=c.x1 and x<=c.x2 and y>=c.y1 and y<=c.y2 end
function P.touch(id,x,y,event)
    local menu=AndroidInput and AndroidInput.menuMode() or DesktopPortrait and DesktopPortrait.menuMode()
    if not P.enabled() or not menu then return false end
    if event=='began' then
        local hit
        for i=#P.controls,1,-1 do
            local c=P.controls[i]
            if c.stage==stage.current_stage and available(c.owner) and (not P.modal or c.owner==P.modal) and contains(c,x,y) then hit=c;break end
        end
        if hit and hit.drag and hit.owner.scrollTouch then hit=nil end
        P.touches[id]={hit=hit,x=x,y=y}
        if hit and hit.drag then P.pending[#P.pending+1]={hit=hit,x=x,y=y,drag=true,phase="began"} end
    else
        local t=P.touches[id]
        if t then
            local dx,dy=x-t.x,y-t.y
            local slop=t.hit and t.hit.swipe and 400 or 144
            if dx*dx+dy*dy>slop then t.moved=true end
            if event=='moved' and t.hit and t.hit.drag then
                P.pending[#P.pending+1]={hit=t.hit,x=x,y=y,drag=true,phase="moved"}
            elseif (event=='ended' or event=='cancelled') and t.hit and t.hit.drag then
                P.pending[#P.pending+1]={hit=t.hit,x=x,y=y,drag=true,phase=event}
            elseif event=='ended' and t.hit and t.hit.swipe and math.abs(dx)>=48 and math.abs(dx)>math.abs(dy)*1.3 then
                P.pending[#P.pending+1]={hit=t.hit,swipe=dx<0 and 1 or -1}
            elseif event=='ended' and t.hit and not t.moved and contains(t.hit,x,y) then
                P.pending[#P.pending+1]={hit=t.hit,x=x,y=y,drag=t.hit.drag~=nil}
            end
        end
        if event=='ended' or event=='cancelled' then P.touches[id]=nil end
    end
    return true
end
function P.dispatch()
    local pending=P.pending;P.pending={}
    if not P.enabled() then P.touches={};return end
    for _,event in ipairs(pending) do
        local c=event.hit
        if c.stage==stage.current_stage and available(c.owner) then
            if event.swipe then c.swipe(event.swipe)
            elseif event.drag then c.drag(event.x,event.y,event.phase) else c.action(event.x,event.y) end
        end
    end
end
local function rect(x1,x2,y1,y2,a,r,g,b)
    SetImageState('white','',Color(a,r,g,b));RenderRect('white',x1,x2,y1,y2)
end
local function label(value,x,y,size,alpha,rgb,align)
    ui:RenderText('title',tostring(value or ''),x,y,size,Color(alpha,unpack(rgb or {255,255,255})),align or 'center','vcenter')
end
local function pulse(key)
    if AndroidInput then AndroidInput.pulse(key) else DesktopPortrait.pulse(key) end
end
-- 横屏面板继续使用自己的字体、贴图、动画和选中效果。这里只变换组件的坐标。
function P.menuPoint(x,y)
    local v=P.menuView
    if not v then return x,y end
    return x*v.scale+v.x,y*v.scale+v.y
end
function P.applyMenuView()
    local v=P.menuView
    if not v then
        if not P.covering and P.enabled() and ext and not ext.StageIsMenu() then
            local height=P.originalCanvas()
            if height then
                if height==480 then
                    local scale=math.min(1,screen.width/640,screen.height/height)
                    local cx,cy=screen.width/2,screen.height/2
                    SetViewport(screen.dx,setting.resx+screen.dx,screen.dy,setting.resy+screen.dy)
                    SetOrtho(cx-cx/scale,cx+(screen.width-cx)/scale,cy-cy/scale,cy+(screen.height-cy)/scale)
                    SetImageScale(1)
                end
                return
            end
            local w=lstg.world
            SetViewport(w.scrl*screen.scale+screen.dx,w.scrr*screen.scale+screen.dx,
                w.scrb*screen.scale+screen.dy,w.scrt*screen.scale+screen.dy)
            SetOrtho(w.scrl,w.scrr,w.scrb,w.scrt)
            SetImageScale(1)
        end
        return
    end
    SetViewport(screen.dx,setting.resx+screen.dx,screen.dy,setting.resy+screen.dy)
    SetOrtho(-v.x/v.scale,(WIDTH-v.x)/v.scale,-v.y/v.scale,(screen.height-v.y)/v.scale)
    SetImageScale(1)
end
function P.coverOutside()
    if not P.enabled() or not ext or ext.StageIsMenu() then return end
    -- 下标指示器等旧组件会主动扩大自己的视口；收尾覆盖保证暂停及特效也不越过场地。
    P.covering=true;SetViewMode('ui')
    local w=lstg.world
    local height=P.originalCanvas()
    if height then
        local scale=math.min(1,screen.width/640,screen.height/height)
        local bottom,top=(screen.height-height*scale)/2,(screen.height+height*scale)/2
        rect(0,WIDTH,0,bottom,255,0,0,0);rect(0,WIDTH,top,screen.height,255,0,0,0)
        P.covering=nil;SetViewMode('ui');return
    end
    local edge=1/screen.scale -- 原生低分辨率画面放大时，留一个原生像素避免边缘插值漏色。
    rect(0,WIDTH,0,w.scrb+edge,255,0,0,0)
    rect(0,WIDTH,w.scrt-edge,screen.height,255,0,0,0)
    if NativePlayers and NativePlayers.enabled() and ui.NativeHUD then ui.NativeHUD.compact.banner()
    elseif ui.OriginalHUD and ui.OriginalHUD.portraitBanner then ui.OriginalHUD.portraitBanner() end
    P.covering=nil;SetViewMode('ui')
end
function P.bossInsetWorld()
    local w=lstg.world
    return P.TOP_INSET*(w.t-w.b)/(w.scrt-w.scrb)
end
-- 与横屏共用底部血条和指示器，仅把整组平移到场地内部。
function P.bossBottomOffsetWorld()
    local w=lstg.world
    return P.BOSS_BOTTOM_INSET*(w.t-w.b)/(w.scrt-w.scrb)
end
function P.place(cx,cy,x,y,scale)
    if not P.rendering then return end
    scale=scale or 1
    P.menuView={scale=scale,x=x-cx*scale,y=y-cy*scale}
    SetViewMode('ui')
end
function P.bind(o,x1,x2,y1,y2,action,drag)
    x1,y1=P.menuPoint(x1,y1);x2,y2=P.menuPoint(x2,y2)
    local v=P.menuView
    local function localPoint(x,y)
        if v then return (x-v.x)/v.scale,(y-v.y)/v.scale end
        return x,y
    end
    control(o,x1,x2,y1,y2,function(x,y) action(localPoint(x,y)) end,drag and function(x,y,phase)
        if v then x,y=(x-v.x)/v.scale,(y-v.y)/v.scale end
        drag(x,y,phase)
    end,P.swipeAction)
end
local function shared(o,render,bind,closeAction)
    P.rendering,P.owner,P.closeAction=true,o,closeAction
    SetViewMode('ui')
    local result=render(o)
    if bind then bind() end
    P.rendering,P.owner,P.menuView,P.closeAction=nil,nil,nil,nil
    SetViewMode('ui')
    return result
end
-- 临时排版不写回菜单状态，避免影响键盘逻辑、横竖屏切换和录像。
local function fields(o,values,fn)
    local saved={}
    for key,value in pairs(values) do saved[key]=o[key];o[key]=value end
    local result=fn()
    for key in pairs(values) do o[key]=saved[key] end
    return result
end
function P.background(alpha)
    local main=alpha==nil
    alpha=alpha or 1
    local view=P.menuView;P.menuView=nil
    SetViewMode('ui')
    local image=main and 'menu_bg' or 'sub_menu_bg'
    if CheckRes('img',image) then
        SetImageState(image,'',Color(alpha*255,255,255,255))
        local scale=math.max(screen.width/960,screen.height/540)
        Render(image,screen.width/2,screen.height/2,0,scale,scale)
    else rect(0,WIDTH,0,screen.height,255*alpha,12,21,36) end
    if main and CheckRes('img','title') then
        local t=stage.current_stage.timer or 0
        SetImageState('title','mul+add',Color(math.min(t/90,1)*255,255,255,255))
        local scale=ui.title_logo_scale*.7
        Render('title',WIDTH/2,screen.height-192+(cur_setting.easyrender and 0 or sin(t/2)*5),0,scale,scale)
    end
    P.menuView=view
    SetViewMode('ui')
end
function P.exit(o,alpha)
    local view=P.menuView;P.menuView=nil;SetViewMode('ui')
    -- 与横屏相同的左上角关闭标记，不再增加一排按钮。
    SetImageState('white','',Color(alpha*153,0,0,0));RenderRect('white',0,36,screen.height-36,screen.height)
    ui:RenderText('big_text','×',18,screen.height-15,.8,Color(alpha*255,255,255,255),'centerpoint')
    control(o,0,48,screen.height-48,screen.height,P.closeAction or function() pulse(27) end)
    P.menuView=view;SetViewMode('ui')
end
function P.mainLayout(o)
    return 232,screen.height-355,math.min(60,(screen.height-415)/#o.text)
end
function P.mainMenu(o,render)
    if o.alpha==0 then return end
    return shared(o,render,function()
        local _,top,gap=P.mainLayout(o)
        for i in ipairs(o.text) do
            local index=i
            P.bind(o,28,WIDTH-28,top-i*gap-gap/2,top-i*gap+gap/2,function()
                if not o.nopos[index] then o.pos=index;pulse(13) end
            end)
        end
        if not (GameDebug and GameDebug.enabled) then
            label(ui.version,WIDTH/2,screen.height-310,.8,o.alpha*200,{190,190,190})
            P.bind(o,WIDTH/2-150,WIDTH/2+150,screen.height-334,screen.height-286,function() pulse(KEY['8']) end)
        end
    end)
end
function P.stagePractice(o,render)
    if o.alpha==0 then return end
    return fields(o,{x=WIDTH/2,y=screen.height/2,moveUnit=300,pulseUnit=20},function()
        return shared(o,render,function()
            for i in ipairs(o.stage_selects) do
                local index=i
                local x=o.x+o.ox+(i-o.pos)*o.moveUnit
                P.bind(o,x-125,x+125,o.y-175,o.y+175,function()
                    if o.pos==index then pulse(13) else o.pos=index end
                end)
            end
            for _,direction in ipairs({-1,1}) do
                local delta=direction;local x=WIDTH/2+direction*235
                SetImageState('weapon_arrow','',Color(o.alpha*220,220,220,220))
                Render('weapon_arrow',x,o.y,delta<0 and 0 or 180,.6,.6)
                P.bind(o,x-32,x+32,o.y-48,o.y+48,function() o.pos=math.max(1,math.min(o.stage_count,o.pos+delta)) end)
            end
        end)
    end)
end
local function chooseSetting(o,group,index)
    o.menus[o.pos1].choosing=false
    o.menus[o.pos1].setting_item[o.pos2].choosing=false
    o.pos1,o.pos2=group,index
    o.menus[group].choosing=true;o.menus[group].setting_item[index].choosing=true
end
function P.settings(o,render)
    if o.alpha==0 then return end
    local saved={}
    local function layout(item,x1,x2,y1,y2)
        saved[#saved+1]={item,item.x1,item.x2,item.y1,item.y2}
        item.x1,item.x2,item.y1,item.y2=x1,x2,y1,y2
    end
    local top=screen.height-160
    local bottom=math.max(115,top-math.max(#o.menus*64,540))
    for i,group in ipairs(o.menus) do
        layout(group,24,148,top-i*64,top-(i-1)*64)
        local gap=math.min(50,(top-bottom)/#group.setting_item)
        for j,item in ipairs(group.setting_item) do layout(item,148,WIDTH-24,top-j*gap,top-(j-1)*gap) end
    end
    local result=fields(o,{x1=24,x2=WIDTH-24,y1=top,y2=bottom,dpline=148},function()
        return shared(o,render,function()
            for i,group in ipairs(o.menus) do
                local index=i
                P.bind(o,group.x1,group.x2,group.y1,group.y2,function() chooseSetting(o,index,1);PlaySound('select00') end)
            end
            for i,item in ipairs(o.menus[o.pos1].setting_item) do
                local index=i
                local x1,x2,y1,y2=item.x1,item.x2,item.y1,item.y2
                if item.max then
                    local left,right=x1+(x2-x1)/12,x2-(x2-x1)/12
                    P.bind(o,x1,x2,y1,y2,function() end,function(x)
                        chooseSetting(o,o.pos1,index)
                        local f=math.max(0,math.min(1,(x-left)/(right-left)))
                        cur_setting[item.name]=math.min(item.max,item.min+math.floor((item.max-item.min)*f/item.min_unit+.5)*item.min_unit)
                    end)
                else
                    P.bind(o,x1,x2,y1,y2,function()
                        chooseSetting(o,o.pos1,index)
                        if not item.action then cur_setting[item.name]=not cur_setting[item.name] end
                        item.otherfunction();PlaySound('select00')
                    end)
                end
            end
            P.bind(o,36,136,bottom+5,bottom+35,function()
                o.restoreDefaults();if not P.desktop then P.configure(cur_setting) end;PlaySound('select00')
            end)
        end)
    end)
    for _,v in ipairs(saved) do v[1].x1,v[1].x2,v[1].y1,v[1].y2=v[2],v[3],v[4],v[5] end
    return result
end
function P.playerSelect(o,pool,render)
    if o.alpha==0 then return end
    return shared(o,render,function()
        P.place(240,250,WIDTH/2,screen.height-300)
        if not o.fixed_player then
        P.bind(o,15,65,200,300,function() o:addpos1(-1) end)
        P.bind(o,415,465,200,300,function() o:addpos1(1) end)
        -- 轮盘上的四个扇区保持横屏的选择方式。
        P.bind(o,85,395,95,405,function(x,y)
            if (x-240)^2+(y-250)^2<155^2 then
                local angle=(math.deg(math.atan2(y-250,x-240))-o.orot)%360
                local delta=angle<45 and -1 or angle<135 and 0 or angle<225 and 1 or angle<315 and 2 or -1
                o:addpos1(delta)
            end
        end)
        end
        if o.pool_options then
            P.place(715,270,WIDTH/2,P.playerOptionsY())
            P.bind(o,505,920,423,457,function() pool.expand(o) end)
            if o.pool_expanded then for i,entry in ipairs(pool.entries(o)) do
                local index=i
                P.bind(o,entry.x,entry.x+(entry.width or 200),entry.y-14,entry.y+14,function() pool.toggle(o,index) end)
            end end
        end
        P.place(480,45,WIDTH/2,90)
        P.bind(o,370,590,17,73,function() pulse(13) end)
    end)
end
function P.playerOptionsY() return math.max(315,screen.height-710) end
function P.spellPractice(o,render)
    if o.alpha==0 then return end
    local previous=P.swipeAction
    local function switch(delta) o.touch_diff=(o.touch_diff or 0)+delta end
    P.swipeAction=switch
    control(o,0,WIDTH,0,screen.height,function()end,nil,P.swipeAction)
    local result=fields(o,{x=480,y=270},function()
        return fields(ui.menu,{sc_pr_line_height=48},function()
            return shared(o,render,function()
                P.place(480,450,WIDTH/2,screen.height-150,WIDTH/960)
                -- 与键盘走同一个逻辑帧入口，点击和手势都不在输入分发中推进菜单动画。
                P.bind(o,0,180,420,480,function() switch(-1) end)
                P.bind(o,780,960,420,480,function() switch(1) end)
                P.place(480,270,WIDTH/2,screen.height/2,.68)
                local scroll=sc_pr_menu.Scroll
                local top=255+scroll.rows*24
                P.bind(o,120,840,top-scroll.rows*48,top,function()end,function(x,y,phase)
                    scroll.touch(o,x,y,phase,48)
                end)
                P.place(480,55,WIDTH/2,140,.6)
                local function filter(field)
                    o[field]=not o[field];sc_pr_menu.TweakCard(o,o.onlyshowcard,o.onlyshowspecialcard)
                    o.spell=o.spells[o.diffpos];o.pos=1;o:setsomealpha(1);PlaySound('select00')
                end
                P.bind(o,500,850,55,85,function() filter('onlyshowcard') end)
                P.bind(o,500,850,25,55,function() filter('onlyshowspecialcard') end)
                P.place(480,55,WIDTH/2,140,.6)
                P.menuView=nil;SetViewMode('ui')
                for _,direction in ipairs({-1,1}) do
                    local delta=direction;local x=WIDTH/2+direction*45
                    SetImageState('weapon_arrow','',Color(o.alpha*220,220,220,220))
                    Render('weapon_arrow',x,205,delta<0 and 270 or 90,.5,.5)
                    P.bind(o,x-30,x+30,180,230,function() o.pos=math.max(1,math.min(#o.spell,o.pos+delta*14)) end)
                end
            end)
        end)
    end)
    P.swipeAction=previous
    return result
end
local function keyboardTouch(o)
    local yOffset=320-(o.alpha or 1)*320
    for row=0,6 do for col=0,12 do
        local x,y=col,row
        local cx=o.x+(col-5.5)*ui.menu.char_width
        local cy=o.y-(row-3.5)*ui.menu.line_height+yOffset
        P.bind(o,cx-ui.menu.char_width/2,cx+ui.menu.char_width/2,cy-ui.menu.line_height/2,cy+ui.menu.line_height/2,function()
            o.state2CursorX,o.state2CursorY=x,y;pulse(13)
        end)
    end end
end
function P.replays(o,saving,keyboard,render)
    if o.alpha==0 then return end
    return fields(o,{x=480,y=270},function()
        return fields(ui.menu,{rep_line_height=38,sc_pr_line_height=38},function()
            P.rendering=true;P.place(480,270,WIDTH/2,screen.height/2,saving and o.state==1 and 1.5 or .72)
            return shared(o,render,function()
                if saving and o.state==1 then keyboardTouch(o);return end
                local rows=o.state==0 and o.state1Text or o.state2Text
                local field=o.state==0 and 'state1Selected' or 'state2Selected'
                local top=o.y+(#rows-1)*19+320-o.alpha*320
                for i in ipairs(rows) do
                    local index=i;local y=top-i*38
                    P.bind(o,160,800,y-19,y+19,function() o[field]=index;pulse(13) end)
                end
            end)
        end)
    end)
end
function P.keys(o,names,render)
    if o.alpha==0 then return end
    return fields(o,{x=480,y=270},function()
        return fields(ui.menu,{line_height=42},function()
            P.rendering=true;P.place(480,270,WIDTH/2,screen.height/2,.95)
            return shared(o,render,function()
                for i=1,o.count do
                    local index=i;local y=o.y+42*(o.count/2-i)
                    P.bind(o,280,680,y-21,y+21,function() o.edit=false;o.pos=index;pulse(13) end)
                end
            end,function() o.edit=false;o.pos=o.count;o.exit_func();PlaySound('cancel00',.3) end)
        end)
    end)
end
function P.keyboard(o,keys,title,render)
    return fields(o,{x=480,y=200},function()
        P.rendering=true;P.place(480,200,WIDTH/2,screen.height/2,1.5)
        return shared(o,render,function() keyboardTouch(o) end)
    end)
end
function P.notice(o,choose,render)
    if o.dk then return end
    P.modal=o
    P.rendering=true;P.place(WIDTH/2,270,WIDTH/2,screen.height/2,.7)
    return shared(o,render,function()
        local x,y,w,h,ph=o.x,o.y,o.width,o.height,o.pheight
        P.bind(o,x-w,choose and x or x+w,y-h-ph,y-h,function() o.pos=1;pulse(13) end)
        if choose then P.bind(o,x,x+w,y-h-ph,y-h,function() o.pos=2;pulse(13) end) end
        P.bind(o,x-w,x+w,y-h,y+h,function() end,function(_,py)
            local direction=py>y and -1 or 1
            o._ty=math.max(0,o._ty+direction*24)
        end)
    end)
end
function P.pause(o)
    if o.kill then return 'killed' end
    -- 暂停沿用横屏的贴图、字体及颜色，内容放进场地。
    SetViewMode('ui');PostEffect('fx:pause_menu_blur','PauseMenuBlur',6,'',{{2,0,0,0}},{})
    local w=lstg.world
    rect(w.scrl,w.scrr,w.scrb,w.scrt,o.mask_alph*.65,6,13,25)
    local cx,cy=(w.scrl+w.scrr)/2,(w.scrb+w.scrt)/2
    SetImageState('pause_eff','',Color(o.mask_alph/3,200,180,255));Render('pause_eff',cx,cy,4+4*sin(o.timer*3),.4,.4)
    local rows=o.choose and {'好！','*不*'} or o.panel_rows or lstg.tmpvar.pause_menu_text or o.text[ext.replay.IsReplay() and 2 or 1]
    local title=o.panel_title or lstg.tmpvar.pause_menu_text and (ext.rep_over and '播放结束' or '游戏结束') or '游戏暂停'
    o.RenderText(cx-90,cy+60,o.choose and '真的吗?' or title,Color(o.mask_alph,250,128,114))
    if o.panel_detail then label(o.panel_detail,cx,cy+95,.55,o.mask_alph)
    elseif o.tip then ui:RenderTip(o.tip,cx,cy-145,w.scrr-w.scrl-40,.8,
        Color(o.mask_alph,250,128,114+50*sin(o.timer*2)),'title') end
    for i,value in ipairs(rows) do
        local index=i;local y=cy+25-(i-1)*40
        local chosen=(o.choose and o.pos2 or o.pos)==i
        o.RenderText(cx-80,y,value,chosen and Color(o.mask_alph,155+100*sin(o.timer*4.5),255,222) or Color(o.mask_alph,100,100,100))
        control(o,cx-100,cx+160,y-20,y+20,function()
            if o.on_select then o.on_select(index)
            else if o.choose then o.pos2=index else o.pos=index end;pulse(13) end
        end)
    end
end
function P.music(o,render)
    P.rendering=true
    if o.salpha>.99 then P.place(480,500,WIDTH/2,screen.height-45,.55)
    else P.place(480,270,WIDTH/2,screen.height/2) end
    return shared(o,render,function()
        if o.salpha>.99 then
            P.bind(o,0,240,460,540,function() pulse(KEY.COMMA) end)
            P.bind(o,720,960,460,540,function() pulse(KEY.PERIOD) end)
        end
    end)
end
function P.loading(o,render)
    -- 加载页使用完整竖屏画布；各元素在共用绘制函数里重新排版，不缩小整张横屏页面。
    P.rendering=true;P.place(0,0,0,0,1)
    return shared(o,render)
end
function P.hud(alpha)
    local port=lenenPanel()
    if port then ui.OriginalHUD.lenen.draw(port);return end
    if P.originalCanvas() then return end
    SetViewMode('ui')
    local w=lstg.world
    local lifeX,lifeY=P.elementPosition('life')
    local bombX,bombY=P.elementPosition('bombs')
    local native=ui.OriginalHUD and ui.OriginalHUD.portraitLower
        and ui.OriginalHUD.portraitLower(w.scrl+12,w.scrb+232,alpha)
    if NativePlayers and NativePlayers.state() then
        ui.NativeHUD.compact.inventory(true,lifeX,lifeY)
        ui.NativeHUD.compact.inventory(false,bombX,bombY)
        ui.NativeHUD.compact.lower(w.scrl+15,w.scrb+280)
        P.score(alpha)
        return
    end
    local count=GameDrops.bombsEnabled() and ((GameNet and GameNet.host()) and 2 or 1) or 0
    if not native then
        P.drawInventory('life',lifeX,lifeY,ui.RunHUD.spareLives(),alpha)
        for slot=1,count do
            P.drawInventory('bombs',bombX,bombY-(slot-1)*30,GameDrops.bombState(slot),alpha,count==2 and 'P'..slot..' ' or '')
        end
        P.growthStats(alpha)
    end
    if not lstg.var.rogue_run then
        P.score(alpha)
        if not lstg.var.__sequence_version then label('×1',w.scrr-14,w.scrt-28,1,alpha,{230,241,250},'right') end
    end
end
function P.growthStats(alpha,layout,preview)
    local lifeX,lifeY=P.elementPosition('life',layout)
    local bombX,bombY=P.elementPosition('bombs',layout)
    local count=not preview and GameNet and GameNet.host() and 2 or 1
    local top=math.min(lstg.world.scrt-52,math.max(lifeY,bombY)+count*44+4)
    ui.RunHUD.growth(math.min(lifeX,bombX),top,alpha,preview)
end
function P.drawInventory(id,x,y,value,alpha,prefix)
    local life=id=='life'
    GameDrops.renderStar(life and 'star_big2' or 'star_big10',x,y,20,1,alpha)
    label((prefix or '')..'x'..value,x+17,y,.85,alpha,life and {255,110,120} or {110,235,145},'left')
    if not life then Status.inventory(x-14,x+104,y,20,alpha) end
end
function P.score(alpha)
    local w=lstg.world
    local value=('%d'):format(math.max(0,math.floor(lstg.var.score or 0)))
    local width=lstg.var.rogue_run and 200 or w.scrr-w.scrl-140
    label(value,(w.scrl+w.scrr)/2,w.scrt-28,math.min(3,width/(#value*16)),alpha,{230,241,250})
end
-- 坐标相对战斗区域保存，横竖屏切换和不同长宽比不会把控件留在屏外。
function P.elementPosition(id,layout)
    local w=lstg.world
    local defaults={slow={42,P.BOSS_BOTTOM_INSET+34},bomb={110,P.BOSS_BOTTOM_INSET+34},life={24,P.BOSS_BOTTOM_INSET+116},bombs={24,P.BOSS_BOTTOM_INSET+86}}
    local d=assert(defaults[id])
    local saved=(layout or setting.androidPortraitLayout or {})[id]
    local x,y=w.scrl+d[1],w.scrb+d[2]
    if type(saved)=='table' and type(saved.x)=='number' and type(saved.y)=='number' then
        x=w.scrl+saved.x*(w.scrr-w.scrl);y=w.scrb+saved.y*(w.scrt-w.scrb)
    elseif not layout and (id=='slow' or id=='bomb') and lenenPanel() and w.scrb>=100 then
        -- Keep default touch targets outside the original canvas. The editor
        -- and explicit player positions still use normalized field coordinates.
        return x,w.scrb-66
    end
    local left,right,bottom,top=30,30,P.BOSS_BOTTOM_INSET+30,30
    if id=='life' or id=='bombs' then left,right,bottom,top=14,108,P.BOSS_BOTTOM_INSET+16,16 end
    return math.max(w.scrl+left,math.min(w.scrr-right,x)),math.max(w.scrb+bottom,math.min(w.scrt-top,y))
end
function P.slowButton() return P.elementPosition('slow') end
function P.bombButton() return P.elementPosition('bomb') end
function P.editLayout(owner)
    if not P.enabled() then
        -- 此页按实际竖屏战斗区域预览，先通过设置切换屏幕方向。
        P.pendingEditor=owner
        cur_setting.androidPortrait=true;setting.androidPortrait=true
        ChangeVideoMode2(cur_setting)
        return
    end
    P.editorModule=P.editorModule or dofile('android/portrait_layout.lua')(P)
    P.editor=P.editorModule.open(owner)
end
function P.drawSlowButton(b,active)
    -- 开启时亮色实心、关闭时深色底，文字同步反色，抬手后仍能分辨切换状态。
    SetImageState('white','',active and Color(235,165,245,195) or Color(210,32,42,55))
    for i=0,47 do
        local a,c=i*math.pi/24,(i+1)*math.pi/24
        Render4V('white',b.x,b.y,.5,b.x+math.cos(c)*28,b.y+math.sin(c)*28,.5,
            b.x+math.cos(a)*28,b.y+math.sin(a)*28,.5,b.x,b.y,.5)
    end
    SetImageState('white','',active and Color(255,100,255,155) or Color(210,115,135,155))
    for i=0,47 do
        local a,c=i*math.pi/24,(i+1)*math.pi/24
        local ca,sa,cc,sc=math.cos(a),math.sin(a),math.cos(c),math.sin(c)
        Render4V('white',b.x+ca*28,b.y+sa*28,.5,b.x+ca*26,b.y+sa*26,.5,
            b.x+cc*26,b.y+sc*26,.5,b.x+cc*28,b.y+sc*28,.5)
    end
end
function P.pauseButton()
    local w=lstg.world
    if lenenPanel() and screen.height-w.scrt>=100 then return w.scrl+32,w.scrt+66 end
    return w.scrl+32,w.scrt-28
end
function P.roguePanel(run)
    local previous=lstg.viewmode
    SetViewMode('ui')
    local w=lstg.world
    if run.mode=='single' or run.mode=='staged' or run.mode=='affixed' then
        ui.RunHUD.stage(RogueTen.progressLabel(run),(w.scrl+w.scrr)/2,w.scrt-28,200,3,RogueTen.progressAlpha(run))
    else P.score(255) end
    if GameHPScale then GameHPScale.render(w.scrr-14,w.scrt-28,165,44,'right') end
    if previous then SetViewMode(previous) end
end
function P.result(o)
    P.background(1)
    label(o.run.won and '胜利' or '挑战结束',WIDTH/2,screen.height/2+120,1.2,255,{225,241,250})
    ui.RunHUD.stage(RogueTen.progressLabel(o.run),WIDTH/2,screen.height/2,WIDTH-48)
    ui.RunHUD.techEarnings(o.run,WIDTH/2,screen.height/2-96)
    if not o.confirmed then
        local y=150
        rect(160,380,y-20,y+20,255,29,64,85)
        label('确定',WIDTH/2,y,.8,255,{225,241,250})
        control(o,160,380,y-28,y+28,function() pulse(13) end)
    end
end
return P
