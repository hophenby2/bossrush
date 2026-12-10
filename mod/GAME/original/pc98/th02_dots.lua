-- TH02 dots.cpp：魔理沙使用的30槽双页移动点，坐标保持原Q12.4。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local D={}
function D.new()
    local m={initial_speed=0,accel=0,turn=0,size_speed=0,color=0,erase_color=0,style=0,left=0,top=0,current_style=0,current_color=0,entities={}}
    for i=0,29 do m.entities[i]={flag=0,angle=0,pos={[0]={x=0,y=0},[1]={x=0,y=0}},size=0,speed=0}end;return m
end
function D.reset(m)
    for i=0,29 do m.entities[i].flag=0 end
    m.initial_speed,m.accel,m.turn,m.size_speed,m.color,m.erase_color,m.style=32,1,0,32,15,0,-1
end
function D.add(m,x,y,a)
    for i=0,29 do local e=m.entities[i];if e.flag==0 then
        e.flag,e.angle,e.size,e.speed=1,a%256,1,m.initial_speed%256
        for page=0,1 do e.pos[page].x,e.pos[page].y=M.word(x*16),M.word(y*16)end;return
    end end
end
function D.invalidate(m,c,sink)
    sink('grcg',m.erase_color)
    for i=0,29 do local e=m.entities[i];if e.flag~=0 then
        local p=e.pos[c.page_back];m.left,m.top=math.floor(p.x/16),math.floor(p.y/16)
        if not c.reduce_effects or c.page_back==i%2 then sink('dot_unput',{x=m.left,y=m.top,height=e.size})end
        if e.flag==2 then e.flag=0 else local f=e.pos[c.page_front];p.x,p.y=f.x,f.y end
    end end;sink('grcg_off')
end
function D.update(m,c,sink)
    sink('grcg',m.color);m.current_style,m.current_color=m.style%256,m.color
    for i=0,29 do local e=m.entities[i];if e.flag==1 then
        e.speed,e.angle=(e.speed+m.accel)%256,(e.angle+m.turn)%256
        local vx,vy=M.polar(e.angle,e.speed);local p=e.pos[c.page_back];p.x,p.y=M.word(p.x+vx),M.word(p.y+vy)
        m.left,m.top=math.floor(p.x/16),math.floor(p.y/16)
        if m.left>=416 or m.left<=24 or m.top<=8 or m.top>=384 then e.flag=2
        else
            local threshold,size=M.word(m.size_speed*5),5
            while threshold>m.size_speed do if e.speed>threshold then break end;threshold=M.word(threshold-m.size_speed);size=(size-1)%256 end
            e.size=size
            if not c.reduce_effects or c.page_back==i%2 then sink('circle_dot',{x=m.left,y=m.top,size=e.size})end
        end
    end end;sink('grcg_off')
end
return D
