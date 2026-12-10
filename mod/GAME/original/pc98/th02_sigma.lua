-- TH02 boss/sigma.cpp：Extra道中图块、16圆形池、九阶段Evil Eye Σ及原击破光束。
local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local M={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function pellet(o,x,y,a,g,v)o('pellet',{x=W.word(x),y=W.word(y),angle=a%256,group=g,speed=W.word(v)})end
local function bullet(o,x,y,a,g,p,v)o('bullet16',{x=W.word(x),y=W.word(y),angle=a%256,group=g,patnum=p,speed=W.word(v)})end
local function pillar(o,x,y)o('pillar',{x=W.word(x),y=W.word(y),duration=1,patnum=111})end
local function rect(o,x,y,p)o('draw_rect',{x=W.word(x),y=W.word(y),patnum=p})end
local function circle(o,x,y,r,fill)o(fill and 'circle_fill'or 'circle',{x=W.word(x),y=W.word(y),radius=r})end
local function pos(s,c)return s.pos[c.page_back]end
function M.new()
    local m={mid_active=0,bullet_x=0,bullet_y=0,x=0,y=0,mid_spread=0,circle_mask=0,circle_shrink=0,beam_w=0,beam_vram_left=0,beam_vram_right=0,beam_left=0,beam_right=0,
        frames_15d56=0,velocity_15d56=0,velocity_15ef7=0,cx_15f95=0,cy_15f95=0,angle_15f95=0,left_1619c=0,round_1619c=0,pillar_i=0,velocity_16421={x=0,y=0},left1_16421=0,top_16421=0,vx2_16421=0,left2_16421=0,velocity_165a5=0,angle_16650=0,phase=0,patterns_done=0,pattern=0,phase_damage=0,ring_angle=0,functions={},tiles={},circles={}}
    for i=0,29 do m.tiles[i]={flag=0,frame=0,x=0,y=0,group=0,angle=0,speed=0,padding=0}end
    for i=0,15 do m.circles[i]={flag=0,frame=0,x=0,y=0,radius_max=0,cel=0,radius=0}end;return m
end
function M.tile_add(m,x,y,g,a,v)
    if y<0 then y=W.word(y+400)elseif y>=400 then y=W.word(y-400)end
    for i=0,29 do local e=m.tiles[i];if e.flag==0 then e.flag,e.frame,e.x,e.y,e.group,e.angle,e.speed=1,0,W.word(x),y,g%256,a%256,v%256;return end end
end
function M.tiles_update(m,c,o)
    local images={[0]=0,1,2,16,17,18,9}
    for i=0,29 do local e=m.tiles[i];if e.flag~=0 then e.frame=(e.frame+1)%256;if e.frame%8==0 then
        o('tile_both',{x=e.x,y=e.y,patnum=assert(images[e.flag])});e.flag=(e.flag+1)%256
        if e.flag>=7 then e.y=W.word(e.y-c.scroll_line);if e.y<0 then e.y=W.word(e.y+400)end;pellet(o,e.x+4,e.y+4,e.angle,e.group,e.speed);e.flag=0 end
    end end end
end
function M.mid_invalidate(m)return m.mid_active end
function M.mid_update(m,s,c,o)
    s.phase_frame=W.word(s.phase_frame+1);local f=s.phase_frame
    local function cross(x,y,g)
        if m.mid_spread==0 then M.tile_add(m,x,y,g,0,100)else for _,q in ipairs({{x-m.mid_spread,y},{x,y-m.mid_spread},{m.mid_spread+x,y},{x,y+m.mid_spread}})do M.tile_add(m,q[1],q[2],g,0,100)end end;m.mid_spread=(m.mid_spread+16)%256
    end
    if f==1 then m.mid_spread,m.mid_active=0,1
    elseif f<96 then if math.fmod(f,16)==0 then cross(128,128,33)end
    elseif f==96 then m.mid_spread=0
    elseif f<192 then if math.fmod(f,16)==0 then cross(304,0,36)end
    elseif f==192 then m.mid_spread=0
    elseif f<288 then if math.fmod(f,16)==0 then cross(192,336,37)end end
    if f>420 then s.phase_frame,m.mid_active=0,0 end;M.tiles_update(m,c,o)
end
function M.circle_add(m,x,y,r,o)
    x,y,r=W.word(x),W.word(y),W.word(r)
    if x>0 and x<444 and y>0 and y<400 then for i=0,15 do local e=m.circles[i];if e.flag==0 then e.flag,e.frame,e.x,e.y,e.radius_max,e.cel,e.radius=1,0,x,y,r,26,64;o('sound',9);return 0 end end end;return 1
end
function M.circles_advance(m)for i=0,15 do local e=m.circles[i];if e.flag==2 then e.flag=3 end end end
function M.circles_update(m,p,c,o)
    for i=0,15 do local e=m.circles[i];if e.flag~=0 then
        e.frame=(e.frame+1)%256
        if e.flag==1 then
            if bit.band(e.frame,m.circle_mask)==0 then e.cel=(e.cel+1)%256;if e.cel>=34 then e.flag=(e.flag+1)%256;o('sound',3)end;e.frame,e.radius=0,(e.radius-8)%256;o('grcg',15);circle(o,e.x,e.y,e.radius);o('grcg_off')end
            if e.flag==1 then rect(o,e.x-16,e.y-16,e.cel)end
        elseif e.flag==3 then
            if c.page_back==i%2 then o('grcg',15);circle(o,e.x,e.y,e.radius,true);o('grcg_off');if e.radius<e.radius_max then e.radius=(e.radius+16)%256 end end
            if e.frame>32 then e.flag,e.frame,e.radius_max,e.radius=(e.flag+1)%256,0,e.radius,8 end
            local q=p.pos[c.page_front];if W.word(e.x-e.radius+m.circle_shrink)<q.x and W.word(e.x+e.radius-m.circle_shrink-32)>q.x and W.word(e.y-e.radius+m.circle_shrink)<q.y and W.word(e.y+e.radius-m.circle_shrink-32)>q.y then p.hit=1 end
        elseif e.flag==4 then
            if c.page_back==i%2 then o('grcg',15);circle(o,e.x,e.y,e.radius_max,true);o('grcg_off');o('grcg',0);circle(o,e.x,e.y,e.radius,true);o('grcg_off');if e.radius>=e.radius_max then e.flag=0 else e.radius=(e.radius+16)%256 end end
        end
    end end
end
function M.put(m,s,c,o)rect(o,m.x,m.y,s.patnum);rect(o,m.x+64,m.y,s.patnum+1)end
function M.hittest(m,s,p,c,o,h)
    local old=s.patnum
    if s.killed==0 then local q=pos(s,c);local damage=assert(h.hittest)(W.word(q.x+36),W.word(q.y+32),56,32);if damage~=0 then s.patnum,s.damage=130,W.word(s.damage+damage)end
        local f=p.pos[c.page_front];if f.x>W.word(m.x+8)and f.x<W.word(m.x+88)and f.y>m.y and f.y<W.word(m.y+64)then p.hit=1 end
    end;M.put(m,s,c,o);s.patnum=old
end
function M.bg(m,s,c,o)
    local b,f=pos(s,c),s.pos[c.page_front];b.x,b.y=f.x,f.y;o('egc_off');o('grcg',0);o('byte_box',{left=4,top=16,right=51,bottom=383});o('grcg_off');M.circles_advance(m)
end
local function beam(m,c,o,color)o('grcg',color);o('byte_box',{left=m.beam_vram_left,top=16,right=m.beam_vram_right,bottom=383});o('grcg_off')end
local function beam_hit(m,p,c)local f=p.pos[c.page_front];if f.x>m.beam_left and f.x<m.beam_right then p.hit=1 end end
function M.defeat(m,s,p,c,o)
    local f=s.phase_frame
    if f<10 then M.put(m,s,c,o);return 0 end
    if f==10 then m.beam_w=8;M.put(m,s,c,o);o('sound',9)
    elseif f<90 then
        M.put(m,s,c,o);if c.page_back==0 then o('grcg',15);circle(o,m.x+64,m.y+64,24,true);o('grcg_off')end
        if f>=50 and c.page_back~=0 then o('grcg',15);o('vline',{x=W.word(m.x+64),top=16,bottom=383});o('grcg_off')end;if f==89 then o('sound',3)end
    elseif f<100 then
        o('grcg',15);o('byte_box',{left=trunc(W.word(m.x+64-m.beam_w)/8),top=16,right=trunc(W.word(m.beam_w+m.x+64)/8),bottom=383});o('grcg_off')
        local x=p.pos[c.page_front].x;if W.word(m.x+56-m.beam_w)<x and x<W.word(m.beam_w+m.x+40)then p.hit=1 end;m.beam_w=(m.beam_w+8)%256;M.put(m,s,c,o)
    elseif f==100 then m.beam_left,m.beam_right=W.word(m.x+56-m.beam_w),W.word(m.beam_w+m.x+40);m.beam_vram_left,m.beam_vram_right=trunc(W.word(m.x+64-m.beam_w)/8)%256,(trunc(W.word(m.beam_w+m.x+64)/8)-1)%256;s.patnum=134
    elseif f<=140 then beam(m,c,o,15);M.put(m,s,c,o);beam_hit(m,p,c)
    elseif f<180 then beam(m,c,o,15);if math.fmod(f,10)==0 then s.patnum=W.word(s.patnum+2)end;M.put(m,s,c,o);beam_hit(m,p,c);local i=f%2;o('graph_scroll',{line1=(400-c.scroll_line)%65536,adr1=(c.scroll_line*40+i)%65536,adr2=i});c.slowdown=2
    elseif f<=220 then c.slowdown=1;beam(m,c,o,15);beam_hit(m,p,c)
    elseif f<224 then beam(m,c,o,0)else return 1 end;return 0
end
function M.pattern_15d56(m,s,p,c,r,o)
    local f=s.phase_frame;if f<20 then return end;local q=pos(s,c)
    if f==20 then m.frames_15d56,m.velocity_15d56=0,p.x<208 and 1 or -1 end;if f%4==0 then o('sound',3)end
    local function shot(a)local x=r:next8()%128+m.x;local v=r:next8()%32+30;pellet(o,x,m.y+64,a,32,v)end
    if f<148 then q.x=W.word(q.x+m.velocity_15d56);if f%2==1 then shot(64)end
    elseif f<212 then q.x=W.word(q.x-m.velocity_15d56*4);if f%2==1 then shot(64)end
    elseif f<340 then q.x=W.word(q.x+m.velocity_15d56);if f%2==1 then shot(64)end
    elseif f<440 then m.frames_15d56=(m.frames_15d56+1)%256;local a=(r:next8()%(m.frames_15d56*2)+64-m.frames_15d56)%256;if f%4==0 then for i=0,2 do shot(a)end end else s.phase_frame=0 end
end
function M.pattern_15e84(m,s,p,c,r,o)
    local f=s.phase_frame;if f<100 then return end
    if f==100 then m.circle_mask,m.circle_shrink=7,4;M.circle_add(m,128,320,64,o)elseif f==120 then M.circle_add(m,320,320,64,o)
    elseif f>130 and f<150 and f%4==0 then pellet(o,m.bullet_x,m.bullet_y,0,23,120)end;if f>200 then s.phase_frame=0 end
end
function M.move_15ef7(m,s,p,c)
    local f=s.phase_frame;if f<50 then return 1 end;if f==50 then m.velocity_15ef7=p.x<208 and 1 or -1 end;local q=pos(s,c)
    if f<114 then q.x,q.y=W.word(q.x+m.velocity_15ef7),W.word(q.y+1)elseif f<242 then q.x=W.word(q.x-m.velocity_15ef7)elseif f<306 then q.x,q.y=W.word(q.x+m.velocity_15ef7),W.word(q.y-1)else s.phase_frame=0 end;return 0
end
function M.pattern_15f6f(m,s,p,c,r,o)if M.move_15ef7(m,s,p,c)~=0 then return end;if s.phase_frame%32==0 then pellet(o,m.bullet_x,m.bullet_y,r:next8(),39,85)end end
function M.pattern_16176(m,s,p,c,r,o)if M.move_15ef7(m,s,p,c)~=0 then return end;if s.phase_frame%8==0 then pellet(o,m.bullet_x,m.bullet_y,r:next8(),37,50)end end
function M.pattern_15f95(m,s,p,c,r,o)
    local f=s.phase_frame;if f<50 then return end;if f==50 then o('sound',9)end;if f<100 then s.patnum=c.page_back*4+128;return end
    if f==100 then m.cx_15f95,m.cy_15f95,m.circle_mask,m.circle_shrink,m.angle_15f95,s.patnum=W.word(p.x+16),W.word(p.y+16),3,-4,0,128 end
    if f<130 then
        if f%8==0 then o('grcg',15);circle(o,m.cx_15f95,m.cy_15f95,112)elseif f%8==2 then o('grcg',0);circle(o,m.cx_15f95,m.cy_15f95,112)end;o('grcg_off')
    elseif f<450 then
        if c.page_back==0 then o('grcg',15);circle(o,m.cx_15f95,m.cy_15f95,112);o('grcg_off')end
        if f>=150 then if math.fmod(f,12)==0 then
            for i=0,1 do local dx,dy=W.polar(m.angle_15f95+i*128,112);M.circle_add(m,W.word(m.cx_15f95+dx),W.word(m.cy_15f95+dy),24,o)end;m.angle_15f95=(m.angle_15f95-16)%256
        end;if f>=200 and f%16==0 then pellet(o,m.bullet_x,m.bullet_y,r:next8(),39,80)end end
    elseif c.page_back==0 then o('grcg',0);circle(o,m.cx_15f95,m.cy_15f95,112);o('grcg_off');s.phase_frame=0 end
end
function M.pattern_1619c(m,s,p,c,r,o)
    local f=s.phase_frame;if f<50 then return end;if f==50 then o('sound',9)end;if f<100 then s.patnum=c.page_back*4+128;return end
    if f==100 then s.patnum,m.left_1619c,m.round_1619c,s.special.u3=128,32,0,1 end
    if f%16==0 then
        bullet(o,m.left_1619c,24,64,135,m.round_1619c+122,64);bullet(o,432-m.left_1619c,24,64,135,m.round_1619c+122,64);m.left_1619c=W.word(m.left_1619c+16)
        if m.left_1619c==224 then s.pillar_frames_new=32;pillar(o,m.x+60,m.bullet_y);s.pillar_frames_new=48;pillar(o,m.x+44,m.bullet_y);pillar(o,m.x+76,m.bullet_y);s.pillar_frames_new=100;pillar(o,m.x+28,m.bullet_y);pillar(o,m.x+92,m.bullet_y);s.pillar_frames_new=16 end
        if m.left_1619c>=432 then m.left_1619c,m.round_1619c=32,(m.round_1619c+1)%256;if m.round_1619c>=2 then s.phase_frame=0 end end
    end
end
function M.pattern_162d3(m,s,p,c,r,o)
    if M.move_15ef7(m,s,p,c)~=0 then return end;local f=s.phase_frame;local offsets={[0]=60,44,76,28,92}
    local function column(increment)pillar(o,assert(offsets[m.pillar_i])+m.x,m.bullet_y);if increment then m.pillar_i=W.byte(m.pillar_i+1)end end
    if f==100 then m.pillar_i=0 elseif f==114 or f==242 then column(true)elseif f==118 or f==246 then column(true);column(true)elseif f==122 or f==250 then column(true);column(false);m.pillar_i=0
    elseif f>120 and f<240 and f%16==0 then for i=0,5 do bullet(o,m.bullet_x,m.bullet_y,144+i*16,135,i%2+122,60)end end
end
function M.pattern_16421(m,s,p,c,r,o)
    local f=s.phase_frame;if f<50 then return end;if f==50 then o('sound',9)end;if f<100 then s.patnum=c.page_back*4+128;return end
    if f==100 then local a=W.angle(m.bullet_x,m.bullet_y,W.word(p.x+16),W.word(p.y+16));local v=m.velocity_16421;v.x,v.y=W.polar(a,48);m.vx2_16421,s.patnum,m.left1_16421,m.left2_16421,m.circle_shrink,m.circle_mask,m.top_16421=W.word(-v.x),128,m.bullet_x,m.bullet_x,-4,3,m.bullet_y end
    if f%8==0 then
        local first=M.circle_add(m,m.left1_16421,m.top_16421,48,o);local second=M.circle_add(m,m.left2_16421,m.top_16421,48,o);if second~=0 and first~=0 then s.phase_frame=0 end
        m.left1_16421,m.left2_16421,m.top_16421=W.word(m.left1_16421+m.velocity_16421.x),W.word(m.left2_16421+m.vx2_16421),W.word(m.top_16421+m.velocity_16421.y)
        local x=W.word(p.x+16);if x>m.left1_16421 then m.left1_16421=W.word(m.left1_16421+16)elseif x<m.left1_16421 then m.left1_16421=W.word(m.left1_16421-16)end
        if x>m.left2_16421 then m.left2_16421=W.word(m.left2_16421-16)elseif x<m.left2_16421 then m.left2_16421=W.word(m.left2_16421+16)end;pellet(o,m.bullet_x,m.bullet_y,r:next8(),37,60)
    end
end
function M.pattern_16555(m,s,p,c,r,o)
    if M.move_15ef7(m,s,p,c)~=0 then return end;local f=s.phase_frame;if f==50 then m.circle_mask=7 end
    if f%64==32 then M.circle_add(m,W.word(p.x+16),W.word(p.y+16),48,o)end;if f%64==0 then pellet(o,m.bullet_x,m.bullet_y,r:next8(),39,60)end
end
function M.move_165a5(m,s,p,c)
    local f=s.phase_frame;if f<50 then return 1 end;if f==50 then m.velocity_165a5=p.x<208 and 2 or -2 end;local q=pos(s,c)
    if f<130 then q.x=W.word(q.x+m.velocity_165a5)elseif f<290 then q.x=W.word(q.x-m.velocity_165a5)elseif f<370 then q.x=W.word(q.x+m.velocity_165a5)else s.phase_frame=0 end;return 0
end
function M.pattern_16606(m,s,p,c,r,o)
    if M.move_165a5(m,s,p,c)~=0 then return end;local f=s.phase_frame;if f==50 then m.circle_mask=7 end;if f%64==0 then M.circle_add(m,W.word(p.x+16),W.word(p.y+16),48,o)end;if f%8==0 then pellet(o,m.bullet_x,m.bullet_y,0,38,70)end
end
function M.pattern_16650(m,s,p,c,r,o)
    if M.move_165a5(m,s,p,c)~=0 then return end;local f=s.phase_frame;if f==50 then m.angle_16650=0 end;if f%8==0 then bullet(o,m.bullet_x,m.bullet_y,m.angle_16650,36,86,80);m.angle_16650=(m.angle_16650+8)%256 end
end
function M.pattern_1668e(m,s,p,c,r,o)
    if M.move_165a5(m,s,p,c)~=0 then return end;local f=s.phase_frame;if f==50 then m.circle_mask=7 end;if f%32==0 then M.circle_add(m,W.word(p.x+16),W.word(p.y+16),48,o)end;if f%32==16 then pellet(o,m.bullet_x,m.bullet_y,r:next8(),37,60)end
end
function M.run_patterns(m,s,p,c,r,o,n)
    if m.pattern>=0 and m.pattern<=2 then local fn=assert(m.functions[m.pattern],'TH02 Σ原函数表未初始化');M['pattern_'..fn](m,s,p,c,r,o)end
    if s.phase_frame==0 then m.pattern=(m.pattern+1)%256;if m.pattern>=n then m.pattern,m.patterns_done=0,1 end
        if s.damage>=m.phase_damage then s.damage,m.phase,m.pattern,m.patterns_done=0,(m.phase+1)%256,0,0 end
    end
end
local function phase_start(m,s,a,b)m.pattern,s.phase_frame,m.phase,m.patterns_done=0,0,(m.phase+1)%256,0;m.functions[0],m.functions[1]=a,b end
function M.update(m,s,p,c,r,o,h)
    local q=pos(s,c);m.x,m.y,m.bullet_x,m.bullet_y=q.x,q.y,W.word(q.x+60),W.word(q.y+60);s.phase_frame=W.word(s.phase_frame+1);s.shot_target_left,s.shot_target_top=m.bullet_x,m.bullet_y
    if c.stage_frame%2==0 then m.ring_angle=(m.ring_angle+8)%256;o('grcg',4);for i=0,1 do o('circle_dots',{x=224,y=200,radius=(m.ring_angle+i*128)%256,step=c.reduce_effects and 16 or 2})end;o('grcg_off')end
    if s.killed~=0 then if M.defeat(m,s,p,c,o)~=0 then return 2 end;M.circles_update(m,p,c,o);return 1 end
    if m.phase==0 then if s.phase_frame>50 then phase_start(m,s,'15d56','15e84');m.functions[2],m.phase_damage='15f6f',1800 end
    elseif m.phase==1 then M.run_patterns(m,s,p,c,r,o,3)
    elseif m.phase==2 then phase_start(m,s,'15f95','16176');m.phase_damage=1800
    elseif m.phase==3 then M.run_patterns(m,s,p,c,r,o,2)
    elseif m.phase==4 then phase_start(m,s,'1619c','162d3');m.phase_damage=1800
    elseif m.phase==5 then M.run_patterns(m,s,p,c,r,o,2)
    elseif m.phase==6 then phase_start(m,s,'16421','16555');m.phase_damage=1800
    elseif m.phase==7 then M.run_patterns(m,s,p,c,r,o,2)
    elseif m.phase==8 then phase_start(m,s,'16606','16650');m.functions[2],m.phase_damage='1668e',5000
    elseif m.phase==9 then M.run_patterns(m,s,p,c,r,o,3);if s.damage>=1300 then s.killed,s.phase_frame=1,0;o('score_direct',300000)end end
    m.x,m.y=q.x,q.y;M.hittest(m,s,p,c,o,h);s.sigma_frame=(s.sigma_frame+1)%4294967296;M.circles_update(m,p,c,o);return 1
end
function M.init(m,s,p,c,o,h)
    assert(h and h.intro_player and h.dialog and h.fade and h.clear_bullets and h.clear_shots,'TH02 Σ缺少原入场服务')
    h.intro_player();o('tile_mode','none');h.dialog('pre');o('patterns_clean',{first=128,last=192});o('patterns_load',{first=128,filename='stage5b1.bft'});o('patterns_append','stage5b2.bft');o('clip',{left=32,top=0,right=416,bottom=399});h.dialog('extra_pre_intro')
    for page=0,1 do s.pos[page].x,s.pos[page].y=160,48 end;m.x,m.y,s.damage,s.phase_frame,s.patnum,m.phase,m.circle_mask=160,48,0,0,128,0,7;h.clear_bullets();h.clear_shots();h.fade('white_out',1);M.put(m,s,c,o)
    o('music_command',{command=1,argument=0});o('music_load',{filename='boss5.m',mode=0x600});o('music_command',{command=0,argument=0});h.fade('white_in',1);h.dialog('preboss');h.dialog('post')
end
function M.finish(m,s,p,c,o,h)
    h.dialog('pre');h.dialog('postboss');assert(h.extra_bonus)();o('key_delay');assert(h.extra_clear,'TH02 Σ缺少原Extra记录和结束交接服务')(m,s,p,c)
end
return M
