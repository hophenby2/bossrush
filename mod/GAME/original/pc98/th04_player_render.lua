-- TH04 port64/player_render.cpp：自机/子机/死亡双环与滚动VRAM像素，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local S=dofile('mod/GAME/original/pc98/th04_sprites.lua')
local R={}
local function physical(y,life,line)
    local q=V.wrap(math.floor(y/16)+(life.scroll_active~=0 and line or 0));if q<0 then q=V.wrap(q+400)elseif q>=400 then q=V.wrap(q-400)end;return q
end
function R.requests(life,p,level,option,mod4,line)
    local draws={};local function draw(kind,left,top,pattern)draws[#draws+1]={kind=kind,left=V.wrap(left),top=V.wrap(top),pattern=pattern%65536}end
    if life.miss_time==0 or life.miss_time>32 then
        draw(life.invincibility~=0 and mod4==0 and 1 or 0,math.floor(p.x/16)+16,physical(V.wrap(p.y-128),life,line),p.vx<0 and 1 or(p.vx~=0 and 2 or 0))
        if level>=2 then
            local top,left=physical(V.wrap(life.options.y+128),life,line),math.floor(life.options.x/16);draw(2,left,top,option);draw(2,V.wrap(left+48),top,option)
        end;return draws
    end
    if life.miss_time<=1 then return draws end
    local radius,angle=V.wrap(life.explosion_radius),life.explosion_angle
    for i=0,7 do
        if i==4 then radius=radius<0 and math.ceil(radius/2)or math.floor(radius/2);angle=(-angle)%256 end
        local dx,dy=V.polar(angle,radius);local x,y=V.wrap(p.x+dx),V.wrap(p.y+dy)
        if y>=-128 and y<6016 and x>=-128 and x<6272 then draw(0,math.floor(x/16)+8,physical(V.wrap(y-128),life,line),3)end;angle=(angle+64)%256
    end;return draws
end
function R.pixels(draws,player,explosion,options,indexed)
    assert(player.width==32 and player.height==48 and player.count==3 and explosion.width==48 and explosion.height==48 and explosion.count==1 and options.width==16 and options.height==16 and options.count>=12,'自机绘制素材尺寸无效')
    for _,d in ipairs(draws)do
        local sheet,image=player,d.pattern
        if d.kind==2 then assert(d.pattern>=28 and d.pattern<28+options.count,'自机子机贴图编号无效');sheet,image=options,d.pattern-28
        elseif d.pattern==3 then sheet,image=explosion,0 else assert(d.pattern<3,'自机贴图编号无效')end
        assert(d.left>=0 and d.left+sheet.width<=640 and d.top>=0 and d.top<400,'自机绘制越过原作内核有效范围')
        for y=0,sheet.height-1 do for x=0,sheet.width-1 do local color=S.pixel(sheet,image,x,y);if color~=0 then indexed[((d.top+y)%400)*640+d.left+x]=d.kind==1 and 15 or color end end end
    end
end
return R
