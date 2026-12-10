local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH05神绮大玉：63个custom槽，48像素聚集云、独立碰撞及四格消散。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local Bul=dofile('mod/GAME/original/pc98/th05_bullets.lua');local Q={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function Q.add(c)
    local t=c.custom[0];local speed=Bul.speed_tune(t.speed,c.playperf)
    for i=1,63 do local e=c.custom[i];if e.flag==0 then Affix.spawn(e) e.flag,e.x,e.y=1,t.x,t.y;e.vx,e.vy=M.polar(t.angle,speed);e.sprite,e.val2=t.sprite,768;return end end
end
function Q.update(c)
    for i=1,63 do local e=c.custom[i]
        if e.flag~=0 then
            local moving=true
            if e.flag==1 then e.val2=M.word(e.val2-32);if e.val2<256 then e.flag=2 else moving=false end end
            if moving then
                if c.bullet_clear_time~=0 or c.bullet_zap~=0 then e.flag=3 end
                e.val1=(e.val1+1)%65536;local ox,oy=Affix.position(5,e);e.px,e.py=e.x,e.y;e.x,e.y=M.word(e.x+e.vx),M.word(e.y+e.vy);Affix.move(5,e,ox,oy,8)
                if e.x<=-256 or e.x>=6400 or e.y<=-256 or e.y>=6144 then e.flag=0
                elseif e.flag~=3 then if(e.x-c.player_x+128)%65536<=256 and(e.y-c.player_y+128)%65536<=256 then c.player_hit,e.flag=1,3 end
                elseif e.sprite<204 then e.sprite,e.vx,e.vy,e.val3=204,trunc(e.vx/2),trunc(e.vy/2),0
                else e.val3=M.word(e.val3+1);if e.val3%4==0 then e.sprite=M.word(e.sprite+1);if e.sprite>=208 then e.flag=0 end end end
            end
        end
    end
end
function Q.render(c,out)
    for i=1,63 do local e=c.custom[i];if e.flag~=0 then
        if e.flag==1 then out('grcg_color',15);out('laser_circle',{x=math.floor(e.x/16)+32,y=math.floor(e.y/16)+16,radius=trunc(e.val2/16)})
        else local top=math.floor(e.y/16);if top>=0 then out('b6ball_sprite',{left=math.floor(e.x/16)+16,top=top,pattern=e.sprite,affix_bullet=true,affix_cancel=e.flag==3,affix_x=32+math.floor(e.x/16),affix_y=(top+16)%400})end end
    end end
end
return Q
