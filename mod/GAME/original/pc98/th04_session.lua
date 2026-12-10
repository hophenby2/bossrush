-- port64/view.cpp的MAIN场景所有权：资源、对话、原作刷新时钟及跨关装载。
local Assets=dofile('mod/GAME/original/pc98/assets.lua')
local World=dofile('mod/GAME/original/pc98/th04_world.lua')
local Sprites=dofile('mod/GAME/original/pc98/th04_sprites.lua')
local Cdg=dofile('mod/GAME/original/pc98/th04_cdg.lua')
local Dialog=dofile('mod/GAME/original/pc98/th04_dialog.lua')
local Common=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local Carpet=dofile('mod/GAME/original/pc98/th04_carpet.lua')
local Stars=dofile('mod/GAME/original/pc98/th04_stage5_stars.lua')
local Font=dofile('mod/GAME/original/pc98/th04_font.lua')
local S={refresh_period_ns=17723227}
local function read(s,name)return Assets.read(s.assets,'a1/'..name:upper())end
local function read_bb(s,name)
    -- src/main/boss/boss.cpp::bb_boss_load与BB_SIZE：file_read固定消费2048字节。
    local bytes=read(s,name);assert(#bytes>=2048,'TH04 BB不足原作读取范围：'..name)
    s.read_extents=s.read_extents or{};s.read_extents[name]={decoded=#bytes,consumed=2048};return bytes:sub(1,2048)
end
local function sound(s,kind,value,name)
    local e={kind=kind,value=value or 0,name=name or ''};s.audio_events[#s.audio_events+1]=e;if s.services.audio then s.services.audio(e)end
end
local function player_palette(s)
    if s.world then s.world.life.palette14={s.palette[42],s.palette[43],s.palette[44]}end
end
function S.clean_stage(s)s.slots={};s.stage_end=128;s.loaded_sheets={}end
local function append(s,sheet)
    assert(sheet.count<=256-s.stage_end,'TH04动态图像槽溢出')
    for i=0,sheet.count-1 do s.slots[s.stage_end]={sheet=sheet,image=i};s.stage_end=s.stage_end+1 end
end
function S.load_sprites(s,name)
    local sheet=Sprites.new(read(s,name));append(s,sheet);s.loaded_sheets[#s.loaded_sheets+1]=sheet
    if sheet.has_palette then s.palette=Common.copy(sheet.palette);player_palette(s)end
end
local function load_stage(s,id)
    local name=string.format('ST%02d',id)
    local stage={id=id,standard=read(s,name..'.STD'),map=read(s,name..'.MAP'),stage_sheet=Sprites.new(read(s,name..'.BFT')),transition=read_bb(s,name..'.BB')}
    stage.data=dofile('mod/GAME/original/4/a1/'..name:lower()..'_std.lua')
    stage.background=World.modules.background.new(stage.map,stage.standard)
    stage.tiles=World.modules.background.tiles(read(s,id==0 and s.character==1 and'ST10.MPN'or name..'.MPN'))
    assert(stage.background.required_image_count<=stage.tiles.count,'TH04地图引用缺失图块')
    if id<4 then stage.boss_sheet=Sprites.new(read(s,name..'.BMT'))end
    local back=id==0 and'ST00BK.CDG'or(id==3 and(s.route_character==0 and'ST03BK2.CDG'or'ST03BK.CDG')or name..'BK.CDG')
    stage.backdrop=id==5 and assert(s.stage.backdrop,'六面需要保留五面CDG16')or Cdg.new(read(s,back))
    stage.faces=Cdg.new(read(s,id==3 and(s.route_character==0 and'KAO3.CD2'or'KAO2.CD2')or('BSS'..id..'.CD2')))
    if id==3 then stage.carpet={cel=0,level=0,active=true}
    elseif id==4 then stage.stars=Stars.new();stage.star_plane=Stars.plane(read(s,'ST04.CDG'))end
    stage.script=Dialog.new(read(s,id==6 and'_DM06.TXT'or('_DM'..(id==3 and s.route_character or s.character)..id..'.TXT')))
    return stage
end
local function install(s,stage)
    S.clean_stage(s);s.cdg_released={};s.stage=stage;s.palette=Common.copy(stage.tiles.palette)
    append(s,stage.stage_sheet);if stage.boss_sheet then append(s,stage.boss_sheet)end
    s.script=stage.script;s.dialog=nil;player_palette(s)
    local song=stage.id==0 and('ST'..s.character..'0')or('ST0'..stage.id)
    sound(s,'load',1536,song);sound(s,'command',0)
end
function S.new(options,services)
    local s={assets=Assets.new(4),character=assert(options.character),route_character=options.route_character or options.character,services=services or{},audio_events={},refreshes=0,pending_ns=0,wait_refreshes=0,dialog_calls=0,dialog_events={},complete=false}
    s.player=Sprites.new(read(s,s.character==0 and'MIKO.BFT'or'MARI.BFT'));s.explosion=Sprites.new(read(s,'MIKOD.BFT'))
    s.items=Sprites.new(read(s,'MIKO16.BFT'));s.enemies=Sprites.new(read(s,'MIKO32.BFT'));s.gaiji=read(s,'GAMEFT.BFT')
    s.font=Font.new();s.title_masks=read_bb(s,'TXT.BB')..read_bb(s,'TXT2.BB'):sub(1,1024)
    s.player_faces=Cdg.new(read(s,'KAO'..s.character..'.CD2'))
    s.bomb_tiles,s.bomb_picture=read_bb(s,'BB'..s.character..'.BB'),Cdg.new(read(s,'BB'..s.character..'.CDG'))
    local stage=load_stage(s,options.stage);install(s,stage);s.world=World.new(options,stage.data,stage.background);player_palette(s)
    return s
end
function S.load_pending_stage(s)
    local w=s.world;assert(w.next_stage_requested,'TH04没有下一关装载请求')
    local stage=load_stage(s,w.stage_id+1);World.next_stage(w,stage.data,stage.background);install(s,stage)
end
local function dialog_event(s,e)
    s.dialog_events[#s.dialog_events+1]=e;s.dialog.events[#s.dialog.events+1]=e
    if e.kind==6 then S.clean_stage(s)
    elseif e.kind==7 then S.load_sprites(s,e.name)
    elseif e.kind==8 then s.cdg_released[e.a]=true
    elseif e.kind==13 then sound(s,'load',e.a,e.name)
    elseif e.kind==14 then sound(s,'command',e.a)
    elseif e.kind==15 then sound(s,'force',e.a)end
    if s.services.dialog_event then s.services.dialog_event(s,e)end
end
local function begin_dialog(s)
    local w=s.world;local kind=assert(w.dialog_pending)
    if kind=='before'and s.stage.id>=5 then s.cdg_released[31]=true end
    if kind=='gengetsu'or kind=='extra_final'then S.clean_stage(s)end
    if s.stage.id==6 then
        s.cdg_released[0]=true;for i=2,7 do s.cdg_released[i]=false end
    end
    if kind=='after'and w.boss_name=='yuuka5'and World.modules.boss.yuuka5.bad_ending_after_defeat(w.stage_id,w.rank,w.scoreboard.digits[0])then
        s.script=Dialog.new(read(s,'_DM'..s.character..'4B.TXT'))
    end
    s.dialog={kind=kind,intro=0,events={}};s.wait_refreshes=0
    if s.services.begin_dialog then s.services.begin_dialog(s)end
end
local function finish_dialog(s)
    if s.stage.id==6 then
        for i=2,10 do s.cdg_released[i]=true end
        s.stage.faces=Cdg.new(read(s,s.dialog_calls==0 and'BSS7.CD2'or'BSS8.CD2'))
        for i=0,s.stage.faces.count-1 do s.cdg_released[8+i]=false end
        s.cdg_released[0]=false;s.dialog_calls=s.dialog_calls+1
        if s.dialog.kind=='gengetsu'then s.stage.backdrop=Cdg.new(read(s,'ST06BK2.CDG'));s.stage.transition=read_bb(s,'ST06B.BB');s.cdg_released[16]=false end
    end
    World.finish_dialog(s.world,{s.palette[0],s.palette[1],s.palette[2]})
    if s.services.finish_dialog then s.services.finish_dialog(s)end
    s.last_dialog=s.dialog;s.dialog=nil
end
local function background_tail(s,before)
    local w,stage=s.world,s.stage
    if w.next_stage_requested then return end
    if stage.carpet then stage.carpet_draw_ring=Common.copy(w.background.ring);Carpet.update(stage.carpet,w.background.ring,before%65536,w.background.scroll_line)end
    if stage.stars then Stars.update(stage.stars,World.boss(w).phase,w.background.scroll_line,true)end
    if not w.background.streams_released then
        local previous=w.background.last_delta;World.modules.background.update(w.background,w.life.scroll_active~=0)
        if stage.carpet then stage.carpet_copy_top=w.background.scroll_line;stage.carpet_copy_height=w.life.scroll_active~=0 and w.background.speed~=0 and math.floor((previous+w.background.last_delta)/16)or 0 end
    end
end
function S.refresh(s,keys,shift)
    assert(not s.stopped,'TH04会话已释放');if s.complete then return false end
    s.refreshes=s.refreshes+1
    if s.wait_refreshes>0 then s.wait_refreshes=s.wait_refreshes-1;return false end
    local w=s.world
    if w.next_stage_requested then
        S.load_pending_stage(s)
    end
    if not s.dialog then
        if World.dialog_ready(w)then World.begin_boss_dialog(w)end
        if w.dialog_pending then begin_dialog(s)end
    end
    if s.dialog then
        local d=s.dialog
        if d.intro<36 then
            if s.services.dialog_box then s.services.dialog_box(s,math.floor(d.intro/12))end
            d.intro=d.intro+1;if d.intro==36 then Dialog.begin(s.script);if s.services.copy_dialog_background then s.services.copy_dialog_background(s)end end
            return false
        end
        Dialog.advance(s.script,keys,function(e)dialog_event(s,e)end)
        if s.script.status~='stopped'then return false end
        finish_dialog(s)
    end
    if w.ending then s.complete=true;s.result=w.ending;return false end
    local boss=World.boss(w)
    if w.boss_active and boss.phase==255 and boss.phase_frame==0 and not w.suspended and w.boss_name~='mugetsu'and w.boss_name~='gengetsu'and w.boss_name~='yuuka6'and s.services.capture_dialog_before_prefix then
        s.services.capture_dialog_before_prefix(s)
    end
    local before=w.frame;local completed=World.update(w,keys,shift,false)
    if completed then
        background_tail(s,before)
        if s.services.completed_frame then s.services.completed_frame(s)end
        s.wait_refreshes=math.max(w.bullets.slowdown,w.boss_active and World.boss(w).slowdown or 1)-1
    elseif w.dialog_pending then begin_dialog(s)end
    for _,e in ipairs(w.events)do
        if e.kind=='sound'or e.kind=='player_sound'or e.kind=='enemy_sound'or e.kind=='midboss_1'or e.kind=='boss_0'then sound(s,'play',e.kind=='enemy_sound'and e.c or(e.kind=='midboss_1'or e.kind=='boss_0')and e.c or e.a)
        elseif e.kind=='boss_8'then sound(s,'command',512+e.c)end
        if e.kind=='departure'and e.a==3 then sound(s,'command',522)end
    end
    sound(s,'update')
    if w.ending or w.game_over then
        s.complete=true;s.result=w.game_over and'game_over'or w.ending
        if w.game_over and s.services.game_over then s.services.game_over(s)end
    end
    return completed
end
function S.advance(s,elapsed_ns,keys,shift)
    assert(elapsed_ns>=0,'TH04刷新时间不能为负');s.pending_ns=s.pending_ns+elapsed_ns
    local n=0;while s.pending_ns>=S.refresh_period_ns and not s.complete do s.pending_ns=s.pending_ns-S.refresh_period_ns;S.refresh(s,keys,shift);n=n+1 end;return n
end
function S.stop(s)
    s.stopped=true;s.assets,s.slots,s.loaded_sheets,s.stage,s.world,s.dialog,s.last_dialog=nil,nil,nil,nil,nil,nil,nil
end
return S
