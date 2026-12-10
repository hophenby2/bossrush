local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH05 bullet/cheeto.cpp：64个26字节custom覆盖、7条蛇弹和第8个未遍历尾迹。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local C={}
function C.new()
    local m={entities={},trails={},player_hit=0}
    for i=0,63 do m.entities[i]={flag=0,angle=0,x=0,y=0,px=0,py=0,vx=0,vy=0,val1=0,val2=0,sprite=0,val3=0,damage=0,speed=0,padding=0}end
    for i=0,7 do local t={flag=0,color=0,nodes={}};m.trails[i]=t;for j=0,15 do t.nodes[j]={x=0,y=0,sprite=0}end end
    return m
end
function C.add(m)
    local template=m.entities[0]
    for i=1,7 do local h,t=m.entities[i],m.trails[i-1]
        if h.flag==0 and t.flag==0 then
            Affix.spawn(h);for j=0,15 do Affix.spawn(t.nodes[j])end
            t.flag=1;h.angle,h.speed=template.angle,template.speed;h.vx,h.vy=M.polar(h.angle,h.speed);t.color=template.sprite%256
            h.sprite=B.patnum(0,h.angle);h.x,h.y=template.x,template.y
            for j=0,15 do local n=t.nodes[j];n.x,n.y,n.sprite=template.x,template.y,h.sprite%256 end
            -- 原生成不写head.flag、age及其余覆盖字段。
            return
        end
    end
end
function C.update(m,c)
    for i=1,7 do local h,t=m.entities[i],m.trails[i-1]
        if t.flag~=0 then
            h.val1=(h.val1+1)%65536
            for j=15,1,-1 do local n,prev=t.nodes[j],t.nodes[j-1];n.x,n.y,n.sprite=prev.x,prev.y,prev.sprite
                Affix.move(5,n,n.x,n.y,6)
                if(n.x-c.player_x+96)%65536<=192 and(n.y-c.player_y+96)%65536<=192 then m.player_hit=1 end
            end
            local n=t.nodes[0];n.x,n.y,n.sprite=h.x,h.y,h.sprite%256;local last=t.nodes[15]
            if last.x<=-256 or last.x>=6400 or last.y<=-256 or last.y>=6144 then t.flag,h.flag=0,0
            else
                local ox,oy=Affix.position(5,h);h.px,h.py=h.x,h.y;h.x,h.y=M.word(h.x+h.vx),M.word(h.y+h.vy);Affix.move(5,h,ox,oy,8)
                if(h.x-c.player_x+128)%65536<=256 and(h.y-c.player_y+128)%65536<=256 then m.player_hit=1 end
                local friction
                if t.flag==1 then h.speed=(h.speed-1)%256;if h.speed<=4 then t.flag=(t.flag+1)%256 end;friction=16
                else h.speed=(h.speed+c.frame_mod2+1)%256;friction=(h.speed+32)%256 end
                local target=M.angle(h.x,h.y,c.player_x,c.player_y);local delta=(h.angle-target)%256
                if delta>=128 then
                    if delta<254 then assert(friction~=0,'TH05原蛇弹角度除法为零');delta=math.floor((256-delta)/friction);if delta<friction then delta=1 end;h.angle=(h.angle+delta)%256 else h.angle=target end
                elseif delta<=2 then h.angle=target
                else assert(friction~=0,'TH05原蛇弹角度除法为零');delta=math.floor(delta/friction);if delta<friction then delta=1 end;h.angle=(h.angle-delta)%256 end
                h.vx,h.vy=M.polar(h.angle,h.speed);h.sprite=B.patnum(0,h.angle)
            end
        end
    end
end
local function point(out,x,y,sprite)
    local left,top=math.floor(x/16)+16,math.floor(y/16)
    if top>=-16 and top<384 and left>=0 and left<416 then if top<0 then top=top+400 end;out('cheeto_sprite',{left=left,top=top,sprite=sprite,affix_bullet=true,affix_x=left+16,affix_y=(top+16)%400})end
end
function C.render(m,out)
    for i=1,7 do local h,t=m.entities[i],m.trails[i-1]
        if t.flag~=0 then out('grcg_color',t.color);for j=15,1,-2 do local n=t.nodes[j];point(out,n.x,n.y,n.sprite)end;point(out,h.x,h.y,h.sprite)end
    end
end
return C
