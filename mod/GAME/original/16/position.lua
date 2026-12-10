-- TH16 PosVel.cpp：4030前的速度/轨道更新，403110的五种运动及1/100像素向下取整。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local Type=ffi.typeof([[struct {
 struct {float x,y,z;} pos,center;float speed,angle;
 struct {float distance,speed;} radial;
 float ellipse_angle,ellipse_ratio,wave_angle;
 struct {float x,y,z;} velocity;uint32_t flags;
}]])
assert(ffi.sizeof(Type)==0x44 and ffi.offsetof(Type,'flags')==0x40)
local P={Type=Type}
function P.new()return ffi.new(Type)end
local function polar(vector,angle,radius)
    -- 原作FSINCOS只写x/y；速度模式必须保留既有z。
    vector.x,vector.y=f(math.cos(angle)*radius),f(math.sin(angle)*radius)
end
function P.secondary(p,scale)
    scale=f(scale);local mode=bit.band(p.flags,15)
    if mode==0 then polar(p.velocity,p.angle,f(p.speed*scale))
    elseif mode==2 or mode==3 then
        p.radial.distance=f(p.radial.distance+f(p.radial.speed*scale))
        p.angle=V.normalize(f(p.angle+f(p.speed*scale)))
    elseif mode==4 then
        p.wave_angle=V.normalize(f(p.wave_angle+f(p.radial.speed*scale)))
        polar(p.velocity,p.ellipse_angle,f(p.speed*scale));p.velocity.z=0
    end
end
function P.step(p,scale,from_center)
    scale=f(scale);local mode=bit.band(p.flags,15)
    if from_center and mode==4 then p.center.x,p.center.y,p.center.z=p.pos.x,p.pos.y,p.pos.z end
    if mode==0 then
        p.pos.x,p.pos.y,p.pos.z=f(p.velocity.x+p.pos.x),f(p.velocity.y+p.pos.y),f(p.velocity.z+p.pos.z)
    elseif mode==2 then
        p.pos.x=f(f(math.cos(p.angle)*p.radial.distance)+p.velocity.x)
        p.pos.y=f(f(math.sin(p.angle)*p.radial.distance)+p.velocity.y);p.pos.z=p.velocity.z
    elseif mode==3 then
        local angle=V.normalize(V.normalize(f(p.angle-p.ellipse_angle)))
        local x=f(p.ellipse_ratio*f(math.cos(angle)*p.radial.distance))
        local y=f(math.sin(angle)*p.radial.distance)
        local sine,cosine=f(math.sin(p.ellipse_angle)),f(math.cos(p.ellipse_angle))
        local ry=f(f(y*cosine)+f(sine*x));local rx=f(f(cosine*x)-f(y*sine))
        p.pos.x,p.pos.y,p.pos.z=f(p.velocity.x+rx),f(p.velocity.y+ry),p.velocity.z
    elseif mode==4 then
        local oldx,oldy=p.pos.x,p.pos.y
        p.center.x,p.center.y,p.center.z=f(p.velocity.x+p.center.x),f(p.velocity.y+p.center.y),f(p.velocity.z+p.center.z)
        local angle=V.normalize(V.normalize(f(p.ellipse_angle+f(math.pi/2))))
        local radius=f(f(f(math.sin(p.wave_angle))*p.radial.distance)*scale)
        p.pos.x=f(f(math.cos(angle)*radius)+p.center.x);p.pos.y=f(f(math.sin(angle)*radius)+p.center.y);p.pos.z=p.center.z
        p.angle=V.normalize(f(math.atan2(f(p.pos.y-oldy),f(p.pos.x-oldx))))
    end
    p.pos.x=f(math.floor(f(p.pos.x*100))/100);p.pos.y=f(math.floor(f(p.pos.y*100))/100)
end
return P
