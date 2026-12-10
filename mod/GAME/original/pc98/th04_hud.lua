-- port64/hud.cpp：原始外字编号、逐位数字、图标和128单位的Power/HP条。
local Text=dofile('mod/GAME/original/pc98/th04_text.lua')
local H={}
local strings=string
local function signed(n)n=n%256;return n<128 and n or n-256 end
local function string(t,x,y,bytes,attr)Text.string(t,x,y,bytes,attr or 225)end
local function chars(values)local out={};for _,n in ipairs(values)do out[#out+1]=strings.char(n)end;return table.concat(out)end
local function gaiji(t,x,y,glyph,attr)Text.gaiji(t,x,y,glyph,attr or 225)end
local function count(t,row,value)
    local digits={};local started=0
    for _,divisor in ipairs({10000,1000,100,10})do local digit=math.floor(value/divisor);value=value%divisor;started=started+digit;digits[#digits+1]=started~=0 and(160+digit)%256 or 2 end
    digits[#digits+1]=(160+value)%256;string(t,62,row,chars(digits))
end
local function icons(t,row,value,icon,small)
    if small then local i=0;while i<value do gaiji(t,62+i*2,row,icon);i=i+1 end;while i<5 do gaiji(t,62+i*2,row,2);i=i+1 end
    else
        Text.sjis(t,62,row,'\129\64\129\64\129\126\129\64\129\64',225)
        if value>=10 then gaiji(t,68,row,(160+math.floor(value/10))%256);value=value%10 end;gaiji(t,70,row,(160+value)%256)
    end
end
function H.lives(t,n)local value=signed(n-1);icons(t,13,value,212,value<6)end
function H.bombs(t,n)icons(t,11,signed(n),211,n<=5)end
function H.points(t,n)count(t,15,n)end
function H.dream(t,n)count(t,17,n*10%65536)end
function H.graze(t,n)count(t,19,n)end
function H.bar(t,row,value,attr)
    local bytes={}
    if value>=128 then for i=0,7 do bytes[#bytes+1]=48+i end
    else
        assert(value>=-32752,'原作文本条栈范围无效');local remainder=value-16
        while remainder>0 do bytes[#bytes+1]=47;remainder=remainder-16 end
        bytes[#bytes+1]=32+(value-1)%16;while #bytes<8 do bytes[#bytes+1]=2 end
    end;string(t,56,row,chars(bytes),attr)
end
function H.power(t,power,level)H.bar(t,22,power,assert(({65,65,65,97,97,33,129,161,193,225})[level+1]))end
function H.hp(t,n)
    if n==0 then string(t,61,8,'\2\2\2');string(t,56,9,strings.rep('\2',8));return end
    assert(n>0 and n<160,'TH04 HP颜色表越界');string(t,61,8,'\234\235\236',193);H.bar(t,9,n,({65,97,161,193,225})[math.floor(n/32)+1])
end
function H.score(t,board)
    for _,row in ipairs({4,6})do local d=row==4 and board.hiscore or board.digits;local bytes={};for i=7,0,-1 do bytes[#bytes+1]=(d[i]+160)%256 end;string(t,56,row,chars(bytes))end
end
function H.initialize(t,v)
    string(t,60,3,'\214\215\216\217',193);string(t,61,5,'\215\216\217',193);H.score(t,v.scoreboard)
    string(t,57,11,v.character==0 and'\218\219'or'\224\225',193);H.bombs(t,v.score.remaining_bombs);H.lives(t,v.score.remaining_lives)
    string(t,57,13,v.character==0 and'\220\221'or'\226\227',193)
    gaiji(t,58,15,230,193);H.points(t,v.score.stage_point_items_collected);gaiji(t,58,17,231,193);H.dream(t,v.score.dream_score)
    gaiji(t,58,19,232,193);H.graze(t,v.bullets.graze);string(t,62,21,v.character==0 and'\222\223'or'\228\229',193);H.power(t,v.score.power,v.shot_level)
    local rank=assert(({'EASY','NORMAL','HARD','LUNATIC','EXTRA'})[v.rank+1]);local bytes={};for i=1,#rank do bytes[#bytes+1]=170+rank:byte(i)-65 end;while #bytes<7 do bytes[#bytes+1]=2 end
    string(t,57,23,chars(bytes),({129,161,97,65,65})[v.rank+1]);H.hp(t,0)
end
return H
