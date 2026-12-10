-- 四机体低速满火力全命中模型；真实68槽、三连射、激光和同帧命中递减。
local P=dofile('mod/GAME/original/pc98/th04_player.lua')
local S=dofile('mod/GAME/original/pc98/th04_shots.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local warmup,sample=1200,1200
for character=0,1 do for shot=0,1 do
    local movement,life,shots=P.movement(),P.life(),S.new();local score={power=128,remaining_lives=3,remaining_bombs=2}
    local bytes={};for i=1,256 do bytes[i]=(i*17)%256 end;local random=V.random(bytes)
    local c={movement=movement,score=score,shots=shots,performance=22,minimum=22,credit_bombs=2,
        event=function(kind)if kind=='fire'then S.fire(shots,character,shot,9,movement,random,{x=3072,y=1024})end end}
    local total,trace=0,{}
    for frame=1,warmup+sample do
        P.update(life,32,true,c);S.update_entities(shots,life.options)
        local damage=S.hittest(shots,3072,2944,16000,2944,false,true,frame%2,frame%4).damage
        if frame>warmup then total=total+damage;trace[#trace+1]=damage end
    end
    print(character,shot,total,table.concat(trace,','))
end end
