-- TH12 SecondaryMotion / SecondaryActorPosition / ExecuteInstruction 的运动域。
-- 本作的镜像、出屏和限位标志与TH11不同；318/319保留原始穿透分支。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
-- 两作StageVectorTween和SecondaryActorPairTween的计时、18曲线及7/8/17分支相同。
local T=dofile('mod/GAME/original/11/tween.lua')
local f=V.f32
local M={}
local local_ops={[300]=true,[301]=true,[304]=true,[305]=true,[308]=true,[309]=true,[312]=true,[314]=true,[316]=true,[318]=true,[320]=true,[321]=true,[325]=true,[328]=true,[329]=true}
local function copy(p)return{p[1],p[2],p[3]}end
local function present(n)return n> -999999 end
local function angle(n)return V.normalize(V.normalize(f(n)))end
function M.new(x,y,z)
    return{position={x or 0,y or 0,z or 0},velocity={0,0,0},angle=0,speed=0,radius=0,radial_velocity=0,tilt=0,ellipse_ratio=0,flags=0}
end
local function quantize(m)
    local p=m.position;p[1],p[2]=f(math.floor(f(p[1]*100))/100),f(math.floor(f(p[2]*100))/100)
end
function M.advance(m)
    if bit.band(m.flags,1)==0 then m.velocity={f(math.cos(m.angle)*m.speed),f(math.sin(m.angle)*m.speed),0}
    else m.radius=f(m.radial_velocity+m.radius);m.angle=angle(f(m.speed+m.angle))end
end
function M.compose(m,recompose)
    local p,v=m.position,m.velocity
    if bit.band(m.flags,1)==0 then
        if not recompose then for n=1,3 do p[n]=f(v[n]+p[n])end end
    else
        local x,y
        if bit.band(m.flags,2)==0 then x,y=f(math.cos(m.angle)*m.radius),f(math.sin(m.angle)*m.radius)
        else
            local difference=m.angle-m.tilt
            if difference>f(math.pi)then difference=m.angle-(m.tilt+f(2*math.pi))
            elseif -difference>f(math.pi)then difference=m.angle-(m.tilt-f(2*math.pi))end
            difference=angle(f(difference))
            local lx,ly=f(f(math.cos(difference)*m.radius)*m.ellipse_ratio),f(math.sin(difference)*m.radius)
            local sine,cosine=f(math.sin(m.tilt)),f(math.cos(m.tilt))
            x,y=f(f(lx*cosine)-f(sine*ly)),f(f(lx*sine)+f(cosine*ly))
        end
        p[1],p[2],p[3]=f(v[1]+x),f(v[2]+y),v[3]
    end
    quantize(m)
end
function M.refresh(a)
    for n=1,3 do a.world.velocity[n]=f(f(a.offset.position[n]+a.local_motion.position[n])-a.world.position[n])end
    M.compose(a.world)
    if bit.band(a.flags,0x10000)~=0 then
        local p,b=a.world.position,a.bounds
        p[1]=f(math.max(b[1]-b[3]*.5,math.min(b[1]+b[3]*.5,p[1])))
        p[2]=f(math.max(b[2]-b[4]*.5,math.min(b[2]+b[4]*.5,p[2])))
        for n=1,3 do a.local_motion.position[n]=f(p[n]-a.offset.position[n])end
    end
end
local function pair(a,index,initial,target,duration,mode)
    a.pairs[index]=T.new(initial,target,duration,mode)
end
function M.step(a,scale)
    for _,index in ipairs({0,2,1,3})do
        local tween=a.pairs[index]
        if tween and tween.duration~=0 then
            local v=T.step(tween,scale);local m=index%2==0 and a.local_motion or a.offset
            if index<2 then
                if bit.band(m.flags,index==0 and 3 or 1)==0 then m.angle=angle(v[1])end
                m.speed=v[2]
            else m.radius,m.radial_velocity=v[1],v[2]end
        end
    end
    for index,m in ipairs({a.local_motion,a.offset})do
        local t=a.tweens[index]
        if t and t.duration~=0 then
            local v=T.step(t,scale);for n=1,3 do m.velocity[n]=f(v[n]-m.position[n])end
        else M.advance(m)end
        if index==2 and bit.band(a.flags,0x2000000)~=0 then
            local delta=assert(a.host.scene_delta,'TH12三维运动缺少场景增量')()
            for n=1,3 do m.position[n]=f(m.position[n]+delta[n])end
        end
        M.compose(m)
    end
    M.refresh(a)
end
function M.command(a,v,row)
    local op,args=row.op,row.args
    if not(op>=300 and op<=331 or op==404 or op==405)then return false end
    local function I(n)return V.argument(v,args[n],'i',n)end
    local function F(n)return V.argument(v,args[n],'f',n)end
    local function reflect(n)
        return angle(f(f(math.pi/2)-angle(f(n-f(math.pi/2)))))
    end
    if op==324 then
        a.flags=bit.bor(bit.band(a.flags,bit.bnot(0x40000)),bit.band(bit.lshift(I(1),18),0x40000));return true
    elseif op==404 then a.bounds={F(1),F(2),F(3),F(4)};a.flags=bit.bor(a.flags,0x10000);return true
    elseif op==405 then a.flags=bit.band(a.flags,bit.bnot(0x10000));return true
    elseif op==327 then
        for n=1,3 do a.local_motion.position[n]=f(a.offset.position[n]+a.local_motion.position[n])end
        a.offset.position={0,0,0};a.tweens,a.pairs={},{}
        for _,m in ipairs({a.offset,a.local_motion})do m.speed=0;m.velocity={0,0,0};m.flags=bit.band(m.flags,bit.bnot(3))end
        return true
    end
    local m=local_ops[op]and a.local_motion or a.offset
    local index=m==a.local_motion and 0 or 1
    if op==300 or op==302 then
        local x,y=F(1),F(2);if present(x)then m.position[1]=x end;if present(y)then m.position[2]=y end
        m.flags=bit.band(m.flags,bit.bnot(3))
        for n=1,3 do a.world.position[n]=f(a.offset.position[n]+a.local_motion.position[n])end;M.refresh(a)
    elseif op==316 or op==317 then
        for n=1,3 do m.position[n]=f(m.position[n]+F(n))end;M.refresh(a)
    elseif op==301 or op==303 or op==325 or op==326 then
        local duration=I(1);local x,y=F(op>=325 and 4 or 3),F(op>=325 and 5 or 4)
        if duration<=0 and op<325 then if a.tweens[index+1]then a.tweens[index+1].duration=0 end;return true end
        local target={present(x)and x or m.position[1],present(y)and y or m.position[2],0}
        a.tweens[index+1]=T.new(m.position,target,duration,op>=325 and 8 or I(2),op>=325 and {F(2),F(3),0},op>=325 and {F(6),F(7),0})
        m.flags=bit.band(m.flags,bit.bnot(3))
    elseif op==304 or op==306 or op==328 or op==330 then
        local theta,speed=F(1),F(2)
        if present(theta)then m.angle=angle(bit.band(a.flags,0x40000)~=0 and op<328 and reflect(theta)or theta)end
        if present(speed)then m.speed=speed end;m.flags=bit.band(m.flags,bit.bnot(3))
    elseif op==305 or op==307 or op==329 or op==331 then
        local duration,mode,theta,speed=I(1),I(2),F(3),F(4)
        if duration<=0 then if a.pairs[index]then a.pairs[index].duration=0 end;return true end
        if mode==7 then theta=present(theta)and theta or 0;speed=present(speed)and speed or 0
        else
            theta=present(theta)and(bit.band(a.flags,0x40000)~=0 and op<329 and reflect(theta)or theta)or m.angle
            speed=present(speed)and speed or m.speed
        end
        local initial=m.angle
        if math.abs(f(initial-theta))>=f(math.pi)then if theta<=initial then theta=f(theta+f(2*math.pi))else initial=f(initial+f(2*math.pi))end end
        pair(a,index,{initial,m.speed},{theta,speed},duration,mode);m.flags=bit.band(m.flags,bit.bnot(3))
    elseif op==308 or op==310 then
        if bit.band(m.flags,1)==0 then m.velocity=copy(m.position)end
        local theta,speed,radius,radial=F(1),F(2),F(3),F(4)
        if present(theta)then m.angle=angle(theta)end;if present(speed)then m.speed=speed end
        if present(radius)then m.radius=radius end;if present(radial)then m.radial_velocity=radial end
        m.flags=bit.bor(m.flags,1);M.compose(m,true);M.refresh(a)
    elseif op==309 or op==311 or op==321 or op==323 then
        local speed,radius,radial,duration,mode=F(3),F(4),F(5),I(1),I(2)
        if duration<=0 then for _,n in ipairs({index,index+2,index+4})do if a.pairs[n]then a.pairs[n].duration=0 end end;return true end
        pair(a,index,{0,m.speed},{0,present(speed)and speed or m.speed},duration,mode)
        pair(a,index+2,{m.radius,m.radial_velocity},{present(radius)and radius or m.radius,present(radial)and radial or m.radial_velocity},duration,mode)
        if op>=321 then
            local tilt,ratio=F(6),F(7);pair(a,index+4,{m.tilt,m.ellipse_ratio},{present(tilt)and tilt or m.tilt,present(ratio)and ratio or m.ellipse_ratio},duration,mode)
            m.flags=bit.bor(m.flags,3);m.velocity=copy(m.position)
        else m.flags=bit.bor(m.flags,1)end
        M.compose(m,true);M.refresh(a)
    elseif op==318 or op==319 or op==320 or op==322 then
        if op==318 or op==319 then
            local x,y=F(1),F(2);if present(x)then m.velocity[1]=x end;if present(y)then m.velocity[2]=y end
            M.compose(m,true);M.refresh(a);m=a.offset -- 原始instruction->opcode只有320选择local。
        end
        if bit.band(m.flags,1)==0 then m.velocity=copy(m.position)end
        local theta,speed,radius,radial,tilt,ratio=F(1),F(2),F(3),F(4),F(5),F(6)
        if present(theta)then m.angle=angle(theta)end;if present(speed)then m.speed=speed end
        if present(radius)then m.radius=radius end;if present(radial)then m.radial_velocity=radial end
        if present(tilt)then m.tilt=angle(tilt)end;if present(ratio)then m.ellipse_ratio=ratio end
        m.flags=bit.bor(m.flags,3);M.compose(m,true);M.refresh(a)
    elseif op==314 or op==315 then
        m.position=copy(assert(a.host.boss(0),'TH12跟随移动缺少主Boss').world.position)
    elseif op==312 or op==313 then
        local x,y,b=a.world.position[1],a.world.position[2],a.bounds
        local random=assert(a.host.random,'TH12随机移动源缺失');local theta
        if x<b[1]-b[3]*.25 then theta=f(random:Float(-math.pi,math.pi)/3)
        elseif x>b[1]+b[3]*.25 then theta=angle(f(random:Float(-math.pi,math.pi)/3+f(math.pi)))
        else
            local px=a.host.player(a)[1];theta=f(random:Float(-math.pi,math.pi)*.25)
            local draw=random:U16()%3
            if px>x and draw==0 or px<=x and draw~=0 then theta=f(theta+f(math.pi))end
        end
        if y<b[2]-b[4]*.25 then theta=math.abs(theta)elseif y>b[2]+b[4]*.25 then theta=-math.abs(theta)end
        if math.abs(f(theta+f(math.pi/2)))<f(.05)then theta=theta>=-f(math.pi/2)and f(-1.5207964181900024)or f(-1.6207963228225708)
        elseif math.abs(f(theta-f(math.pi/2)))<.05 then theta=theta>=f(math.pi/2)and f(1.6207963228225708)or f(1.5207964181900024)end
        pair(a,index,{theta,F(3)},{theta,0},I(1),I(2));m.flags=bit.band(m.flags,bit.bnot(3))
    else return false end
    return true
end
return M
