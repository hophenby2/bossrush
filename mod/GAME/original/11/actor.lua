-- TH11原始ECL对象宿主。对象行为取自SecondaryActorInstructionCases.inc及SecondaryActorUpdate.cpp。
-- 所有外部绘制/资源/生成/伤害操作由具体游戏宿主提供，缺失时立即失败。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/11/emitters.lua')
local T=dofile('mod/GAME/original/11/tween.lua')
local native_noops=dofile('mod/GAME/original/11/host_dispatch.lua').noops
local f=V.f32
local A={}
local function motion(x,y,z)
    return {position={x or 0,y or 0,z or 0},velocity={0,0,0},speed=0,angle=0,radius=0,
        radial_velocity=0,tilt=0,ellipse_ratio=0,flags=0}
end
local function flag(a,n) return bit.band(a.flags,n)~=0 end
local function setFlag(a,n,value) a.flags=value and bit.bor(a.flags,n) or bit.band(a.flags,bit.bnot(n)) end
local function present(n) return n> -999999 end
local function copy(v) return {v[1],v[2],v[3]} end
local function event(a,name,...)
    assert(a.host.event,'TH11对象缺少外部事件接口：'..name)
    local result=a.host.event(name,a,...)
    assert(result==true,'TH11对象事件尚未接入：'..name)
end
local function quantize(p)
    p[1]=f(math.floor(f(p[1]*100))/100);p[2]=f(math.floor(f(100*p[2]))/100)
end
local function compose(m,advance)
    local p,v=m.position,m.velocity
    if bit.band(m.flags,1)==0 then
        if advance then v[1],v[2],v[3]=f(math.cos(m.angle)*m.speed),f(math.sin(m.angle)*m.speed),0 end
        for i=1,3 do p[i]=f(p[i]+v[i]) end
    else
        if advance then m.radius=f(m.radial_velocity+m.radius);m.angle=V.normalize(f(m.speed+m.angle)) end
        local x,y
        if bit.band(m.flags,2)==0 then x,y=f(math.cos(m.angle)*m.radius),f(math.sin(m.angle)*m.radius)
        else
            local angle=V.normalize(f(m.angle-m.tilt));local sine,cosine=f(math.sin(m.tilt)),f(math.cos(m.tilt))
            local lx,ly=f(m.ellipse_ratio*f(math.cos(angle)*m.radius)),f(math.sin(angle)*m.radius)
            x,y=f(f(lx*cosine)-f(sine*ly)),f(f(lx*sine)+f(cosine*ly))
        end
        p[1],p[2],p[3]=f(v[1]+x),f(v[2]+y),v[3]
    end
    quantize(p)
end
function A.refresh(a,raw)
    local world=a.world
    local next={}
    for i=1,3 do next[i]=f(a.offset.position[i]+a.local_motion.position[i]) end
    if raw then world.position=next;return end
    for i=1,3 do world.velocity[i]=f(next[i]-world.position[i]) end
    compose(world,false)
    if flag(a,0x2000) then
        local b=a.bounds;world.position[1]=f(math.max(b[1]-b[3]*.5,math.min(b[1]+b[3]*.5,world.position[1])))
        world.position[2]=f(math.max(b[2]-b[4]*.5,math.min(b[2]+b[4]*.5,world.position[2])))
        for i=1,3 do a.local_motion.position[i]=f(world.position[i]-a.offset.position[i]) end
    end
end
local function globals(a,index,kind)
    local world,local_,offset=a.world,a.local_motion,a.offset
    if index==-9997 or index==-9977 then return world.position[1] end
    if index==-9996 or index==-9976 then return world.position[2] end
    if index==-9995 or index==-9975 then return local_.position[1] end
    if index==-9994 or index==-9974 then return local_.position[2] end
    if index==-9993 or index==-9973 then return offset.position[1] end
    if index==-9992 or index==-9972 then return offset.position[2] end
    if index==-9988 then return kind=='f' and a.frame_fraction or a.frame end
    if index==-9986 then return flag(a,0x100000) and 1 or 0 end
    if index>=-9985 and index<=-9982 then return tonumber(a.integers[index+9985]) end
    if index>=-9981 and index<=-9978 then return tonumber(a.reals[index+9981]) end
    if index>=-9935 and index<=-9932 then return tonumber(a.reals[index+9939]) end
    if index==-9971 then return local_.angle end
    if index==-9970 then return offset.angle end
    if index==-9969 then return local_.speed end
    if index==-9968 then return offset.speed end
    if index==-9967 then return local_.radius end
    if index==-9966 then return offset.radius end
    if index==-9959 then return a.difficulty end
    if index==-9957 then return 1 end
    if index==-9954 then return a.life end
    if index>=-9953 and index<=-9950 then return a.difficulty==index+9953 and 1 or 0 end
    assert(a.host.read_global,'TH11对象全局变量未接入：'..index)
    return a.host.read_global(a,index,kind)
end
local function writeGlobal(a,index,n,kind)
    if kind=='i' and index>=-9985 and index<=-9982 then a.integers[index+9985]=n;return true end
    if kind=='f' and index>=-9981 and index<=-9978 then a.reals[index+9981]=n;return true end
    if kind=='f' and index>=-9935 and index<=-9932 then a.reals[index+9939]=n;return true end
    return a.host.write_global and a.host.write_global(a,index,n,kind)
end
local function vmHost(a)
    return {difficulty=2^a.difficulty,lookup=a.host.lookup,
        read_global=function(v,index,kind)return globals(a,index,kind)end,
        write_global=function(v,index,n,kind)return writeGlobal(a,index,n,kind)end,
        command=function(v,row)return A.command(a,v,row)end}
end
function A.new(data,name,host,spawn)
    spawn=spawn or {}
    local a={data=data,host=assert(host),difficulty=assert(host.difficulty),flags=spawn.mirrored and 0x8000 or 0,
        local_motion=motion(spawn.x,spawn.y,spawn.z),offset=motion(),world=motion(),snapshot=motion(),
        frame=0,frame_fraction=0,invulnerability=2,contact_delay=0,life=spawn.life or 0,total_life=spawn.life or 0,
        life_remaining=spawn.life or 0,baseline=0,scaled_life=0,counter_flags=0,score=spawn.score or 0,
        extent={24,24,24,24},hit_width=0,hit_height=0,animations={},selection=0,script_base=0,direction=0,
        index=-1,enabled=1,unknown11c=0,bounds={0,0,0,0},pairs={},tweens={},slots={},effect={id=spawn.item or 0,width=32,height=32,values={}},
        integers=ffi.new('int32_t[4]'),reals=ffi.new('float[8]'),done=false,reason=nil,events={}}
    if spawn.integers then for i=0,3 do a.integers[i]=spawn.integers[i] end end
    if spawn.reals then for i=0,7 do a.reals[i]=spawn.reals[i] end end
    for i=0,7 do a.slots[i]={life=-1,time=-1} end
    if spawn.flags and bit.band(spawn.flags,1)~=0 then setFlag(a,0x400000,true) end
    if a.life>=1000 then setFlag(a,0x4000000,true) end
    a.guns=G.new({difficulty_index=a.difficulty,position=function()local p=a.world.position;return{x=p[1],y=p[2],z=p[3]}end,
        emit=function(record)assert(host.emit,'TH11对象发弹宿主缺失')(a,record)end})
    a.vm=V.start(data,name,vmHost(a));a.name=name
    return a
end
local function pair(a,index,initial,target,duration,mode)
    a.pairs[index]=T.new(initial,target,duration,mode)
end
local function change(a,name,immediate)
    a.frame,a.frame_fraction=0,0
    a.vm=V.start(a.data,assert(name,'TH11阶段缺少转段脚本'),vmHost(a));a.name=name
    event(a,'transition',name,a.reason,immediate)
    if immediate then return V.step(a.vm,a.host.scale or 1) end
    return true
end
function A.transition(a)
    a.life_remaining,a.baseline=a.life,0
    for i=0,7 do
        local s=a.slots[i]
        if s.life>=0 then
            a.life_remaining,a.baseline=a.life-s.life,s.life
            if a.life<=s.life then
                a.life=s.life;s.life=-1;a.frame,a.frame_fraction=0,0;setFlag(a,0x100000,false)
                a.reason='defeat';return s.life_script
            end
            break
        end
    end
    for i=0,7 do
        local s=a.slots[i]
        if s.life>=0 and s.time>0 then
            if a.frame<s.time then return end
            a.life=s.life;s.life=-1;a.frame,a.frame_fraction=0,0;setFlag(a,0x100000,true)
            a.reason='timeout';event(a,'timeout');return s.time_script
        end
    end
end
function A.damage(a,damage)
    if flag(a,0x21) or flag(a,0x10) or a.invulnerability>0 then return end
    assert(a.host.damage,'TH11对象伤害换算缺失')
    damage=a.host.damage(a,damage)
    A.subtract_life(a,damage)
    setFlag(a,0x20000,true)
    local name=A.transition(a)
    if name then return change(a,name,true) end
    if a.life<=0 and not flag(a,0x80) then a.done=true;event(a,'death') end
end
function A.subtract_life(a,damage)
    if a.counter_flags%2==1 then
        a.scaled_life=bit.tobit(a.scaled_life-damage)
        local n=bit.tobit(a.scaled_life-bit.tobit(a.baseline*7))/7
        a.life=bit.tobit((n<0 and math.ceil(n)or math.floor(n))+a.baseline)
    else a.life=bit.tobit(a.life-damage)end
end
function A.update(a)
    if a.done then return false end
    local scale=f(a.host.scale or 1)
    a.snapshot.position=copy(a.world.position)
    for i=0,3 do
        local t=a.pairs[i]
        if t and t.duration~=0 then
            local p=T.step(t,scale);local m=i%2==0 and a.local_motion or a.offset
            if i<2 then if bit.band(m.flags,1)==0 then m.angle=V.normalize(p[1]) end;m.speed=p[2]
            else m.radius,m.radial_velocity=p[1],p[2] end
        end
    end
    for index,m in ipairs({a.local_motion,a.offset}) do
        local t=a.tweens[index]
        if t and t.duration~=0 then
            local p=T.step(t,scale);for i=1,3 do m.velocity[i]=f(p[i]-m.position[i]) end;compose(m,false)
        else compose(m,true) end
    end
    A.refresh(a)
    local x,y=a.world.position[1],a.world.position[2]
    local outside=x+a.hit_width*.5< -192 or x-a.hit_width*.5>192 or y+a.hit_height*.5<0 or y-a.hit_height*.5>448
    if outside then
        local horizontal=x+a.hit_width*.5< -192 or x-a.hit_width*.5>192
        if flag(a,0x1000) and not flag(a,horizontal and 4 or 8) then a.done=true;event(a,'outside');return false end
    else setFlag(a,0x1000,true) end
    if not V.step(a.vm,scale) then a.done=true;event(a,'delete');return false end
    if a.update_hook and a.update_hook~=0 then
        local result=assert(a.host.actor_callback,'TH11原生对象回调未接入')(a,a.update_hook)
        assert(type(result)=='number','TH11对象回调缺少原始返回值')
        if result~=0 then a.done=true;event(a,'delete');return false end
    end
    if a.host.sample_damage and not flag(a,0x21)then
        local damage=a.host.sample_damage(a)
        assert(type(damage)=='number','TH11自机伤害采样没有返回原始数值')
        if damage~=0 then A.damage(a,damage);if a.done then return false end end
    end
    if a.pending_damage and a.pending_damage~=0 then
        local damage=a.pending_damage;a.pending_damage=0;A.damage(a,damage)
        if a.done then return false end
    end
    local name=A.transition(a)
    if name then change(a,name,false) end
    event(a,'after_update')
    if scale>f(.99) and scale<f(1.01) then a.frame=a.frame+1;a.frame_fraction=f(a.frame_fraction+1)
    else a.frame_fraction=f(a.frame_fraction+scale);a.frame=a.frame_fraction<0 and math.ceil(a.frame_fraction) or math.floor(a.frame_fraction) end
    local step=scale>f(.99)and scale<f(1.01)and 1 or scale
    if a.invulnerability>0 then a.invulnerability=f(a.invulnerability-step)end
    if a.contact_delay>0 then a.contact_delay=f(a.contact_delay-step)end
    return true
end
function A.command(a,v,row)
    if native_noops[row.op]then return true end
    if G.command(a.guns,v,row) then return true end
    if a.host.laser_command and a.host.laser_command(a,v,row)then return true end
    local op,args=row.op,row.args
    local function I(i)return V.read(v,args[i],'i')end
    local function F(i)return V.read(v,args[i],'f')end
    local function E(name,...)event(a,name,...);return true end
    if op==256 or op==257 or op==260 or op==261 or op==265 or op==266 or op==267 or op==268 or op==270 or op==271 then
        if op>=265 and op~=270 and assert(a.host.boss,'TH11主Boss槽接口缺失')(0)then return true end
        local x,y,z=F(2),F(3),0
        local three=op==270 or op==271
        if three then
            z=F(4);local offset=assert(a.host.scene_offset,'TH11三维生成的场景偏移接口缺失')()
            x,y=f(x+offset[1]),f(y+offset[2])
        elseif op==256 or op==260 or op==265 or op==267 then
            x,y=f(x+a.world.position[1]),f(y+a.world.position[2])
            if flag(a,0x400000)then x,y=assert(a.host.project,'TH11三维生成投影未接入')(a,x,y,a.world.position[3])end
        end
        local first=three and 5 or 4
        local life,score,item=I(first),I(first+1),I(first+2)
        local spawn={x=x,y=y,z=z,life=life,score=score,item=item,flags=three and 1 or 0,
            mirrored=op==260 or op==261 or op==267 or op==268,integers=a.integers,reals=a.reals}
        assert(a.host.spawn,'TH11敌机生成接口缺失')(args[1].value,spawn)
    elseif op==258 then a.selection=I(1)
    elseif op==259 or op==262 then
        local slot,script=I(1),I(2)
        if op==262 then a.script_base,a.direction=script,0;setFlag(a,0x10000,true) end
        event(a,'animation',slot,a.selection,script,op==262,true,true)
    elseif op==269 then event(a,'animation',I(1),a.selection,a.script_base+5,false,true,false)
    elseif op==274 then event(a,'animation',I(1),a.selection,a.script_base+I(2)+5,false,true,false)
    elseif op==275 then event(a,'animation_interrupt',I(1),I(2))
    elseif op==276 then
        setFlag(a,0x10000,false);a.direction=0;a.saved_file,a.saved_script=a.selection,a.script_base
        event(a,'animation',0,a.selection,a.script_base,false,false,false)
    elseif op==263 or op==264 or op==272 or op==273 then
        local file,script=I(1),I(2)
        if flag(a,0x400000)then return E('animation_projected_effect',file,script,op,op==273 and F(3)or nil)end
        event(a,'animation_effect',file,script,op==264 and nil or copy(a.world.position),op==273 and F(3)or nil,op)
    elseif op==277 then event(a,'animation_rotation',I(1),F(2))
    elseif op==278 then
        -- 原EXE的opcode分发表0x416DF0把278映射到默认返回0分支0x416BAE。
    elseif op==280 or op==282 then
        local m=op==280 and a.local_motion or a.offset;local x,y=F(1),F(2)
        if present(x)then m.position[1]=x end;if present(y)then m.position[2]=y end
        m.flags=bit.band(m.flags,bit.bnot(1));A.refresh(a,true);A.refresh(a)
    elseif op==281 or op==283 or op==305 or op==306 then
        local index=(op==281 or op==305)and 1 or 2;local m=index==1 and a.local_motion or a.offset
        local duration,mode=I(1),op>=305 and 8 or I(2)
        local x,y=F(op>=305 and 4 or 3),F(op>=305 and 5 or 4)
        local target={present(x)and x or m.position[1],present(y)and y or m.position[2],0}
        local c1,c2
        if op>=305 then c1={F(2),F(3),0};c2={F(6),F(7),0} end
        a.tweens[index]=T.new(m.position,target,duration,mode,c1,c2);m.flags=bit.band(m.flags,bit.bnot(1))
    elseif op==284 or op==286 then
        local m=op==284 and a.local_motion or a.offset;local angle,speed=F(1),F(2)
        if present(angle)then
            if flag(a,0x8000)then angle=V.normalize(f(f(math.pi/2)-V.normalize(f(angle-f(math.pi/2)))))end
            m.angle=V.normalize(angle)
        end
        if present(speed)then m.speed=speed end;m.flags=bit.band(m.flags,bit.bnot(1))
    elseif op==285 or op==287 then
        local m=op==285 and a.local_motion or a.offset;local duration,mode,angle,speed=I(1),I(2),F(3),F(4)
        local target_angle=present(angle)and angle or m.angle
        if present(angle)and flag(a,0x8000)then target_angle=V.normalize(f(f(math.pi/2)-V.normalize(f(angle-f(math.pi/2)))))end
        local initial={m.angle,m.speed};local target={target_angle,present(speed)and speed or m.speed}
        if mode==7 then target={present(angle)and angle or 0,present(speed)and speed or 0} end
        if math.abs(f(initial[1]-target[1]))>=f(math.pi)then
            if target[1]>initial[1]then initial[1]=f(initial[1]+f(2*math.pi))else target[1]=f(target[1]+f(2*math.pi))end
        end
        pair(a,op==285 and 0 or 1,initial,target,duration,mode);m.flags=bit.band(m.flags,bit.bnot(1))
    elseif op==288 or op==290 then
        local m=op==288 and a.local_motion or a.offset;local angle,speed,radius,radial=F(1),F(2),F(3),F(4)
        if bit.band(m.flags,1)==0 then m.velocity=copy(m.position)end
        if present(angle)then m.angle=V.normalize(angle)end;if present(speed)then m.speed=speed end
        if present(radius)then m.radius=radius end;if present(radial)then m.radial_velocity=radial end
        m.flags=bit.bor(m.flags,1);compose(m,false);A.refresh(a)
    elseif op==292 or op==293 then
        local m=op==292 and a.local_motion or a.offset
        local x,y=a.world.position[1],a.world.position[2];local bounds=a.bounds
        local px=assert(a.host.player)(a)[1];local random=assert(a.host.random_angle,'TH11随机移动源缺失')
        local angle
        if x>=bounds[1]-bounds[3]*.25 then
            local center=x<=bounds[1]+bounds[3]*.25
            if center and x<px then angle=f(random()*.5)
            else angle=V.normalize(f(random()/(center and 2 or 3)+f(math.pi)))end
        else angle=f(random()/3)end
        if y>=bounds[2]-bounds[4]*.25 then if y>bounds[2]+bounds[4]*.25 then angle=-math.abs(angle)end
        else angle=math.abs(angle)end
        pair(a,op==292 and 0 or 1,{angle,F(3)},{angle,0},I(1),I(2));m.flags=bit.band(m.flags,bit.bnot(1))
    elseif op==289 or op==291 then
        local index=op==289 and 0 or 1;local m=index==0 and a.local_motion or a.offset
        local speed,radius,radial=F(3),F(4),F(5);local duration,mode=I(1),I(2)
        pair(a,index,{m.angle,m.speed},{0,present(speed)and speed or m.speed},duration,mode)
        pair(a,index+2,{m.radius,m.radial_velocity},{present(radius)and radius or m.radius,present(radial)and radial or m.radial_velocity},duration,mode)
        m.flags=bit.bor(m.flags,1);compose(m,false);A.refresh(a)
    elseif op==300 or op==302 then
        local m=op==300 and a.local_motion or a.offset
        local angle,speed,radius,radial,tilt,ratio=F(1),F(2),F(3),F(4),F(5),F(6)
        if bit.band(m.flags,1)==0 then m.velocity=copy(m.position)end
        if present(angle)then m.angle=V.normalize(angle)end;if present(speed)then m.speed=speed end
        if present(radius)then m.radius=radius end;if present(radial)then m.radial_velocity=radial end
        if present(tilt)then m.tilt=V.normalize(tilt)end;if present(ratio)then m.ellipse_ratio=ratio end
        m.flags=bit.bor(m.flags,3);compose(m,false);A.refresh(a)
    elseif op==296 or op==297 then
        local m=op==296 and a.local_motion or a.offset
        m.position[1]=f(m.position[1]+F(1));m.position[2]=f(m.position[2]+F(2));m.position[3]=f(m.position[3]+F(3));A.refresh(a)
    elseif op==307 then
        for i=1,3 do a.local_motion.position[i]=f(a.local_motion.position[i]+a.offset.position[i])end
        a.offset.position={0,0,0}
        for _,m in ipairs({a.local_motion,a.offset})do m.speed=0;m.velocity={0,0,0};m.flags=bit.band(m.flags,bit.bnot(3))end
        a.pairs,a.tweens={},{}
    elseif op==320 then a.extent[1],a.extent[2]=F(1),F(2)
    elseif op==321 then a.extent[3],a.extent[4]=F(1),F(2)
    elseif op==322 then a.flags=bit.bor(a.flags,I(1));event(a,'visibility',not flag(a,0x20))
    elseif op==323 then a.flags=bit.band(a.flags,bit.bnot(I(1)));event(a,'visibility',not flag(a,0x20))
    elseif op==324 then a.bounds={F(1),F(2),F(3),F(4)};setFlag(a,0x2000,true)
    elseif op==325 then setFlag(a,0x2000,false)
    elseif op==326 then a.effect.values={}
    elseif op==327 then local index=I(1);if flag(a,0x80000)then index=index==1 and 10 or index==4 and 11 or index end;a.effect.values[index]=I(2)
    elseif op==328 then a.effect.width,a.effect.height=F(1),F(2)
    elseif op==329 then event(a,'drop')
    elseif op==330 then a.effect.id=I(1);if flag(a,0x80000)then if a.effect.id==1 then a.effect.id=10 elseif a.effect.id==4 then a.effect.id=11 end end
    elseif op==331 then a.life=I(1);a.total_life,a.life_remaining,a.scaled_life=a.life,a.life,a.life*7;if flag(a,0x80000)then setFlag(a,0x4000000,true)end
    elseif op==332 then local index=I(1);a.index=index;setFlag(a,0x80000,index>=0);event(a,'boss_slot',index)
    elseif op==333 then a.frame,a.frame_fraction=0,0
    elseif op==334 then
        local limit,life=I(3),I(2);local slot=I(1);local s=assert(a.slots[slot],'TH11转段槽越界');s.life=life
        -- 原EXE 0x417AD0分别写frameLimit、lifeScript和frameScript，后两者初始相同。
        if life>=0 then s.life_script=args[4].value;s.time_script=args[4].value;s.time=limit;event(a,'slot',slot,life,limit,args[4].value)end
    elseif op==335 then a.invulnerability=I(1)
    elseif op==336 then return E('sound',I(1))
    elseif op==337 then return E('screen_effect',I(1),I(2),I(3))
    elseif op==338 then event(a,'scene_transition',I(1));event(a,'clear_actors')
    elseif op==345 then return E('clear_actors')
    elseif op==339 then
        event(a,'dialogue_wait')
        if a.host.dialogue_active and a.host.dialogue_active()then return 'yield'end
    elseif op==340 then
        if assert(a.host.boss,'TH11等待Boss缺少槽接口')(0)then return 'yield'end
    elseif op==341 then local slot=I(1);assert(a.slots[slot]).time_script=args[2].value
    elseif op==342 or op==348 or op==357 or op==358 or op==359 then
        local id=I(1);local value=I(3);local duration=I(2)
        if op==357 then id=id+a.difficulty elseif op==358 then id=id+a.difficulty-1 elseif op==359 then id=id+a.difficulty-2 end
        a.counter_flags=bit.bor(a.counter_flags,1);a.scaled_life=a.life*7;a.frame,a.frame_fraction=0,0
        event(a,'spell',id,duration,value,args[4].value)
    elseif op==343 then a.counter_flags=bit.band(a.counter_flags,bit.bnot(1));event(a,'spell_end')
    elseif op==344 then return E('stage_label',I(1))
    elseif op==346 then local n=F(1);a.bullet_cutoff=f(n*n)
    elseif op==347 then return E('hud_gauge',I(1),F(2),I(3))
    elseif op==360 then return E('hud_state',I(1))
    elseif op==361 then a.contact_delay=I(1)
    elseif op==362 then return E('spell_survival')
    elseif op==363 then return E('spell_animation_release')
    elseif op==364 then setFlag(a,0x800000,I(1)%2==1)
    elseif op==365 then return E('mark_lasers')
    elseif op==367 then a.host.scale=F(1)
    elseif op==368 then v.time=f(v.time-I(math.min(a.difficulty,3)+1))
    elseif op==369 then setFlag(a,0x8000000,I(1)%2==1)
    elseif op==370 then a.unknown11c=I(1)
    elseif op==371 then return E('clear_actor_group',I(1))
    elseif op==372 then a.enabled=I(1)
    elseif op==410 then return E('clear_lasers')
    elseif op==420 or op==421 or op==446 or op==447 then return E('clear_radius',F(1),op==420 or op==446,op==446 or op==447)
    elseif op==440 then
        a.mesh_limit,a.mesh_progress,a.mesh_color,a.mesh_phase_x,a.mesh_phase_y=F(1),16,I(2),0,0
        return E('mesh',a.mesh_limit,a.mesh_color)
    elseif op==441 then return E('stage_label',I(1))
    elseif op==442 then return E('master_flag',I(1))
    elseif op==443 then a.update_hook=I(1)
    elseif op==444 then a.damage_hook=I(1)
    elseif op==445 then a.contact_hook=I(1)
    elseif op==449 then assert(a.host.actor_callback,'TH11原生对象回调未接入')(a,I(1))
    elseif op==450 then return E('score',I(1))
    elseif op==30 then return E('trace',row)
    else return false end
    return true
end
A.compose=compose
return A
