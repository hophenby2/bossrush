-- TH05 stage/bonus_full.cpp与bonus_helpers.cpp；分数以10分为单位。
local P=dofile('mod/GAME/original/pc98/th05_playperf.lua');local T=dofile('mod/GAME/original/pc98/th05_bonus_text.lua');local B={}
local descriptions={'timeout','credit_six','credit_five','credit_four','continue_one','continue_two','continue_three','easy','normal','hard','lunatic'}
local function label(out,row,name,attr)out('sjis_string',{x=6,y=row,bytes=assert(T[name]),attribute=attr or 225})end
local function points(out,row,n)out('hud_points',{x=34,y=row,points=n})end
local function factor(c,n,row,id,f,out)
    n=(n*f)%4294967296;n=math.floor(n/10);label(out,row,descriptions[id+1],f<10 and 65 or 129);return n
end
function B.modifiers(c,n,out)
    if c.boss_phase_state==0 then return factor(c,n,20,0,0,out)end
    local credit=({[6]={1,3},[5]={2,5},[4]={3,7}})[c.credit_lives];if credit then n=factor(c,n,18,credit[1],credit[2],out)end
    local cont=({[1]={4,8},[2]={5,6},[3]={6,4}})[c.continues_used];if cont then n=factor(c,n,19,cont[1],cont[2],out)end
    if c.rank<4 then n=factor(c,n,20,7+c.rank,({5,10,12,14})[c.rank+1],out)end;return n
end
function B.tally(c,allclear,out)
    local no_miss=c.miss_count==c.bonus_previous_miss_count;c.bonus_previous_miss_count=c.miss_count
    local no_bomb=c.bombs_used==c.bonus_previous_bomb_count and no_miss;c.bonus_previous_bomb_count=c.bombs_used
    c.palette_tone=60;out('palette_show')
    if allclear then c.extends_gained=10 end
    out('gaiji_string',{x=allclear and 19 or 20,y=4,bytes=allclear and '\92\93\94\95\96\97\98\99\100' or '\77\78\79\2\88\89\90\91',attribute=225})
    label(out,allclear and 6 or 8,allclear and 'all_clear'or'stage');label(out,allclear and 8 or 10,'dream');label(out,allclear and 10 or 12,'graze')
    if allclear then label(out,12,'lives')end;label(out,14,'point_items');if no_miss then label(out,16,'no_miss',161)end;if no_bomb then label(out,17,'no_bomb',161)end
    if allclear then label(out,18,'point_total',161)end;label(out,21,'total')
    local value=allclear and 1000 or(c.stage_id*100+100)%65536;local n=value;points(out,allclear and 6 or 8,value)
    value=c.dream*10;n=(n+value)%4294967296;points(out,allclear and 8 or 10,value)
    value=c.stage_graze*5%65536;n=(n+value)%4294967296;points(out,allclear and 10 or 12,value)
    if allclear then value=(c.lives*1000-1000)%65536;n=(n+value)%4294967296;points(out,12,value)end
    n=n*c.stage_point_items%4294967296;out('hud_number',{x=40,y=14,value=c.stage_point_items,attribute=225})
    value=allclear and 50000 or(c.stage_id*5000+10000)%65536
    if no_miss then n=(n+value)%4294967296;points(out,16,value)end;if no_bomb then n=(n+value)%4294967296;points(out,17,value)end
    if allclear then value=c.extend_point_items*250;n=(n+value)%4294967296;points(out,18,value)
    elseif n>=500000 then c.playperf=P.raise(c.playperf,n>=1200000 and 4 or n>=800000 and 2 or 1,c.playperf_max)
    elseif n<=200000 then c.playperf=P.lower(c.playperf,n<=100000 and 2 or 1,c.playperf_min)end
    n=B.modifiers(c,n,out);points(out,21,n);c.score_delta=(c.score_delta+n)%4294967296;return n
end
return B
