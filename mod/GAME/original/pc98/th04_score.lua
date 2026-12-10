-- TH04 port64/score.cpp，N0zoM1z0 MIT：十点单位十进制字节与原作逐位加残。
local S={}
function S.new()
    local s={delta=0,frame_delta=0,hiscore_popup_shown=0,unused=0,extends=0,lives=3,bullet_clear=0,performance=16,minimum=11,maximum=24,popup_id=0,popup_callback=false}
    for _,k in ipairs({'digits','hiscore','temporary','hud'})do s[k]={};for i=0,7 do s[k][i]=0 end end;return s
end
local function event(out,kind,left,row,value,bytes)out[#out+1]={kind=kind,left=left or 0,row=row or 0,value=value or 0,bytes=bytes or ''}end
function S.numeric_units(d)local n,power=0,1;for i=1,7 do n=n+d[i]*power;power=power*10 end;return n end
function S.render(s)
    local events={};for _,row in ipairs({4,6})do
        local digits=row==4 and s.hiscore or s.digits;local glyphs={}
        for i=0,7 do s.hud[i]=(digits[7-i]+0xa0)%256;glyphs[#glyphs+1]=string.char(s.hud[i])end
        local bytes=table.concat(glyphs);local at=bytes:find('\0',1,true);if at then bytes=bytes:sub(1,at-1)end
        event(events,0,56,row,0xe1,bytes)
    end;return events
end
function S.extend(s)
    local d,index=s.digits,s.extends;local reached=index==0 and d[6]>=3 or index==1 and d[6]>=8
        or index==2 and d[7]>=1 and d[6]>=5 or index==3 and d[7]>=2 and d[6]>=2 or index==4 and d[7]>=3
    if not reached then return{}end
    local events={};event(events,1,0,0,4);s.performance=math.min((s.performance+4)%256,s.maximum);s.extends=(s.extends+1)%256
    if s.lives<=99 then
        s.lives=s.lives+1;s.bullet_clear=math.max(s.bullet_clear,20);event(events,2)
        s.popup_id,s.popup_callback=1,true;event(events,3,0,0,7)
    end;return events
end
function S.update(s)
    if s.delta==0 then return{}end
    if s.frame_delta>s.delta then s.frame_delta=math.floor(s.frame_delta/65536)*65536+s.delta%65536 end
    local proposed=math.max(1,math.min(math.floor(s.delta/32),6111))
    if s.frame_delta%65536<proposed then s.frame_delta=math.floor(s.frame_delta/65536)*65536+proposed end
    local remaining=s.frame_delta%65536
    for index,divisor in ipairs({10000,1000,100,10})do s.temporary[5-index]=math.floor(remaining/divisor)%256;remaining=remaining%divisor end
    s.temporary[0]=remaining%256
    for i=0,5 do
        local a,b=s.temporary[i],s.digits[i+1];local sum=(a+b)%256
        local adjust=sum%16>9 or a%16+b%16>15
        local adjusted=sum+(adjust and 0x106 or 0);s.digits[i+1]=adjusted%16
        s.digits[i+2]=(s.digits[i+2]+math.floor(adjusted/256))%256
    end
    s.digits[7]=(s.digits[7]+s.temporary[6])%256
    local confirmed=s.hiscore_popup_shown~=0
    if not confirmed then confirmed=true;for i=7,0,-1 do if s.hiscore[i]~=s.digits[i]then confirmed=s.hiscore[i]<s.digits[i];break end end end
    if confirmed then for i=0,7 do s.hiscore[i]=s.digits[i]end end
    if s.hiscore_popup_shown==0 and confirmed then s.hiscore_popup_shown,s.popup_id,s.popup_callback=1,0,true end
    s.delta=(s.delta-s.frame_delta)%4294967296
    local events=S.render(s);s.unused=0;for _,e in ipairs(S.extend(s))do events[#events+1]=e end;return events
end
return S
