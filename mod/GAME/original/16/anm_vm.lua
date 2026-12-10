-- TH16 AnmVm::run(45F980)：现代ANM独立解释器，绘制/托管子节点由本作动画管理器提供。
local bit,ffi=require('bit'),require('ffi')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local S=dofile('mod/GAME/original/16/interpolation_typed.lua')
local X=dofile('mod/GAME/original/16/anm_variables.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local A={}
local function copy(a)local out={};for n,x in pairs(a)do out[n]=x end;return out end
local function test(v,key,mask)return bit.band(v[key],mask)~=0 end
local function set(v,key,shift,width,value)
    local mask=bit.lshift(2^width-1,shift)
    v[key]=bit.bor(bit.band(v[key],bit.bnot(mask)),bit.band(bit.lshift(value,shift),mask))
end
local function mark(v,key,mask)v[key]=bit.bor(v[key],mask)end
local function unmark(v,key,mask)v[key]=bit.band(v[key],bit.bnot(mask))end
function A.layer(v,layer)
    v.layer=layer;set(v,'flags_hi',18,2,layer>=3 and layer<=19 and 1 or layer>=20 and layer<=23 and 2 or 0)
    if layer>=20 and layer<=31 or layer>=36 and layer<=42 then set(v,'flags_hi',20,3,1)end
end
function A.new(data,id,host)
    local v={data=assert(data),script=assert(data.scripts[data.ids and data.ids[id]or id],'TH16 ANM脚本不存在：'..id),id=id,host=assert(host),pc=1,
        flags_lo=6,flags_hi=32768,layer=0,pending_interrupt=0,return_pc=1,script_time=T.new(),time_in_script=T.new(),return_time=T.new(),
        pos={0,0,0},pos_2={0,0,0},entity_pos={0,0,0},rotation={0,0,0},angular_velocity={0,0,0},scale={1,1},scale_2={1,1},
        scale_growth={0,0},uv_scale={1,1},sprite_size={0,0},uv_scroll_pos={0,0},uv_scroll_vel={0,0},anchor_offset={0,0},
        color_1={255,255,255,255},color_2={0,0,0,0},vars={},rand_scale_one=1,rand_scale_pi=f(math.pi),num_cycles=65536,
        mixed_inherited_color={0,0,0,0},last_sprite_time=0,slowdown=0,children={},on_tick=0,on_wait=0,on_draw=0,on_destroy=0,on_interrupt=0}
    for id=10000,10009 do v.vars[id]=0 end;for id=10033,10035 do v.vars[id]=0 end
    T.reset(v.script_time);T.reset(v.time_in_script)
    v.pos_i,v.rotate_i=I.new(3),I.new(3);v.rotate_2d_i=S.new('angle',1)
    for _,name in ipairs({'scale_i','scale_2_i','uv_scale_i'})do v[name]=I.new(2)end
    for _,name in ipairs({'u_vel_i','v_vel_i'})do v[name]=I.new(1)end
    v.rgb1_i,v.rgb2_i=S.new('integer',3),S.new('integer',3);v.alpha1_i,v.alpha2_i=S.new('integer',1),S.new('integer',1)
    return v
end
function A.interpolate(v,name,time,mode,initial,goal,zero)
    local i=v[name];local b1,b2
    if not zero then b1,b2=copy(i.bezier_1),copy(i.bezier_2)end
    if i.kind then S.start(i,time,mode,initial,goal)else I.start(i,time,mode,initial,goal)end
    if not zero then i.bezier_1,i.bezier_2=b1,b2 end
end
function A.signal(v,event)
    if v.on_interrupt and v.on_interrupt~=0 then assert(v.host.on_interrupt,'TH16动画中断回调未接入')(v,event)end
    v.pending_interrupt=bit.tobit(event)
end
local function interrupt(v)
    local fallback,found
    for n,c in ipairs(v.script)do
        if c[2]==5 then
            if c[3]==v.pending_interrupt then found=n;break end
            if c[3]==-1 then fallback=n end
        elseif c[2]==-1 then break end
    end
    unmark(v,'flags_lo',0x4000);v.pending_interrupt=0;found=found or fallback
    if not found then return false end
    T.set(v.return_time,v.script_time.current);v.return_pc=v.pc
    T.set(v.script_time,v.script[found][1]);v.pc=found+1;mark(v,'flags_lo',1);return true
end
local function velocities(v,scale)
    for n=1,3 do if v.angular_velocity[n]~=0 then v.rotation[n]=V.normalize(f(v.rotation[n]+f(v.angular_velocity[n]*scale)));mark(v,'flags_lo',4)end end
    for n=1,2 do if v.scale_growth[n]~=0 then v.scale[n]=f(v.scale[n]+f(v.scale_growth[n]*scale));mark(v,'flags_lo',8)end end
    for n=1,2 do if v.uv_scroll_vel[n]~=0 then
        local x=f(v.uv_scroll_pos[n]+f(v.uv_scroll_vel[n]*scale))
        if x>=2 then x=f(x-2)elseif x<0 then x=f(x+2)end;v.uv_scroll_pos[n]=x
    end end
end
local function interps(v,scale)
    local function step(name)
        local i=v[name];if i.duration==0 then return end
        return i.kind and S.step(i,scale)or I.step(i,scale)
    end
    local value=step('pos_i');if value then v[test(v,'flags_lo',1024)and'pos_2'or'pos']=value end
    value=step('rgb1_i');if value then v.color_1[1],v.color_1[2],v.color_1[3]=value[3]%256,value[2]%256,value[1]%256 end
    value=step('alpha1_i');if value then v.color_1[4]=value[1]%256 end
    for _,name in ipairs({'scale','scale_2','uv_scale'})do value=step(name..'_i');if value then v[name]=value;mark(v,'flags_lo',name=='uv_scale'and 16 or 8)end end
    value=step('rotate_i');if value then v.rotation=value;mark(v,'flags_lo',4)end
    value=step('rotate_2d_i');if value then v.rotation[3]=value[1];mark(v,'flags_lo',4)end
    value=step('rgb2_i');if value then v.color_2[1],v.color_2[2],v.color_2[3]=value[3]%256,value[2]%256,value[1]%256 end
    value=step('alpha2_i');if value then v.color_2[4]=value[1]%256 end
    value=step('u_vel_i');if value then v.uv_scroll_vel[1]=value[1]end
    value=step('v_vel_i');if value then v.uv_scroll_vel[2]=value[1]end
end
function A.run(v,game_speed,world_frozen)
    game_speed=f(assert(game_speed));local scale=test(v,'flags_hi',512)and 1 or game_speed
    local root=v;local depth=0
    while root.root and not test(root,'flags_hi',65536)do root=root.root;depth=depth+1;assert(depth<256,'TH16 ANM父链成环')end
    if root.slowdown>0 then scale=f(game_speed-f(root.slowdown*game_speed));if scale<0 then scale=0 end end
    if v.on_tick~=0 and assert(v.host.on_tick)(v,scale)~=0 then return true end
    if v.pc<0 or test(v,'flags_lo',0x100000)then return false end
    T.tick(v.time_in_script,scale);local stopped=false
    if v.pending_interrupt~=0 then stopped=not interrupt(v)
    elseif bit.band(v.flags_hi,0xc000)==0x4000 and world_frozen then return false end
    local settled=stopped
    for _=1,65536 do
        if stopped then break end
        local c=v.script[v.pc]
        if not c then unmark(v,'flags_lo',1);v.pc=-1;return true end
        if c[1]>v.script_time.current then settled=true;break end
        local op=c[2];local at=v.pc;v.pc=v.pc+1
        local function N(n)return X.read(v,c[n+2],'i')end
        local function F(n)return X.read(v,c[n+2],'f')end
        local function raw(n)return X.raw(c[n+2],'i')end
        local function write(n,x,kind)X.write(v,c,n+2,x,kind)end
        local function jump(pc,time)assert(v.script[pc],'TH16 ANM跳转目标不存在');v.pc=pc;T.set(v.script_time,time)end
        if op==-1 or op==1 then unmark(v,'flags_lo',1);v.pc=-1;return true
        elseif op==2 then v.pc=-1;return false
        elseif op==3 or op==4 then
            v.pc=at;if op==4 then unmark(v,'flags_lo',1)end
            if v.pending_interrupt~=0 then stopped=not interrupt(v)
            else mark(v,'flags_lo',0x4000);stopped=true end
            if stopped then settled=true;break end
        elseif op==0 or op==5 then
        elseif op==6 then
            v.script_time.previous=v.script_time.current;v.script_time.fraction=f(v.script_time.fraction-f(N(1)));v.script_time.current=X.integer(v.script_time.fraction)
        elseif op==7 then jump(v.return_pc,v.return_time.current)
        elseif op==200 then jump(raw(1),raw(2))
        elseif op==201 then
            write(1,bit.tobit(X.pointer_read(v,c[3],'i')-1),'i');if N(1)>0 then jump(raw(2),raw(3))end
        elseif op>=202 and op<=213 then
            local kind=op%2==0 and'i'or'f';local a,b=X.read(v,c[3],kind),X.read(v,c[4],kind);local method=math.floor((op-202)/2)
            if method==0 and a==b or method==1 and a~=b or method==2 and a<b or method==3 and a<=b or method==4 and a>b or method==5 and a>=b then jump(raw(3),raw(4))end
        elseif op>=100 and op<=121 then
            local kind=op%2==0 and'i'or'f';local value
            if op<=101 then value=X.read(v,c[4],kind)
            else
                local method=math.floor((op-(op>=112 and 112 or 102))/2)
                local a,b
                if op>=112 then a,b=X.read(v,c[4],kind),X.read(v,c[5],kind)
                else b=X.read(v,c[4],kind);a=X.pointer_read(v,c[3],kind)end
                if method==0 then value=a+b elseif method==1 then value=a-b
                elseif method==2 then value=kind=='i'and tonumber(ffi.cast('int32_t',ffi.new('int64_t',a)*ffi.new('int64_t',b)))or a*b
                elseif method==3 then value=kind=='i'and X.integer(a/b)or a/b
                else value=math.fmod(a,b)end
            end
            write(1,kind=='i'and bit.tobit(value)or f(value),kind)
        elseif op==122 then local range=N(2)%4294967296;write(1,bit.tobit(R.range32(assert(v.host.unsafe_random),range)),'i')
        elseif op==123 then write(1,f(R.float01(assert(v.host.unsafe_random))*F(2)),'f')
        elseif op>=124 and op<=128 then write(1,f(math[({'sin','cos','tan','acos','atan'})[op-123]](F(2))),'f')
        elseif op==129 then write(1,V.normalize(V.normalize(f(F(1)+0))),'f')
        elseif op==130 or op==131 then
            local angle,radius
            if op==130 then radius,angle=F(4),F(3)
            else
                local low,high=F(3),F(4);local rng=assert(v.host.unsafe_random)
                angle=f(R.signed(rng)*f(math.pi));radius=f(f(R.signed(rng)*f(high-low))+low)
            end
            write(1,f(math.cos(angle)*radius),'f');write(2,f(math.sin(angle)*radius),'f')
        elseif op==300 or op==301 then
            local id
            if op==300 then id=N(1)else id=N(1)+R.next32(assert(v.host.unsafe_random))%N(2)end
            if v.sprite_resolver then id=v.sprite_resolver(id)end
            mark(v,'flags_lo',1);assert(v.host.bind_sprite,'TH16精灵绑定服务未提供')(v,id);v.last_sprite_time=v.script_time.current
        elseif op==302 then set(v,'flags_lo',25,5,raw(1));if bit.band(raw(1),31)==10 then assert(v.host.fan_init)(v)end
        elseif op==303 then set(v,'flags_lo',5,4,raw(1))
        elseif op==304 then A.layer(v,raw(1)%256)
        elseif op==305 then set(v,'flags_lo',13,1,raw(1))
        elseif op==306 then set(v,'flags_lo',15,1,raw(1))
        elseif op==307 then set(v,'flags_hi',10,1,raw(1))
        elseif op==308 or op==309 then
            local axis=op-307;v.flags_lo=bit.bxor(v.flags_lo,bit.lshift(1,op-297));v.scale[axis]=f(-v.scale[axis]);mark(v,'flags_lo',8)
        elseif op==310 then set(v,'flags_lo',0,1,raw(1))
        elseif op==311 then set(v,'flags_hi',11,1,raw(1))
        elseif op==312 then set(v,'flags_hi',0,2,N(1));set(v,'flags_lo',30,2,N(2))
        elseif op==313 then set(v,'flags_hi',20,3,N(1))
        elseif op==314 then set(v,'flags_hi',23,1,N(1))
        elseif op==315 then set(v,'flags_hi',25,1,raw(1)%256)
        elseif op==316 then mark(v,'flags_lo',2)
        elseif op==317 then unmark(v,'flags_lo',2)
        elseif op==400 then v[test(v,'flags_lo',1024)and'pos_2'or'pos']={F(1),F(2),F(3)}
        elseif op==401 then v.rotation={F(1),F(2),F(3)};mark(v,'flags_lo',4)
        elseif op==402 or op==434 or op==429 then
            v[op==402 and'scale'or op==434 and'scale_2'or'uv_scale']={F(1),F(2)};mark(v,'flags_lo',op==429 and 16 or 8)
        elseif op>=403 and op<=406 then
            local color=(op==405 or op==406)and v.color_2 or v.color_1
            if op%2==1 then color[4]=N(1)%256 else color[1],color[2],color[3]=N(1)%256,N(2)%256,N(3)%256 end
        elseif op==407 or op==433 or op==420 then
            local name=test(v,'flags_lo',1024)and'pos_2'or'pos';local goal,mode
            if op==433 then local angle,radius=F(3),F(4);goal={f(math.cos(angle)*radius),f(math.sin(angle)*radius),0};mode=raw(2)
            elseif op==420 then goal={F(5),F(6),F(7)};mode=8 else goal={F(3),F(4),F(5)};mode=raw(2)end
            A.interpolate(v,'pos_i',N(1),mode,copy(v[name]),goal,true)
            if op==420 then v.pos_i.bezier_1={F(2),F(3),F(4)};v.pos_i.bezier_2={F(8),F(9),F(10)}end
        elseif op==408 or op==413 then
            local second=op==413;local color=second and v.color_2 or v.color_1
            local goal={N(5)%256,N(4)%256,N(3)%256};A.interpolate(v,second and'rgb2_i'or'rgb1_i',N(1),raw(2)%256,{color[3],color[2],color[1]},goal,true)
            if second then set(v,'flags_lo',17,2,1)end
        elseif op==409 or op==414 or op==417 then
            local second=op==414;local color=second and v.color_2 or v.color_1
            A.interpolate(v,second and'alpha2_i'or'alpha1_i',op==417 and N(2)or N(1),op==417 and 0 or raw(2)%256,{color[4]},{(op==417 and raw(1)or N(3))%256},not second)
            if second then set(v,'flags_lo',17,2,1)end
        elseif op==410 or op==411 then
            A.interpolate(v,op==410 and'rotate_i'or'rotate_2d_i',N(1),raw(2),op==410 and copy(v.rotation)or{v.rotation[3]},op==410 and{F(3),F(4),F(5)}or{F(3)},true);mark(v,'flags_lo',4)
        elseif op==412 or op==435 or op==430 then
            local name=op==412 and'scale_i'or op==435 and'scale_2_i'or'uv_scale_i'
            A.interpolate(v,name,N(1),raw(2)%256,copy(op==430 and v.uv_scale or v.scale),{F(3),F(4)},false);mark(v,'flags_lo',op==430 and 16 or 8)
        elseif op==415 then v.angular_velocity={F(1),F(2),F(3)};mark(v,'flags_hi',0x1000000)
        elseif op==416 then v.scale_growth={F(1),F(2)};mark(v,'flags_hi',0x1000000)
        elseif op==418 then assert(v.host.frame_uv)(v)
        elseif op==419 then set(v,'flags_hi',13,1,N(1))
        elseif op==421 then set(v,'flags_lo',21,2,raw(1));set(v,'flags_lo',23,2,raw(2))
        elseif op==422 then v.pos=copy(v.entity_pos);v.entity_pos={0,0,0}
        elseif op==423 then set(v,'flags_lo',17,2,raw(1)%256)
        elseif op==424 then set(v,'flags_hi',7,1,raw(1)%256)
        elseif op==425 or op==426 then v.uv_scroll_vel[op-424]=F(1);mark(v,'flags_hi',0x1000000)
        elseif op==427 or op==428 then local axis=op-426;A.interpolate(v,axis==1 and'u_vel_i'or'v_vel_i',N(1),raw(2),{v.uv_scroll_vel[axis]},{F(3)},true)
        elseif op==431 then set(v,'flags_hi',8,1,raw(1)%256)
        elseif op==432 then set(v,'flags_hi',9,1,N(1))
        elseif op==436 then v.anchor_offset={F(1),F(2)}
        elseif op==437 then set(v,'flags_hi',2,3,N(1))
        elseif op==438 then set(v,'flags_hi',18,2,raw(1)%256)
        elseif op>=500 and op<=506 then
            local child=assert(v.host.new_child,'TH16托管子动画服务未提供')(v,N(1),op)
            if op==505 or op==506 then child.pos_2[1],child.pos_2[2]=F(2),F(3)end
        elseif op==507 then set(v,'flags_hi',16,1,N(1))
        elseif op==508 then assert(v.host.effect_new,'TH16动画效果服务未提供')(v,N(1))
        elseif op==509 then
            if v.parent then v.vars=copy(v.parent.vars);v.rand_scale_one,v.rand_scale_pi,v.num_cycles=v.parent.rand_scale_one,v.parent.rand_scale_pi,v.parent.num_cycles end
        elseif op>=600 and op<=613 then
            local modes={[600]=9,[601]=13,[602]=14,[603]=16,[604]=17,[605]=18,[606]=20,[607]=21,[608]=22,[609]=24,[610]=25,[611]=19,[612]=27,[613]=26}
            set(v,'flags_lo',25,5,assert(modes[op]))
            if op<=602 or op==609 or op==610 then v.extra_capacity=N(1);assert(v.host.allocate_vertices)(v,v.extra_capacity,op>=609 and 3 or 2)
            else v.sprite_size[1]=F(1);if op==604 or op==605 then v.vars[10000]=N(2)else v.sprite_size[2]=F(2);if op==611 then v.vars[10000]=N(3)end end end
        else error('TH16 ANM指令未接入：'..op)end
    end
    assert(settled,'TH16 ANM同帧指令未收敛：'..v.id)
    if stopped then T.decrement(v.script_time,scale)end
    if test(v,'flags_hi',0x1000000)then velocities(v,scale)end
    if test(v,'flags_lo',32768)then local delta=assert(v.host.camera_delta)();for n=1,3 do v.entity_pos[n]=f(v.entity_pos[n]+delta[n])end end
    if test(v,'flags_hi',8192)then assert(v.host.frame_uv)(v)end
    interps(v,scale)
    local mode=bit.band(bit.rshift(v.flags_lo,25),31)
    if mode==9 or mode==13 or mode==14 or mode==24 or mode==25 then assert(v.host.update_vertices)(v)end
    if v.on_wait~=0 and assert(v.host.on_wait)(v,scale)~=0 then return true end
    T.tick(v.script_time,scale);return false
end
function A.start(v,scale)
    local result=A.run(v,scale,false)
    if bit.band(v.flags_hi,0xc000)==0x8000 then unmark(v,'flags_hi',32768);mark(v,'flags_hi',16384)end
    return result
end
return A
