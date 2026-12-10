-- TH04 port64/stage_bonus.cpp，N0zoM1z0 MIT：16位组成项与逐项32位倍率。
local text=dofile('mod/GAME/original/4/bonus_text.lua')
local B={}
local function digits(value,places,trailing_zero)
    local out,divisor,started={},10^(places-1),false
    while divisor>1 do
        local digit=math.floor(value/divisor);value=value%divisor;started=started or digit~=0
        out[#out+1]=string.char((started and digit+0xa0 or 2)%256);divisor=divisor/10
    end
    out[#out+1]=string.char((value+0xa0)%256);if trailing_zero then out[#out+1]=string.char(0xa0)end;return table.concat(out)
end
local function signed(n)return n<128 and n or n-256 end
function B.apply(c,s,all_clear)
    local r={before_modifiers=0,awarded=0,events={}}
    local function emit(kind,left,row,color,value,bytes)r.events[#r.events+1]={kind=kind,left=left or 0,row=row or 0,color=color or 0,value=value or 0,bytes=bytes or ''}end
    local function txt(row,bytes,color)emit(1,6,row,color or 0xe1,0,bytes)end
    local function gaiji(left,row,bytes)emit(2,left,row,0xe1,0,bytes)end
    local function value(row,n)gaiji(34,row,digits(n,7,true))end
    local function performance(amount,raise)
        emit(raise and 3 or 4,0,0,0,amount)
        if raise then s.performance=math.min((s.performance+amount)%256,s.maximum)
        else local lowered=(s.performance-amount)%256;s.performance=signed(lowered)<signed(s.minimum)and s.minimum or lowered end
    end
    s.palette_tone=60;emit(0,0,0,0,60);if all_clear then s.extends=10 end
    gaiji(all_clear and 19 or 20,4,all_clear and text.gpCONGRATULATION or text.gpCLEAR_BONUS)
    local first=all_clear and 6 or 7;txt(first,all_clear and text.aALL_CLEAR or text.aBONUS_STAGE)
    txt(first+2,text.aPOWERX50);txt(first+4,text.aBONUS_DREAM);txt(first+6,text.aGRAZEX50)
    if all_clear then txt(14,c.rank==4 and text.aPLAYER_REM_30000 or text.aPLAYER_REM_10000)end
    txt(all_clear and 17 or 16,text.aBONUS_POINT);txt(21,text.aBONUS_TOTAL);if not all_clear then txt(22,text.aBOMB_EXTEND,0xc3)end
    local component=(all_clear and 1000 or(c.stage+1)*100)%65536;local points=component;value(first,component)
    component=c.power*5%65536;points=points+component;value(first+2,component)
    points=points+c.dream;value(first+4,c.dream);component=c.graze*5%65536;points=points+component;value(first+6,component)
    if all_clear then local multiplier=c.rank==4 and 3000 or 1000;component=(c.remaining_lives*multiplier-multiplier)%65536;points=points+component;value(14,component)end
    points=points*c.point_items%4294967296;gaiji(40,all_clear and 17 or 16,digits(c.point_items,5,false));r.before_modifiers=points
    local function factor(row,n,description)points=math.floor((points*n)%4294967296/10);txt(row,description,n<10 and 0x41 or 0x81)end
    if c.defeated_in_time==0 then factor(20,0,text.aBOSS_FINAL_TIMEOUT)
    else
        if c.credit_lives==6 then factor(18,3,text.aPENALTY_6)elseif c.credit_lives==5 then factor(18,5,text.aPENALTY_5)elseif c.credit_lives==4 then factor(18,7,text.aPENALTY_4)end
        if c.continues==1 then factor(19,8,text.aPENALTY_CONT_1)elseif c.continues==2 then factor(19,6,text.aPENALTY_CONT_2)elseif c.continues==3 then factor(19,4,text.aPENALTY_CONT_3)end
        if c.rank==0 then factor(20,5,text.aBONUS_EASY)elseif c.rank==1 then factor(20,10,text.aBONUS_NORMAL)elseif c.rank==2 then factor(20,12,text.aBONUS_HARD)elseif c.rank==3 then factor(20,14,text.aBONUS_LUNATIC)end
    end
    r.awarded=points;gaiji(34,21,digits(points,7,true));s.score_delta=(s.score_delta+points)%4294967296
    if not all_clear then
        if r.before_modifiers>=1200000 then performance(4,true)elseif r.before_modifiers>=800000 then performance(2,true)elseif r.before_modifiers>=500000 then performance(1,true)
        elseif r.before_modifiers<=100000 then performance(2,false)elseif r.before_modifiers<=200000 then performance(1,false)end
        s.bombs=(s.bombs+1)%256;emit(5)
        if c.misses<=c.resource_stage then performance(2,true)end;if c.bombs_used<=c.resource_stage*2 then performance(2,true)end
    end;return r
end
return B
