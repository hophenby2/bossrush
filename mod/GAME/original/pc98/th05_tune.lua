-- TH05 bullet/tune.cpp与spawn_raw.asm；原BYTE发弹模板及难度/游玩表现调整。
local bit=require('bit');local T={}
function T.apply(b,rank,performance)
    assert(rank>=0 and rank<=4,'TH05原难度超出五项分派')
    local group=bit.band(b.group,254)
    if group==6 then
        if performance>=38 then b.stack=(b.stack+1)%256
        elseif performance<=24 and b.stack>=2 then b.stack=b.stack-1 end
    end
    if rank==0 then
        if b.group<2 or b.group>13 then return end
        if group==2 or group==8 then if b.spread>=3 then b.spread=b.spread-2 end
        elseif group==6 then
            b.stack_delta=b.stack_delta-math.floor(b.stack_delta/4)
            -- 原程序读取上次残留的展开角差，不读取stack数量；此处保留原分支。
            if b.spread_delta>=2 then b.stack=(b.stack-1)%256 end
        else b.spread=math.floor(b.spread/2)end
    elseif rank==2 then
        if b.group<=1 then b.group=b.group+6;b.stack,b.stack_delta=2,6
        elseif b.group>=4 and b.group<=13 then
            if group==6 or group==8 then b.stack_delta=(b.stack_delta+math.floor(b.stack_delta/2))%256
            elseif group==12 then b.spread=(b.spread+math.floor(b.spread/2))%256
            else b.spread=(b.spread+math.min(math.floor(b.spread/4),6))%256 end
        end
    elseif rank==3 and b.group<=13 then
        if group==0 then b.group=b.group+2;b.spread,b.spread_delta=3,6
        elseif group==2 or group==8 then b.spread=(b.spread+2)%256
        elseif group==6 then b.stack_delta=(b.stack_delta+math.floor(b.stack_delta/2))%256;b.stack=(b.stack+1)%256
        elseif group==12 then b.spread=b.spread*2%256
        else b.spread=(b.spread+math.min(math.floor(b.spread/3),12))%256 end
    end
end
return T
