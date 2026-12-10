local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH05 bullet/spawn_groups.asm、spawn_raw.asm、clip.cpp与update.cpp；180小玉+220大玉。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local B={pellet_count=180,large_count=220,pool_size=400}
local function byte(n)return n%256 end
local function signed(n)return(n+128)%256-128 end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function copy(b)local r={};for k,n in pairs(b)do r[k]=n end;return r end
local function inside(x,y)return x> -128 and x<6272 and y> -128 and y<6016 end
local function inside_cloud(x,y)return x>=-128 and x<6272 and y>=-128 and y<6016 end
local function hit(x,y,c)return(x-c.player_x+64)%65536<=128 and(y-c.player_y+64)%65536<=128 end
local function move(b)b.px,b.py=b.x,b.y;b.x,b.y=M.word(b.x+b.vx),M.word(b.y+b.vy)end
local function velocity(b)b.vx,b.vy=M.polar(b.angle,b.speed)end
function B.template()return{spawn_type=0,pattern=0,x=0,y=0,group=0,special_motion=0,spread=0,spread_delta=0,stack=0,stack_delta=0,angle=0,speed=0}end
function B.entity()
    return{flag=0,age=0,x=0,y=0,px=0,py=0,vx=0,vy=0,group=0,unused=0,speed=0,angle=0,phase=0,movement=0,special=0,final_speed=0,timer_or_turns=0,delta_or_angle=0,pattern=0,origin_x=0,origin_y=0,distance=0}
end
function B.new()
    local m={entities={},scratch=B.template(),group_special=0,group_fixedspeed=0,group_i=0,spread_angle=0,absolute_angle=0,group_speed=0,group_vx=0,group_vy=0,
        special_parameter=0,special_angle=0,clear_time=0,zap_frame=0,zap_drop_items=0,graze=0,score_delta=0,bonus=0,popup_id_new=0,overlay2=0,draw_x=0,draw_y=0,player_hit=0,slowdown=1,slowdown_caused=0,pellet_clouds={},pellets={},gather_template={x=0,y=0,vx=0,vy=0,radius=0,ring_points=0,color=0,angle_delta=0}}
    for i=0,399 do m.entities[i]=B.entity()end;return m
end
function B.patnum(base,angle)return(base+math.floor(((angle+3)%(base<84 and 128 or 256))/8))%65536 end
local function update_patnum(b)
    if b.pattern>=52 then local base=b.pattern<68 and 52 or b.pattern<84 and 68 or b.pattern<116 and 84 or 116;b.pattern=B.patnum(base,b.angle)end
end
local function resolve(m,b,c,random)
    local group,member,speed=b.group,m.group_i,b.speed;local angle,done=0,false
    local spread=math.max(1,b.spread);local stack=b.stack;local relative=member
    if group>15 then done=true
    elseif group==0 or group==1 or group==14 or group==15 then done=true
    elseif group>=8 and group<=11 then
        speed=byte(speed+math.floor(member/spread)*b.stack_delta);done=byte(byte(spread*stack)-1)<=member;relative=member%spread
    elseif group==2 or group==3 or group==4 or group==5 then done=byte(spread-1)<=member
    elseif group==6 or group==7 then
        speed=byte(speed+b.stack_delta*member);done=signed(stack-1)<=signed(member)or speed>=160
    elseif group==12 or group==13 then
        if group==13 then speed=byte(speed+bit.band(random:next8(),31))end
        done=byte(member+1)>=spread;angle=random:next8()
    end
    if group==2 or group==3 or group==8 or group==9 then
        if relative==0 then m.spread_angle=spread%2==1 and 0 or math.floor(b.spread_delta/2);angle=m.spread_angle
        else
            local positive=spread%2==1 and relative%2==1 or spread%2==0 and relative%2==0
            if positive then m.spread_angle=byte(m.spread_angle+b.spread_delta);angle=m.spread_angle else angle=byte(-m.spread_angle)end
        end
    elseif group==4 or group==5 or group==10 or group==11 then
        local quotient=math.floor(relative*256/spread);assert(quotient<=255,'TH05原环形发弹除法溢出');angle=quotient
    end
    if group<=15 and group%2==1 and group~=13 then angle=byte(angle+M.angle(b.x,b.y,c.player_x,c.player_y))end
    m.absolute_angle,m.group_speed=byte(angle+b.angle),speed;m.group_vx,m.group_vy=M.polar(m.absolute_angle,speed)
    return done
end
function B.speed_tune(speed,performance)
    speed=math.floor(speed/2);return math.max(8,math.min(128,byte(speed+math.floor(speed*performance/32))))
end
function B.add(m,b,c,random,slot,out)
    assert(slot==0 or slot==1 or slot==2 or slot==3,'TH05原发弹模式越界');assert(type(out)=='function','TH05发弹服务缺失');m.scratch=b
    if m.zap_frame~=0 then return end
    m.group_fixedspeed=slot%2==1 and 1 or 0;m.group_special=slot>=2 and 1 or 0
    local saved_angle,saved_speed=b.angle,b.speed
    if b.spawn_type==1 or b.spawn_type==17 then
        local saved_type=b.spawn_type;b.spawn_type=slot>=2 and 254 or byte(b.spawn_type-1)
        local g={x=b.x,y=b.y,vx=0,vy=0,radius=1024,angle_delta=2,color=9,ring_points=8};m.gather_template=g
        local request=copy(g);request.template=copy(b);out('gather',request)
        b.spawn_type=saved_type
    elseif not(m.clear_time~=0 and m.clear_time<17)and inside(b.x,b.y)then
        if hit(b.x,b.y,c)then m.player_hit=1 end
        if slot%2==0 then b.speed=B.speed_tune(b.speed,c.playperf)end
        local pellet=b.pattern==0;local first,last=pellet and 0 or 180,pellet and 179 or 399
        local phase=bit.band(b.spawn_type,15)==3 and 3 or bit.band(b.spawn_type,15)==2 and 4 or 0
        local movement=slot>=2 and 1 or((b.speed<64 or m.clear_time~=0)and bit.band(b.spawn_type,16)==0 and 0 or 2)
        m.group_i=0
        for i=last,first,-1 do local e=m.entities[i]
            if e.flag==0 then
                Affix.spawn(e)
                e.flag,e.phase,e.x,e.y,e.movement=1,phase,b.x,b.y,movement
                if slot>=2 then e.origin_x,e.origin_y,e.distance,e.timer_or_turns,e.delta_or_angle,e.special=b.x,b.y,0,0,m.special_angle,b.special_motion
                else e.timer_or_turns,e.delta_or_angle=32,byte(72-b.speed)end
                e.age,e.group=0,b.group;local done=resolve(m,b,c,random)
                e.pattern=b.pattern>=52 and B.patnum(b.pattern,m.absolute_angle)or b.pattern
                e.vx,e.vy,e.angle,e.speed,e.final_speed=m.group_vx,m.group_vy,m.absolute_angle,m.group_speed,m.group_speed
                if done then break end;m.group_i=byte(m.group_i+1)
            end
        end
    end
    b.angle,b.speed=saved_angle,saved_speed;m.group_fixedspeed,m.group_special=0,0
end
function B.fire(m,event,c,random,out)return B.add(m,event.template,c,random,event.slot,out)end
function B.update_special(m,b,c)
    local function turn_done()
        update_patnum(b);b.speed=b.final_speed;if b.timer_or_turns>=m.special_parameter then b.movement=2 end;velocity(b)
    end
    local function bounce(horizontal)
        b.timer_or_turns=byte(b.timer_or_turns+1);b.angle=byte(horizontal and 128-b.angle or -b.angle)
        if b.timer_or_turns>=m.special_parameter then b.movement=2 end;velocity(b);update_patnum(b)
    end
    local special=b.special
    if special==1 or special==2 then
        if b.speed~=0 then velocity(b);b.speed=byte(b.speed-1)
        else b.timer_or_turns=byte(b.timer_or_turns+1);b.angle=special==1 and M.angle(b.x,b.y,c.player_x,c.player_y)or byte(b.angle+b.delta_or_angle);turn_done()end
    elseif special==3 then velocity(b);b.speed=byte(b.speed+m.special_parameter)
    elseif special==4 then
        if b.speed~=0 then
            velocity(b);b.speed=b.speed>1 and byte(b.speed-2)or 0
            if b.speed<32 then b.angle=byte(b.angle+trunc(signed(b.delta_or_angle-b.angle)/4))end
        else b.angle,b.speed,b.movement=b.delta_or_angle,b.final_speed,2;velocity(b)end
    elseif special>=5 and special<=8 then
        if special~=6 and(b.x<=0 or b.x>=6144)then bounce(true)end
        if special~=5 and(b.y<=0 or special~=8 and b.y>=5888)then bounce(false)end
    elseif special==9 then if c.frame_mod2~=0 then b.vy=M.word(b.vy+m.special_parameter)end
    elseif special==10 then
        b.distance=M.word(b.distance+b.speed);local dx,dy=M.polar(b.angle,b.distance)
        m.draw_x,m.draw_y=M.word(b.origin_x+dx),M.word(b.origin_y+dy);b.vx,b.vy=M.word(m.draw_x-b.x),M.word(m.draw_y-b.y)
    end
end
local function vram_y(c,y)
    local top=math.floor(M.word(y)/16);if c.scroll_active~=0 then top=M.word(top+c.scroll_line)end
    if top<0 then top=top+400 elseif top>=400 then top=top-400 end;return top
end
function B.update(m,c,out)
    assert(type(out)=='function','TH05子弹更新服务缺失');local seen=0;m.pellet_clouds,m.pellets,m.pellet_cloud_count={},{},0
    if m.zap_frame==0 then
        for i=399,0,-1 do local b=m.entities[i]
            if b.flag==2 then b.flag=0;b.project_clear=nil
            elseif b.flag~=0 then
                seen=seen+1;local skip=false
                if m.clear_time~=0 or b.project_clear then
                    if b.movement<4 then b.movement=4;b.pattern=i>=180 and 160 or 156;m.score_delta=(m.score_delta+(b.age~=0 and 100 or 10))%4294967296
                    else
                        b.movement=byte(b.movement+1)
                        if b.movement>=20 then move(b);b.flag=2;skip=true elseif b.movement%4==0 then b.pattern=(b.pattern+1)%65536 end
                    end
                end
                if not skip then
                    b.age=byte(b.age+1)
                    if b.phase>=2 then
                        if b.phase==2 then b.phase=0
                        else
                            if b.phase==3 then b.px,b.py=b.x,b.y;b.x,b.y=M.word(b.x-b.vx*8),M.word(b.y-b.vy*8);b.phase=4
                            elseif b.phase==4 then local x,y=Affix.position(5,b);move(b);Affix.move(5,b,x,y,4)
                            else local x,y=Affix.position(5,b);b.px,b.py=b.x,b.y;b.x,b.y=M.word(b.x+trunc(b.vx/3)),M.word(b.y+trunc(b.vy/3));Affix.move(5,b,x,y,4)end
                            b.phase=byte(b.phase+1)
                            if b.phase>=20 then if inside_cloud(b.x,b.y)then b.phase=2 else b.flag=2 end
                            elseif i<180 then m.pellet_clouds[#m.pellet_clouds+1]=i;m.pellet_cloud_count=m.pellet_cloud_count+1 end
                            skip=true
                        end
                    end
                    if not skip then
                        local ox,oy=Affix.position(5,b)
                        if b.movement==1 then B.update_special(m,b,c)
                        elseif b.movement==0 then
                            b.timer_or_turns=byte(b.timer_or_turns-1);b.speed=byte(b.final_speed+trunc(M.word(b.timer_or_turns*b.delta_or_angle)/32))
                            if b.timer_or_turns==0 then b.speed,b.movement=b.final_speed,2 end;velocity(b)
                        end
                        move(b)
                        Affix.move(5,b,ox,oy,4)
                        if not inside(b.x,b.y)then b.flag=2
                        elseif m.clear_time==0 and not b.project_clear then
                            if c.invincibility==0 then
                                if b.phase~=0 then if hit(b.x,b.y,c)then b.flag=2;m.player_hit=1;skip=true end
                                elseif(b.x-c.player_x+256)%65536<=576 and(b.y-c.player_y+352)%65536<=704 then
                                    out('sparks',{x=b.x,y=b.y,radius=32,count=2});b.phase=1
                                    if m.graze<999 then m.graze=m.graze+1;out('hud_graze',m.graze);m.score_delta=(m.score_delta+c.graze_score)%4294967296 end
                                end
                            end
                            if not skip and i<180 then m.pellets[#m.pellets+1]={index=i,left=28+math.floor(b.x/16),top=vram_y(c,b.y+192)}end
                        end
                    end
                end
            end
        end
        if not c.turbo then
            m.slowdown_caused=0
            if seen>=42+c.rank*8 and c.frame_mod2==0 then m.slowdown,m.slowdown_caused=2,1 end
        end
    else
        -- 原TH05把152号动画与残留的TH04 72号阈值比较，因此一次更新即结算/移除，不播放该消弹动画。
        local pattern=byte(152+math.floor(m.zap_frame/4));local reward,step=1,1;local cap=c.rank==0 and 960 or c.rank==4 and 1600 or 1280;m.bonus=0
        for i=399,0,-1 do local b=m.entities[i]
            if b.flag==1 then
                b.vx,b.vy=0,0;move(b)
                if pattern<76 then b.pattern=pattern;seen=seen+1
                else
                    m.bonus=(m.bonus+reward)%4294967296;m.score_delta=(m.score_delta+reward)%4294967296;out('point_number',{x=b.x,y=b.y,value=reward})
                    reward=math.min((reward+step)%65536,cap);step=(step+3)%65536;b.flag=2
                    if m.zap_drop_items~=0 and seen%4==0 then out('drop',{x=b.x,y=b.y,item=1})end;seen=seen+1
                end
            end
        end
        if m.bonus~=0 then m.popup_id_new,m.overlay2=2,0x7459;out('bonus_popup',m.bonus)end
        m.zap_frame=byte(m.zap_frame+1);if pattern>=76 then m.zap_frame=0 end
    end
    if m.clear_time~=0 then m.clear_time=byte(m.clear_time-1)end
end
function B.begin_frame(m)m.slowdown=1 end
function B.clear(m)if m.clear_time<20 then m.clear_time=20 end end
-- 仅项目自机雷的圆形范围进入原有消弹动画/计分链，原作自机仍走原clear_time。
function B.cancel(m,x,y,radius)
    for i=0,399 do local b=m.entities[i];if b.flag==1 and(b.x-x)^2+(b.y-y)^2<=radius*radius then b.project_clear=true end end
end
function B.zap(m)m.zap_frame=1 end
function B.invalidate(m,gathers,out)
    assert(gathers and gathers.entities and type(out)=='function','TH05子弹背景失效服务缺失')
    local first=0
    if m.zap_frame==0 and m.clear_time==0 then
        for i=0,179 do local b=m.entities[i];if b.flag~=0 then local size=b.phase>1 and 16 or 8;out(b.px,b.py,size,size)end end
        first=180
    end
    for i=first,399 do local b=m.entities[i];if b.flag~=0 then local size=b.phase>1 and 32 or 16;out(b.px,b.py,size,size)end end
    local size=16
    for i=0,15 do local g=gathers.entities[i]
        if g.flag~=0 then size=math.floor((g.radius%65536)/8)+16;out(g.px,g.py,size,size)end
    end
    return size,size
end
B.math=M
return B
