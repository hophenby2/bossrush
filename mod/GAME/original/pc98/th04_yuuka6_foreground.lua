-- TH04 port64/yuuka6_foreground.cpp，N0zoM1z0 MIT：主/镜像红闪与有序绘制尾部。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local E=dofile('mod/GAME/original/pc98/th04_yuuka6_entities.lua')
local F={}
function F.new()return{body_flash=0,mirror_flash=0,draws={}}end
function F.prepare_render(f,m,frame,lasers,entities)
    f.draws={};local s=m.boss;local function draw(kind,x,y,value,color,ex,ey,mode)
        f.draws[#f.draws+1]={kind=kind,x=V.wrap(x or 0),y=V.wrap(y or 0),value=(value or 0)%65536,color=(color or 0)%65536,end_x=V.wrap(ex or 0),end_y=V.wrap(ey or 0),mode=(mode or 0)%65536}
    end
    local left,top=math.floor(s.x/16)-16,math.floor(s.y/16)-32
    if s.phase==255 then return end
    if s.phase==254 then draw(10,left,top,s.sprite,0,0,0,3);return end
    if m.aux_flag~=0 then draw(0,left+24,top+24,182+math.floor(frame%16/4))end
    if s.sprite~=0 then
        local function body(x,y,damage,cycle)
            local kind=damage~=0 and cycle%2==0 and 11 or 0;draw(kind,x,y,s.sprite);draw(kind,x+48,y,s.sprite+1)
            return(cycle+(damage~=0 and 1 or 0))%256
        end
        f.body_flash=body(left,top,s.damage,f.body_flash);s.damage=0
        if m.mirror_state==2 then f.mirror_flash=body(math.floor(m.mirror_x/16)-16,math.floor(m.mirror_y/16)-32,m.mirror_damage,f.mirror_flash);m.mirror_damage=0 end
    end
    s.draws={};C.prepare_explosions(s);for _,d in ipairs(s.draws)do draw(d.kind,d.left,d.top,d.pattern_or_radius,d.color)end
    local color=0;for _,d in ipairs(L.draws(lasers))do
        if d.kind==1 then color=d.color;draw(5,0,0,0,color,0,0,d.mode)
        elseif d.kind==2 then draw(8,d.x,d.y,0,color,0,d.end_y)
        elseif d.kind==3 then draw(6,d.x,d.y,d.radius,color)
        elseif d.kind==4 then draw(7,d.x,d.y,0,color,d.end_x,d.end_y)else draw(9)end
    end
    E.prepare_render(entities);for _,d in ipairs(entities.draws)do
        if d.kind==0 or d.kind==1 then draw(d.kind,d.x,d.y,d.value)
        elseif d.kind==2 then draw(12,0,0,0,0,0,0,d.value)
        elseif d.kind==3 then color=d.value;draw(5,0,0,0,color)
        elseif d.kind==4 or d.kind==5 then draw(d.kind==4 and 6 or 4,d.x,d.y,d.value,color)else draw(9)end
    end
end
return F
