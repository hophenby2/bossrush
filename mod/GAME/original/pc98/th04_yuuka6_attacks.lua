-- TH04 port64/yuuka6_attacks.cpp，N0zoM1z0 MIT：五种聚集与十二种完整攻击辅助。
return function(Y,V,B,F,L,C,E)
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
function Y.gathering(m,kind,gathers,bullet,sink)
    local s,g=m.boss,gathers.scratch;local function add()F.gather.add(gathers,g,bullet,true)end
    local function pair()g.angle_delta=254;add();g.angle_delta=2;add()end
    local function circle(x,y)C.emit(sink,2,x,y)end
    local function sound(id)C.emit(sink,0,0,0,id)end
    local frame=s.phase_frame
    if kind==1 then pair()
    elseif kind==0 then
        if frame==16 or frame==20 then
            if frame==16 then sound(8);g.radius,g.x,g.y,g.ring_points,g.color,g.angle_delta=5120,V.wrap(s.x+384),V.wrap(s.y-64),16,9,254 end
            add();g.x,g.angle_delta=V.wrap(g.x-704),2;add()
        elseif frame==18 then g.color=8;add();g.x,g.angle_delta=V.wrap(g.x+704),254;add()
        elseif frame==32 then circle(g.x,g.y);circle(V.wrap(g.x+704),g.y);s.circle_color=15 end
    elseif kind==2 then
        if frame==48 then sound(8);g.radius,g.x,g.y,g.ring_points,g.color=5120,s.x,V.wrap(s.y+512),8,9;pair()
        elseif frame==50 then g.color=8;pair()elseif frame==52 then pair()
        elseif frame==64 then circle(g.x,g.y);s.circle_color=15 end
    elseif kind==3 then
        if frame==32 or frame==34 or frame==36 then
            if frame==32 then sound(8);g.radius,g.ring_points,g.color=5120,8,9 end;if frame==34 then g.color=8 end
            g.x,g.y=s.x,V.wrap(s.y+512);pair();g.x,g.y=m.mirror_x,V.wrap(m.mirror_y+512);pair()
        elseif frame==48 then circle(s.x,V.wrap(s.y+512));circle(m.mirror_x,V.wrap(m.mirror_y+512));s.circle_color=15 end
    elseif kind==4 then
        if frame==16 then sound(8);g.radius,g.x,g.y,g.ring_points,g.color=5120,s.x,s.y,16,7;pair()
        elseif frame==18 then g.color=6;pair()elseif frame==20 then pair()
        elseif frame==32 then circle(g.x,g.y);s.circle_color=15 end
    else error('六面幽香聚集类型未知：'..tostring(kind))end
end
function Y.attack(m,kind,c,bullets,gathers,lasers,entities,random,sink)
    local s,t=m.boss,bullets.scratch
    local function sound(id)C.emit(sink,0,0,0,id)end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function fire(special,fixed)
        local previous=bullets.player_hit;bullets.player_hit=false;B.add(bullets,t,c.bullets,random,special,fixed)
        local contact=bullets.player_hit;if contact then lasers.player_hit=1 end;bullets.player_hit=previous or contact
    end
    local function gather(k)Y.gathering(m,k,gathers,t,sink)end
    local function finish()s.phase_frame,s.mode=0,255 end
    local function circle(x,y)C.emit(sink,2,x,y);s.circle_color=15 end
    local function start_forward()if m.sprite_flag==1 then Y.animate(m,0)elseif m.sprite_flag==2 then Y.animate(m,2)end end
    local function end_forward()if m.sprite_flag~=2 then Y.animate(m,4)elseif Y.animate(m,1)then finish()end end
    local function spinning_sprite()s.sprite=(math.floor(c.frame%4/2)*2+146)%256 end
    local frame=s.phase_frame
    if kind==0 then
        if m.sprite_flag==1 then Y.animate(m,0)end;gather(0)
        if frame==48 or frame==64 then
            if frame==48 then t.speed=40 end
            t.spawn_type,t.pattern,t.x,t.y,t.angle,t.group,t.special_motion,t.count=2,59,s.x,V.wrap(s.y-64),0,38,129,20
            bullets.special_angle=192;tune();fire(true,true);bullets.special_angle=64;fire(true,true);sound(9);t.speed=(t.speed+16)%256
        elseif frame==80 then finish()end
    elseif kind==1 then
        if frame<48 then if m.sprite_flag==2 then Y.animate(m,3)end
        elseif m.sprite_flag==4 then
            Y.animate(m,4)
            if frame<=80 then
                t.spawn_type,t.group,t.count=1,38,s.additional[1];local angle=(-V.wrap(frame*8))%256;t.speed,t.angle=40,angle
                local dx,dy=V.polar(angle,544);t.x,t.y=V.wrap(s.x+dx),V.wrap(s.y+dy);fire()
                angle=(128-angle)%256;dx,dy=V.polar(angle,544);t.x,t.y=V.wrap(s.x+dx),V.wrap(s.y+dy);t.speed=(60-trunc(frame/2))%256;fire();if c.frame%4==0 then sound(9)end
            end
        end
        if frame==32 then circle(V.wrap(s.x-640),V.wrap(s.y+640))elseif frame==96 then finish()end
    elseif kind==2 then
        if m.sprite_flag==2 then Y.animate(m,1)end
        if frame>=48 and frame<=80 then
            if c.frame%4==0 then
                t.spawn_type,t.pattern,t.y,t.group,t.count,t.special_motion,t.speed=(math.floor(c.frame%8/4)+1)%256,60,V.wrap(s.y-64),28,4,136,(random:next16()%24+8)%256
                t.x,t.angle=V.wrap(s.x-320),random:next16()%256;bullets.special_parameter=1;tune();fire(true,true)
                t.angle,t.x=random:next16()%256,V.wrap(t.x+704);fire(true,true);sound(9)
            end
        elseif frame>80 then finish()end;gather(0)
    elseif kind==3 then
        if frame<64 then start_forward()elseif frame<=112 then s.sprite=140 elseif frame>=288 then end_forward()end
        gather(2);if s.phase_frame==64 then E.add_safety_circle(entities,c.bullets.player_x,c.bullets.player_y,sink)end
    elseif kind==4 then
        if c.frame%16~=0 then return end;t.x,t.y=s.x,s.y
        if s.phase==6 then
            t.spawn_type,t.pattern,t.angle,t.group,t.count,t.speed=2,60,random:next16()%256,38,16,30;tune();fire()
            t.spawn_type,t.pattern,t.count,t.speed=4,57,(trunc(frame/16)+2)%256,34
        else
            t.spawn_type,t.pattern,t.angle,t.group,t.count,t.speed,t.delta=4,76,0,48,7,32,10;tune();fire(false,true);sound(15)
            t.spawn_type,t.group,t.count,t.speed=1,28,4,24
        end;tune();fire()
    elseif kind==5 then
        if frame<64 then start_forward();t.speed=16
        elseif frame<=128 then
            s.sprite=140;if c.frame%8==0 then
                t.x,t.y,t.spawn_type,t.pattern,t.group,t.delta,t.count=s.x,s.y,4,76,45,8,3;tune();t.angle=96;fire();t.angle=32;fire();t.x=m.mirror_x;fire();t.angle=96;fire();t.speed=(t.speed+12)%256;sound(3)
            end
        else end_forward()end;gather(3)
        if s.phase_frame==64 then
            local beam=lasers.scratch;beam.maximum_radius,beam.radius_speed,beam.line_frames,beam.static_frames,beam.outline=s.additional[0],4,36,40,8
            beam.x,beam.y=s.x,V.wrap(s.y+512);L.add(lasers,sound);beam.x,beam.y=m.mirror_x,V.wrap(m.mirror_y+640);L.add(lasers,sound)
        end
    elseif kind==6 then
        if frame<64 then start_forward();s.additional[15]=2
        elseif frame<=128 then
            s.sprite=140;if c.frame%4==0 then
                t.y,t.spawn_type,t.pattern,t.group,t.count,t.speed,t.delta=V.wrap(s.y+512),2,92,45,5,random:next16()%32+12,16
                local function angle()local n=random:next16();local divisor=s.additional[15]*2;assert(divisor~=0,'幽香双散弹随机除数为零');return(n%divisor+64-s.additional[15])%256 end
                t.angle,t.x=angle(),s.x;fire();t.angle,t.x=angle(),m.mirror_x;fire();sound(9);s.additional[15]=(s.additional[15]+6)%256
            end
        else end_forward()end;gather(3)
    elseif kind==7 then
        if frame<=48 then if m.sprite_flag~=8 then Y.animate(m,7)end
        elseif frame<136 then
            spinning_sprite();if c.bullets.frame_mod2~=0 then fire(false,true)end;if c.frame%4==0 then sound(3)end;if frame>=112 then t.angle=(t.angle+s.angle)%256 end
        elseif c.bullets.rank>=2 and frame<150 then t.angle=(t.angle-s.angle)%256;if c.bullets.frame_mod2~=0 then fire(false,true)end;if c.frame%4==0 then sound(3)end
        else s.sprite=146 end;gather(4)
        if s.phase_frame==48 then
            t.angle=(V.angle(c.bullets.player_x,c.bullets.player_y,s.x,s.y)+16)%256;t.spawn_type,t.pattern,t.x,t.y,t.group,t.count,t.speed=4,61,s.x,s.y,38,8,144
            s.angle=c.bullets.rank==0 and 0 or(random:next16()%2~=0 and 1 or 255)
        elseif s.phase_frame==156 or(s.phase_frame==144 and c.bullets.rank<2)then finish()end
    elseif kind==8 then
        if frame>48 then spinning_sprite();if c.frame%8==0 then
            sound(3);t.angle,t.group,t.spawn_type,t.pattern,t.speed,t.count=(t.angle+2)%256,38,2,76,48,(trunc(frame/4)+4)%256;tune();fire()
        end else s.sprite=146 end;gather(4);if s.phase_frame==144 then finish()end
    elseif kind==9 then
        if frame>48 then spinning_sprite();if c.frame%8==0 then E.add_cross(entities,s.x,s.y,random:next16()%256,32);E.add_cross(entities,s.x,s.y,random:next16()%256,32);sound(3)end
        else s.sprite=146 end;if s.phase_frame==144 then finish()end
    elseif kind==10 then
        local sub=frame%32;spinning_sprite()
        if sub%4==0 then
            t.x,t.y,t.spawn_type,t.pattern,t.group,t.count,t.speed=s.x,s.y,(3-t.spawn_type)%256,60,38,8,(sub+32)%256;tune()
            t.angle=(130-t.angle)%256;fire(false,true);t.angle=(128-t.angle)%256;fire(false,true)
        end
        if sub==0 then t.angle=(t.angle+8)%256;local g=gathers.scratch;g.ring_points,g.color,g.angle_delta=8,9,(-g.angle_delta)%256;F.gather.add(gathers,g,t,true)end
    elseif kind==11 then
        if frame<64 then start_forward()
        elseif frame<=192 then
            s.sprite=140;if c.frame%16==0 then
                t.spawn_type,t.pattern,t.speed,t.delta=2,76,40,14
                if c.frame%32==0 then t.count,t.group,t.angle=10,45,64 else t.count,t.group,t.angle=7,46,0 end
                t.x,t.y=s.x,V.wrap(s.y+512);fire();t.x=m.mirror_x;fire();sound(3)
            end
        else end_forward()end;gather(3)
    else error('六面幽香攻击未知：'..tostring(kind))end
end
end
