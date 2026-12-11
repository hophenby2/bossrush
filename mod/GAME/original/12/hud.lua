-- TH12原front边框、存量、UFO页、血条、倒计时与SessionHostEvents。
local Scene=dofile('mod/GAME/original/12/scene.lua')
local Text=dofile('mod/GAME/original/12/ui_text.lua')
local Audio=dofile('mod/GAME/original/12/audio.lua')
local Records=dofile('mod/GAME/original/12/records.lua')
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local A=OriginalANM
local H={}
function H.active()
    local scene=stage.current_stage;local session=TH45 and TH45.session.active
    return scene and not scene.is_menu and session and session.root and IsValid(session.root)
        and not session.root.stopped and session.root.native_stage_owner==scene
end
function H.layout()
    if AndroidPortrait and AndroidPortrait.enabled() then AndroidPortrait.layoutOriginal(32,480);return end
    local w=lstg.world;local ox,oy=(screen.width-640)/2,(screen.height-480)/2
    w.scrl,w.scrr,w.scrb,w.scrt=ox+32,ox+416,oy+16,oy+464
end
local function animation(h,file,id,embedded)
    return A.new(12,file,id,nil,nil,h.runtime.scene.primary_random,nil,Scene.animation_context(h.runtime.scene,nil,23,embedded))
end
local function release(h,v)if v then Scene.release_animation(h.runtime.scene,v)end end
local function notify(v,id)if v and not v.native_deleted then A.signal(v,id)end end
local function stock(rows,active,fragments,overflow)
    for i=1,active do notify(rows[i]or assert(overflow,'TH12存量动画超出原始布局'),2)end
    if active<8 then notify(rows[active+1],fragments+7)end
    for i=active+2,8 do notify(rows[i],3)end
end
function H.new(runtime)
    local h={runtime=runtime,lives={},bombs={},paired={},auxiliary={},messages={},digits={},stars={},star_count=0,
        cursor=0,gauges={},bar=0,seconds=-1,previous_seconds=-1,boss_label_faded=false}
    h.root=animation(h,'front',0,false)
    h.text=Text.new(runtime.scene.primary_random)
    for i=1,8 do h.lives[i]=animation(h,'front',i+12,true);h.bombs[i]=animation(h,'front',i+20,true)end
    for i=1,2 do h.paired[i]=animation(h,'ascii',i+2,true)end
    for i=1,4 do h.auxiliary[i]=animation(h,'front',i==1 and 79 or 80,true)end
    for i=2,4 do notify(h.auxiliary[i],i+5);A.step(h.auxiliary[i])end
    -- 原始三色槽依次占cursor之后的三个页面，空色也发送10号事件。
    for i=1,3 do notify(h.auxiliary[i+1],10+runtime.resources.queue[i]);A.step(h.auxiliary[i+1])end
    H.refresh(h);return h
end
function H.refresh(h)
    local c,r=h.runtime.controller,h.runtime.resources
    stock(h.lives,c.lives,r.life_fragments)
    -- 原生第九个Bomb通知落到紧接八槽之后的第一个paired VM。
    stock(h.bombs,c.bombs,r.bomb_fragments,h.paired[1])
    h.life,h.life_fragments,h.bomb,h.bomb_fragments=c.lives,r.life_fragments,c.bombs,r.bomb_fragments
end
function H.message(h,code,value)
    local slot=(code==2 or code==3 or code==4)and 2 or 1
    if code==5 then return true end
    local script=assert(({[0]=43,[1]=44,[2]=45,[3]=46,[4]=47,[6]=48})[code],'TH12界面事件编号未接入：'..code)
    release(h,h.messages[slot]);h.messages[slot]=animation(h,'front',script,false)
    if code==0 then
        local total=value
        local divisor,significant=10000000,false
        for i=1,8 do
            release(h,h.digits[i]);local vm=animation(h,'ascii',i+4,false);h.digits[i]=vm
            local digit=math.floor(value/divisor);value=value%divisor;divisor=divisor/10
            if digit~=0 then significant=true end;A.sprite(vm,digit+243);vm.visible=significant
        end
        -- 结果数字的两个分隔符以完整原始分值决定，不能用循环余数。
        release(h,h.digits[9]);release(h,h.digits[10]);h.digits[9],h.digits[10]=nil,nil
        if total>=1000000 then h.digits[9]=animation(h,'ascii',13,false);A.sprite(h.digits[9],257)end
        if total>=1000 then h.digits[10]=animation(h,'ascii',14,false);A.sprite(h.digits[10],257)end
    end
    if code==0 or code==1 then release(h,h.result_effect);h.result_effect=animation(h,'front',78,false)end
    return true
end
-- 4214B0：三个物理页随cursor循环，收取页另执行一次17号事件。
function H.token(h,index)
    local q=h.runtime.resources.queue;local scale=h.runtime.scene.scale
    for i=1,3 do
        local vm=h.auxiliary[(h.cursor+i-1)%3+2]
        notify(vm,10+q[i]);A.step(vm,scale)
        if index==i-1 then notify(vm,17);A.step(vm,scale)end
    end
    if index>=0 then
        local vm=animation(h,'front',81,false)
        notify(vm,7+index);A.step(vm,scale);notify(vm,10+q[index+1]);A.step(vm,scale)
    end
end
function H.token_flash(h,flag)
    local q=h.runtime.resources.queue;local base=flag==0 and 59 or 63
    for i=1,3 do A.sprite(h.auxiliary[(h.cursor+i-1)%3+2],q[i]+base)end
end
function H.rotate_tokens(h)
    for i,id in ipairs({9,7,8})do
        local vm=h.auxiliary[(h.cursor+i-1)%3+2];notify(vm,id);A.step(vm,h.runtime.scene.scale)
    end
    h.cursor=(h.cursor+1)%3
end
function H.boss_script(chapter,setting)
    if chapter==1 then return setting>=24 and 118 or nil
    elseif chapter>=2 and chapter<=4 then return setting>=24 and 117+chapter or nil
    elseif chapter==5 then return setting<24 and 118 or 122
    elseif chapter==6 then return setting>=24 and 123 or nil
    elseif chapter==7 then return setting<24 and 119 or 124 end
    return 118 -- 41E5CE越过原始七项跳转表时保留EAX=118。
end
function H.update_labels(h)
    if not h.boss_visible then
        if h.boss_name then notify(h.boss_name,1);h.boss_name=nil end
        return
    end
    local p=h.runtime.controller.player;local signal
    if h.boss_label_faded then
        if p.y>=80 or p.x>0 then h.boss_label_faded=false;signal=2 end
    elseif p.y<=64 and p.x< -64 then h.boss_label_faded=true;signal=3 end
    if signal then for i=1,h.star_count do notify(h.stars[i],signal)end;notify(h.boss_name,signal)end
    if not h.boss_name then
        local script=H.boss_script(h.runtime.chapter,h.runtime.scene.stage_setting or 0)
        if script then h.boss_name=animation(h,'front',script,false)end
    end
    for i=1,10 do
        if i<=h.star_count then if not h.stars[i]then h.stars[i]=animation(h,'front',i+52,false)end
        elseif h.stars[i]then notify(h.stars[i],1);h.stars[i]=nil end
    end
end
function H.update(h,scale)
    local c,r=h.runtime.controller,h.runtime.resources
    if h.life~=c.lives or h.life_fragments~=r.life_fragments or h.bomb~=c.bombs or h.bomb_fragments~=r.bomb_fragments then H.refresh(h)end
    for _,rows in ipairs({h.lives,h.bombs,h.paired,h.auxiliary})do for _,vm in ipairs(rows)do A.step(vm,scale)end end
    local s=h.runtime.scene;local boss=s.boss_slots[0]
    h.boss_visible=boss~=nil and bit.band(s.master_flag or 0,1)==0 and not h.runtime.dialogue
    if h.boss_visible then
        local target=f(boss.life/boss.total_life)
        if h.bar<target then h.bar=f(h.bar+f(.025))end;h.bar=math.min(h.bar,target)
        h.seconds,h.fraction=s.clock_seconds,s.clock_fraction
        if h.seconds>=0 then
            local signal
            if h.seconds<h.previous_seconds then signal=h.seconds<5 and 9 or h.seconds<10 and 8 or nil
                if signal then Audio.queue(h.runtime.audio,h.seconds<5 and 12 or 11)end
            elseif h.seconds>h.previous_seconds then signal=7 end
            if signal then for _,vm in ipairs(h.paired)do notify(vm,signal)end end
            if h.seconds~=h.previous_seconds then A.sprite(h.paired[1],math.floor(h.seconds/10)+243);A.sprite(h.paired[2],h.seconds%10+243)end
            h.previous_seconds=h.seconds
        end
    else h.bar=0;for _,row in pairs(h.gauges)do row[1]=0 end end
    H.update_labels(h)
end
local function integer_text(n)
    if n<1000 then return tostring(n)end
    local rows={};repeat rows[#rows+1]=n%1000;n=math.floor(n/1000)until n==0
    local out=tostring(rows[#rows]);for i=#rows-1,1,-1 do out=out..string.format(',%03d',rows[i])end;return out
end
-- 41F040常驻数字叠层；坐标/字体/对齐以及152/159两条火力基线来自原始绘制请求。
function H.stat_rows(h)
    local p,r=h.runtime.controller.player,h.runtime.resources
    local alpha=h.lives[1].alpha[1];local color=bit.bor(0xffffff,bit.lshift(alpha,24));local rows={}
    local function add(kind,value,x,y,scale,mode)
        rows[#rows+1]={kind=kind,value=value,x=x,y=y,scale=scale or 1,font=3,mode=mode or 2,alignment=1,color=color}
    end
    add('integer',bit.tobit(r.highscore*10+r.highscore_continue_count),620,48)
    add('integer',bit.tobit(r.displayed_score*10+r.continue_count),620,72)
    if h.runtime.project_counts then
        add('text',string.format('%.2f',h.runtime.project_counts().power),620,152)
    else
    add('text',string.format('%d.',math.floor(p.power/p.power_unit)),540,152,1,1)
    add('text',string.format('%02d',math.floor(p.power%p.power_unit*100/p.power_unit)),560,159,f(.6),1)
    add('text',string.format('/%d.',math.floor(p.maximum_power/p.power_unit)),574,152,1,1)
    add('text','00',606,159,f(.6),1)
    end
    add('integer',math.floor(math.floor(r.point_value/100)/10)*10,620,176)
    add('integer',r.graze,620,200)
    return rows
end
-- 40DEF0在绘制链10排入ASCII pass 1；第三张随符卡移动的VM决定文字alpha。
function H.spell_rows(h)
    local m=h.runtime;local d=m.spell;local vm=d.followers[3]
    if bit.band(d.flags,1)==0 or not vm or vm.native_deleted then return{}end
    local color=bit.bor(0xffffff,bit.lshift(vm.alpha[1],24));local r=Records.get(m.records,m.selection,d.frame)
    local function row(value,x)return{value=value,x=x,y=51,font=2,color=color}end
    local bonus=bit.band(d.flags,2)~=0
    return{row(bonus and string.format('%8d',d.raw_score)or'$',bonus and 261 or 275),
        row(string.format('%02d/%02d',r.clears,r.attempts),356)}
end
function H.draw_text(h,pass)
    SetViewMode('ui')
    -- AsciiScene的普通请求在69绘制，value128=1的倒计时请求在45绘制。
    -- HUD在44只排队；若把所有字直接画在45，52层front边框会盖住右栏数字。
    if pass==nil or pass==1 then for _,row in ipairs(H.spell_rows(h))do
        Text.text(h.text,row.value,row.x,row.y,row.font,row.color,1,1,1,1)
    end end
    if pass==nil or pass==0 then for _,row in ipairs(H.stat_rows(h))do
        Text.text(h.text,row.kind=='integer'and integer_text(row.value)or row.value,row.x,row.y,row.font,row.color,
            row.scale,row.scale,row.mode,row.alignment)
    end end
    if(pass==nil or pass==1)and h.boss_visible and h.seconds>=0 then
        local vm=h.paired[1];local c=vm.color;local co=bit.bor(bit.lshift(vm.alpha[1],24),bit.lshift(c[1],16),bit.lshift(c[2],8),c[3])
        Text.text(h.text,'.',394,16,3,co,1,1,1,1)
        Text.text(h.text,string.format('%02d',h.fraction),402,22,3,co,f(.6),f(.6),1,1)
    end
end
function H.event(h,name,...)
    local args={...}
    if name=='host_event'then return H.message(h,...)
    elseif name=='spell_result'then return H.message(h,...)
    elseif name=='hud_update'then H.update(h,...);return true
    elseif name=='lives'or name=='bombs'or name=='bomb_stock'then H.refresh(h);return true
    elseif name=='hud_gauge'then local _,slot,value,color=...;h.gauges[slot]={value,color};return true
    elseif name=='hud_state'then local _,count=...;h.star_count=count;return true
    elseif name=='token_hud'then H.token(h,...);return true
    elseif name=='token_flash'then H.token_flash(h,...);return true
    elseif name=='rotate_token_animations'then H.rotate_tokens(h);return true
    end
    return false
end
local function draw(vm)A.draw(vm,(screen.width-640)/2,(screen.height+480)/2)end
function H.overlay_rects(h)
    local rows={}
    if h.bar>0 then
        rows[1]={41,23,f(h.bar*330+41),25,0xff000000}
        rows[2]={40,22,f(rows[1][3]-1),24,0xffffffff}
        for slot=0,3 do local row=h.gauges[slot]
            if row and row[1]~=0 then rows[#rows+1]={40,22,f(math.min(row[1],h.bar)*330+40),24,row[2]}end
        end
    end
    return rows
end
function H.draw_overlay(h)
    SetViewMode('ui');local ox,oy=(screen.width-640)/2,(screen.height+480)/2
    for _,r in ipairs(H.overlay_rects(h))do
        SetImageState('white','',Color(r[5]));RenderRect('white',ox+r[1],ox+r[3],oy-r[4],oy-r[2])
    end
    for _,vm in ipairs(h.auxiliary)do draw(vm)end
    if h.boss_visible and h.seconds>=0 then for _,vm in ipairs(h.paired)do draw(vm)end end
end
function H.draw(h)
    SetViewMode('ui')
    if h.runtime.project_counts then
        local counts=h.runtime.project_counts()
        Text.text(h.text,tostring(counts.life),620,104,3,0xffffffff,1,1,2,1)
        Text.text(h.text,tostring(counts.bombs),620,128,3,0xffffffff,1,1,2,1)
        return
    end
    for _,vm in ipairs(h.lives)do draw(vm)end
    for _,vm in ipairs(h.bombs)do draw(vm)end
end
function H.stop(h)
    release(h,h.root);release(h,h.result_effect);release(h,h.boss_name)
    for _,rows in ipairs({h.lives,h.bombs,h.paired,h.auxiliary,h.messages,h.digits,h.stars})do for _,vm in pairs(rows)do release(h,vm)end end
end
return H
