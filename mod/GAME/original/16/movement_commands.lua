-- TH16 EnemyEcl.cpp / 41DCB0：运动指令；不共用TH11/12的编号与插值初始化。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/16/position.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local M=dofile('mod/GAME/original/16/actor_motion.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local pi,tau,halfpi=f(math.pi),f(2*math.pi),f(math.pi/2)
local C={}
local relative={ [402]=true,[403]=true,[406]=true,[407]=true,[410]=true,[411]=true,
    [413]=true,[415]=true,[417]=true,[419]=true,[422]=true,[423]=true,[426]=true,
    [430]=true,[431]=true,[433]=true,[435]=true,[437]=true,[439]=true,
    [442]=true,[443]=true,[446]=true,[447]=true }
local function copy3(target,source)target.x,target.y,target.z=source.x,source.y,source.z end
local function zero3(target)target.x,target.y,target.z=0,0,0 end
local function linear(p)p.flags=bit.band(p.flags,bit.bnot(15))end
local function setmode(p,mode)p.flags=bit.bor(bit.band(p.flags,bit.bnot(15)),mode)end
local function mirror(angle)return V.normalize(f(halfpi-V.normalize(f(angle-halfpi))))end
local function keep(value,current)return value> -999999 and value or current end
local function vector(p)return{tonumber(p.x),tonumber(p.y),tonumber(p.z)}end
local function position_start(i,p,time,mode,x,y)
    I.start(i,time,mode,vector(p.pos),{keep(x,p.pos.x),keep(y,p.pos.y),0});linear(p)
end
local function angle_goal(angle,current,mirrored,mode)
    if mode==7 then return angle> -999999 and(mirrored and f(-angle)or angle)or 0 end
    if angle<= -999999 then return tonumber(current)end
    return mirrored and mirror(angle)or angle
end
function C.command(a,v,row,scale,host)
    local op,args=row.op,row.args
    if not(op>=400 and op<=447 or op==504 or op==505)then return false end
    local function N(n)return V.argument(v,args[n],'i',n)end
    local function F(n)return V.argument(v,args[n],'f',n)end
    local prefix=relative[op]and'rel'or'abs'
    local p=a[prefix..'_pos'];local mirrored=bit.band(a.flags_low,0x80000)~=0
    local function finish()M.finalize(a,scale)end
    if op==400 or op==402 then
        local x,y=F(1),F(2);p.pos.x,p.pos.y=keep(x,p.pos.x),keep(y,p.pos.y);linear(p)
        for _,axis in ipairs({'x','y','z'})do a.final_pos.pos[axis]=f(a.rel_pos.pos[axis]+a.abs_pos.pos[axis])end
        finish()
    elseif op==416 or op==417 then
        local x,y,z=F(1),F(2),F(3);p.pos.x,p.pos.y,p.pos.z=f(p.pos.x+x),f(p.pos.y+y),f(z+p.pos.z);finish()
    elseif op==401 or op==403 or op==436 or op==437 or op==434 or op==435 or op==438 or op==439 then
        local curve=op==434 or op==435 or op==438 or op==439
        local i=a[prefix..'_pos_i'];local x,y=F(curve and 4 or 3),F(curve and 5 or 4);local time=N(1)
        if time<=0 then i.duration=0;return true end
        if op>=436 then x=mirrored and f(p.pos.x-x)or f(p.pos.x+x);y=f(p.pos.y+y)end
        local mode=curve and i.mode or N(2)
        position_start(i,p,time,mode,x,y)
        if curve then i.methods_1d[1],i.methods_1d[2]=N(2),N(3);i.axis_flags=bit.bor(i.axis_flags,1)
        else i.axis_flags=bit.band(i.axis_flags,bit.bnot(1))end
    elseif op==425 or op==426 then
        local x,y,b1x,b1y,b2x,b2y=F(4),F(5),F(2),F(3),F(6),F(7)
        local i=a[prefix..'_pos_i'];position_start(i,p,N(1),8,x,y)
        i.bezier_1,i.bezier_2={b1x,b1y,0},{b2x,b2y,0};i.axis_flags=bit.band(i.axis_flags,bit.bnot(1))
    elseif op==404 or op==406 or op==428 or op==430 then
        local angle,speed=F(1),F(2)
        if angle> -999999 then p.angle=V.normalize(mirrored and op<428 and mirror(angle)or angle)end
        p.speed=keep(speed,p.speed);linear(p)
    elseif op==405 or op==407 or op==429 or op==431 then
        local angle,speed,time=F(3),F(4),N(1)
        local ai,si=a[prefix..'_angle_i'],a[prefix..'_speed_i']
        if time<=0 then ai.duration,si.duration=0,0;return true end
        local mode=N(2);angle=angle_goal(angle,p.angle,mirrored and op<429,mode)
        speed=keep(speed,mode==7 and 0 or p.speed)
        local initial=tonumber(p.angle)
        if math.abs(f(initial-angle))>=pi then
            if angle>initial then initial=f(initial+tau)else angle=f(angle+tau)end
        end
        I.start(ai,time,mode,{initial},{angle});I.start(si,time,mode,{tonumber(p.speed)},{speed});linear(p)
    elseif op==440 or op==442 then
        local angle=F(1);p.angle=V.normalize(mirrored and mirror(angle)or angle);linear(p)
    elseif op==441 or op==443 then
        local angle,time=F(3),N(1);local ai=a[prefix..'_angle_i']
        if time<=0 then ai.duration=0;return true end
        local mode=N(2);angle=angle_goal(angle,p.angle,mirrored,mode)
        local initial=tonumber(p.angle);local delta
        if f(angle-initial)>pi then delta=f(angle-f(initial+tau))
        elseif f(initial-angle)>pi then delta=f(angle-f(initial-tau))else delta=f(angle-initial)end
        I.start(ai,time,mode,{initial},{f(delta+initial)});linear(p)
    elseif op==444 or op==446 then p.speed=keep(F(1),p.speed);linear(p)
    elseif op==445 or op==447 then
        local speed,time=F(3),N(1);local si=a[prefix..'_speed_i']
        if time<=0 then si.duration=0;return true end
        local mode=N(2);I.start(si,time,mode,{tonumber(p.speed)},{keep(speed,mode==7 and 0 or p.speed)});linear(p)
    elseif op==408 or op==410 or op==420 or op==422 or op==418 or op==419 then
        if op==418 or op==419 then
            local x,y=F(1),F(2);p.velocity.x,p.velocity.y=keep(x,p.velocity.x),keep(y,p.velocity.y)
            P.step(p,scale,true);finish()
            -- 原作418/419无break，会继续执行椭圆分支；该分支418也选择rel_pos。
            p=a.rel_pos
        end
        local angle,speed,radius,radial=F(1),F(2),F(3),F(4)
        local ellipse=op~=408 and op~=410
        local ea,er;if ellipse then ea,er=F(5),F(6)end
        if bit.band(p.flags,15)~=2 then copy3(p.velocity,p.pos)end
        if angle> -999999 then p.angle=V.normalize(angle)end
        p.speed,p.radial.distance,p.radial.speed=keep(speed,p.speed),keep(radius,p.radial.distance),keep(radial,p.radial.speed)
        if ellipse then
            if ea> -999999 then p.ellipse_angle=V.normalize(ea)end
            p.ellipse_ratio=keep(er,p.ellipse_ratio)
        end
        setmode(p,ellipse and 3 or 2);P.step(p,scale,true);finish()
    elseif op==409 or op==411 or op==421 or op==423 then
        local ellipse=op==421 or op==423
        local speed,radius,radial=F(3),F(4),F(5);local ea,er;if ellipse then ea,er=F(6),F(7)end
        speed,radius,radial=keep(speed,p.speed),keep(radius,p.radial.distance),keep(radial,p.radial.speed)
        if ellipse then ea,er=keep(ea,p.ellipse_angle),keep(er,p.ellipse_ratio)end
        local time,mode=N(1),N(2);local si,ri,ei=a[prefix..'_speed_i'],a[prefix..'_radial_dist_i'],a[prefix..'_ellipse_i']
        if time<=0 then si.duration,ri.duration=0,0;if ellipse then ei.duration=0 end;return true end
        I.start(si,time,mode,{tonumber(p.speed)},{speed})
        I.start(ri,time,mode,{tonumber(p.radial.distance),tonumber(p.radial.speed)},{radius,radial})
        if ellipse then
            I.start(ei,time,mode,{tonumber(p.ellipse_angle),tonumber(p.ellipse_ratio)},{ea,er});copy3(p.velocity,p.pos)
        end
        setmode(p,ellipse and 3 or 2);P.step(p,scale,true);finish()
    elseif op==412 or op==413 then
        local rng=assert(host.random,'TH16安全随机源未提供');local angle
        local x,y=a.final_pos.pos.x,a.final_pos.pos.y
        local hw=f(a.move_limit_size[1]*.25);local left,right=f(a.move_limit_center[1]-hw),f(a.move_limit_center[1]+hw)
        if left>x then angle=f(R.signed_angle(rng)/3)
        elseif right<x then angle=V.normalize(f(f(R.signed_angle(rng)/3)+pi))
        else
            local player=assert(host.player_position)();angle=f(R.signed_angle(rng)*.25)
            local roll=R.next16(rng)%3
            if(player.x>x and roll==0)or(player.x<=x and roll~=0)then angle=f(angle+pi)end
        end
        local hh=f(a.move_limit_size[2]*.25);local lower,upper=f(a.move_limit_center[2]-hh),f(a.move_limit_center[2]+hh)
        if lower>y then angle=math.abs(angle)elseif y>upper then angle=-math.abs(angle)end
        if math.abs(f(angle+halfpi))<f(.05)then angle=angle< -halfpi and f(-halfpi-f(.05))or f(-halfpi+f(.05))
        elseif math.abs(f(angle-halfpi))<.05 then angle=angle<halfpi and f(halfpi-f(.05))or f(halfpi+f(.05))end
        local mode,speed,time=N(2),F(3),N(1);local ai,si=a[prefix..'_angle_i'],a[prefix..'_speed_i']
        I.start(ai,time,mode,{angle},{angle});I.start(si,time,si.mode,{speed},{0});linear(p)
    elseif op==414 or op==415 or op==432 or op==433 then
        local target
        if op==414 or op==415 then target=assert(host.boss)(0)else target=assert(host.enemy)(N(1))end
        copy3(p.pos,assert(target,'TH16运动目标不存在').final_pos.pos)
    elseif op==424 then
        a.flags_low=bit.bor(bit.band(a.flags_low,bit.bnot(0x80000)),bit.lshift(bit.band(N(1),1),19))
    elseif op==427 then
        for _,axis in ipairs({'x','y','z'})do a.abs_pos.pos[axis]=f(a.rel_pos.pos[axis]+a.abs_pos.pos[axis])end
        zero3(a.rel_pos.pos);a.rel_pos.speed,a.abs_pos.speed=0,0;zero3(a.rel_pos.velocity);zero3(a.abs_pos.velocity)
        linear(a.rel_pos);linear(a.abs_pos)
        for _,side in ipairs({'abs','rel'})do for _,name in ipairs({'pos','angle','speed','radial_dist','ellipse'})do a[side..'_'..name..'_i'].duration=0 end end
    elseif op==504 then a.flags_low=bit.bor(a.flags_low,0x20000);a.move_limit_center={F(1),F(2)};a.move_limit_size={F(3),F(4)}
    elseif op==505 then a.flags_low=bit.band(a.flags_low,bit.bnot(0x20000))end
    return true
end
return C
