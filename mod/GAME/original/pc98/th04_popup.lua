-- port64/hud_popup.cpp：四类TRAM提示共用请求、128帧显示及64帧切换门。
local Text=dofile('mod/GAME/original/pc98/th04_text.lua')
local P={}
function P.new()return{frame=0,current=0,requested=0,length=0,left=0,destination=0,reached=false,active=false,shift={[0]=0,0,0,0,0,0,0,0,0},bonus=0}end
function P.request(s,id,bonus)s.requested,s.active=id,true;if id==2 and bonus~=nil then s.bonus=bonus end end
local function label(id)
    local first,length=({64,72,88,80})[id+1],({8,5,4,8})[id+1];assert(first,'TH04提示编号越界')
    local out={};for i=0,length-1 do out[#out+1]=string.char(first+i)end;return table.concat(out)
end
local function wipe(t,row)Text.sjis(t,4,row,string.rep(' ',48),225)end
function P.update(s,text)
    if not s.active then return end
    if s.requested~=s.current and s.frame>=64 then wipe(text,2);wipe(text,23);s.frame=0 end
    if s.frame==0 then
        s.current=s.requested;s.length=#label(s.current);for i=0,7 do s.shift[i]=2 end;s.shift[s.length]=0
        s.left,s.destination,s.reached=52-s.length*2,s.requested==2 and 16 or 28-s.length,false
    end
    if s.frame>=128 then wipe(text,2);s.frame,s.active=0,false;return end
    local source=label(s.current)
    if s.frame<s.length-1 then
        for i=0,s.length-2 do s.shift[i]=s.shift[i+1]end;s.shift[s.length-1]=source:byte(s.frame+1)
        local shift={};for i=0,s.length-1 do shift[#shift+1]=string.char(s.shift[i])end;Text.string(text,s.left,2,table.concat(shift),225)
    elseif s.left>s.destination then
        Text.string(text,s.left,2,source,225);local right=s.left+s.length*2;if right<=50 then Text.character(text,right,2,0x2020,225)end;s.left=s.left-2
    else
        if not s.reached then s.reached=true;wipe(text,2)end;Text.string(text,s.destination,2,source,225)
        if s.current==2 then
            local value,leading,digits=s.bonus,true,{}
            for _,divisor in ipairs({1000000,100000,10000,1000,100,10})do local digit=math.floor(value/divisor);value=value%divisor;leading=leading and digit==0;digits[#digits+1]=string.char(leading and 2 or(160+digit)%256)end
            digits[#digits+1]=string.char((160+value)%256);digits[#digits+1]=string.char(160);Text.string(text,28,2,table.concat(digits),225)
        end
    end;s.frame=(s.frame+1)%256
end
return P
