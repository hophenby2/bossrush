local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH04 port64/enemy_bullets.cpp：240小玉+200大玉，沿用原1/16像素和字节角。
-- 空环按上游可运行版跳过；DOS原始count=0除法异常不作为可发射弹型。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B={pellet_count=240,large_count=200,pool_size=440}
local wrap=V.wrap
local function byte(n)return n%256 end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function copy(row)local out={};for k,v in pairs(row)do out[k]=v end;return out end
local function inside(x,y)return x> -128 and x<6272 and y> -128 and y<6016 end
local function hit(x,y,c)return(x-c.player_x+64)%65536<=128 and(y-c.player_y+64)%65536<=128 end
local function velocity(b)b.vx,b.vy=V.polar(b.angle,b.speed)end
local function move(b)b.px,b.py=b.x,b.y;b.x,b.y=wrap(b.x+b.vx),wrap(b.y+b.vy)end
local function emit(sink,kind,x,y,value,count,template)
    if sink then sink(kind,x or 0,y or 0,(value or 0)%65536,(count or 0)%65536,template)end
end
function B.template()
    return{spawn_type=0,pattern=0,x=0,y=0,vx=0,vy=0,group=0,angle=0,speed=0,count=0,delta=0,unused_1=0,special_motion=0,unused_2=0}
end
function B.entity()
    return{flag=0,age=0,x=0,y=0,px=0,py=0,vx=0,vy=0,group=0,unused=0,speed=0,angle=0,phase=0,movement=0,
        special=0,final_speed=0,timer_or_turns=0,delta_or_angle=0,pattern=0}
end
function B.new()
    local m={entities={},scratch=B.template(),pellet_visible={},special_parameter=0,special_angle=0,clear_time=0,zap_frame=0,
        graze=0,slowdown=1,score_delta=0,bonus=0,player_hit=false}
    for index=0,439 do m.entities[index]=B.entity()end
    return m
end
function B.directional_cel(angle)return math.floor(((angle+3)%128)/8)end
function B.pellet_pixel(x,y)
    assert(x>=0 and x<8 and y>=0 and y<8)
    local color=0;local dx,dy=2*x-7,2*y-7
    if y<6 and dx*dx+dy*dy<=64 then color=15 end
    if y>=3 then local row=y-3
        local ink=row<2 and x==7 or row==2 and(x==0 or x>=6)or row==3 and x>=1 and x<=6 or row==4 and x>=2 and x<=5
        if ink then color=9 end
    end
    return color
end
function B.tune(b,rank,performance)
    local group=b.group
    if group==47 or group==48 then
        if performance>=24 then b.count=byte(b.count+1)elseif performance<=6 and b.count>=2 then b.count=byte(b.count-1)end
    elseif group==45 or group==46 then
        if performance>=24 then b.count=byte(b.count+2)elseif performance<=6 and b.count>=3 then b.count=byte(b.count-2)end
    elseif group==38 or group==44 then
        if performance>=24 then b.count=byte(b.count+4)elseif performance>=20 then b.count=byte(b.count+2)
        elseif b.count>=5 then
            if performance<=10 then b.count=byte(b.count-2)end
            if performance<=4 then b.count=byte(b.count-4)end
        end
    end
    if rank==0 then
        if group==47 or group==48 then b.delta=byte(b.delta-math.floor(b.delta/4));if b.count>=2 then b.count=byte(b.count-1)end
        elseif group==45 or group==46 then if b.count>=3 then b.count=byte(b.count-2)end
        elseif group==27 or group==38 or group==44 then b.count=math.floor(b.count/2)end
    elseif rank==2 or rank==3 then
        local lunatic=rank==3
        if group==0 or group==1 then
            b.group=group==0 and(lunatic and 45 or 47)or(lunatic and 46 or 48);b.count=lunatic and 3 or 2;b.delta=6
        elseif group==47 or group==48 then b.delta=byte(b.delta+math.floor(b.delta/2));if lunatic then b.count=byte(b.count+1)end
        elseif group==45 or group==46 then b.count=byte(b.count+(lunatic and 4 or 2))
        elseif group==38 or group==44 then b.count=byte(b.count*(lunatic and 2 or 3));if not lunatic then b.count=math.floor(b.count/2)end;b.count=math.min(b.count,48)
        elseif group==27 or group==28 then b.count=byte(lunatic and b.count*2 or b.count+math.floor(b.count/2))end
    end
end
local function resolve(b,member,c,random)
    local offset,speed,complete,aimed=0,b.speed,false,true
    local last=member>=b.count-1;local group=b.group
    if group==45 or group==46 then
        local magnitude=b.count%2==1 and math.floor((member+1)/2)*b.delta or math.floor(b.delta/2)+math.floor(member/2)*b.delta
        offset=member%2==1 and -byte(magnitude)or byte(magnitude);complete,aimed=last,group==46
    elseif group==38 or group==44 then offset=math.floor(member*256/b.count);complete,aimed=last,group==44
    elseif group==26 then offset,complete,aimed=random:next16(),true,false
    elseif group==64 or group==0 then complete,aimed=true,false
    elseif group==27 then offset,complete,aimed=random:next16(),last,false
    elseif group==28 then offset=random:next16();speed=byte(speed+random:next16()%32);complete,aimed=last,false
    elseif group==29 then offset=random:next16()%32-16;complete=last
    elseif group==65 or group==1 then complete=true
    elseif group==47 or group==48 then speed=byte(speed+b.delta*member);complete,aimed=last or b.speed>=160,group==48 end
    if aimed then offset=offset+V.angle(b.x,b.y,c.player_x,c.player_y)end
    local angle=byte(offset+b.angle);b.vx,b.vy=V.polar(angle,speed);return complete,angle
end
function B.add(m,b,c,random,special,fixed_speed,sink)
    if m.zap_frame~=0 then return end
    local saved_speed,saved_count=b.speed,b.count
    if not special and b.spawn_type==3 then b.spawn_type=1;emit(sink,'gather',b.x,b.y,1024,8,copy(b));return end
    if(b.group==38 or b.group==44)and b.count==0 then return end
    if(m.clear_time~=0 and m.clear_time<=17)or not inside(b.x,b.y)then return end
    if hit(b.x,b.y,c)then m.player_hit=true;return end
    if not fixed_speed then b.speed=math.floor(b.speed/2);b.speed=byte(b.speed+math.floor(b.speed*c.performance/16));b.speed=math.max(8,math.min(128,b.speed))end
    local pellet=b.spawn_type==1;local first,last=pellet and 0 or 240,pellet and 239 or 439
    local phase=b.spawn_type==4 and 4 or b.spawn_type==5 and 3 or 0
    local movement=special and 1 or((b.speed<64 or m.clear_time~=0)and b.group~=47 and b.group~=48)and 0 or 2
    local member=0
    for index=last,first,-1 do local e=m.entities[index]
        if e.flag==0 then
            Affix.spawn(e)
            e.flag,e.age,e.x,e.y,e.group,e.pattern,e.phase,e.movement=1,0,b.x,b.y,b.group,b.pattern,phase,movement
            if special then e.special,e.timer_or_turns,e.delta_or_angle=b.special_motion,0,m.special_angle
            else e.timer_or_turns,e.delta_or_angle=32,byte(72-b.speed)end
            local complete,angle=resolve(b,member,c,random);e.angle=angle
            if b.pattern>=76 then e.pattern=(e.pattern+B.directional_cel(angle))%65536 end
            e.vx,e.vy,e.speed,e.final_speed=b.vx,b.vy,b.speed,b.speed
            if complete then break end;member=member+1
        end
    end
    b.speed=saved_speed;if not special and c.rank==0 then b.count=saved_count end
end
function B.fire(m,event,c,random,sink)
    if event.value~=0 then m.scratch=copy(event.bullet)
    else for _,key in ipairs({'spawn_type','pattern','x','y','group','angle','speed','count','delta'})do m.scratch[key]=event.bullet[key]end end
    B.tune(m.scratch,c.rank,c.performance);B.add(m,m.scratch,c,random,false,false,sink)
end
function B.release(m,saved,c,random,sink)m.scratch=copy(saved);B.add(m,m.scratch,c,random,false,false,sink)end
local function update_special(m,b,c)
    local function turn_done()
        b.speed=b.final_speed;if b.timer_or_turns>=m.special_parameter then b.movement=2 end;velocity(b)
    end
    local function bounce(horizontal)
        b.timer_or_turns=byte(b.timer_or_turns+1);b.angle=byte(horizontal and 128-b.angle or -b.angle)
        if b.timer_or_turns>=m.special_parameter then b.movement=2 end;velocity(b)
    end
    local special=b.special
    if special==128 or special==129 then
        if b.speed~=0 then velocity(b);b.speed=byte(b.speed-1)
        else b.timer_or_turns=byte(b.timer_or_turns+1);b.angle=special==128 and V.angle(b.x,b.y,c.player_x,c.player_y)or byte(b.angle+b.delta_or_angle);turn_done()end
    elseif special==130 then velocity(b);b.speed=byte(b.speed+m.special_parameter)
    elseif special==131 then
        if b.speed~=0 then
            velocity(b);b.speed=b.speed>1 and byte(b.speed-2)or 0
            if b.speed<32 then local difference=byte(b.delta_or_angle-b.angle);if difference>=128 then difference=difference-256 end;b.angle=byte(b.angle+trunc(difference/4))end
        else b.angle,b.speed,b.movement=b.delta_or_angle,b.final_speed,2;velocity(b)end
    elseif special>=132 and special<=135 then
        if special~=133 and(b.x<=0 or b.x>=6144)then bounce(true)end
        if special~=132 and(b.y<=0 or special~=135 and b.y>=5888)then bounce(false)end
    elseif special==136 and c.frame_mod2~=0 then b.vy=wrap(b.vy+m.special_parameter)end
end
function B.update(m,c,sink)
    local seen=0;m.pellet_visible={}
    if m.zap_frame==0 then
        for index=439,0,-1 do local b=m.entities[index]
            if b.flag==2 then b.flag=0;b.project_clear=nil
            elseif b.flag~=0 then
                seen=seen+1;local skip=false
                if m.clear_time~=0 or b.project_clear then
                    if b.movement<4 then b.movement=4;b.pattern=index>=240 and 112 or 108;m.score_delta=(m.score_delta+(b.age~=0 and 100 or 10))%4294967296
                    else
                        b.movement=byte(b.movement+1)
                        if b.movement>=20 then move(b);b.flag=2;skip=true
                        elseif b.movement%4==0 then b.pattern=(b.pattern+1)%65536 end
                    end
                end
                if not skip then
                    b.age=byte(b.age+1)
                    if b.phase>=2 then
                        if b.phase==2 then b.phase=0
                        else
                            if b.phase==3 then b.px,b.py=b.x,b.y;b.x,b.y=wrap(b.x-b.vx*8),wrap(b.y-b.vy*8);b.phase=4
                            elseif b.phase==4 then local x,y=Affix.position(4,b);move(b);Affix.move(4,b,x,y,4)
                            else local x,y=Affix.position(4,b);b.px,b.py=b.x,b.y;b.x,b.y=wrap(b.x+trunc(b.vx/3)),wrap(b.y+trunc(b.vy/3));Affix.move(4,b,x,y,4)end
                            b.phase=byte(b.phase+1);if b.phase>=20 then b.phase=2 end;skip=true
                        end
                    end
                    if not skip then
                        local ox,oy=Affix.position(4,b)
                        if b.movement==1 then update_special(m,b,c)
                        elseif b.movement==0 then
                            b.timer_or_turns=byte(b.timer_or_turns-1);local product=wrap(b.timer_or_turns*b.delta_or_angle)
                            b.speed=byte(b.final_speed+trunc(product/32))
                            if b.timer_or_turns==0 then b.speed,b.movement=b.final_speed,2 end;velocity(b)
                        end
                        move(b)
                        Affix.move(4,b,ox,oy,4)
                        if not inside(b.x,b.y)then b.flag=2
                        elseif m.clear_time==0 and not b.project_clear then
                            if c.invincibility==0 then
                                if b.phase~=0 then
                                    if hit(b.x,b.y,c)then b.flag=2;m.player_hit=true;skip=true end
                                elseif(b.x-c.player_x+256)%65536<=576 and(b.y-c.player_y+352)%65536<=704 then
                                    emit(sink,'sparks',b.x,b.y,32,2);b.phase=1
                                    if m.graze<999 then m.graze=m.graze+1;if c.hud_graze then c.hud_graze(m.graze)end;m.score_delta=(m.score_delta+c.graze_score)%4294967296 end
                                end
                            end
                            if not skip and index<240 then m.pellet_visible[index]=true end
                        end
                    end
                end
            end
        end
        if not c.turbo and seen>=24+c.performance+c.rank*8 and c.frame_mod2==0 then m.slowdown=2 end
    else
        local pattern=72+math.floor(m.zap_frame/4);local reward,step=1,1;local cap=c.rank==0 and 1000 or c.rank==4 and 2000 or 1600;m.bonus=0
        for index=439,0,-1 do local b=m.entities[index]
            if b.flag==1 then
                b.vx,b.vy=0,0;move(b)
                if pattern<76 then b.pattern=pattern
                else
                    m.bonus=(m.bonus+reward)%4294967296;m.score_delta=(m.score_delta+reward)%4294967296;emit(sink,'point_number',b.x,b.y,reward)
                    reward=(reward+step)%65536;step=(step+3)%65536;reward=math.min(reward,cap);b.flag=2
                end
            end
        end
        if m.bonus~=0 then emit(sink,'bonus_popup')end
        m.zap_frame=byte(m.zap_frame+1);if pattern>=76 then m.zap_frame=0 end
    end
    if m.clear_time~=0 then m.clear_time=byte(m.clear_time-1)end
end
function B.clear(m)if m.clear_time<20 then m.clear_time=20 end end
function B.zap(m)m.zap_frame=1 end
-- 项目雷范围来自项目对象；进入原作相同的movement=4消弹显示/计分链。
function B.cancel(m,x,y,radius)
    for i=0,439 do local b=m.entities[i]
        if b.flag==1 and(b.x-x)^2+(b.y-y)^2<=radius*radius then b.project_clear=true end
    end
end
function B.begin_frame(m)m.slowdown=1 end
return B
