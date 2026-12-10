-- TH05 MAIN场景所有者：原素材槽、TX2阻塞对话、双页显示与56.42Hz刷新。
local A=dofile('mod/GAME/original/pc98/th05_assets.lua');local W=dofile('mod/GAME/original/pc98/th05_world.lua');local R=dofile('mod/GAME/original/pc98/th05_raster.lua');local D=dofile('mod/GAME/original/pc98/th05_dialog.lua');local O=dofile('mod/GAME/original/pc98/th05_overlay.lua');local S={refresh_period_ns=17723227}
local function palette0(s,w)local p=s.assets.palette;w.c.palette0.r,w.c.palette0.g,w.c.palette0.b=p[0],p[1],p[2]end
local function audio(s,kind,value)
    local event={kind=kind,value=value};s.audio_events[#s.audio_events+1]=event;if s.services.audio then s.services.audio(event)end
end
local function resource(s,w,kind,value)
    if kind=='load_bfnt'then local data=A.sprites(s.assets,value);palette0(s,w);return data
    elseif kind=='load_cdg'then return A.picture(s.assets,value.slot,value.name,value.image)
    elseif kind=='load_bb'then return A.bitmap(s.assets,value)
    elseif kind=='convert_tiny'then return A.convert(s.assets,value)
    elseif kind=='dialog_load'then return D.load(s.dialog,A.read(s.assets,value),w.c.character)
    else error('TH05未知素材请求：'..kind)end
end
local function request(s,w,kind,value)
    if kind=='sound'or kind=='sound_update'or kind=='kaja_interrupt'or kind=='sound_load'then return audio(s,kind,value)end
    return R.request(s.raster,w,kind,value)
end
local function dialog_request(s,kind,value)
    local w=s.world
    if kind=='load_bfnt'or kind=='load_cdg'or kind=='convert_tiny'then return resource(s,w,kind,value)
    elseif kind=='clean_sprites'then return A.clean(s.assets,value.first,value.last)
    elseif kind=='cdg_free'then s.assets.cdg[value]=nil
    elseif kind=='dialog_face_load'then local faces=value.side==0 and s.faces_player or s.faces_boss;assert(value.face<faces.count,'TH05对话头像编号越界');s.assets.cdg[1]={data=faces,image=value.face}
    elseif kind=='dialog_face_free'then s.assets.cdg[1]=nil
    elseif kind=='palette_white_out'or kind=='palette_white_in'then
        local tone=kind=='palette_white_out'and 100 or 200;local step=kind=='palette_white_out'and 6 or-6;local goal=kind=='palette_white_out'and 200 or 100
        w.c.palette_tone=tone;coroutine.yield({kind='delay',frames=1})
        while step>0 and tone<goal or step<0 and tone>goal do w.c.palette_tone=tone;R.palette(s.raster,w);if value>0 then coroutine.yield({kind='delay',frames=value})end;tone=tone+step end
        w.c.palette_tone=goal;R.palette(s.raster,w)
    else return request(s,w,kind,value)end
end
local function sprites_stage(s,id)A.clean(s.assets,180,320);A.sprites(s.assets,string.format('ST%02d.BFT',id==5 and 4 or id))end
local function install(s,w)
    local id=w.c.stage_id;s.faces_boss=A.cdg.new(A.read(s.assets,'BSS'..(id==5 and 4 or id)..'.CD2'))
    D.load(s.dialog,A.read(s.assets,string.format('_DM0%d.TX2',id)),w.c.character)
    if id~=5 or not s.tiles then s.tiles=A.tiles(s.assets,string.format('ST%02d.MPN',id==5 and 4 or id))end
    palette0(s,w);R.install_tiles(s.raster,s.tiles)
    local old=s.raster.access;for page=0,1 do s.raster.access=page;W.modules.tiles.render_all(w.tiles,w,function(k,v)R.request(s.raster,w,k,v)end)end
    s.raster.access,s.raster.show,s.raster.line=1,0,0;w.c.page_front,w.c.page_back,w.c.overlay1,w.c.overlay2=0,1,O.enter,w.c.null_near
    O.wipe(function(k,v)R.request(s.raster,w,k,v)end,5);R.palette(s.raster,w)
    audio(s,'sound_load',{name=string.format('ST%02d',id),operation=1536});audio(s,'kaja_interrupt',0)
end
function S.new(options,services)
    local s={options=options,assets=A.new(),services=services or{},audio_events={},dialog=D.new(),refreshes=0,pending_ns=0,wait_refreshes=0,complete=false}
    local char=options.character;for _,name in ipairs({({'REIMU.BFT','MARI.BFT','MIMA.BFT','YUKA.BFT'})[char+1],'MIKOD.BFT','MIKO32.BFT',({'REIMU16.BFT','MARI16.BFT','MIMA16.BFT','YUKA16.BFT'})[char+1],'MIKO16.BFT'})do A.sprites(s.assets,name)end
    for i=12,171 do A.convert(s.assets,i)end;A.sprites(s.assets,char==3 and'BOMB3.BFT'or'BOMB0.BFT');sprites_stage(s,options.stage)
    s.cheeto_mask=A.read(s.assets,'LS00.BB'):sub(1,2048);s.title_masks=A.read(s.assets,'TXT1.BB'):sub(1,2048)..A.read(s.assets,'TXT2.BB'):sub(1,1024)
    s.faces_player=A.cdg.new(A.read(s.assets,'KAO'..char..'.CD2'));s.raster=R.new(s)
    local host={};for k,v in pairs(s.services)do host[k]=v end
    host.resource=function(w,k,v)return resource(s,w,k,v)end;host.bb_bytes=function(w,id)return assert(s.assets.bb[id],'TH05 BB句柄失效')end;host.request=function(w,k,v)return request(s,w,k,v)end
    host.gameover=host.gameover or function()s.game_over=true;return 1 end
    s.world=W.new(options,host);s.world.c.bb_playchar_seg=A.bitmap(s.assets,'BB'..char..'.BB');A.picture(s.assets,0,'BB'..char..'.CDG');install(s,s.world);return s
end
function S.load_pending_stage(s)
    local w=s.world;assert(w.next_stage_requested,'TH05没有原下一关请求');sprites_stage(s,w.c.stage_id+1);W.next_stage(w);install(s,w)
end
function S.refresh(s,keys,shift)
    assert(not s.stopped,'TH05会话已释放');if s.complete then return false end;s.refreshes=s.refreshes+1
    if s.wait_refreshes>0 then s.wait_refreshes=s.wait_refreshes-1;return false end
    local w=s.world
    if w.c.quit~=0 then
        if w.c.quit==2 and w.c.stage_id<5 then if s.options.hold_next_stage then return false end;S.load_pending_stage(s)
        else s.complete=true;s.result=s.game_over and'game_over'or w.ending or'stage_end';return false end
    end
    if w.pending then
        if not s.dialog.thread then D.begin(s.dialog,w.c,function(k,v)dialog_request(s,k,v)end)end
        if not D.advance(s.dialog,keys,function(k,v)dialog_request(s,k,v)end)then return false end
        W.resume_dialog(w)
    end
    local done=W.update(w,keys,shift)
    if done then s.wait_refreshes=math.max(0,(w.frame_slowdown or 1)-1)+w.wait_refreshes;w.wait_refreshes=0 end
    if s.services.completed_frame and done then s.services.completed_frame(s)end;return done
end
function S.advance(s,elapsed_ns,keys,shift)
    assert(elapsed_ns>=0,'TH05刷新时间不能为负');s.pending_ns=s.pending_ns+elapsed_ns;local n=0
    while s.pending_ns>=S.refresh_period_ns and not s.complete do s.pending_ns=s.pending_ns-S.refresh_period_ns;S.refresh(s,keys,shift);n=n+1 end;return n
end
function S.stop(s)s.stopped=true;s.assets,s.world,s.raster,s.dialog,s.faces_boss,s.faces_player=nil,nil,nil,nil,nil,nil end
S.world=W;S.raster=R
return S
