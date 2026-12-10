-- TH12 SecondaryItemFactory：600普通槽、16特殊槽和2048延迟消弹掉落槽。
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local bit=require('bit')
local T=dofile('mod/GAME/original/12/player_shots.lua')
local constants=dofile('mod/GAME/original/12/player_constants.lua')
local I={}
local function copy(p)return{f(p[1]),f(p[2]),f(assert(p[3],'TH12 掉落位置缺少Z'))}end
local function event(p,name,...)return assert(p.host.event,'TH12 掉落物事件未接入：'..name)(name,...)end
local function reset(t)T.reset_timer(t,0);t.initialized=true end
local function clamp(p)if p[1]<=-192 then p[1]=-192 elseif p[1]>=192 then p[1]=192 end end
local function velocity(a,theta,speed)a.velocity={f(math.cos(theta)*speed),f(math.sin(theta)*speed),0}end
local function animation(pool,a,script,embedded,origin)
    return assert(pool.host.animation,'TH12 掉落物动画未接入')(a,script,embedded,origin)
end
function I.new(host)
    local pool={host=assert(host),slots={},ring_index=0,ring_issues=0,special_cursor=0,active_count=0}
    for i=0,2663 do pool.slots[i]={index=i,state=0,type=0,position={0,0,0},velocity={0,0,0},scalar=0,animation_id=nil,
        first_time={previous=0,current=0,fraction=0,initialized=false},second_time={previous=0,current=0,fraction=0,initialized=false},
        attracted=0,selection=0,variant=0,phase=0,primary_color=0}
    end
    return pool
end
function I.player_info(c)
    local p=c.player;local character=math.floor(p.selection/2)+1
    local function box(size)local half=size*.5;return{f(p.x-half),f(p.y-half),f(p.x+half),f(p.y+half)}end
    return{state=p.state,x=p.x,y=p.y,dialogue=c.dialogue,focused=p.focused,collect_speed=constants.raw_focus_field[character],
        -- 4371EF再次乘0.5，收取矩形的半径为原始collect_extent的四分之一。
        pickup_bounds=box(constants.collect_extent[character]*.5),focus_bounds=box(constants.focus_collect_extent[character]),
        normal_bounds=box(constants.collect_extent[character])}
end
local function free(pool,first,count)
    for i=first,first+count-1 do if pool.slots[i].state==0 then return pool.slots[i],true end end
    -- 原始工厂在满池时返回窗口末尾指针，调用者可能继续读取该现有记录。
    return assert(pool.slots[first+count]),false
end
function I.spawn(pool,kind,p,theta,speed)
    assert(kind>=0 and kind<=18 and kind==math.floor(kind),'TH12 掉落物类型未接入：'..kind)
    theta,speed=f(theta),f(speed)
    local a,available
    if kind>=10 and kind<=15 then
        pool.special_cursor=(pool.special_cursor+1)%4294967296;event(pool,'sound',55,p[1])
        a,available=free(pool,600,16);if not available then return a,false end
        a.state=6;a.position=copy(p);clamp(a.position)
        theta=pool.special_cursor%2==0 and f(math.pi/4)or f(math.pi*.75);velocity(a,theta,f(1.5))
        reset(a.first_time);reset(a.second_time);a.scalar,a.animation_id,a.attracted,a.phase=0,nil,0,0;a.type=kind
        a.vm=animation(pool,a,kind+165,true,nil);a.vm.color={255,255,255};a.vm.alpha[1]=255;a.primary_color=0xffffffff
    elseif kind>=16 then
        a,available=free(pool,600,16);if not available then return a,false end
        a.state=8;a.position=copy(p);clamp(a.position);if a.position[2]<=0 then a.position[2]=0 end
        velocity(a,theta,0);reset(a.first_time);a.scalar,a.type,a.attracted=0,kind,0
        a.animation_id=animation(pool,a,kind+165,false,nil)
        a.primary_color=0xffffffff
        if a.vm then a.vm.color={255,255,255};a.vm.alpha[1]=255 end
    elseif kind==9 then
        local index=pool.ring_index;pool.ring_issues=(pool.ring_issues+1)%4294967296;a=pool.slots[616+index]
        if a.state==0 then
            local n=pool.ring_issues
            a.variant=n>=1024 and index%32+16 or n>=512 and index%16+8 or n>=256 and index%8+4 or index%4
            a.state,a.type,a.attracted=5,9,9;a.position=copy(p);velocity(a,theta,speed);reset(a.first_time);a.scalar,a.animation_id=0,nil
            available=true
        end
        pool.ring_index=(index+1)%2048;return a,available==true
    else
        a,available=free(pool,0,600);if not available then return a,false end
        a.state=1;a.position=copy(p);clamp(a.position);velocity(a,theta,speed);reset(a.first_time)
        a.scalar,a.selection,a.animation_id=0,0,nil
        if kind>=4 and kind<=7 then animation(pool,a,100,false,a.position);event(pool,'sound',50)end
        a.attracted,a.type=0,kind
        a.vm=animation(pool,a,kind+165,true,nil);a.secondary_vm=animation(pool,a,kind+185,true,nil)
        a.vm.color={255,255,255};a.vm.alpha[1]=255;a.primary_color=0xffffffff
    end
    return a,true
end
local function signal(vm,id)if vm and not vm.native_deleted then OriginalANM.signal(vm,id)end end
local function release(pool,a)
    if a.animation_id then assert(pool.host.release_animation,'TH12 掉落物动态动画回收未接入')(a.animation_id);a.animation_id=nil end
end
local function integrate(a,scale)
    for i=1,3 do a.position[i]=f(a.position[i]+f(a.velocity[i]*scale))end
end
local function distance(p,q)local x,y=p[1]-q[1],p[2]-q[2];return f(x*x+y*y)end
local function toward(a,p,speed)
    local dx,dy=f(p[1]-a.position[1]),f(p[2]-a.position[2]);local theta=dx==0 and dy==0 and f(math.pi/2)or f(math.atan2(dy,dx))
    -- 427D00只写二维速度，保留记录中原有的Z分量。
    a.velocity[1],a.velocity[2]=f(math.cos(theta)*speed),f(math.sin(theta)*speed)
end
local function admits(a,u)
    if u.active and u.age>=60 and(u.kind==-1 or u.kind==1 or u.kind==2 or u.kind==3)and(a.type==1 or a.type==2)then
        a.state=7;a.velocity[1],a.velocity[2],a.selection=0,0,0;return true
    end
end
local function contains(box,p)return p[1]>=box[1]and p[2]>=box[2]and p[1]<=box[3]and p[2]<=box[4]end
local function token(pool,a,info,scale)
    if info.dialogue then T.reset_timer(a.first_time,10000)end
    if a.type>=13 and a.type<=15 then
        if distance(a.position,{info.x,info.y})<=3600 then
            T.tick_timer(a.second_time,scale,-1);T.tick_timer(a.first_time,scale,-1)
            if a.second_time.current==90 then T.tick_timer(a.second_time,scale,-1)end
            if a.phase==0 then signal(a.vm,7);a.phase=1 end
        elseif a.phase~=0 then signal(a.vm,a.second_time.current>=90 and 2 or 3);a.phase=0 end
        if a.second_time.current==90 then signal(a.vm,2)
        elseif a.second_time.current>=150 then
            T.reset_timer(a.second_time,0);a.type=(a.type-12)%3+13
            a.vm=animation(pool,a,a.type+165,true,nil);event(pool,'sound',53,a.position[1]);release(pool,a)
        end
        T.tick_timer(a.second_time,scale,1)
    end
    integrate(a,scale)
    local p,v=a.position,a.velocity
    if a.first_time.current<1200 then
        if p[1]<=-176 and v[1]<0 or p[1]>=176 and v[1]>0 then v[1]=f(-v[1])end
        if p[2]<=160 and v[2]<0 or p[2]>=370 and v[2]>0 then v[2]=f(-v[2])end
    elseif p[1]<=-208 or p[1]>=208 or p[2]<=-16 or p[2]>=464 then
        a.state=0;event(pool,'rank',-4);release(pool,a);return true
    end
    local values=assert(pool.host.tokens,'TH12 UFO色队列未接入')()
    if values.count>=3 then release(pool,a)
    else
        local color=(a.type-10)%3+1;local first,second=values[1],values[2];local notification
        if first==color and second==color then notification=color+6
        elseif first~=second and first~=color and second~=color and first>=1 and first<=3 and second>=1 and second<=3 then notification=10 end
        if notification then
            if not a.animation_id then a.animation_id=animation(pool,a,211,false,nil);signal(a.animation_id,notification)end
        else release(pool,a)end
    end
end
local function absorbed(pool,a,u,scale)
    if not u.active then a.state=1;a.velocity[1],a.velocity[2]=0,0;return end
    local target=assert(u.position,'TH12 吸收中的UFO缺少原始敌机位置')
    assert(u.target_valid~=nil,'TH12 UFO敌机序号校验未接入')
    if u.target_valid then toward(a,target,a.selection)else a.velocity[1],a.velocity[2]=a.selection,0 end
    integrate(a,scale)
    if a.selection<6 then a.selection=f(a.selection+u.age/600*.05000000074505806+.019999999552965164)end
    if distance(a.position,target)<324 then a.state=0;event(pool,'sound',38,a.position[1]);event(pool,'ufo_absorb',a.type);return true end
end
function I.update(pool,scale)
    scale=f(scale or 1);local info=assert(pool.host.player,'TH12 掉落物自机状态未接入')()
    local u=assert(pool.host.ufo,'TH12 UFO吸收状态未接入')();pool.ring_issues,pool.active_count=0,0
    for index=0,2663 do local a=pool.slots[index]
        if a.state~=0 then
            local skip=false;local state=a.state
            if state==5 then
                a.variant=bit.tobit(a.variant-1)
                if a.variant<0 then a.state=2;a.vm=animation(pool,a,a.type+165,true,nil)end
                skip=true
            elseif state==1 then
                if admits(a,u)then skip=absorbed(pool,a,u,scale)
                elseif(info.state~=2 and info.state~=4 and info.y<128)or info.dialogue then
                    a.selection=info.collect_speed;a.state=3
                else
                    integrate(a,scale);a.velocity[2]=f(a.velocity[2]+scale*.029999999329447746)
                    if a.velocity[2]>=0 then a.velocity[1]=0 end
                    a.velocity[2]=math.min(2,a.velocity[2]);if a.position[2]>472 then a.state=0;skip=true end
                end
            elseif state==2 then
                integrate(a,scale);a.velocity[2]=f(a.velocity[2]+scale*.029999999329447746)
                if a.velocity[2]>=0 then a.state=3;a.selection=info.collect_speed
                elseif a.position[2]>472 then a.state=0;event(pool,'rank',-4);skip=true end
            elseif state==6 then
                if admits(a,u)then skip=absorbed(pool,a,u,scale)else skip=token(pool,a,info,scale)end
            elseif state==7 then skip=absorbed(pool,a,u,scale)
            else assert(state==3 or state==4 or state==8,'TH12 掉落物状态未接入：'..state)end
            -- 1/2 转入3时当帧继续吸收/追踪；已存在的3/4/8同样先移动后收取。
            if not skip and(a.state==3 or a.state==4 or a.state==8)then
                if a.state~=8 and admits(a,u)then skip=absorbed(pool,a,u,scale)
                else
                    local speed=a.state==8 and a.scalar or a.selection
                    toward(a,{info.x,info.y},speed);integrate(a,scale)
                    if a.state==8 then if a.first_time.current>=60 and a.scalar<12 then a.scalar=f(a.scalar+.20000000298023224)end
                    elseif a.selection<12 then a.selection=f(a.selection+.20000000298023224)end
                    if info.state==4 then a.state=1;a.velocity[1],a.velocity[2]=0,0 end
                end
            end
            if not skip then
                if info.state~=2 then
                    if contains(assert(info.pickup_bounds,'TH12 掉落物收取矩形缺失'),a.position)then
                        assert(pool.host.pickup,'TH12 掉落物奖励未接入')(a,pool)
                        a.state=0;event(pool,'sound',38,a.position[1]);signal(a.animation_id,1);skip=true
                    elseif a.state==1 or a.state==2 then
                        local bounds=info.focused and info.focus_bounds or info.normal_bounds
                        if contains(assert(bounds,'TH12 掉落物吸引矩形缺失'),a.position)then a.state=4;a.selection=f(info.collect_speed/3)end
                    end
                end
                if not skip then
                    if a.vm then OriginalANM.step(a.vm,scale)end
                    if a.secondary_vm then OriginalANM.step(a.secondary_vm,scale)end
                    if a.animation_id and not a.animation_id.native_deleted then a.animation_id.native_origin=copy(a.position)end
                    T.tick_timer(a.first_time,scale,1);pool.active_count=pool.active_count+1
                end
            end
        end
    end
end
function I.draw(pool)
    -- 427230的实际绘制前缀为0xA58条；更新前缀为0xA68条。
    for index=0,2647 do local a=pool.slots[index]
        if a.state~=0 and a.vm and a.vm.visible then
            local p={f(a.position[1]+224),f(a.position[2]+16),a.position[3]}
            a.vm.position=p
            if a.secondary_vm then a.secondary_vm.position={unpack(p)}end
            if p[2]<8 and a.secondary_vm then
                local delta=p[2]-8;a.secondary_vm.position[2]=24
                a.secondary_vm.alpha[1]=delta>=32 and 255 or bit.band(delta/32*255<0 and math.ceil(delta/32*255)or math.floor(delta/32*255),255)
                OriginalANM.draw(a.secondary_vm,-224,240);a.attracted=1
            else OriginalANM.draw(a.vm,-224,240);a.attracted=0 end
        end
    end
end
return I
