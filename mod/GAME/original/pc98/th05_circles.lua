-- TH05 effects/circles.cpp，屏幕像素中心、8槽和原17次半径推进。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local C={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function C.new()
    local m={entities={},color=0};for i=0,7 do m.entities[i]={flag=0,age=0,x=0,y=0,radius=0,delta=0}end;return m
end
function C.add(m,x,y,shrinking)
    for i=0,7 do local e=m.entities[i];if e.flag==0 then e.flag,e.age,e.x,e.y,e.radius,e.delta=1,0,M.word(32+trunc(M.word(x)/16)),M.word(16+trunc(M.word(y)/16)),shrinking and 132 or 4,shrinking and -8 or 8;return end end
end
function C.update(m)
    for i=0,7 do local e=m.entities[i];if e.flag==2 then e.flag=0 end
        if e.flag==1 then e.radius=M.word(e.radius+e.delta);e.age=(e.age+1)%256;if e.age>16 then e.flag=2 end end
    end
end
function C.render(m,out)
    out('grcg_color',m.color)
    for i=0,7 do local e=m.entities[i];if e.flag==1 then out('circle',{x=e.x,y=e.y,radius=e.radius})end end
end
return C
