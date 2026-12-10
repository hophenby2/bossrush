-- 三型原武器满80火力，实际38槽/双射击周期/命中年龄与原hittest前35槽限制。
local P=dofile('mod/GAME/original/pc98/th02_player.lua');local S=dofile('mod/GAME/original/pc98/th02_shots.lua')
local I=dofile('mod/GAME/original/pc98/th02_items.lua');local V=dofile('mod/GAME/original/pc98/th02_math.lua')
local function sink()end
for kind=0,2 do
    local p=P.new();P.setup(p,kind);p.power=80;I.power_update(p,sink);P.stage_position(p)
    local bytes={};for i=1,256 do bytes[i]=i*17%256 end;local random=V.random(bytes)
    local total,trace=0,{};local c={rank=3,page_back=0,page_front=1,scroll_line=0,stage_frame=0,keys=16,reduce_effects=false,bombing=false}
    for frame=1,2400 do c.page_back,c.page_front,c.stage_frame=frame%2,1-frame%2,frame
        P.invalidate(p,c,sink);P.controls(p,c,random,sink,{});P.update(p,c,sink,{})
        local damage=S.hittest(p.shots,32,0,384,384,p.shot_level,c,sink)
        if frame>1200 then total=total+damage;trace[#trace+1]=damage end
    end
    print(kind,total,table.concat(trace,','))
end
