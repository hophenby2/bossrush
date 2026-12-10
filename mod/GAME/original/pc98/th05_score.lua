-- TH05 hud/score.asm、score_reset.cpp：BYTE十进制、32位待结分与原AAA进位。
local S={}
function S.new()
    local s={delta=0,frame_delta=0,hiscore_popup_shown=0,digits={},hiscore={},row={}}
    for i=0,7 do s.digits[i],s.hiscore[i],s.row[i]=0,0,0 end;s.row[8]=0;return s
end
local function bytes(row,first,count)
    local out={};for i=first,first+count-1 do local b=row[i]%256;if b==0 then break end;out[#out+1]=string.char(b)end;return table.concat(out)
end
function S.render(s,out)
    for _,y in ipairs({4,6})do local d=y==4 and s.hiscore or s.digits
        for i=0,7 do s.row[i]=(d[7-i]+160)%256 end
        out('gaiji_string',{x=56,y=y,bytes=bytes(s.row,0,9),attribute=225})
    end
end
function S.reset(s,resident_highest)
    local record=1
    for i=7,1,-1 do
        if record==1 then if resident_highest[i]<s.digits[i]then record=2 elseif resident_highest[i]>s.digits[i]then record=0 end end
        if record==2 then resident_highest[i]=s.digits[i]end;s.digits[i]=0
    end
    s.delta,s.frame_delta,s.hiscore_popup_shown=0,0,0
end
function S.update(s,c,out)
    if s.delta==0 then return end
    if s.frame_delta>s.delta then s.frame_delta=math.floor(s.frame_delta/65536)*65536+s.delta%65536 end
    local proposed=math.max(1,math.min(math.floor(s.delta/32),6111))
    if s.frame_delta%65536<proposed then s.frame_delta=math.floor(s.frame_delta/65536)*65536+proposed end
    local temporary={};for i=0,7 do temporary[i]=0 end;local remaining=s.frame_delta%65536
    for i,divisor in ipairs({10000,1000,100,10})do temporary[5-i]=math.floor(remaining/divisor)%256;remaining=remaining%divisor end;temporary[0]=remaining%256
    for i=0,5 do
        local a,b=temporary[i],s.digits[i+1];local sum=(a+b)%256
        local adjusted=sum+((sum%16>9 or a%16+b%16>15)and 0x106 or 0)
        s.digits[i+1]=adjusted%16;s.digits[i+2]=(s.digits[i+2]+math.floor(adjusted/256))%256
    end
    s.digits[7]=(s.digits[7]+temporary[6])%256
    local record=s.hiscore_popup_shown~=0
    if not record then record=true;for i=7,0,-1 do if s.hiscore[i]~=s.digits[i]then record=s.hiscore[i]<s.digits[i];break end end end
    if record then for i=0,7 do s.hiscore[i]=s.digits[i]end end
    if s.hiscore_popup_shown==0 and record then s.hiscore_popup_shown=1;c.overlay_popup_id_new=0;c.overlay2=c.overlay_popup_func end
    s.delta=(s.delta-s.frame_delta)%4294967296;S.render(s,out)
end
function S.numeric_units(d)local n,power=0,1;for i=1,7 do n=n+d[i]*power;power=power*10 end;return n end
S.bytes=bytes
return S
