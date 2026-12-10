-- TH02 score.cpp：32位有符号分数与16位追赶量；原加分/奖励两条路径。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local S={thresholds={100000,200000,300000,500000,800000,99999999}}
function S.long(n)return(n+2147483648)%4294967296-2147483648 end
function S.new()return{score=0,delta=0,hiscore=0,extends=0,transferred=0,reset_unknown=40000}end
local function threshold(s)return assert(S.thresholds[s.extends+1],'TH02原加残机表已越过哨兵')end
function S.extend_init(s)s.extends=0;while threshold(s)<=s.score do s.extends=s.extends+1 end;s.delta=0 end
function S.commit(s)s.score=S.long(s.score+s.delta);s.delta,s.transferred=0,0 end
function S.reset(s)s.score,s.delta,s.transferred,s.reset_unknown=0,0,0,40000 end
local function render(s,p,sink,bombs)
    sink('hud_score',{y=6,value=s.score})
    if s.score>s.hiscore then s.hiscore=s.score;sink('hud_score',{y=4,value=s.hiscore})end
    if threshold(s)<=s.score then
        if p.lives<5 then p.lives=M.byte(p.lives+1);sink('hud_lives');sink('sound',8)
        elseif bombs then if p.bombs<5 then p.bombs=M.byte(p.bombs+1);sink('hud_bombs')end;sink('sound',8)end
        s.extends=(s.extends+1)%65536
    end
end
function S.update(s,p,c,sink)
    if s.delta~=0 then
        if not c.reduce_effects then local n=math.floor(math.max(s.delta,32)/32);if s.transferred<n then s.transferred=math.min(n,1111)%65536 end
        else s.transferred=3111 end
        local remaining=S.long(s.delta-s.transferred);if remaining<0 then s.transferred=s.delta%65536;remaining=0 end
        s.delta,s.score=remaining,S.long(s.score+s.transferred);render(s,p,sink,true)
    else s.transferred=0 end
end
function S.bonus(s,p,sink)s.score=S.long(s.score+s.delta);render(s,p,sink,false)end
return S
