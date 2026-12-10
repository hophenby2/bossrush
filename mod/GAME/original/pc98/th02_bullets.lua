local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH02 src/main/bullet/bullet.cpp：原150槽、难度调速/叠弹、特殊运动及两页坐标。
local M=dofile('mod/GAME/original/pc98/th02_math.lua')
local B={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function pixel(n)return math.floor(n/16)end
local function vector(b,angle,speed)b.vx,b.vy=M.polar(angle,speed)end
local function aimed(b,x,y,tx,ty,plus,speed)vector(b,M.angle(x,y,tx,ty)+plus,speed)end
function B.new()
    local m={entities={},spark_defaults={},special={u1=0,u2=0,u3=0},base_speed=0,base_stack=0,stack=0,slow_skip=0,
        player_is_hit=false,draws={},screen_left=0,screen_top=0}
    for i=0,149 do m.entities[i]={flag=0,size_type=0,pos={[0]={x=0,y=0},[1]={x=0,y=0}},vx=0,vy=0,patnum=0,group=0,angle=0,speed=0,u1=0,padding=0}end
    for i=0,63 do m.spark_defaults[i]={angle=0,speed=0,render_as=0}end
    return m
end
function B.init(m,c,irand)
    assert(type(irand)=='function','TH02初始化子弹/火花需要原IRand提供者')
    local interval=c.reduce_effects and 7 or 1;m.spark_sprite_interval,m.spark_age_max=interval,c.reduce_effects and 24 or 48
    for i=0,149 do m.entities[i].flag=0 end
    for i=0,63 do local s=m.spark_defaults[i];s.angle,s.speed=irand()%256,irand()%64;s.render_as=require('bit').band(interval,i)==0 and 14 or 0 end
    m.special.u1,m.special.u2,m.special.u3=1,64,1
    m.base_speed=c.rank==0 and -10 or c.rank==3 and 12 or 0;m.base_stack=(c.rank==2 or c.rank==3)and 1 or 0;m.stack=m.base_stack
    -- easy_slow_skip_cycle在原作为跨关BSS值，初始化函数没有清零。
end
function B.set_stack_multiplier(m,n)m.stack=(m.base_stack*(n%256))%256 end
function B.speed_tune(m,speed,c)
    speed=M.word(speed+trunc(M.word(speed*c.playperf)/48));speed=M.word(speed+m.base_speed)
    if speed>=16 then return speed,false end
    m.slow_skip=M.byte(m.slow_skip+1)
    if c.rank==0 and m.slow_skip%2==1 then return speed,true end
    return 16,false
end
local function group_velocity(b,i,group,speed,c,random)
    local offset,done,aim=0,false,true
    if group>=1 and group<=24 or group==38 then
        local count,spread
        if group==38 then count,spread,aim=2,14,true
        else
            local block=math.floor((group-1)/6);count=block+2
            local member=(group-1)%6;aim=member>=3;spread=member%3
        end
        if count==2 then local gap=group==38 and spread or 3+spread*3;offset=i==0 and gap or i==1 and-gap or 0
        elseif count==3 then local gap=8+spread*8;offset=i==1 and gap or i==2 and-gap or 0
        elseif count==4 then local gap=3+spread*6;offset=i==0 and gap or i==1 and-gap or i==2 and gap*3 or i==3 and-gap*3 or 0
        else local gap=6+spread*6;offset=i==1 and gap or i==2 and-gap or i==3 and gap*2 or i==4 and-gap*2 or 0 end
        done=i==count-1
    elseif group==25 then done=true
    elseif group==34 then offset=i==0 and 0 or 128;done=i~=0;aim=false
    elseif group==33 or group==36 or group==37 or group==39 then
        local count=group==33 and 4 or group==36 and 8 or group==37 and 16 or 32;offset=i*(256/count);done=i>=count-1;aim=false
    elseif group==35 then offset=i==0 and 0 or 128-b.angle*2;done=i~=0;aim=false
    elseif group==32 then done=true;aim=false
    elseif group==26 or group==27 or group==28 then
        offset=random:next8();done=group==26 or i>=b.angle;aim=false
        if group==28 then speed=M.word(speed+random:next8()%32)end
    end
    local p=b.pos[c.page_back]
    -- 未定义组在原switch中进入aim且done始终为false，确实填满剩余槽。
    if aim then aimed(b,p.x,p.y,M.word(c.player_x+12),M.word(c.player_y+20),b.angle+offset,speed)
    else vector(b,b.angle+offset,speed)end
    p.x,p.y=M.word(p.x*16),M.word(p.y*16)
    return i+1,done
end
function B.add(m,kind,left,top,angle,group,patnum,speed,c,random)
    left,top,speed=M.word(left),M.word(top),M.word(speed);angle,group=angle%256,group%256
    if left<24 or left>416 or top<0 or top>383 or c.bombing then return end
    if kind==1 or group~=131 then local skip;speed,skip=B.speed_tune(m,speed,c);if skip then return end end
    local group_i,stack_i,slot=0,0,0
    repeat
        while slot<150 do
            local b=m.entities[slot];slot=slot+1
            if b.flag==0 then
                Affix.spawn(b.pos[0]);Affix.spawn(b.pos[1])
                local p=b.pos[c.page_back];b.flag,b.size_type,b.group,b.u1,b.angle=1,kind,kind==1 and 0 or group,0,angle
                if kind==2 then b.patnum,b.speed=patnum%256,speed%256 end
                if kind==1 or group<128 then
                    p.x,p.y=left,top;local done;group_i,done=group_velocity(b,group_i,group,speed,c,random)
                    if done then break end
                else p.x,p.y=M.word(left*16),M.word(top*16);vector(b,angle,speed);break end
            end
        end
        if stack_i>=m.stack then break end
        speed=math.floor(speed/2);if c.rank==3 then speed=M.word(speed+8)end
        if speed<16 then break end
        stack_i,group_i=stack_i+1,0
    until false
end
function B.pellet(m,q,c,random)B.add(m,1,q.x,q.y,q.angle,q.group,0,q.speed,c,random)end
function B.bullet16(m,q,c,random)B.add(m,2,q.x,q.y,q.angle,q.group,q.patnum,q.speed,c,random)end
local function special(m,b,p,c)
    local group,u=b.group,m.special;local x,y=pixel(p.x),pixel(p.y);local ax,ay=M.word(c.player_x+8),M.word(c.player_y+8)
    local function chase(speed)
        if x<ax then b.vx=M.word(b.vx+speed)elseif x>ax then b.vx=M.word(b.vx-speed)end
        if y<ay then b.vy=M.word(b.vy+speed)elseif y>ay then b.vy=M.word(b.vy-speed)end
    end
    if group==128 then chase(u.u1)
    elseif group==129 then b.u1=(b.u1+1)%256;if b.u1<u.u2 then aimed(b,x,y,ax,ay,0,b.speed)else b.group=0 end
    elseif group==130 then
        if c.stage_frame%8~=0 then return end;b.vx,b.vy=trunc(b.vx/2),trunc(b.vy/2)
        if b.vx==0 and b.vy==0 then aimed(b,x,y,ax,ay,0,b.speed);b.u1=(b.u1+1)%256;if b.u1>=u.u3 then b.group=0 end end
    elseif group==131 then b.vy=M.word(b.vy+u.u1)
    elseif group==132 or group==133 then
        b.angle=(b.angle+u.u1)%256;if group==132 then b.speed=(b.speed+u.u2)%256 end;vector(b,b.angle,b.speed)
        if group==133 then chase(u.u2)end;b.u1=(b.u1+1)%256;if b.u1>u.u3 then b.group=0 end
    elseif group==135 or group==136 then
        if group==135 and(x<40 or x>392)then b.vx=M.word(-b.vx);b.u1=(b.u1+1)%256 end
        if y<24 or y>360 then b.vy=M.word(-b.vy);b.u1=(b.u1+1)%256 end
        if b.u1>u.u3 then b.group=0 end
    end
end
function B.update(m,c,sink)
    m.draws={};local pellets=false
    for i=0,149 do local b=m.entities[i]
        if b.flag==1 then
            local p=b.pos[c.page_back];local ox,oy=Affix.position(2,p);p.x,p.y=M.word(p.x+b.vx),M.word(p.y+b.vy)
            if b.size_type==2 then special(m,b,p,c)end
            Affix.move(2,p,ox,oy,b.size_type==1 and 2 or 4)
            local x,y=pixel(p.x),pixel(p.y);m.screen_left,m.screen_top=x,y
            if x<=20 or x>=416 or y>=384 or y<=0 then b.flag=2
            else
                local hit
                if b.size_type==1 then hit=x>=c.player_x+7 and x<c.player_x+17 and y>=c.player_y+12 and y<=c.player_y+22
                else hit=x>=c.player_x-3 and x<c.player_x+19 and y>=c.player_y+4 and y<=c.player_y+24 end
                if hit then m.player_is_hit=true;b.flag=2
                else
                    y=M.word(y+c.scroll_line);if y>=400 then y=M.word(y-400)end
                    local q={x=x,y=y,patnum=b.patnum,kind=b.size_type};m.draws[#m.draws+1]=q
                    if b.size_type==1 then if not pellets then sink('grcg',15);pellets=true end;sink('pellet_draw',q)
                    else sink('grcg_off');sink('bullet_draw',q);pellets=false end
                end
            end
        end
    end
    sink('grcg_off')
end
function B.invalidate(m,c,sink)
    for i=0,149 do local b=m.entities[i]
        if b.flag~=0 then
            local p=b.pos[c.page_back];local size=b.size_type*8;sink('invalidate',{x=pixel(p.x),y=pixel(p.y),width=size,height=size})
            if b.flag==2 then b.flag=0 else local front=b.pos[1-c.page_back];p.x,p.y=front.x,front.y end
        end
    end
end
function B.clear(m,c,sink)
    B.invalidate(m,c,sink);for i=0,149 do if m.entities[i].flag==1 then m.entities[i].flag=2 end end
end
return B
