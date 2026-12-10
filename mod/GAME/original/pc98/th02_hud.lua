-- TH02 hud/hud.cpp、hud/overlay.cpp：原外字、逐位分数、Power条及文本遮罩。
local T=dofile('mod/GAME/original/pc98/th04_text.lua')
local H={}
local levels={0,1,2,2,3,3,4,4,5,5,6,6,6,7,7,7,8,8,8,8,9}
local function div(a,b)local n=a/b;return n<0 and math.ceil(n)or math.floor(n)end
local function text(t,x,y,s,attr)T.string(t,x,y,s,attr or 225)end
function H.score(t,row,value)
    local x=56
    for _,power in ipairs({1000000,100000,10000,1000,100,10,1})do
        local digit=div(value,power);value=value-digit*power;T.gaiji(t,x,row,160+digit,225);x=x+2
    end
end
function H.continues(t,row,value)T.gaiji(t,70,row,160+math.min(value,9),225)end
local function tally(t,row,value,glyph)
    for i=0,value-1 do T.gaiji(t,62+i*2,row,glyph,225)end
    for i=value,4 do T.gaiji(t,62+i*2,row,207,225)end
end
function H.lives(t,value)tally(t,17,value,2)end
function H.bombs(t,value)tally(t,15,value,3)end
function H.power(t,power)
    local level=assert(levels[math.floor(power/4)+1],'TH02原Power索引越界')
    if level==9 then text(t,62,20,'\64\65\66\67\68');return level end
    local glyphs={207,207,207,207,207};local remain,i=power-16,1
    while remain>0 do glyphs[i]=63;remain=remain-16;i=i+1 end
    glyphs[i]=48+(power-1)%16
    text(t,62,20,string.char(unpack(glyphs)),({65,65,65,97,97,33,129,161,193})[level+1]);return level
end
function H.put(t,w)
    text(t,61,5,'\196\197\198',193);H.score(t,6,w.score.score);H.continues(t,6,w.stats.continues)
    text(t,60,3,'\206\196\197\198',193);H.score(t,4,w.score.hiscore);H.continues(t,4,w.options.hiscore_continues or 0)
    text(t,57,17,'\201\202',193);H.lives(t,w.player.lives)
    text(t,57,15,'\204\205',193);H.bombs(t,w.player.bombs)
    text(t,57,20,'\199\200',193);w.player.shot_level=H.power(t,w.player.power)
    local name=assert(({'EASY','NORMAL','HARD','LUNATIC','EXTRA'})[w.context.rank+1]);local bytes={}
    for i=1,#name do local c=name:byte(i);bytes[#bytes+1]=c==77 and 183 or(c==78 and 182 or c-65+170)end
    while #bytes<7 do bytes[#bytes+1]=207 end
    text(t,57,22,string.char(unpack(bytes)),({129,161,97,65,65})[w.context.rank+1])
end
function H.uint(t,x,y,digits,value)
    assert(digits>=1 and digits<=8,'TH02原覆盖数字位数越界');local divisor=10^(digits-1);local seen=false
    for i=0,digits-1 do
        local digit=math.fmod(div(value,divisor),10);divisor=divisor/10
        if digit~=0 then seen=true end;if i==digits-1 then seen=true end
        if seen then T.gaiji(t,x+i*2,y,160+digit,225)end
    end
end
function H.wipe(t)
    for y=1,23 do for x=4,51 do T.character(t,x,y,32,225)end end
end
function H.fade(t,first,wait)
    assert(first==207 or first==241,'TH02原覆盖渐变图案无效')
    for frame=0,20 do
        for x=0,23 do local glyph=math.max(first,math.min(first+8,first+frame-math.floor(x/2)))
            for y=1,23 do T.gaiji(t,4+x*2,y,glyph,1)end
        end;wait(2)
    end
end
return H
