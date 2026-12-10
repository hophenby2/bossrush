local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH05四面雪弹：模板占custom[0]，63个实体保留全部26字节及绘制阶段的伤害闪光复位。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local Bul=dofile('mod/GAME/original/pc98/th05_bullets.lua');local Q={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function Q.reset(c)for i=1,63 do c.custom[i].flag=0 end end
function Q.add(c)
    local t=c.custom[0];local speed=Bul.speed_tune(t.speed,c.playperf)
    for i=1,63 do local e=c.custom[i];if e.flag==0 then Affix.spawn(e)
        e.flag,e.x,e.y=1,t.x,t.y;e.vx,e.vy=M.polar(t.angle,speed);e.angle,e.speed,e.sprite,e.val3,e.damage,e.val2=t.angle,t.speed,t.sprite,t.val3,0,t.val2;return
    end end
end
function Q.update(c,host,out)
    c.shot_box_rx,c.shot_box_ry=128,128
    for i=1,63 do local e=c.custom[i]
        if e.flag~=0 then
            e.val1=(e.val1+1)%65536;local ox,oy=Affix.position(5,e);e.px,e.py=e.x,e.y;e.x,e.y=M.word(e.x+e.vx),M.word(e.y+e.vy);Affix.move(5,e,ox,oy,8)
            if e.x<=-256 or e.x>=6400 or e.y<=-256 or e.y>=6144 then e.flag=0
            elseif e.flag~=2 then
                if(e.x-c.player_x+128)%65536<=256 and(e.y-c.player_y+128)%65536<=256 then c.player_hit=1 end
                c.shot_box_x,c.shot_box_y=e.x,e.y;c.project_hit_owner=e;local damage=M.word(assert(host.shots_hittest(c)));c.project_hit_owner=nil
                if damage~=0 then
                    if e.sprite~=212 then out('sound',10)
                    else
                        e.damage=1;e.val3=M.word(e.val3-damage);out('sound',4)
                        if e.val3<0 then
                            e.flag,e.val1,e.sprite,e.vx,e.vy=(e.flag+1)%256,0,224,trunc(e.vx/4),trunc(e.vy/4);c.score_delta=(c.score_delta+550)%4294967296
                            if e.val2~=0 and e.y<=3840 then
                                local t=c.bullet_template;t.x,t.y=e.x,e.y;local copy={};for k,v in pairs(t)do copy[k]=v end;out('bullet',{slot=0,template=copy,special_parameter=c.special_parameter,special_angle=c.special_angle})
                            end;out('sound',3)
                        end
                    end
                end
            elseif e.val1%4==0 then e.sprite=M.word(e.sprite+1);if e.sprite>=228 then e.flag=0 end end
        end
    end
end
function Q.render(c,out)
    for i=1,63 do local e=c.custom[i];if e.flag~=0 then
        local pattern=e.sprite
        if pattern<220 then pattern=M.word(pattern+e.val1%4);if e.damage~=0 then pattern=M.word(pattern+8)end;e.damage=0 end
        local top=M.word(math.floor(e.y/16)+(c.scroll_active~=0 and c.scroll_line or 0));if top<0 then top=M.word(top+400)elseif top>=400 then top=M.word(top-400)end
        out('snowball_sprite',{left=math.floor(e.x/16)+16,top=top,pattern=pattern,affix_bullet=true,affix_cancel=e.flag==2,affix_x=32+math.floor(e.x/16),affix_y=(top+16)%400})
    end end
end
return Q
