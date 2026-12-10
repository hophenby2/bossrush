-- TH05 laser_control.cpp、laser_update.cpp及laser_render_hit.asm的32槽激光与离散命中。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local P=dofile('mod/GAME/original/pc98/th05_polygon.lua');local L={pool_size=32}
local function signed(n)return(n+128)%256-128 end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function L.entity()return{flag=0,color=0,x=0,y=0,start=0,finish=0,angle=0,width=0,speed=0,age=0,active_age=0,shrink_age=0,target_width=0,padding={0,0,0}}end
function L.new()local m={entities={},template=L.entity(),player_hit=0,draw_x=0,draw_y=0,endpoint_x=0,endpoint_y=0};for i=0,31 do m.entities[i]=L.entity()end;return m end
local function sound(out,n)assert(type(out)=='function','TH05激光音效服务缺失');out('sound',n)end
local function slot(m,i)assert(i>=0 and i<32 and i%1==0,'TH05激光槽越过原拥有范围');return m.entities[i]end
function L.shootout(m,c,out)
    local t=m.template;local speed=B.speed_tune(t.speed%256,c.playperf)
    for i=0,31 do local l=m.entities[i]
        if l.flag==0 then
            l.flag,l.start,l.finish,l.age,l.active_age,l.color,l.speed,l.target_width,l.width,l.angle=1,256,256,0,t.active_age,t.color,speed,6,6,t.angle
            local dx,dy=M.polar(t.angle,128);l.x,l.y=M.word(t.x+dx),M.word(t.y+dy);sound(out,5);return true
        end
    end;return false
end
function L.fixed(m,i,manual,out)
    local l,t=slot(m,i),m.template;if l.flag~=0 then return false end
    l.flag,l.x,l.y,l.start,l.finish,l.age=2,t.x,t.y,256,8800,0
    l.active_age,l.shrink_age=manual and -1 or t.active_age,manual and -1 or t.shrink_age
    l.color,l.target_width,l.width,l.angle=t.color,t.width,1,t.angle;sound(out,5);return true
end
function L.grow(m,i,out)local l=slot(m,i);if l.flag~=2 then return false end;l.flag=3;sound(out,6);return true end
function L.stop(m,i)
    local l=slot(m,i);if l.flag==4 then l.flag=5 elseif l.flag==1 then l.flag=7 elseif l.flag~=5 and l.flag~=7 then l.flag=0 end
end
function L.hittest(m,l,c)
    local distance=l.finish
    for budget=1,256 do
        local dx,dy=M.polar(l.angle,distance);local x,y=M.word(l.x+dx),M.word(l.y+dy)
        if(y+96-c.player_y)%65536<192 and(x+96-c.player_x)%65536<192 then m.player_hit=1;return true end
        distance=M.word(distance-256);if distance<l.start then return false end
    end
    error('TH05原激光采样距离未能返回')
end
function L.update(m,c,out)
    for i=0,31 do local l=m.entities[i]
        if l.flag~=0 then
            if(c.clear_time~=0 or c.zap_frame~=0)and l.flag==1 then l.flag=7;l.speed=trunc(l.speed/2)end
            local function shootout()
                if l.start<8800 then l.finish=M.word(l.finish+l.speed)end
                if l.age>=l.active_age then l.start=M.word(l.start+l.speed)end
            end
            if l.flag==1 then shootout();L.hittest(m,l,c)
            elseif l.flag==2 then if l.active_age>0 and l.age>=l.active_age then l.flag=3;sound(out,6)end
            elseif l.flag==3 then if l.age%2~=0 then l.width=(l.width+2)%256 end;if l.width>=l.target_width then l.flag=4 end
            elseif l.flag==4 then L.hittest(m,l,c);if l.shrink_age>0 and l.age>=l.shrink_age then l.flag=5 end
            elseif l.flag==5 then if l.age%2~=0 then l.width=(l.width-2)%256 end;if signed(l.width)<1 then l.flag=0 end
            elseif l.flag==6 then if l.age%2~=0 then l.width=(l.width-2)%256 end;if signed(l.width)<=1 then l.flag,l.age=2,0 end
            elseif l.flag==7 then shootout();l.width=(l.width+2)%256;if l.width>=28 then l.flag=0 end end
            l.age=M.word(l.age+1)
        end
    end
end
local function at(x,y,angle,length)local dx,dy=M.polar(angle,length);return M.word(x+dx),M.word(y+dy)end
function L.ray(l,clip,out)
    local x,y=M.word(l.x+512),M.word(l.y+256);local cw_x,cw_y=at(x,y,l.angle+64,l.width*8);local ccw_x,ccw_y=at(x,y,l.angle+192,l.width*8)
    local dx,dy=M.word(cw_x-ccw_x),M.word(cw_y-ccw_y);local sx,sy=at(ccw_x,ccw_y,l.angle,l.start);local ex,ey=at(ccw_x,ccw_y,l.angle,l.finish)
    local polygon=P.clip({{x=math.floor(sx/16),y=math.floor(sy/16)},{x=math.floor(M.word(sx+dx)/16),y=math.floor(M.word(sy+dy)/16)},{x=math.floor(M.word(ex+dx)/16),y=math.floor(M.word(ey+dy)/16)},{x=math.floor(ex/16),y=math.floor(ey/16)}},clip)
    if #polygon==0 then return true end;out('laser_polygon',polygon);return false
end
local function line(m,out)
    m.draw_x,m.draw_y=math.floor(m.draw_x/16)+32,math.floor(m.draw_y/16)+16;m.endpoint_x,m.endpoint_y=math.floor(m.endpoint_x/16)+32,math.floor(m.endpoint_y/16)+16
    out('laser_line',{x1=m.draw_x,y1=m.draw_y,x2=m.endpoint_x,y2=m.endpoint_y})
end
function L.render(m,c,out)
    for i=0,31 do local l=m.entities[i]
        if l.flag~=0 then
            local original_width,radius=l.width,l.width;m.draw_x,m.draw_y=at(l.x,l.y,l.angle,256);local x,y=math.floor(m.draw_x/16)+32,math.floor(m.draw_y/16)+16
            if l.flag~=7 then
                radius=math.max(radius,2)
                if l.width>=3 then
                    out('grcg_color',l.color)
                    if l.start<=256 then out('laser_circle',{x=x,y=y,radius=radius});radius=(radius-2)%256 end
                    if l.finish>32 then local finish=l.finish;l.finish=M.word(l.finish-32);L.ray(l,c.clip,out);l.finish=finish end
                    l.width=(l.width-(l.width>=5 and 4 or 2))%256
                end
                out('grcg_color',15)
                if l.start<=256 then out('laser_circle',{x=x,y=y,radius=radius})end
                if l.width<=1 then m.draw_x,m.draw_y=at(l.x,l.y,l.angle,l.start);m.endpoint_x,m.endpoint_y=at(l.x,l.y,l.angle,l.finish);line(m,out)
                elseif L.ray(l,c.clip,out)then l.flag=0 end
            else
                out('grcg_color',15);radius=radius*8%256;m.draw_x,m.draw_y=at(l.x,l.y,l.angle+64,radius)
                for _=1,2 do
                    m.endpoint_x,m.endpoint_y=at(m.draw_x,m.draw_y,l.angle,l.finish);m.draw_x,m.draw_y=at(m.draw_x,m.draw_y,l.angle,l.start);line(m,out)
                    m.draw_x,m.draw_y=at(l.x,l.y,l.angle-64,radius)
                end
            end
            l.width=original_width
        end
    end
end
return L
