-- TH02 boss/rika.cpp：一面背景/道中坦克、里香全部HP分段与离场请求。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local R={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function rolled(y,c,negative)y=M.word(y+c.scroll_line);if negative and y<0 then y=M.word(y+400)elseif y>=400 then y=M.word(y-400)end;return y end
local function draw(sink,kind,x,y,pattern,extra)sink(kind,{x=M.word(x),y=M.word(y),patnum=pattern,zoom=extra})end
local function spark(sink,x,y,speed,count,sprite)sink('sparks',{x=M.word(x),y=y%65536,speed=speed,count=count,unused=sprite})end
local function pellet(sink,x,y,angle,group,speed)sink('pellet',{x=M.word(x),y=M.word(y),angle=angle%256,group=group,speed=speed})end
local function palette(c,sink)
    local colors={};for i=0,15 do local p=assert(c.palette[i]);colors[i]={r=p.r,g=p.g,b=p.b}end;sink('palette',{tone=c.palette_tone,colors=colors})
end
function R.new()
    local m={x=0,y=0,phase=0,mid_active=0,mid_patnum=0,particles={},angle=0,frame=0,bg_frame=0,mid_kill_frame=0,kill_frame=0}
    for i=0,49 do m.particles[i]={flag=0,padding=0,pos={[0]={x=0,y=0},[1]={x=0,y=0}},speed=0}end;return m
end
function R.particle_add(m,left,top,random)
    for i=0,49 do local p=m.particles[i];if p.flag==0 then p.flag=1;for page=0,1 do p.pos[page].x,p.pos[page].y=left,top end;p.speed=random:next8()%4+3;return end end
end
function R.bg_invalidate(m,c,sink)
    for i=0,49 do local e=m.particles[i]
        if e.flag~=0 then local p=e.pos[c.page_back];sink('invalidate',{x=p.x,y=p.y,width=2,height=3})
            if e.flag==2 then e.flag=0 else local f=e.pos[1-c.page_back];p.x,p.y=f.x,f.y end
        end
    end
end
function R.bg_particles(m,c,sink)
    for i=0,49 do local e=m.particles[i]
        if e.flag==1 then local p=e.pos[c.page_back];p.x,p.y=M.word(p.x-e.speed),M.word(p.y+e.speed)
            if p.x<32 then e.flag=2 elseif p.y<384 and p.x<416 then sink('circle_dot',{x=p.x,y=rolled(p.y,c),radius=2})end
        end
    end;sink('grcg_off')
end
function R.bg_update(m,s,c,random,sink,host)
    if m.bg_frame<999 and m.bg_frame~=0 then
        m.bg_frame=M.word(m.bg_frame+1);local f=m.bg_frame;local p8,p13=c.palette[8],c.palette[13]
        p8.r,p8.g,p8.b=176,(trunc(f/16)+144)%256,(trunc(f/8)+144)%256
        p13.r,p13.g,p13.b=(160-trunc(f/16))%256,(160-trunc(f/16))%256,(255-trunc(f/4))%256
        if p13.r<=128 then
            m.bg_frame=1000;sink('clip',{left=32,top=0,right=416,bottom=399});local p=c.palette[14];p.r,p.g,p.b=224,192,176;s.spark_accel_x,s.lightning_frame=-1,1
        end;palette(c,sink);return
    end
    if m.bg_frame>=1000 then
        assert(host and host.lightning_update,'TH02一面背景缺少原闪电服务');host.lightning_update(s,c,sink)
        m.bg_frame=M.word(m.bg_frame+1)
        if (c.reduce_effects and 1004 or 1002)<m.bg_frame then R.particle_add(m,random:next16()%640+48,16,random);m.bg_frame=1000 end
        sink('egc_off');sink('grcg',8);R.bg_particles(m,c,sink)
    end
end
function R.mid_invalidate(m,s,c,sink)
    local p=s.pos[c.page_back];sink('invalidate',{x=M.word(p.x-(s.killed~=0 and 16 or 0)),y=p.y,width=s.killed~=0 and 96 or 64,height=96})
    local front=s.pos[1-c.page_back];p.x,p.y=front.x,front.y;return m.mid_active
end
function R.mid_kill(m,s,c,sink)
    local p=s.pos[c.page_back];local zoom=10+math.floor(m.mid_kill_frame/8);m.mid_kill_frame=M.word(m.mid_kill_frame+1)
    spark(sink,p.x+32,p.y+48,60,1,false)
    if m.mid_kill_frame>=64 then
        spark(sink,p.x+32,p.y+48,128,48,true);m.mid_kill_frame,s.phase_frame,s.shot_target_left,s.shot_target_top,m.mid_active=0,0,-1,-1,0
    else if m.mid_kill_frame%4==0 then p.y=M.word(p.y+1)end;draw(sink,'zoom',p.x-16,rolled(p.y,c),zoom,3)end
end
function R.mid_fire(s,c,sink)
    local p=s.pos[c.page_back];local f=s.phase_frame%128
    if f==0 or f==96 then pellet(sink,p.x+28,p.y+88,0,18,50)elseif f==48 then pellet(sink,p.x+28,p.y+88,0,11,30)end
end
function R.mid_update(m,s,c,sink,host)
    s.shot_target_left,s.shot_target_top=216,64;s.phase_frame=M.word(s.phase_frame+1);local p=s.pos[c.page_back];local y
    if s.phase_frame==1 then
        for page=0,1 do s.pos[page].x,s.pos[page].y=192,-16 end
        s.damage,m.mid_patnum,m.mid_active,m.bg_frame=0,148,1,1;return
    end
    if s.phase_frame<18 then p.y=M.word(p.y+2);y=rolled(p.y,c,true)
    else
        m.mid_patnum=c.scroll_line%2==1 and 149 or 148
        if s.killed~=0 then R.mid_kill(m,s,c,sink);return end
        R.mid_fire(s,c,sink)
        if c.scroll_line%16==0 then local top=rolled(48,c);for i=0,3 do sink('tile',{x=M.word(p.x+i*16),y=top,patnum=60+i})end end
        y=rolled(p.y,c);assert(host and host.hittest,'TH02道中坦克缺少原命中服务');local damage=host.hittest(p.x,p.y,64,96)
        if damage~=0 then
            s.damage=M.word(s.damage+damage)
            if s.damage<=300 or y>=304 then sink('sound',4);draw(sink,'draw_white',p.x,y,148)
            else sink('sound',2);s.killed=1;sink('score',10000)end;return
        end
        if c.tile_rows_scrolled>=184 and p.y<=304 then sink('sound',2);s.killed=1;return end
    end
    draw(sink,'draw32',p.x,y,m.mid_patnum)
end
function R.init(m,s,c,sink,host)
    sink('music_command',{command=1,argument=0});sink('music_load',{filename='boss1.m',mode=0x600});sink('music_command',{command=0,argument=0})
    assert(host and host.dialog,'TH02里香出场缺少原对话服务');host.dialog('pre',c,sink);host.dialog('preboss',c,sink);host.dialog('post',c,sink)
    s.angle_1e510=32;for page=0,1 do s.pos[page].x=192 end;s.damage,s.killed,s.patnum,c.stage_frame,m.phase=0,0,150,0,0
    sink('enable_pillars');s.patnum=150;m.y=rolled(48,c)
    s.b6e,s.b6f,s.group,s.b71,s.b72=c.rank~=0 and 11 or 25,21,32,c.rank~=0 and 2 or 32,c.rank~=0 and 3 or 7
end
function R.finish(m,s,c,sink,host)
    assert(host and host.dialog and host.stage_bonus,'TH02里香离场缺少原对话/关卡结算服务');host.dialog('pre',c,sink);host.dialog('postboss',c,sink);host.stage_bonus(c,sink)
    sink('key_delay');sink('overlay_leave');c.stage_id=c.stage_id+1;s.spark_accel_x,s.lightning_frame=0,0
end
function R.boss_bg(m,s,c,sink)
    local p=s.pos[c.page_back];sink('invalidate',{x=p.x,y=48,width=64,height=96});p.x=s.pos[1-c.page_back].x
    if m.phase==0 and s.phase_frame<3 then sink('invalidate',{x=208,y=16,width=32,height=32})end
end
function R.defeat(m,s,c,sink)
    spark(sink,m.x+32,128,50,2,false);local zoom=10+trunc(M.word(m.kill_frame-32)/8);m.kill_frame=M.word(m.kill_frame+1)
    if m.kill_frame>=80 then m.kill_frame=0;return 1 end
    if s.phase_frame<32 then draw(sink,'draw32',m.x,m.y,s.patnum)else draw(sink,'zoom',m.x,m.y+16,zoom,2)end
    sink('explode',{x=M.word(m.x+24),y=112,frame=m.kill_frame});return 0
end
function R.fire(m,s,c,sink)
    local left=M.word(m.x+28)
    if s.damage<700 then
        m.phase=0;if s.phase_frame%64==0 then sink('sound',3);pellet(sink,left,112,0,s.b6e,50);pellet(sink,left,112,64,s.b6f,30)end
    elseif s.damage<1400 then
        if c.stage_frame%32==0 then
            m.angle=(m.angle+24)%256;m.angle=m.angle%128;left=M.word(m.x+8);sink('sound',3)
            pellet(sink,left,112,m.angle,s.group,54);pellet(sink,left,112,m.angle,s.b71,44);left=M.word(left+44)
            pellet(sink,left,112,128-m.angle,s.group,54);pellet(sink,left,112,128-m.angle,s.b71,44)
        end
    else
        if m.phase==0 then m.phase,m.frame,m.angle=1,0,0 end;m.frame=(m.frame+1)%65536;local f=m.frame
        if f<100 then s.patnum=f%8<4 and 150 or 151;if f%32==0 then sink('sound',9)end
        elseif f==100 then
            if f%32==0 then sink('sound',9)end;s.pillar_frames_new=64
            sink('pillar',{x=M.word(m.x+2),y=112,duration=160,patnum=111});sink('pillar',{x=M.word(m.x+46),y=112,duration=160,patnum=111})
        elseif f>164 and f<280 then
            if f<250 then s.patnum=f%8<4 and 150 or 151 elseif f==260 then s.patnum=152 elseif f==270 then s.patnum=153 end
            if f%16==0 then sink('sound',6);local group=(f%64==0 or f%64==32)and 15 or 14;pellet(sink,left,112,64,group,58)end
        elseif f>=280 and bit.band(f,s.b72)==0 then sink('bullet16',{x=left,y=72,angle=1,group=28,patnum=80,speed=44})end
    end
end
function R.hittest(m,s,c,sink,host)
    assert(host and host.hittest,'TH02里香缺少原命中服务');local damage=host.hittest(m.x,48,64,96)
    if damage~=0 then
        s.damage=M.word(s.damage+damage)
        if s.damage<=2260 then sink('sound',4);draw(sink,'draw_white',m.x,m.y,s.patnum)
        else s.killed=1;sink('score',20000);sink('invincibility',200)end;return 1
    end;return 0
end
function R.move(m,s,c,sink)
    local p=s.pos[c.page_back];local f=s.phase_frame
    if m.phase==0 then
        if f<16 then if f%4==0 then pellet(sink,228,112,c.rank>=2 and f%256 or 0,37,M.word(f*4+40))end
        elseif f<116 then p.x=M.word(p.x-1)elseif f<316 then p.x=M.word(p.x+1)
        else if f>=416 then s.phase_frame=16 end;p.x=M.word(p.x-1)end
    elseif m.phase==1 then
        if p.x<192 then p.x=M.word(p.x+1)elseif s.phase_frame>192 then p.x=M.word(p.x-1)else m.phase=2 end
    elseif m.phase==2 then s.phase_frame=0 end
end
function R.update(m,s,c,sink,host)
    s.shot_target_left,s.shot_target_top=M.word(m.x+24),48;s.phase_frame=M.word(s.phase_frame+1)
    if s.killed==0 then R.move(m,s,c,sink);m.x=s.pos[c.page_back].x;if R.hittest(m,s,c,sink,host)==0 then draw(sink,'draw32',m.x,m.y,s.patnum)end;R.fire(m,s,c,sink)
    elseif R.defeat(m,s,c,sink)==1 then return 2 end;return 1
end
return R
