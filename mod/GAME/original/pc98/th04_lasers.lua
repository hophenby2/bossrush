-- TH04 port64/thick_lasers.cpp，N0zoM1z0 MIT：两个24字节粗激光与三层绘制请求。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local L={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
function L.beam()return{flag=0,unused_first=0,x=0,y=0,unused_origin={[0]=0,0,0,0},phase_frame=0,line_frames=0,static_frames=0,outline=0,unused_color=0,maximum_radius=0,radius=0,radius_speed=0}end
function L.new()return{scratch=L.beam(),beams={[0]=L.beam(),[1]=L.beam()},player_hit=0}end
function L.initialize(s)
    for i=0,1 do s.beams[i].flag=0 end
    local b=s.scratch;b.phase_frame,b.flag,b.radius,b.radius_speed=0,1,1,1
end
function L.pull(s,slot)
    assert(slot>=0 and slot<2 and slot%1==0,'TH04粗激光槽无效');s.beams[slot]=C.copy(s.scratch)
end
function L.add(s,sound)
    for i=0,1 do if s.beams[i].flag==0 then L.pull(s,i);if sound then sound(5)end;return true end end;return false
end
function L.update(s,px,py,sound)
    for i=0,1 do local b=s.beams[i]
        if b.flag~=0 then
            if b.flag==1 then if b.phase_frame>=b.line_frames then b.flag,b.phase_frame=2,0;if sound then sound(6)end end
            elseif b.flag==2 then b.radius=V.wrap(b.radius+b.radius_speed);if b.radius>=b.maximum_radius then b.flag,b.phase_frame,b.radius=3,0,b.maximum_radius end
            elseif b.flag==3 then if b.phase_frame>=b.static_frames then b.flag,b.phase_frame=4,0 end
            elseif b.flag==4 then b.radius=V.wrap(b.radius-b.radius_speed);if b.radius<=1 then b.flag=0 end end
            b.phase_frame=V.wrap(b.phase_frame+1)
            if b.flag>1 then
                local r=V.wrap(b.radius*8)
                if V.wrap(b.y+r)<=py then
                    r=V.wrap(b.radius*4);if r>=256 then r=256 end;r=V.wrap(b.radius*16-r)
                    if V.wrap(b.x-r)<=px and V.wrap(b.x+r)>=px then s.player_hit=1 end
                end
            end
        end
    end
end
function L.draws(s)
    local out={};local function draw(kind,mode,color,x,y,ex,ey,radius)
        out[#out+1]={kind=kind,mode=mode or 0,color=color or 0,x=V.wrap(x or 0),y=V.wrap(y or 0),end_x=V.wrap(ex or 0),end_y=V.wrap(ey or 0),radius=V.wrap(radius or 0)}
    end
    local function color(n)draw(1,192,n)end
    local function disc(x,y,r)draw(3,0,0,x,y,0,0,r)end
    local function box(left,top,right)draw(4,0,0,left,top,right,383)end
    for i=0,1 do local b=s.beams[i]
        if b.flag~=0 then
            local x=V.wrap(math.floor(b.x/16)+32)
            if b.flag==1 then color(15);draw(2,0,0,x,V.wrap(math.floor(b.y/16)+16),0,383)
            else
                local y=V.wrap(math.floor(b.y/16)+16+b.radius);local left,right=V.wrap(x-b.radius),V.wrap(x+b.radius)
                local quarter=math.min(trunc(b.radius/4),16);local half=trunc(quarter/2)
                if half~=0 then color(b.outline);disc(x,y,b.radius);box(left,y,V.wrap(left+half));box(V.wrap(right-half),y,right)end
                if quarter~=0 then color(b.outline+1);disc(x,y,V.wrap(b.radius-half));box(V.wrap(left+half),y,V.wrap(left+quarter));box(V.wrap(right-quarter),y,V.wrap(right-half))end
                left,right=V.wrap(left+quarter),V.wrap(right-quarter);color(15);disc(x,y,V.wrap(b.radius-quarter));box(left,y,right)
            end
        end
    end;draw(5);return out
end
return L
