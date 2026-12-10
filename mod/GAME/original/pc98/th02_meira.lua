-- TH02 boss/meira.cpp：二面闪电/道中、40槽花弹、全部九个攻击与残像移动。
local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local M={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function rolled(y,c,negative)y=W.word(y+c.scroll_line);if negative and y<0 then y=W.word(y+400)elseif y>=400 then y=W.word(y-400)end;return y end
local function draw(sink,kind,x,y,pattern,extra)sink(kind,{x=W.word(x),y=W.word(y),patnum=pattern,zoom=extra})end
local function pellet(sink,x,y,angle,group,speed)sink('pellet',{x=W.word(x),y=W.word(y),angle=angle%256,group=group,speed=speed})end
local function palette(c,sink)local colors={};for i=0,15 do local p=assert(c.palette[i]);colors[i]={r=p.r,g=p.g,b=p.b}end;sink('palette',{tone=c.palette_tone,colors=colors})end
function M.new()
    local m={mid_active=0,lightning_next=0,trails={[0]={},[1]={}},trail_active=0,flowers={},flower_patnum=0,flower_fire_i=0,flower_group=0,flower_speed=0,flower_frames=0,
        dir=0,speed1=0,speed2=0,origin_x=0,origin_y=0,target_x=0,target_y=0,step=0,phase=0,pattern=0,bg_frame=0,bg_clip_reset=true,mid_kill_frame=0,kill_frame=0}
    for page=0,1 do for i=0,2 do m.trails[page][i]={x=0,y=0}end end
    for i=0,39 do m.flowers[i]={flag=0,group=0,x=0,y=0,angle=0,frame=0,speed=0,patnum=0,frames_left=0,padding=0}end;return m
end
function M.lightning(m,s,c,random,sink)
    if s.lightning_frame==0 then return end;if s.lightning_frame==1 then m.lightning_next=100 end;s.lightning_frame=(s.lightning_frame+1)%65536
    if s.lightning_frame>=m.lightning_next and(m.lightning_next+8)%65536>s.lightning_frame then
        c.palette_tone=s.lightning_frame%2==1 and 140 or 100;palette(c,sink)
        if(m.lightning_next+7)%65536==s.lightning_frame then c.palette_tone=100;palette(c,sink);m.lightning_next=(m.lightning_next+random:next16()%1024+20)%65536 end
    end
end
function M.bg_update(m,s,c,random,sink,host)
    if m.bg_clip_reset then sink('clip',{left=32,top=0,right=416,bottom=399});m.bg_clip_reset=false;s.spark_accel_x=-1 end
    m.bg_frame=(m.bg_frame+1)%65536
    assert(host and host.stage1_particle_add and host.stage1_particles_render,'TH02二面缺少共享背景粒子服务')
    if m.bg_frame%2==0 then host.stage1_particle_add(random:next16()%640+48,16,random)end
    M.lightning(m,s,c,random,sink);sink('egc_off');sink('grcg',3);host.stage1_particles_render(c,sink)
end
function M.mid_invalidate(m,s,c,sink)
    local p=s.pos[c.page_back];sink('invalidate',{x=p.x,y=p.y,width=64,height=64});local front=s.pos[1-c.page_back];p.x,p.y=front.x,front.y;return m.mid_active
end
function M.mid_kill(m,s,c,sink)
    local p=s.pos[c.page_back]
    if m.mid_kill_frame<48 and m.mid_kill_frame%16==5 then sink('sparks',{x=W.word(p.x+32),y=(p.y+32)%65536,speed=128,count=24,unused=true})end
    local zoom=10+math.floor(m.mid_kill_frame/8);m.mid_kill_frame=W.word(m.mid_kill_frame+1)
    if m.mid_kill_frame>=64 then m.mid_kill_frame,s.phase_frame,s.killed,m.mid_active,s.shot_target_left,s.shot_target_top=0,0,0,0,-1,-1
    else draw(sink,'zoom',p.x,rolled(p.y,c),zoom,2)end
end
function M.mid_fire(s,c,sink)
    if math.fmod(s.phase_frame,8)==0 and math.fmod(s.phase_frame,192)<64 then local p=s.pos[c.page_back];sink('bullet16',{x=W.word(p.x+28),y=W.word(p.y+32),angle=(s.phase_frame*4)%256,group=128,patnum=84,speed=30})end
end
function M.mid_update(m,s,c,sink,host)
    local p=s.pos[c.page_back];s.shot_target_left,s.shot_target_top=216,W.word(p.y+24);s.phase_frame=W.word(s.phase_frame+1)
    if s.phase_frame==1 then for page=0,1 do s.pos[page].x,s.pos[page].y=192,-16 end;s.damage,m.mid_active,s.lightning_frame=0,1,1;return end
    local pattern=math.floor(c.scroll_line/2)%4+137;local top
    assert(host and host.hittest,'TH02二面道中缺少原命中服务')
    if s.phase_frame<320 then
        if s.phase_frame%4==0 then p.y=W.word(p.y+1)end;top=rolled(p.y,c,true)
        if host.hittest(p.x,p.y,64,58)~=0 then sink('sound',4);draw(sink,'draw_white',p.x,top,136);s.damage=W.word(s.damage+1);return end
    else
        if s.killed~=0 then M.mid_kill(m,s,c,sink);return end;M.mid_fire(s,c,sink);top=rolled(p.y,c,true)
        local damage=host.hittest(p.x,p.y,64,58)
        if damage~=0 then
            s.damage=W.word(s.damage+damage)
            if s.damage<=380 or top>=304 then sink('sound',4);draw(sink,'draw_white',p.x,top,136)else sink('sound',2);s.killed=1;sink('score',20000)end;return
        end
        if s.phase_frame>1600 then s.killed=1 end
    end;draw(sink,'draw32',p.x,top,pattern)
end
function M.flowers_invalidate(m,c,sink)
    for i=0,39 do local e=m.flowers[i];if e.flag~=0 then sink('invalidate',{x=e.x,y=e.y,width=32,height=32});if e.flag==2 then e.flag=0 end end end
end
function M.boss_bg(m,s,c,sink)
    local p=s.pos[c.page_back];sink('invalidate',{x=p.x,y=p.y,width=64,height=64})
    if m.trail_active~=0 then for i=0,2 do local t=m.trails[c.page_back][i];if t.x~=p.x and t.y~=p.y then sink('invalidate',{x=t.x,y=t.y,width=64,height=64})end;local front=m.trails[1-c.page_back][i];t.x,t.y=front.x,front.y end end
    local front=s.pos[1-c.page_back];p.x,p.y=front.x,front.y;M.flowers_invalidate(m,c,sink)
end
function M.defeat(m,s,c,sink)
    local p=s.pos[c.page_back];sink('explode',{x=W.word(p.x+24),y=W.word(p.y+24),frame=m.kill_frame});sink('explode',{x=W.word(p.x+24),y=W.word(p.y+24),frame=W.word(m.kill_frame-24)})
    sink('sparks',{x=W.word(p.x+48),y=(p.y+48)%65536,speed=60,count=1,unused=false})
    local zoom=10+trunc(W.word(m.kill_frame-32)/10);m.kill_frame=W.word(m.kill_frame+1);if m.kill_frame>=96 then m.kill_frame=0;return 1 end
    if s.phase_frame<32 then draw(sink,'draw32',p.x,rolled(p.y,c),s.patnum)else draw(sink,'zoom',p.x,rolled(p.y,c),zoom,2)end;return 0
end
function M.hittest(m,s,p,c,sink,host)
    local b=s.pos[c.page_back]
    if b.x<=p.x and W.word(b.x+32)>p.x and W.word(b.y-16)<p.y and W.word(b.y+32)>p.y then p.hit=1 end
    assert(host and host.hittest,'TH02明罗缺少原命中服务');local damage=host.hittest(W.word(b.x+8),b.y,48,48);local top=rolled(b.y,c)
    if damage~=0 then
        s.damage=W.word(s.damage+damage);sink('sound',4);draw(sink,'draw_white',b.x,top,s.patnum)
        if s.damage>=2400 then s.killed=1;sink('score',30000);sink('invincibility',200)end
    else draw(sink,'draw32',b.x,top,s.patnum)end
end
function M.flower_add(m,left,top,angle,group,speed,frames)
    for i=0,39 do local e=m.flowers[i];if e.flag==0 then e.flag,e.group,e.x,e.y,e.angle,e.frame,e.speed,e.patnum,e.frames_left=1,group%256,W.word(left),W.word(top),angle%256,0,speed%256,m.flower_patnum,frames%256;return end end
end
function M.flowers_update(m,p,c,sink)
    for i=0,39 do local e=m.flowers[i]
        if e.flag==1 then
            if e.frames_left>0 then
                draw(sink,'draw16',e.x,rolled(e.y,c),e.patnum);e.frames_left=(e.frames_left-1)%256
                if W.word(e.x-16)<=p.x and e.x>=p.x and W.word(e.y-16)<p.y and e.y>p.y then p.hit=1 end
            elseif e.frame>=32 then
                if m.flower_fire_i%2<=c.rank then pellet(sink,e.x+12,e.y+12,e.angle,e.group,e.speed)end;m.flower_fire_i=(m.flower_fire_i+1)%256;e.flag=2
            else
                if e.frame==0 then sink('sound',10);e.x,e.y=W.word(e.x-8),W.word(e.y-8)end
                draw(sink,'draw32',e.x,rolled(e.y,c),math.floor(e.frame/4)+26);e.frame=(e.frame+1)%256
            end
        end
    end
end
function M.move(m,s,c,dir,dx,dy)
    local p=s.pos[c.page_back]
    if dir==0 then p.x=math.min(368,W.word(p.x+dx))else p.x=math.max(16,W.word(p.x-dx))end;p.y=W.word(p.y+dy)
    M.flower_add(m,W.word(p.x+12),W.word(p.y+12),0,m.flower_group,m.flower_speed,m.flower_frames)
end
function M.pattern_1483b(m,s,p,c,r,sink)
    local f=s.phase_frame
    if f<10 then return elseif f==10 then sink('sound',9);s.patnum=142;return elseif f<50 then return elseif f==50 then sink('sound',3);s.patnum=143;return end
    if f<=90 then local b=s.pos[c.page_back];b.y=W.word(b.y+6);return end;s.patnum,s.phase_frame=141,0
end
function M.pattern_148fd(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<20 then return end;local b=s.pos[c.page_back];local top=b.y
    if f==20 then m.dir=W.word(b.x+16)<p.x and 1 or 0;s.patnum,m.flower_frames,m.flower_patnum,m.flower_group,m.flower_speed=m.dir+144,16,121-m.dir,25,64
    elseif f<=32 then M.move(m,s,c,m.dir,-8,-8);m.flower_frames=W.word(m.flower_frames+2)
    elseif f<56 then s.patnum=141
    elseif f==56 then s.patnum,m.flower_patnum,m.flower_frames=145-m.dir,m.dir+120,16
    elseif f==57 then M.move(m,s,c,m.dir,8,-8);m.flower_frames=W.word(m.flower_frames+2);if top>48 then s.phase_frame=56 end
    elseif f<80 then s.patnum=141
    elseif f==80 then s.patnum,m.flower_patnum,m.flower_frames=149-m.dir,121-m.dir,16
    elseif b.x>32 and b.x<352 then M.move(m,s,c,m.dir,8,8);m.flower_frames=W.word(m.flower_frames+2)
    elseif top>48 then b.y=W.word(b.y-2);s.patnum=141 else s.phase_frame=0 end
end
function M.pattern_14a39(m,s,p,c,r,sink)
    local f=s.phase_frame;local b=s.pos[c.page_back]
    if f<50 then return elseif f==50 then sink('sound',9);s.patnum,m.flower_group=142,s.b6e;return elseif f<99 then return
    elseif f==99 then sink('sound',3);s.patnum,m.flower_patnum,m.flower_frames=149-m.dir,m.dir+120,80;return end
    if f<120 then M.move(m,s,c,m.dir,-8,8);m.flower_frames=W.word(m.flower_frames-1);return end
    if f<136 then s.patnum,m.flower_patnum=144+m.dir,121-m.dir;m.flower_frames=W.word(m.flower_frames-1);if f==135 then sink('sound',3)end;return end
    if f<156 then M.move(m,s,c,m.dir,-8,-8);m.flower_frames=W.word(m.flower_frames-1);return end
    if b.x~=192 then s.patnum=141;b.x=W.word(b.x+(m.dir==0 and 2 or-2));return end;s.phase_frame=0
end
function M.pattern_14b33(m,s,p,c,r,sink)
    local f=s.phase_frame;local b=s.pos[c.page_back]
    if f<50 then return elseif f==50 then sink('sound',9);s.patnum=142;return elseif f<99 then return elseif f==99 then sink('sound',3);s.patnum,m.speed1=143,32;return end
    if f<116 then if f%2==1 then pellet(sink,b.x+24,b.y+32,64,s.b6f,m.speed1);m.speed1=W.word(m.speed1+11)end;return end;s.patnum,s.phase_frame=141,0
end
function M.pattern_14bc2(m,s,p,c,r,sink)
    local f=s.phase_frame;local b=s.pos[c.page_back]
    if f<50 then return elseif f==50 then sink('sound',9);s.patnum,m.flower_group=142,26;return elseif f<99 then return elseif f==99 then sink('sound',3);s.patnum,m.speed2=143,32;return end
    if f<120 then
        if f%2==1 then pellet(sink,b.x+24,b.y+32,0,s.group,m.speed2);m.speed2=W.word(m.speed2+11)end
        if b.x~=192 then b.x=W.word(b.x+(b.x<192 and 8 or-8))end;return
    end;s.patnum,s.phase_frame=141,0
end
function M.pattern_14c76(m,s,p,c,r,sink)
    local f=s.phase_frame;local b=s.pos[c.page_back]
    if f<50 then return elseif f==50 then m.dir=W.word(b.x+16)<p.x and 1 or 0;sink('sound',9);s.patnum,m.flower_group,m.flower_speed=142,26,48;return elseif f<99 then return
    elseif f==99 then sink('sound',3);s.patnum,m.flower_patnum,m.flower_frames=m.dir+148,m.dir+120,20;return end
    if f<116 then M.move(m,s,c,m.dir,-8,8);m.flower_frames=W.word(m.flower_frames+2);return end
    if f<136 then s.patnum,m.flower_patnum,m.flower_frames=149-m.dir,121-m.dir,20;if f==135 then sink('sound',3)end;return end
    if f<152 then M.move(m,s,c,m.dir,8,8);m.flower_frames=W.word(m.flower_frames+2);return end
    if f<172 then s.patnum,m.flower_patnum,m.flower_frames=145-m.dir,m.dir+120,20;if f==171 then sink('sound',3)end;return end
    if f<188 then M.move(m,s,c,m.dir,8,-8);m.flower_frames=W.word(m.flower_frames+2);return end
    if f<208 then s.patnum,m.flower_patnum,m.flower_frames=m.dir+144,121-m.dir,20;if f==207 then sink('sound',3)end;return end
    if f<224 then M.move(m,s,c,m.dir,-8,-8);m.flower_frames=W.word(m.flower_frames+2);return end;s.patnum,s.phase_frame=141,0
end
local function fire_df(m,s,c,sink)local b=s.pos[c.page_back];sink('sound',3);s.patnum=143;pellet(sink,b.x+24,b.y+32,0,s.group,74)end
function M.pattern_14e30(m,s,p,c,r,sink)
    local f=s.phase_frame
    if f<50 then return elseif f==50 then sink('sound',9);s.patnum,m.flower_group=142,26;return elseif f<99 then return elseif f==99 then fire_df(m,s,c,sink);return end
    if f<108 then s.patnum=142;return elseif f==108 then fire_df(m,s,c,sink);return elseif f<116 then s.patnum=142;return elseif f==116 then fire_df(m,s,c,sink);return end;s.patnum,s.phase_frame=141,0
end
function M.pattern_14e9d(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<50 then return end
    if f==50 then sink('sound',9);s.patnum=142;assert(s.special,'TH02明罗缺少共享特殊弹参数').u3=5
    elseif f>=99 then local b=s.pos[c.page_back];s.patnum=146
        for i=0,2 do sink('bullet16',{x=W.word(b.x+24),y=W.word(b.y+24),angle=r:next8(),group=135,patnum=i%2+122,speed=54})end;s.phase_frame,m.trail_active=0,1
    end
end
function M.pattern_14f16(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<50 then return end;local b=s.pos[c.page_back];local trails=m.trails[c.page_back]
    if f%8==0 then trails[0].x,trails[0].y=trails[1].x,trails[1].y;trails[1].x,trails[1].y=trails[2].x,trails[2].y;trails[2].x,trails[2].y=b.x,b.y end
    if f==50 then
        for i=0,2 do trails[i].x,trails[i].y=b.x,b.y end;m.target_x,m.target_y=r:next16()%320+32,r:next8()+16;m.origin_x,m.origin_y,m.step=b.x,b.y,1
    elseif f<=114 then
        local dx=trunc(W.word(W.word(m.target_x-m.origin_x)*m.step)/64);local top=trunc(W.word(W.word(m.target_y-m.origin_y)*m.step)/64)
        b.x,b.y=W.word(dx+m.origin_x),W.word(top+m.origin_y);m.step=W.word(m.step+1)
    -- 原f==114的音效分支被上面的<=114覆盖，保留其不可达行为。
    elseif f<164 then return
    else s.patnum=146;for i=0,1 do sink('bullet16',{x=W.word(b.x+24),y=W.word(b.y+24),angle=r:next8(),group=135,patnum=i+122,speed=54})end;s.phase_frame=0 end
    for i=0,2 do local t=trails[i];if t.x~=b.x and t.y~=b.y then sink('draw_plane',{x=t.x,y=rolled(t.y,c),patnum=147,color=14})end end
end
local patterns={{'1483b','148fd','14a39','14b33'},{'14bc2','14c76','14e30'},{'14e9d','14f16'}}
function M.update(m,s,p,c,random,sink,host)
    local b=s.pos[c.page_back];s.phase_frame=W.word(s.phase_frame+1);s.shot_target_left,s.shot_target_top=W.word(b.x+40),W.word(b.y+40)
    if s.killed~=0 then if M.defeat(m,s,c,sink)==1 then return 2 end
    else
        local list=assert(patterns[m.phase+1],'TH02明罗阶段越界');local key=assert(list[m.pattern+1],'TH02明罗攻击索引越界');M['pattern_'..key](m,s,p,c,random,sink)
        if s.phase_frame==0 then
            if m.phase==0 then m.pattern=(m.pattern+1)%256;if m.pattern>3 then m.pattern=0 end;if s.damage>700 and m.pattern~=1 then m.phase,m.pattern=(m.phase+1)%256,0 end
            elseif m.phase==1 then m.pattern=(m.pattern+1)%256;if m.pattern>2 then m.pattern=0 end;if s.damage>1500 then m.phase,m.pattern=(m.phase+1)%256,0 end
            else m.pattern=1 end
        end;M.hittest(m,s,p,c,sink,host)
    end
    M.flowers_update(m,p,c,sink);return 1
end
function M.finish(m,s,c,sink,host)
    assert(host and host.dialog and host.stage_bonus,'TH02明罗离场缺少原对话/结算服务');host.dialog('pre',c,sink);host.dialog('postboss',c,sink);host.stage_bonus(c,sink);sink('key_delay');sink('overlay_leave');c.stage_id=c.stage_id+1;s.spark_accel_x=0
end
function M.init(m,s,c,sink,host)
    assert(host and host.dialog and host.fade,'TH02明罗出场缺少原对话/渐变服务');s.patnum=141;host.dialog('pre',c,sink);host.dialog('stage2_pre_intro',c,sink)
    for page=0,1 do s.pos[page].x,s.pos[page].y=192,48 end;host.fade('white_out',1,c,sink);draw(sink,'draw32',s.pos[c.page_back].x,rolled(48,c),s.patnum)
    sink('music_command',{command=1,argument=0});sink('music_load',{filename='boss4.m',mode=0x600});sink('music_command',{command=0,argument=0});host.fade('white_in',1,c,sink)
    host.dialog('preboss',c,sink);host.dialog('post',c,sink);s.damage,s.killed=0,0;assert(s.special,'TH02明罗缺少共享特殊弹参数').u3=2
    s.angle_1e510,m.phase,m.pattern,m.trail_active=0,0,0,0;s.b6e,s.b6f,s.group=26,c.rank~=0 and 21 or 9,c.rank~=0 and 23 or 11
end
return M
