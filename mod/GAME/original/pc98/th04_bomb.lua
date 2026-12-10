-- TH04 port64/player_bomb.cpp，N0zoM1z0 MIT：角色Bomb每逻辑帧缓存一次绘制命令。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local C=dofile('mod/GAME/original/pc98/th04_circles.lua')
local B={}
function B.new()
    local s={stars={},draws={}}
    for i=0,47 do s.stars[i]={x=0,y=0,angle=0,speed=0}end
    return s
end
local function draw(s,kind,x,y,value)s.draws[#s.draws+1]={kind=kind,x=x or 0,y=y or 0,value=value or 0}end
local function stars(s,character,c)
    assert(character==0 or character==1,'TH04 Bomb机体无效')
    local first,random=character==0,c.random
    if c.life.bomb_frame==48 then
        for i=0,47 do local e=s.stars[i];e.x,e.y=random:next16()%6144,random:next16()%5888
            if first then
                e.angle=0xc0
                while e.x>=2048 and e.x<=4096 do e.x=random:next16()%6144 end
                local distance=e.x<=3072 and 2080-e.x or e.x-4064;e.speed=math.floor(distance/9)%256
            else e.angle,e.speed=0xe0,(random:next16()%128+160)%256 end
        end
    end
    for i=0,47 do local e=s.stars[i];local dx,dy=V.polar(e.angle,e.speed)
        e.x,e.y=V.wrap(e.x+dx),V.wrap(e.y+dy)
        if e.x<=-128 or e.x>=6272 or e.y<=-128 or e.y>=6144 then
            if first then e.y=6144
            elseif i%2==1 then e.x,e.y=-128,random:next16()%5888
            else e.x,e.y=random:next16()%6144,6016 end
        end
        draw(s,4,V.wrap(math.floor(e.x/16)+24),V.wrap(math.floor(e.y/16)+8),first and 14 or 8)
    end
end
function B.render(s,character,c,stars_only)
    assert(character==0 or character==1,'TH04 Bomb机体无效');s.draws={}
    if not stars_only then
        local first,life=character==0,c.life;local frame=life.bomb_frame
        draw(s,0,0,0,first and 15 or 1);draw(s,1,32,56)
        if frame<=80 then
            life.circle_color=first and 9 or 15;c.circles.color=life.circle_color
            life.palette_tone=(196-(frame-48)*3)%65536;life.palette_changed=1
        elseif frame<=160 and c.stage_mod4==0 then
            local function circle(x,y)draw(s,2,x,y);C.add(c.circles,x,y,true)end
            if first then
                local angle=(c.stage_frame*4)%256
                local function center(a)local dx,dy=V.polar(a,2048);circle(V.wrap(3072+dx),V.wrap(2944+dy))end
                center(angle);center((128-angle)%256)
            else
                local x,y=(frame-80)*4,(161-frame)*3+40
                if frame<120 then x=x+c.random:next16()%((frame-80)*8)-(frame-64)*4
                else x=x+c.random:next16()%((161-frame)*8)-(161-frame)*4 end
                circle(V.wrap(x*16),V.wrap(y*16))
            end
            draw(s,3,0,0,9)
        end
    end
    stars(s,character,c)
end
return B
