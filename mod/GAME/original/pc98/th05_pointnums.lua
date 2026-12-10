-- TH05 200白色/80黄色的原16字节得点数字；未被覆盖的字段跨环回保留。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local N={}
function N.new()
    local m={entities={},white=0,yellow=0,alive={},first_yellow=nil}
    for i=0,279 do m.entities[i]={flag=0,age=0,x=0,y=0,previous_y=0,width=0,digits={0,0,0,0,0},padding=0}end
    return m
end
function N.initialize(m)m.white,m.yellow=0,0 end
function N.digits(points)
    points=points%65536;local d={};local first=0
    for remaining=4,1,-1 do local power=10^remaining;local digit=math.floor(points/power);points=points%power;d[remaining+1]=digit;if digit~=0 and first==0 then first=remaining end end
    d[1]=points;return d,(first+2)*8
end
function N.add(m,x,y,points,yellow)
    local i;if yellow then i=200+m.yellow;m.yellow=(m.yellow+1)%80 else i=m.white;m.white=(m.white+1)%200 end
    local e=assert(m.entities[i]);e.flag,e.age,e.x,e.y=1,0,M.word(x),M.word(y);e.digits,e.width=N.digits(points)
end
function N.update(m)
    m.alive,m.first_yellow={},nil
    for i=0,279 do local e=m.entities[i]
        if e.flag==2 then e.flag=0
        elseif e.flag~=0 then
            e.previous_y=e.y;if e.age>=24 then e.y=M.word(e.y-8)end
            if e.y<=-64 then e.flag=2
            else e.age=(e.age+1)%256;if e.age>36 then e.flag=2 else m.alive[#m.alive+1]=i;if i>=200 and not m.first_yellow then m.first_yellow=i end end end
        end
    end
end
function N.invalidate(m,width,out)
    for i=0,279 do local e=m.entities[i];if e.flag~=0 then width=e.width;out({x=e.x,y=e.previous_y,width=width,height=8})end end
    return width,8
end
function N.render(m,c,out)
    if #m.alive==0 then return end
    out('grcg_tiles',{255,255,255,255})
    for _,i in ipairs(m.alive)do local e=m.entities[i]
        if i==m.first_yellow then out('grcg_tiles',{255,255,0,255})end
        local left=M.word(math.floor(e.x/16)+32-math.floor(e.width/2));local y=math.floor(M.word(e.y+192)/16)
        if c.scroll_active~=0 then y=M.word(y+c.scroll_line)end;if y>=400 then y=y-400 elseif y<0 then y=y+400 end
        for digit=math.floor(e.width/8)-2,0,-1 do out('pointnum_digit',{left=left,top=y,digit=e.digits[digit+1]});left=M.word(left+8)end
        out('pointnum_digit',{left=left,top=y,digit=0})
    end
end
return N
