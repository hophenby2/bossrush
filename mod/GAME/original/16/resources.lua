-- TH16 Globals.cpp：原始分数单位为10分，火力/残机/Bomb/季节资源共用。
local bit=require('bit')
local B=dofile('mod/GAME/original/16/bomb.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local G={}
local quotas={500000,1000000,2000000,4000000,7000000,10000000,15000000,25000000,50000000,100000000}
local extra_quotas={1000000,2000000,4000000,6000000,8000000,10000000}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function call(g,name,...)return assert(g.host[name],'TH16资源服务未接入：'..name)(...)end
function G.new(world,host)return{world=assert(world),host=assert(host)}end
function G.next_quota(g)
    local w=g.world;return(w.difficulty==4 and extra_quotas or quotas)[w.next_score_extend_index+1]or 1000000000
end
function G.add_power(g,amount)
    local w=g.world;if w.power>=w.max_power then return false end
    w.power=bit.tobit(w.power+amount)
    if w.power>w.max_power then w.power=w.max_power;call(g,'notice',0,2)end
    return trunc(bit.tobit(w.power-amount)/w.power_per_level)~=trunc(w.power/w.power_per_level)
end
function G.season_item(g)
    local w=g.world;if w.season_power>=w.max_season_power then return false end
    local before=B.season_level(w);w.season_power=math.min(bit.tobit(w.season_power+1),w.max_season_power)
    return before~=B.season_level(w)
end
function G.season_fill(g)
    local w=g.world;local level=B.season_level(w);if level>=6 then return 1 end
    return f(f(w.season_power-w.season_thresholds[level])/f(w.season_deltas[level+1]))
end
function G.extend(g)
    local w=g.world;if w.lives>=8 then return false end
    w.lives=math.min(8,bit.tobit(w.lives+1));call(g,'resource','lives');return true
end
function G.bomb(g)
    local w=g.world;w.bombs=bit.tobit(w.bombs+1)
    if w.bombs>8 then w.bombs=8 else call(g,'centered_sound',46,0)end;call(g,'resource','bombs')
end
function G.bomb_fragment(g)
    local w=g.world;if w.bombs>=8 then w.bomb_fragments=0;return end
    w.bomb_fragments=bit.tobit(w.bomb_fragments+1)
    if w.bomb_fragments>=5 then w.bomb_fragments=0;G.bomb(g)end;call(g,'resource','bombs')
end
function G.score(g,amount)
    local w=g.world;w.score=(w.score+trunc(amount/10))%4294967296
    local list=w.difficulty==4 and extra_quotas or quotas
    -- 原表末项10亿是上界哨兵；达到封顶时不能继续越表发奖。
    while w.next_score_extend_index<#list and w.score>=list[w.next_score_extend_index+1]do
        if G.extend(g)then call(g,'centered_sound',17,0);call(g,'notice',0,4)end
        w.next_score_extend_index=w.next_score_extend_index+1
    end
    if w.score>=1000000000 then w.score=999999999 end
end
function G.piv(g,value)
    local w=g.world;w.piv=math.min(w.max_piv,bit.tobit(w.piv+trunc(f(value*100))))
end
function G.piv_rounded(g)
    local n=trunc(g.world.piv/100);return trunc(n/10)*10
end
return G
