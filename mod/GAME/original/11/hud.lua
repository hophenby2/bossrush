-- 地灵殿front/ascii原图界面；屏幕坐标来自SecondaryHudDraw与原作ANM。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local A=OriginalANM
local H={}
function H.active()
    local scene=stage.current_stage
    return scene and not scene.is_menu and scene.level==42 and TH44 and TH44.session.active
        and TH44.session.active.controller
        and screen.width>screen.height and not(AndroidPortrait and AndroidPortrait.enabled())
end
function H.layout()
    local w=lstg.world
    w.scrl,w.scrr=(screen.width-640)/2+32,(screen.width-640)/2+416
    w.scrb,w.scrt=(screen.height-480)/2+16,(screen.height-480)/2+464
end
function H.new(scene_random,text_random,host)
    local h={root=A.new(11,'front',0,nil,nil,scene_random),lives={},gauges={},digits={},bar=0,frames=0,seconds=-1,host=assert(host)}
    for n=1,9 do h.lives[n]=A.new(11,'front',n+9,nil,nil,text_random)end
    for n=1,4 do h.gauges[n]=A.new(11,'front',n+31,nil,nil,text_random)end
    for n=1,2 do h.digits[n]=A.new(11,'ascii',n+2,nil,nil,text_random)end
    h.text=A.new(11,'ascii',0,nil,nil,text_random)
    return h
end
function H.update(h,m,scene,scale)
    local c=m.controller;local items=m.items
    A.step(h.root,scale)
    if c and(h.life~=c.lives or h.fragments~=(items and items.fragments or 0))then
        h.life,h.fragments=c.lives,items and items.fragments or 0
        for n,vm in ipairs(h.lives)do
            vm.stock_visible=n<=h.life+1
            if n<=h.life then A.interrupt(vm,2)elseif n==h.life+1 then A.interrupt(vm,h.fragments+7)end
        end
    end
    for _,vm in ipairs(h.lives)do A.step(vm,scale)end
    for _,vm in ipairs(h.digits)do A.step(vm,scale)end
    local p=c and c.player
    if p then
        local faded=h.faded
        if not faded and p.y>416 and p.x< -64 then h.faded=true
        elseif faded and(p.y<400 or p.x> -64)then h.faded=false end
        if faded~=h.faded then for _,vm in ipairs(h.gauges)do A.interrupt(vm,h.faded and 3 or 2)end end
    end
    local percent=items and math.floor(items.gauge/100)or 0
    local band=percent<100 and 7 or percent<110 and 8 or percent<120 and 9 or 10
    if h.frames>=20 and band~=h.gauge_band then
        h.gauge_band=band;A.interrupt(h.gauges[2],band);A.interrupt(h.gauges[3],band)
    end
    for _,vm in ipairs(h.gauges)do A.step(vm,scale)end
    local boss=scene.boss_slots[0]
    if boss then
        local target=math.max(0,boss.life/boss.total_life)
        if h.bar<target then h.bar=V.f32(h.bar+V.f32(.025))end;h.bar=math.min(target,h.bar)
        local seconds,hundredths=-1,0
        for slot=0,7 do local s=boss.slots[slot]
            if s.life>=0 and s.time and s.time>0 then
                local left=s.time-boss.frame;seconds=math.min(99,math.floor(left/60));hundredths=seconds>=99 and 99 or math.floor(left%60*100/60);break
            end
        end
        if seconds>=0 and seconds~=h.seconds then
            local signal=seconds<h.seconds and(seconds<5 and 9 or seconds<10 and 8)or seconds>h.seconds and 7
            if signal then for _,vm in ipairs(h.digits)do A.interrupt(vm,signal)end end
            if seconds<h.seconds and seconds<10 then h.host.sound(seconds<5 and 36 or 27)end
            A.sprite(h.digits[1],math.floor(seconds/10)+0xf3);A.sprite(h.digits[2],seconds%10+0xf3)
        end
        h.seconds,h.hundredths=seconds,hundredths
    else h.bar,h.seconds=0,-1 end
    h.frames=h.frames+1
end
local function draw(vm)
    A.draw(vm,(screen.width-640)/2,(screen.height+480)/2)
end
local function text(h,value,x,y,style,scale)
    local vm=h.text;scale=scale or 1;vm.scale={scale,scale};vm.visible=true
    for n=1,#value do local char=value:byte(n)
        local advance=(style==3 and 12 or style==2 and 7 or 14)*scale
        if char~=32 then
            local id
            if style==3 then id=char==47 and 253 or char==46 and 254 or char==115 and 255 or char+0xc3
            elseif style==2 then id=({[47]=237,[43]=238,[45]=239,[42]=240,[37]=241,[36]=260,[46]=242})[char]or char+0xb3;if char==46 then advance=4*scale end
            else id=char-32 end
            A.sprite(vm,id);vm.position={x,y,0};draw(vm)
        end
        x=x+advance
    end
end
local function rect(x1,y1,x2,y2,color)
    local ox,oy=(screen.width-640)/2,(screen.height+480)/2
    SetImageState('white','',Color(color));RenderRect('white',ox+x1,ox+x2,oy-y2,oy-y1)
end
function H.frame()
    if not H.active()then return false end
    H.layout();local m=TH44.session.active
    if not m.hud then return false end
    SetViewMode('ui');RenderClear(Color(255,0,0,0));draw(m.hud.root);SetViewMode('world');return true
end
function H.draw()
    if not H.active()then return false end
    local m=TH44.session.active;local h=m.hud;if not h then return false end
    local c=m.controller;local items=m.items;SetViewMode('ui')
    for _,vm in ipairs(h.lives)do if vm.stock_visible then draw(vm)end end
    -- 与原作相同的条长与两像素阴影；四段颜色由ECL347传入。
    if h.bar>0 then
        rect(41,23,h.bar*330+41,25,0xff000000);rect(40,22,h.bar*330+40,24,0xffffffff)
        for slot=0,3 do local row=m.root and m.root.hud_gauges and m.root.hud_gauges[slot]
            if row and row[1]~=0 then rect(40,22,math.min(row[1],h.bar)*330+40,24,row[2])end
        end
    end
    for _,vm in ipairs(h.gauges)do draw(vm)end
    local score=math.floor((lstg.var.score or 0)/10)
    local high=math.max(score,math.floor((lstg.tmpvar.hiscore or 0)/10))
    text(h,string.format('%09d0',high),508,48,3)
    text(h,string.format('%09d0',score),508,72,3)
    if c then
        local p=c.player;local level=math.floor(p.power/p.power_unit);local max=math.floor(p.maximum_power/p.power_unit)
        text(h,level..'.',520,128,3);text(h,string.format('%02d',math.floor(p.power%p.power_unit*100/p.power_unit)),540,135,3,.6)
        text(h,'/'..max..'.',554,128,3);text(h,'00',586,135,3,.6)
    end
    text(h,tostring(items and items.graze or 0),520,152,3)
    if items then
        local base=math.floor(items.value/100);base=base-base%10
        local bonus=math.min(899,math.floor(items.graze/100))+math.min(100,math.floor(items.gauge/100))
        text(h,string.format('%06d*%.2f',base,bonus/100),48,455,2)
    end
    if h.seconds>=0 then for _,vm in ipairs(h.digits)do draw(vm)end;text(h,'.',394,16,3);text(h,string.format('%02d',h.hundredths),402,22,3,.6)end
    SetViewMode('world');return true
end
return H
