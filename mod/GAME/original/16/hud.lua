-- TH16 Gui的原始front/ascii动画、资源存量、季节条、Boss环和倒计时。
local bit=require('bit')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local W=dofile('mod/GAME/original/16/anm_world.lua')
local Enemies=dofile('mod/GAME/original/16/enemy_manager.lua')
local Core=dofile('mod/GAME/original/16/bomb.lua')
local G=dofile('mod/GAME/original/16/resources.lua')
local Audio=dofile('mod/GAME/original/16/audio.lua')
local Text=dofile('mod/GAME/original/16/ui_ascii.lua')
local Tables=dofile('mod/GAME/original/16/system_tables.lua')
local Records=dofile('mod/GAME/original/16/records.lua')
local V=dofile('mod/GAME/original/modern_vm.lua');local f=V.f32
local H={}
function H.active()
    local scene=stage.current_stage;local session=TH46 and TH46.session.active
    return scene and not scene.is_menu and session and session.root and IsValid(session.root)
        and not session.root.stopped and session.root.native_stage_owner==scene
end
function H.layout()
    if AndroidPortrait and AndroidPortrait.enabled() then
        AndroidPortrait.originalLeft=32;AndroidPortrait.layoutOriginal(32,480);return
    end
    local w=lstg.world;local ox,oy=(screen.width-640)/2,(screen.height-480)/2
    w.scrl,w.scrr,w.scrb,w.scrt=ox+32,ox+416,oy+16,oy+464
end
local function signal(v,n,run,scale)if v and not v.dead then A.interrupt_tree(v,n);if run then VM.run(v,scale,false)end end end
local function remove(v)if v then A.delete_tree(v)end end
local function create(h,file,id,ui)return ui and A.create_ui(h.runtime.animations,file,id)or A.create(h.runtime.animations,file,id,nil,0,-1,false)end
local function child(h,id)return assert(W.search(h.gauge,id,0),'TH16季节条子动画丢失：'..id)end
local function stock(rows,amount,fragments)
    local i=1;while i<=amount do signal(assert(rows[i]),2);i=i+1 end
    if i<=8 then signal(rows[i],fragments+7);for n=i+1,8 do signal(rows[n],3)end end
end
function H.resource(h,kind)
    local w=h.runtime.world
    if kind=='lives'then stock(h.lives,w.lives,math.floor(w.life_fragments*5/G.next_quota(h.runtime.resources)))
    elseif kind=='bombs'then stock(h.bombs,w.bombs,w.bomb_fragments)end
end
function H.gauge(h)
    local m,w=h.runtime,h.runtime.world;local level=Core.season_level(w);local bar,number=child(h,115),child(h,116)
    bar.sprite_size[1]=f(G.season_fill(m.resources)*100);bar.flags_lo=bit.bor(bar.flags_lo,8);A.show_tree(number,level>0)
    if level==0 then if h.gauge_has_level==1 then signal(bar,3,true,m.scale)end;h.gauge_has_level=0
    else signal(number,level+7);if h.gauge_has_level==0 then signal(bar,2,true,m.scale)end;h.gauge_has_level=1 end
end
function H.new(m,draw)
    local h=m.world.gui;h.runtime=m;h.lives,h.bombs,h.timer,h.bars,h.stars,h.digits={},{},{},{},{},{}
    h.gauge_has_level,h.release_ready,h.gauge_away=0,0,false;h.timer_state,h.timer_shown_seconds=0,0
    h.current_score,h.score_step,h.hiscore=m.world.score,0,m.options.highscore or 0;h.boss_timer_seconds=h.boss_timer_seconds or 0
    h.frame=create(h,'front',0,true);h.text=Text.new(m.animations,draw)
    for n=1,8 do h.lives[n]=create(h,'front',n+29,true);h.bombs[n]=create(h,'front',n+37,true)end
    for n=1,2 do h.timer[n]=create(h,'ascii',n+1);A.show_tree(h.timer[n],false);h.timer[n].flags_hi=bit.band(h.timer[n].flags_hi,bit.bnot(0xc0000))end
    for i=0,2 do h.bars[i]={shown=0,markers={},vms={},faded=false};for j=0,3 do h.bars[i].markers[j]={position=0,color=0}end end
    H.resource(h,'lives');H.resource(h,'bombs')
    if not m.options.spell_practice then create(h,m.file..'logo',1)end
    h.enemy_marker=create(h,'front',112)
    if m.chapter==1 then local v=create(h,'front',69);v.entity_pos={0,m.world.character==3 and 148 or 128,0}end
    h.difficulty_2=create(h,'front',81+m.world.difficulty);signal(h.difficulty_2,3)
    h.difficulty=create(h,'front',87+m.world.difficulty);signal(h.difficulty_2,3)
    h.gauge=create(h,'front',113);A.bind(m.animations,child(h,117),m.world.subseason+82);H.gauge(h)
    return h
end
function H.timer_signal(h,n)for _,v in ipairs(h.timer)do signal(v,n,true,h.runtime.scale)end end
function H.marker(h,boss,index,ratio,color)
    assert(h.bars[boss]and h.bars[boss].markers[index],'TH16血条标记编号越界');h.bars[boss].markers[index]={position=ratio,color=color}
end
function H.notice(h,bonus,kind)
    if kind==0 then
        remove(h.spell_notice);h.spell_notice=create(h,'front',61);local rest,divisor,shown=bonus,10000000,false
        for i=1,8 do
            remove(h.digits[i]);local v=create(h,'ascii',i+3);h.digits[i]=v;local digit=math.floor(rest/divisor);rest=rest%divisor;divisor=divisor/10
            if digit~=0 then shown=true end;A.bind(h.runtime.animations,v,digit+239);A.show_tree(v,shown)
        end
        for _,row in ipairs({{9,1000000,12},{10,1000,13}})do remove(h.digits[row[1]]);h.digits[row[1]]=nil;if bonus>=row[2]then local v=create(h,'ascii',row[3]);A.bind(h.runtime.animations,v,253);h.digits[row[1]]=v end end
        h.bonus_back=create(h,'front',96)
    elseif kind==1 then remove(h.spell_notice);h.spell_notice=create(h,'front',62);h.bonus_back=create(h,'front',96)
    elseif kind==2 or kind==3 or kind==4 then remove(h.notice);h.notice=create(h,'front',kind+61)
    elseif kind==6 then remove(h.spell_notice);h.spell_notice=create(h,'front',66)
    else assert(kind==5,'TH16未知通知：'..kind)end
end
function H.stage_clear(h,bonus)
    h.stage_clear_vm=create(h,'front',120);h.stage_clear_bonus=bonus
end
local function delete_bar(bar)for _,v in ipairs(bar.vms)do remove(v)end;bar.vms={}end
local function boss_marker(h)
    if h.boss_marker and not h.boss_marker.dead then return end
    local w=h.runtime.world;local slot=w.chapter>=41 and 0 or 1;local id=Tables.stages[w.stage_num].bosses[slot].marker_script
    if id>=0 then h.boss_marker=create(h,'front',164+id)end
end
function H.update(h)
    local m,w=h.runtime,h.runtime.world;local p=m.player
    if not h.gauge_away and p.pos.y>400 and p.pos.x< -64 then signal(h.gauge,5);h.gauge_away=true
    elseif h.gauge_away and(p.pos.y<384 or p.pos.x> -64)then signal(h.gauge,4);h.gauge_away=false end
    local main=Enemies.boss(m.manager,0);local timer=h.boss_timer_seconds
    h.timer_visible=main~=nil and timer>=0 and m.manager.life_bar_hidden==0 and h.msg==nil
    if h.timer_visible then
        for _,v in ipairs(h.timer)do A.show_tree(v,true)end
        local bottom=bit.band(m.spell.flags,256)~=0;local y=p.pos.y
        if h.timer_state==0 then
            if not bottom and y<128 or bottom and y>320 then h.timer_state=1;for _,v in ipairs(h.timer)do signal(v,5)end end
        elseif h.timer_state==1 then
            if not bottom and y<160 or bottom and y>288 then h.timer_state=0;for _,v in ipairs(h.timer)do signal(v,4)end end
        else
            for _,v in ipairs(h.timer)do signal(v,bit.band(m.spell.flags,1)~=0 and 2 or 3,true,m.scale);signal(v,4,true,m.scale)end;h.timer_state=0
        end
        if timer<h.timer_shown_seconds then
            if timer<5 then for _,v in ipairs(h.timer)do signal(v,timer<2 and 9 or 8)end;Audio.queue(m.audio,timer<2 and 12 or 11)end
        elseif timer>h.timer_shown_seconds then for _,v in ipairs(h.timer)do signal(v,7)end end
        if timer~=h.timer_shown_seconds then A.bind(m.animations,h.timer[1],math.floor(timer/10)+239);A.bind(m.animations,h.timer[2],timer%10+239)end
        h.timer_shown_seconds=timer
    else for _,v in ipairs(h.timer)do A.show_tree(v,false)end;h.timer_state=2 end
    if m.manager.life_bar_hidden==0 then for i=0,1 do
        local bar,boss=h.bars[i],Enemies.boss(m.manager,i)
        if not boss then
            bar.shown=0;for _,marker in pairs(bar.markers)do marker.position=0 end;delete_bar(bar)
            if i==0 then remove(h.boss_marker);h.boss_marker=nil end
        elseif boss.life.current>=100000 or bit.band(boss.flags_low,0x31)~=0 or boss.set_invuln.current>0 or h.msg then delete_bar(bar)
        else
            local fill=f(f(boss.life.current)/f(boss.life.maximum));if fill>bar.shown then bar.shown=f(bar.shown+f(.025))end;bar.shown=math.min(bar.shown,fill)
            if #bar.vms==0 then for n=1,7 do bar.vms[n]=create(h,'front',n<=3 and 243+n or 247)end end;boss_marker(h)
            local pos=boss.final_pos.pos;local x,y,z=f(pos.x*2),f(pos.y*2),pos.z
            local v=bar.vms[1];v.rotation[1]=f(bar.shown*f(-2*math.pi));v.flags_lo=bit.bor(v.flags_lo,4)
            for n=1,3 do bar.vms[n].entity_pos={x,y,z}end
            local mz=0
            for j=0,3 do
                local marker=bar.markers[j];local vm=bar.vms[j+4];local show=marker.position~=0 and marker.position<bar.shown;A.show_tree(vm,show)
                if show then
                    local angle=V.normalize(f(f(-math.pi)-f(marker.position*f(2*math.pi))));vm.rotation[3]=angle;vm.flags_lo=bit.bor(vm.flags_lo,4)
                    mz=f(mz+z);vm.entity_pos={f(f(-math.sin(angle)*112)+x),f(f(math.cos(angle)*112)+y),mz}
                end
            end
            local dx,dy=f(pos.x-p.pos.x),f(pos.y-p.pos.y);local distance=f(f(dx*dx)+f(dy*dy))
            if bar.faded and distance>=9216 then for _,vm in ipairs(bar.vms)do signal(vm,2)end;bar.faded=false
            elseif not bar.faded and distance<6400 then for _,vm in ipairs(bar.vms)do signal(vm,3)end;bar.faded=true end
        end
    end end
    for n=1,10 do
        if n<=(h.boss_star_count or 0)then if not h.stars[n]then h.stars[n]=create(h,'front',n+69)end
        elseif h.stars[n]then signal(h.stars[n],1);h.stars[n]=nil end
    end
    if main and bit.band(main.flags_low,0x21)==0 then
        local vm=h.enemy_marker;A.show_tree(vm,true);local level=h.enemy_marker_level or 0
        local spell=bit.band(m.spell.flags,1)~=0;local life=main.life.remaining_for_cur_attack
        local first,second,third=spell and 2000 or 700,spell and 1000 or 400,spell and 400 or 200
        if level==0 and life<first then signal(vm,7);h.enemy_marker_level=2
        elseif level==2 and life<second then signal(vm,8);h.enemy_marker_level=4
        elseif level==4 and life<third then signal(vm,9);h.enemy_marker_level=6
        elseif level==6 and life>third then signal(vm,10);h.enemy_marker_level=0 end
        vm.entity_pos={f(f(main.final_pos.pos.x+224)*2),960,0}
        local distance=math.abs(f(main.final_pos.pos.x-p.pos.x));vm.color_1[4]=distance>=64 and 255 or math.floor(f(f(distance*191)/64))+64
        if main.final_pos.pos.x< -192 or main.final_pos.pos.x>192 then vm.color_1[4]=0 end
    else A.show_tree(h.enemy_marker,false)end
    local ready=Core.can_activate(w.subseason_bomb)
    if ready and h.release_ready==0 then signal(child(h,118),2,true,m.scale)
    elseif not ready and h.release_ready==1 then signal(child(h,118),3,true,m.scale)end;h.release_ready=ready and 1 or 0
end
function H.update_score(h)
    local w=h.runtime.world
    if w.score~=h.current_score then
        local step=math.min(579934,math.max(1,bit.rshift(w.score-h.current_score,5)));h.score_step=math.max(h.score_step,step)
        h.score_step=math.min(h.score_step,w.score-h.current_score);h.current_score=h.current_score+h.score_step
        if h.current_score>=w.score then h.score_step=0 end
    end;h.hiscore=math.max(h.hiscore,h.current_score)
end
function H.refresh(h,discard_preroll)
    local m=h.runtime;h.current_score,h.score_step,h.hiscore=m.world.score,0,math.max(m.options.highscore or 0,m.world.score)
    H.resource(h,'lives');H.resource(h,'bombs');H.gauge(h)
    if discard_preroll then
        for _,key in ipairs({'spell_notice','bonus_back','notice'})do remove(h[key]);h[key]=nil end
        for _,v in pairs(h.digits)do remove(v)end;h.digits={}
    end
end
function H.spell_text(h)
    local m=h.runtime;local s=m.spell
    if bit.band(s.flags,1)==0 then return end
    local vm=s.text_vms[3];if not vm or vm.dead then return end
    local color=bit.bor(0xffffff,bit.lshift(vm.color_1[4],24))
    local capturable=bit.band(s.flags,2)~=0
    Text.queue(h.text,capturable and string.format('%8d',s.bonus)or'$',capturable and 266 or 282,35,2,color,1,1,1,1,2)
    local mode=m.options.spell_practice and 1 or 0;local row=Records.get(m.records,m.world.character,s.spell_id)
    local captures,attempts=row.captures[mode],row.attempts[mode]
    local value=captures>=100 and 'MASTER'or attempts>=100 and string.format('%02d/99+',captures)or string.format('%02d/%02d',captures,attempts)
    Text.queue(h.text,value,360,35,2,color,1,1,1,1,2)
end
local function commas(n)
    local s=tostring(math.floor(n));local out=s:reverse():gsub('(%d%d%d)','%1,'):reverse();return out:gsub('^,','')
end
function H.prepare_text(h)
    local w,m=h.runtime.world,h.runtime;local alpha=h.lives[1].color_1[4]
    local function q(value,x,y,color,sx,align_h,group,font,align_v)Text.queue(h.text,value,x,y,font or 4,bit.bor(bit.band(color,0xffffff),bit.lshift(alpha,24)),sx,sx,align_h,align_v,group)end
    if h.stage_clear_vm and not h.stage_clear_vm.dead then Text.queue(h.text,commas(h.stage_clear_bonus),224,200,4,bit.bor(0xffffff,bit.lshift(h.stage_clear_vm.color_1[4],24)),1,1,0,0,2)end
    q(commas(h.hiscore*10),620,42,0xff808080,1,2,0);q(commas(h.current_score*10),620,64,0xffffffff,1,2,0)
    local quota=G.next_quota(m.resources);if quota<900000000 then q(commas(quota*10),618,118,0xff80c0f0,.6,2,0)end
    q(string.format('%3d',w.bomb_fragments),576,158,0xffffffff,.6,1,0);q('/5',597,158,0xffffffff,.6,1,0)
    q(math.floor(w.power/100)..'.',540,182,0xffff8030,1,1,0);q(string.format('%02d',w.power%100),560,189,0xffff8030,.6,1,0)
    q('/4.',574,182,0xffff8030,1,1,0);q('00',606,189,0xffff8030,.6,1,0)
    q(commas(G.piv_rounded(m.resources)),620,204,0xff40c0ff,1,2,0);q(commas(w.graze),620,226,0xffffffff,1,2,0)
    if h.timer_visible then
        local v=h.timer[1];local color=v.color_1;local co=color[4]*16777216+color[1]*65536+color[2]*256+color[3]
        Text.queue(h.text,'.',v.pos[1]+16,v.pos[2]-7,4,co,1,1,1,1,2)
        Text.queue(h.text,string.format('%02d',h.boss_timer_hundredths or 0),v.pos[1]+24,v.pos[2]-1,4,co,.6,.6,1,1,2)
    end
    local level=Core.season_level(w);local color=({0x60606060,0xa0b0b080,0xb0b8b880,0xc0c0c080,0xd0d0d080,0xe0e0e080,0xffffff30})[level+1]
    if h.gauge_away then color=bit.bor(bit.band(color,0xffffff),0x40000000)end
    Text.queue(h.text,level,-132,446,2,color,1,1,0,2,1)
end
function H.draw(h,group)Text.draw(h.text,group)end
return H
