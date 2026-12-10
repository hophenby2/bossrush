-- 原TH05四机体低速满火力全命中模型；真实64活动槽及逐命中递减。
local P=dofile('mod/GAME/original/pc98/th05_player.lua');local S=dofile('mod/GAME/original/pc98/th05_shots.lua');local W=dofile('mod/GAME/original/pc98/th05_weapons.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua')
for character=0,3 do
    local player,shots=P.new(),S.new();player.power,player.shot_level=128,9
    local bytes={};for i=1,256 do bytes[i]=(i*17)%256 end;local random=M.random(bytes)
    local c={keys=32,shift=1,aligned_speed=56,diagonal_speed=40,character=character,boss_phase=0,frame_mod2=0,frame_mod4=0,dream=1,bombing=0,bomb_frame=0,against_boss=1,stage_id=0,rank=3,player_x=3072,player_y=5120,homing_x=3072,homing_y=1024,resident={credit_bombs=3}}
    local out=function()end;local host={shot=function(p)W.fire(shots,p,character,9,random,out)end,bomb=function()end}
    local total,trace=0,{}
    for frame=1,2400 do
        c.frame_mod2,c.frame_mod4=frame%2,frame%4;P.update(player,c,host,out);S.update(shots,c)
        local damage=S.hittest(shots,c,3072,2944,16000,2944,false,random,out)
        if frame>1200 then total=total+damage;trace[#trace+1]=damage end
    end
    print(character,total,table.concat(trace,','))
end
