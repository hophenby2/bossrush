-- TH05 spark lifecycle/update与sparks_add_random/circle.asm。
-- 原64槽后有4槽未使用记录，再后即子弹池；96次初始化/失效确实会别名到前14颗子弹。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local S={pool_size=64}
local function empty()return{flag=0,age=0,x=0,y=0,px=0,py=0,vx=0,vy=0,angle=0}end
function S.new()
    local m={entities={},unused={},ring_offset=0}
    for i=0,63 do m.entities[i]=empty()end;for i=0,3 do m.unused[i]=empty()end;return m
end
function S.initialize(m,next_irand,bullets)
    assert(type(next_irand)=='function'and bullets and bullets.entities,'TH05火花初始化缺少原IRand或相邻子弹池')
    for i=0,95 do local n=next_irand()%256
        if i<68 then local g=i<64 and m.entities[i]or m.unused[i-64];g.angle=math.floor(g.angle/256)*256+n
        else local offset=i-68;local b=assert(bullets.entities[math.floor(offset/2)])
            if offset%2==0 then b.group=n else b.distance=M.word(math.floor((b.distance%65536)/256)*256+n)end
        end
    end
    m.ring_offset=math.floor(m.ring_offset/256)*256
end
local function advance(m)m.ring_offset=(m.ring_offset+16)%65536;if m.ring_offset>=1024 then m.ring_offset=0 end end
local function center_inside(x,y)return x%65536<=6144 and y%65536<=5888 end
local function current(m)
    assert(m.ring_offset%16==0 and m.ring_offset<1024,'TH05火花环指针越出原64槽拥有范围');return m.entities[m.ring_offset/16]
end
function S.add_random(m,x,y,radius,count,random)
    if not center_inside(x,y)then return end
    local attempts=count%65536;if attempts==0 then attempts=65536 end
    for i=1,attempts do local g=current(m)
        if g.flag==0 then
            g.flag,g.age,g.x,g.y=1,0,x,y;local length=M.word(bit.band(random:next16(),31)+radius);g.vx,g.vy=M.polar(g.angle,length)
        end;advance(m)
    end
end
function S.add_circle(m,x,y,radius,count)
    if not center_inside(x,y)then return end
    local divisor=count%65536;local di=divisor*256%65536;local attempts=divisor%256;if attempts==0 then attempts=256 end
    for i=1,attempts do local g=current(m)
        if g.flag==0 then
            g.flag,g.age,g.x,g.y=1,0,x,y;assert(divisor~=0,'TH05原火花圆周生成除数为零')
            local angle=math.floor(di/divisor)%256;g.vx,g.vy=M.polar(angle,M.word(radius))
        end;advance(m);di=(di-256)%65536
    end
end
function S.update(m)
    for i=0,63 do local g=m.entities[i]
        if g.flag~=0 then
            if g.flag~=1 then g.flag=0
            else
                g.px,g.py=g.x,g.y;g.x,g.y=M.word(g.x+g.vx),M.word(g.y+g.vy)
                if(g.x+64)%65536>=6272 or(g.y+64)%65536>=6016 then g.flag=2
                else g.vy=M.word(g.vy+1);g.age=(g.age+1)%256;if g.age>40 then g.flag=2 end end
            end
        end
    end
end
function S.invalidate(m,bullets,out)
    assert(bullets and bullets.entities and type(out)=='function','TH05火花失效缺少相邻子弹池或背景服务')
    for i=0,95 do
        if i<68 then local g=i<64 and m.entities[i]or m.unused[i-64];if g.flag~=0 then out(g.px,g.py,8,8)end
        else local offset=i-68;local b=bullets.entities[math.floor(offset/2)]
            if offset%2==0 then if b.flag~=0 then out(b.px,b.py,8,8)end
            elseif b.speed~=0 then out(M.word(b.timer_or_turns+b.delta_or_angle*256),M.word(b.pattern),8,8)end
        end
    end
end
function S.render(m,c,out)
    assert(type(out)=='function','TH05火花绘制服务缺失');out('grcg_color',12)
    for i=0,63 do local g=m.entities[i]
        if g.flag==1 then
            local top=math.floor(M.word(g.y+192)/16);if c.scroll_active~=0 then top=M.word(top+c.scroll_line)end
            if top<0 then top=top+400 elseif top>=400 then top=top-400 end
            out('spark',{left=math.floor(M.word(g.x+448)/16),top=top,age=g.age})
        end
    end
end
return S
