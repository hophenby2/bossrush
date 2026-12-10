-- TH05 gather/gather.cpp；保留16槽储存，但原生成、更新、绘制仅遍历前8槽。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local G={pool_size=16,active_cap=8}
local function copy(t)local q={};for k,n in pairs(t)do q[k]=n end;return q end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function G.new()
    local m={entities={},draw_x=0,draw_y=0}
    for i=0,15 do m.entities[i]={flag=0,color=0,x=0,y=0,px=0,py=0,vx=0,vy=0,radius=0,ring_points=0,angle=0,angle_delta=0,previous_radius=0,radius_delta=0,bullet=B.template()}end
    return m
end
function G.add(m,t,bullet,only)
    for i=0,7 do local g=m.entities[i]
        if g.flag==0 then
            g.flag=1;if only then g.bullet.spawn_type=255 else g.bullet=copy(bullet)end
            g.x,g.y,g.radius,g.previous_radius,g.vx,g.vy=t.x,t.y,t.radius,t.radius,t.vx,t.vy
            g.angle,g.angle_delta,g.color,g.ring_points,g.radius_delta=0,t.angle_delta,t.color,t.ring_points,trunc(t.radius/32)
            return true
        end
    end;return false
end
function G.add_only_3stack(m,t,frame,color0,color2,bullet)
    if frame==0 then t.color=color0%256;return G.add(m,t,bullet,true)
    elseif frame==2 then t.color=color2%256;return G.add(m,t,bullet,true)
    elseif frame==4 then return G.add(m,t,bullet,true)end
    return false
end
function G.update(m,c,out)
    assert(type(out)=='function','TH05聚集发弹服务缺失')
    for i=0,7 do local g=m.entities[i]
        if g.flag>=2 then g.flag=0
        elseif g.flag~=0 then
            g.px,g.py=g.x,g.y;g.x,g.y=M.word(g.x+g.vx),M.word(g.y+g.vy)
            g.previous_radius,g.radius=g.radius,M.word(g.radius-g.radius_delta);g.angle=(g.angle+g.angle_delta)%256
            if g.radius<32 then
                g.flag=2
                if g.bullet.spawn_type~=255 then
                    local b=copy(g.bullet);b.x,b.y=g.x,g.y;c.bullet_template=b
                    local slot=b.spawn_type<254 and 0 or 2;if slot==2 then b.spawn_type=0 end
                    out('bullet',{slot=slot,template=b})
                end
            end
        end
    end
end
function G.render(m,c,out)
    assert(type(out)=='function','TH05聚集绘制服务缺失');local color=255
    for i=0,7 do local g=m.entities[i]
        if g.flag==1 then
            if g.color~=color then color=g.color;out('grcg_color',color)end
            for point=0,g.ring_points-1 do
                local angle=(trunc(M.word(point*256)/g.ring_points)+g.angle)%256;local dx,dy=M.polar(angle,g.radius)
                m.draw_x,m.draw_y=M.word(g.x+dx),M.word(g.y+dy)
                if m.draw_x> -64 and m.draw_x<6208 and m.draw_y> -64 and m.draw_y<5952 then
                    local top=math.floor(M.word(m.draw_y+192)/16);if c.scroll_active~=0 then top=M.word(top+c.scroll_line)end
                    if top>=400 then top=top-400 elseif top<0 then top=top+400 end
                    out('gather_point',{left=28+math.floor(m.draw_x/16),top=top})
                end
            end
        end
    end
end
return G
