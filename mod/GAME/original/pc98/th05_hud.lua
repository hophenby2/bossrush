-- TH05 combined.cpp、numbers.asm、bar.asm及hp.cpp；输出原外字/CP932文本请求。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local S=dofile('mod/GAME/original/pc98/th05_score.lua');local bit=require('bit');local H={}
local dream_colors={65,65,97,97,33,129,161,193,225};local power_colors={65,65,65,97,97,33,129,161,193,225};local hp_colors={65,97,161,193,225}
local function char(out,x,y,glyph,attribute)out('gaiji_char',{x=x,y=y,glyph=glyph%65536,attribute=attribute or 225})end
local function text(out,x,y,bytes,attribute)out('gaiji_string',{x=x,y=y,bytes=bytes,attribute=attribute or 225})end
local function signed(n)return(n+128)%256-128 end
local function icons(out,row,value,icon,small)
    if small then local i=0;while i<value do char(out,62+i*2,row,icon);i=i+1 end;while i<5 do char(out,62+i*2,row,2);i=i+1 end
    else
        out('sjis_string',{x=62,y=row,bytes='\129\64\129\64\129\126\129\64\129\64',attribute=225})
        if value>=10 then char(out,68,row,160+math.floor(value/10));value=value%10 end;char(out,70,row,160+value)
    end
end
function H.new(score)return{row=score.row,dream_prev=0,hp_prev=0}end
function H.lives(value,out)value=signed(value-1);icons(out,13,value,212,value<6)end
function H.bombs(value,out)icons(out,11,signed(value),211,value<=5)end
function H.number(h,x,y,value,attribute,out)
    value=value%65536;local seen=0
    for i,power in ipairs({10000,1000,100,10})do local d=math.floor(value/power);value=value%power;seen=seen+d;h.row[i+2]=seen==0 and 2 or(d+160)%256 end
    h.row[7]=(value+160)%256;text(out,x,y,S.bytes(h.row,3,6),attribute)
end
function H.points_number(h,x,y,value,out)
    value=value%4294967296;local seen=0;h.row[7]=160
    for i,power in ipairs({1000000,100000,10000,1000,100,10})do local d=math.floor(value/power)%256;value=value%power;seen=bit.bor(seen,d);h.row[i-1]=seen==0 and 2 or(d+160)%256 end
    h.row[6]=(value+160)%256;text(out,x,y,S.bytes(h.row,0,9),225)
end
function H.bar(h,row,value,attribute,out)
    value=value%256
    if value>=128 then for i=0,7 do h.row[i]=48+i end
    else
        local i,remaining=0,value-16;while remaining>0 do h.row[i]=47;i=i+1;remaining=remaining-16 end
        h.row[i]=32+(value-1)%16;for j=i+1,7 do h.row[j]=2 end
    end
    text(out,56,row,S.bytes(h.row,0,9),attribute)
end
function H.points(h,items,out)H.number(h,62,16,items.stage_points,225,out);H.number(h,62,15,items.extend_points,161,out)end
function H.dream(h,c,out)
    if h.dream_prev<=127 and c.dream>=128 then c.overlay_popup_id_new=4;c.overlay2=c.overlay_popup_func;if c.bullet_clear_time<20 then c.bullet_clear_time=20 end end
    h.dream_prev=c.dream;H.bar(h,20,c.dream,assert(dream_colors[math.floor(c.dream/16)+1]),out)
end
function H.power(h,p,out)H.bar(h,22,p.power,assert(power_colors[p.shot_level+1]),out)end
function H.graze(h,value,out)H.number(h,62,18,value,225,out)end
function H.hp(h,value,out)
    if value~=0 then text(out,61,8,'\234\235\236',193);H.bar(h,9,value,assert(hp_colors[math.floor(value/32)+1]),out)
    else text(out,61,8,'\2\2\2');text(out,56,9,string.rep('\2',8))end
end
function H.hp_update(h,current,maximum,out)
    current,maximum=M.word(current),M.word(maximum);local value
    if current<=0 then value=0 elseif current>=maximum then value=128 else value=math.floor(current*128/maximum);if value<128 then value=value+1 end end
    if h.hp_prev<value then h.hp_prev=M.word(h.hp_prev+1)end;if h.hp_prev>value then h.hp_prev=value end;H.hp(h,h.hp_prev,out)
end
function H.put(h,p,items,c,score,out)
    text(out,60,3,'\214\215\216\217',193);text(out,61,5,'\215\216\217',193);S.render(score,out)
    if c.character==0 then text(out,57,11,'\218\219',193);text(out,57,13,'\220\221',193);text(out,62,21,'\222\223',193)
    elseif c.character>=1 and c.character<=3 then text(out,57,11,'\224\225',193);text(out,57,13,'\226\227',193);text(out,62,21,'\228\229',193)end
    H.bombs(p.bombs,out);H.lives(p.lives,out);char(out,58,16,230,193);text(out,57,15,'\237\238',161);H.points(h,items,out)
    char(out,63,19,231,193);H.dream(h,c,out);char(out,58,18,232,193);H.graze(h,c.stage_graze,out);H.power(h,p,out)
    local name=assert(({'EASY','NORMAL','HARD','LUNATIC','EXTRA'})[c.rank+1]);local glyphs={};for i=1,#name do glyphs[#glyphs+1]=string.char(name:byte(i)-65+170)end;while #glyphs<7 do glyphs[#glyphs+1]='\2'end
    text(out,57,23,table.concat(glyphs),({129,161,97,65,65})[c.rank+1]);H.hp(h,0,out)
end
return H
