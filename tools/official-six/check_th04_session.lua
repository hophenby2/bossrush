-- 实际包内资源的完整场景烟测：不代替C++场景逐像素对照或原生正式入口验收。
local S=dofile('mod/GAME/original/pc98/th04_session.lua')
local R=dofile('mod/GAME/original/pc98/th04_raster.lua')
local W=dofile('mod/GAME/original/pc98/th04_world.lua')
local ffi,bit=require('ffi'),require('bit')
local rank,character=assert(tonumber(arg[1])),assert(tonumber(arg[2]));local r,last,draws=nil,'',0
local function digest(p)
    local h=2166136261;for i=0,640*400-1 do local n=bit.bxor(h,p[i]);h=(n*403+bit.lshift(n,24))%4294967296 end;return h
end
local function completed(s)
    local w=s.world;local b=W.boss(w);local tag=w.stage_id..':'..w.boss_name..':'..tostring(w.boss_active)..':'..b.phase
    if w.frame%64==0 or tag~=last or w.bomb_frame.active then
        local p=R.main(r);assert(ffi.sizeof(p)==640*400);draws=draws+1
        if w.bomb_frame.active then assert(ffi.string(p,640*400)==ffi.string(R.main(r),640*400),'重复显示改变Bomb保留页')end
        if tag~=last then print('DRAW',w.completed_frames,tag,digest(p));last=tag end
    end
end
local s=S.new({rank=rank,character=character,shot_type=0,stage=rank==4 and 6 or 0,turbo=true,seed=17,consume_player_hits=false},{completed_frame=completed});r=R.new(s)
local blocked=0
for step=0,250000 do
    local keys=32+(math.floor(step/240)%2==0 and 4 or 8)+((step==1024 or step==2048)and 16 or 0)
    if s.dialog then keys=s.script.status=='release'and 0 or 32;blocked=blocked+1 end
    S.refresh(s,keys,step%600>=300)
    if s.complete then
        print('END',s.result,s.world.completed_frames,s.refreshes,draws,blocked,#s.dialog_events,#s.audio_events)
        for name,extent in pairs(s.read_extents)do print('READ',name,extent.decoded,extent.consumed)end
        S.stop(s);assert(not s.world and not s.assets and not s.slots);return
    end
end
error('TH04场景未在固定窗口完成')
