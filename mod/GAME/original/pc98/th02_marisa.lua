-- TH02 boss/marisa.cpp：四面道中、四魔法球和本体全部攻击；保留原共享页及有符号BYTE。
local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local M={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function draw(out,k,x,y,p)out(k,{x=W.word(x),y=W.word(y),patnum=p})end
local function pellet(out,x,y,a,g,v)out('pellet',{x=W.word(x),y=W.word(y),angle=a%256,group=g,speed=W.word(v)})end
local function bullet(out,x,y,a,g,p,v)out('bullet16',{x=W.word(x),y=W.word(y),angle=a%256,group=g,patnum=p,speed=W.word(v)})end
local function roll(y,c)y=W.word(y+c.scroll_line);if y>=400 then y=W.word(y-400)end;return y end
local function body(m,out)draw(out,'draw_rect',m.x,m.y,m.patnum);draw(out,'draw_rect',m.x+48,m.y,m.patnum+1)end
function M.new()
    local m={phase=0,dir=0,mid_bullet_top=0,x=0,y=0,mid_active=0,mid_pattern=0,mid_patterns_done=0,mid_kill_frame=0,defeat_frame=0,vulnerable=0,drift_angle=2,drift_sign=1,
        state_sum=0,bg_col=0,pattern=0,cycle=0,patterns_seen=0,bg_top=0,initial_fan=0,angle7f=0,angle80=0,dir81=0,cx=0,cy=0,angle86=0,angle87=0,angle88=0,byte89=0,dx=0,dy=0,rounds=0,bits={}}
    for i=0,3 do m.bits[i]={pos={[0]={x=0,y=0},[1]={x=0,y=0}},hits=0,state=0,hit=0,radius=0,speed=0,angle=0,spin=0,flash_frame=0}end;return m
end
function M.stage_bg(m,s,c,out)
    if c.page_back==0 then
        out('egc_on');for _,q in ipairs({{0x4a0,0xfff7},{0x4a2,0x3ff},{0x4a8,0xffff},{0x4ac,0},{0x4ae,15},{0x4a4,0x1100}})do out('egc_register',{port=q[1],value=q[2]})end
        out('invalidate',{x=176,y=156,width=96,height=96});out('tiles_render');out('egc_register',{port=0x4a4,value=0x08fc})
        m.bg_top=W.word(152+c.scroll_line);if m.bg_top>=400 then m.bg_top=W.word(m.bg_top-400)end;local top=m.bg_top
        for row=0,5 do for col=0,5 do out('tile',{x=176+col*16,y=top,patnum=row*16+col})end;top=W.word(top+16);if top>=400 then top=W.word(top-400)end end;out('egc_off')
    end
end
function M.mid_invalidate(m,s,c,out)
    local back,front=s.pos[c.page_back],s.pos[c.page_front];out('invalidate',{x=back.x,y=back.y,width=64,height=64});back.x,back.y=front.x,front.y;return m.mid_active
end
local function mid_turn(m,s,r)s.phase_frame,s.patnum,m.dir,m.mid_pattern=2,148,W.word(-m.dir),r:next8()%5 end
function M.mid_update(m,s,p,c,r,out,h)
    s.shot_target_left,s.shot_target_top=W.word(m.x+24),W.word(m.y+24);s.phase_frame=W.word(s.phase_frame+1);local back=s.pos[c.page_back]
    if s.phase_frame==1 then
        local x=m.dir==0 and 64 or 320;s.patnum=m.dir==0 and 150 or 149;for page=0,1 do s.pos[page].x,s.pos[page].y=x,-16 end
        -- 初帧源程序把回写指针固定到page 0。
        back=s.pos[0];m.back_page=0;s.damage,s.killed,s.b6b,m.phase,m.dir,m.mid_patterns_done,m.mid_pattern,m.mid_active=0,0,0,0,m.dir==0 and 1 or -1,0,0,1
    else m.back_page=c.page_back end
    m.mid_bullet_top,m.y=W.word(back.y+48),back.y
    if s.killed==0 then
        if m.phase==0 then
            back.x,back.y=W.word(back.x+m.dir*8),W.word(back.y+2);m.x,m.y=back.x,back.y
            if s.phase_frame%8==0 then out('sound',7);pellet(out,m.dir*16+m.x+28,m.mid_bullet_top,64,32,80)end
            if s.phase_frame>=32 then m.phase=1;mid_turn(m,s,r)end
        elseif m.phase==1 and s.phase_frame>50 then
            s.patnum=m.dir==-1 and 149 or 150;back.x=W.word(back.x+m.dir*4);m.x=back.x;local x=W.word(m.dir*16+m.x+28);local f=s.phase_frame
            if m.mid_pattern==0 and f%16==0 then out('sound',3);pellet(out,x,96,64,32,80)
            elseif m.mid_pattern==1 and f%16==0 then out('sound',3);pellet(out,x,96,64,c.rank==0 and 15 or 20,f-20)
            elseif m.mid_pattern==2 and f%8==0 then bullet(out,x,96,64,128,80,8)
            elseif m.mid_pattern==3 and math.fmod(f,16-c.rank*2)==0 then s.pillar_frames_new=16;out('pillar',{x=x,y=80,duration=6,patnum=111})
            elseif m.mid_pattern==4 and f%16==0 then out('sound',7);for i=0,3 do pellet(out,x,m.mid_bullet_top,r:next8()%64+32,32,70)end end
            if m.mid_patterns_done<12 then if f>=114 then mid_turn(m,s,r);m.mid_patterns_done=(m.mid_patterns_done+1)%256 end
            elseif m.x<=0 or m.x>=384 then s.phase_frame,m.dir,c.midboss_tile_row,m.mid_active=0,-1,0x660,0;return end
        end
    end
    if s.killed~=0 then
        if math.fmod(s.phase_frame,24)==0 then out('sparks',{x=W.word(m.x+32),y=(m.y+32)%65536,speed=128,count=24,unused=true})end
        local zoom=10+bit.arshift(m.mid_kill_frame,3);m.mid_kill_frame=W.word(m.mid_kill_frame+1)
        if m.mid_kill_frame>=64 then m.mid_kill_frame,s.phase_frame,s.killed,s.shot_target_left,s.shot_target_top,m.mid_active,m.dir,c.midboss_tile_row=0,0,2,-1,-1,0,-1,0x660
        else out('zoom',{x=m.x,y=roll(m.y,c),zoom=2,patnum=zoom})end;return
    end
    local damage=assert(h.hittest)(W.word(m.x+8),m.y,48,48)
    if damage~=0 then s.b6b,s.damage=1,W.word(s.damage+damage);local y=roll(m.y,c)
        if s.damage>=400 and y<336 and y>96 then out('sound',2);s.killed=1;out('score',50000);out('item',{x=W.word(m.x+24),y=m.y,type=c.midboss_tile_row==0x660 and 4 or 2})end
    end
    local y=W.word(m.y+c.scroll_line);if y<0 then y=W.word(y+400)elseif y>=400 then y=W.word(y-400)end
    if s.b6b~=0 then out('sound',4);draw(out,'draw_white',m.x,y,s.patnum);s.b6b=0 else draw(out,'draw32',m.x,y,s.patnum)end
end
function M.config(s,c)s.b6e,s.b6f,s.group,s.b71=c.rank~=0 and 23 or 24,c.rank~=0 and 17 or 18,c.rank~=0 and 2 or 32,c.rank~=0 and 4 or 2 end
function M.animate(m,s,out,frame)
    local f=s.phase_frame;if f<frame then return end
    if f==frame then out('sound',9);s.patnum=130
    elseif f==frame+30 then s.patnum=130 elseif f==frame+36 then s.patnum=132 elseif f==frame+42 then s.patnum=134 elseif f==frame+50 then s.patnum=136 elseif f==frame+60 then s.patnum=128 end
end
local function anim_basic(m,s,out)
    local f=s.phase_frame;if f==50 then out('sound',9);s.patnum=130
    elseif f==100 or f==108 or f==116 then out('sound',10);s.patnum=f==100 and 132 or f==108 and 134 or 136 elseif f==130 then s.patnum=128 end
end
function M.pattern_1b24a(m,s,p,c,r,out)
    if s.phase_frame<50 then return end;anim_basic(m,s,out)
    if s.phase_frame==50 then m.angle7f=24 elseif s.phase_frame==130 then s.phase_frame,m.initial_fan=0,0 end
    if s.phase_frame>100 and math.fmod(s.phase_frame,3)==0 then
        if m.initial_fan~=0 then pellet(out,m.x+36,m.y+64,m.angle7f,32,60);pellet(out,m.x+52,m.y+64,m.angle7f,32,60)else pellet(out,m.x+44,m.y+64,m.angle7f,32,50)end;m.angle7f=(m.angle7f+10)%256
    end
end
function M.pattern_1b2e9(m,s,p,c,r,out)
    local f=s.phase_frame;if f<50 then return end;if f==50 then out('sound',9);s.patnum=130 end
    if math.fmod(f,24)==0 then pellet(out,m.x+64,m.y+16,0,s.b6e,54);pellet(out,m.x+64,m.y+16,0,s.b6f,60)end
    if f>192 then s.phase_frame,s.patnum=0,128 end
end
function M.pattern_1b35f(m,s,p,c,r,out)
    if s.phase_frame<50 then return end;anim_basic(m,s,out)
    if s.phase_frame==50 then m.angle80=r:next8();s.special.u1,s.special.u2,s.special.u3=m.drift_angle,2,128;m.drift_angle=(-m.drift_angle)%256 elseif s.phase_frame==130 then s.phase_frame=0 end
    if s.phase_frame>=100 and s.phase_frame%4==0 then bullet(out,m.x+44,m.y+64,m.angle80,132,85,40);m.angle80=(m.angle80+43)%256 end
end
function M.pattern_1b477(m,s,p,c,r,out)
    local f=s.phase_frame;if f<100 then return end
    if f==100 then out('sound',9);s.patnum=130
    elseif f==130 then for i=0,3 do local b=m.bits[i];b.state,b.angle,b.radius,b.speed=0,i*64,8,2;for page=0,1 do b.pos[page].x,b.pos[page].y=W.word(m.x+32),W.word(m.y+32)end end
    elseif f==154 then s.patnum,s.phase_frame=128,0 end
    if s.phase_frame>130 then for i=0,3 do local b=m.bits[i];b.radius=W.word(b.radius+2)end end
end
function M.pattern_1b555(m,s,p,c,r,out)
    local f=s.phase_frame;if f<10 then return end
    if f==10 then m.dir81,m.cx,m.cy,m.angle86=m.x+32<p.x and 1 or -1,m.x,W.word(m.y+112),192 end
    m.angle86=(m.angle86+m.dir81)%256;local dx,dy=W.polar(m.angle86,112);local b=s.pos[c.page_back];b.x,b.y=W.word(m.cx+dx),W.word(m.cy+dy);m.x,m.y=b.x,b.y
    if f%16==0 then local i=r:next8()%4;local e=m.bits[i];local q=e.pos[c.page_back]
        if e.state==0 then pellet(out,q.x+12,q.y+12,0,25,80)end;if m.state_sum==8 and i<1 then pellet(out,m.x+64,m.y+16,0,10,80)end
    end;if f>=266 then s.phase_frame=0 end
end
local function speeds(m,a,b)for i=0,3 do m.bits[i].speed=i%2==0 and a or b end end
function M.pattern_1b6da(m,s,p,c,r,out)
    local f=s.phase_frame;if f<50 then return end
    if f<280 then for i=0,3 do local b=m.bits[i];b.radius=W.word(b.radius+1)end
    elseif f<510 then for i=0,3 do local b=m.bits[i];b.radius=W.word(b.radius-1)end else s.phase_frame,s.patnum=0,128 end
    M.animate(m,s,out,220);if s.phase_frame==220 then m.angle87=0 end;if m.state_sum==8 then s.patnum=130 end
    f=s.phase_frame;if f>=250 and f<270 or m.state_sum==8 then
        if m.state_sum~=8 then m.angle87=(m.angle87+13)%256;if c.rank>=f%2 then pellet(out,m.x+44,m.y+64,m.angle87,32,50)end
        else m.angle87=(m.angle87+10)%256;pellet(out,m.x+64,m.y+16,m.angle87,32,60);if f>270 then s.phase_frame,s.patnum=0,128 end end
    end
end
function M.pattern_1b7d3(m,s,p,c,r,out)
    local f=s.phase_frame;if f==10 then speeds(m,3,-2)end;if f<50 then return end
    if f<130 then for i=0,2,2 do m.bits[i].radius=W.word(m.bits[i].radius+2)end
    elseif f<260 then
    elseif f<340 then for i=0,2,2 do m.bits[i].radius=W.word(m.bits[i].radius-2)end;if c.rank~=0 then for i=1,3,2 do m.bits[i].radius=W.word(m.bits[i].radius+1)end end
    elseif f<420 then if c.rank~=0 then for i=1,3,2 do m.bits[i].radius=W.word(m.bits[i].radius-1)end end
    else speeds(m,2,-2);s.phase_frame,s.patnum=0,128 end
    M.animate(m,s,out,140);f=s.phase_frame;if f==140 then m.angle88=0 end
    if m.state_sum==8 then s.patnum=130;m.angle88=(m.angle88-24+c.rank)%256;bullet(out,m.x+64,m.y+16,m.angle88,255,85,60)
    elseif f>=150 and f<250 and f%4==0 then m.angle88=(m.angle88+3)%256;out('sound',10);for i=0,2,2 do local b=m.bits[i];local q=b.pos[c.page_back];if b.state==0 and q.x>0 and q.x<416 and q.y>=0 and q.y<=368 then pellet(out,q.x+12,q.y+12,b.angle+m.angle88,32,70)end end end
end
function M.pattern_1b996(m,s,p,c,r,out)
    local f=s.phase_frame;if f==10 then speeds(m,-3,-3)end;if m.state_sum==8 then s.patnum,s.phase_frame=128,0 end;f=s.phase_frame;if f<50 then return end
    if f==50 then speeds(m,-4,-4);out('sound',9);s.patnum=130
    elseif f==100 or f==110 then
        out('sound',3);for i=0,3 do local b=m.bits[i];local q=b.pos[c.page_back];if b.state==0 then
            local first,last,step=f==100 and -64 or -70,f==100 and 63 or 69,f==100 and 16 or 12
            for a=first,last,step do pellet(out,q.x+12,q.y+12,b.angle+a,32,f==100 and 70 or r:next8()%32+16)end;if f==110 then b.state=1 end
        end end
    end
end
function M.pattern_1baff(m,s,p,c,r,out)
    if s.phase_frame<50 then return end;if s.phase_frame>=150 then M.animate(m,s,out,120)end
    if s.phase_frame==50 then out('sound',9);s.patnum,m.byte89=130,0;for i=0,3 do m.bits[i].spin=0 end
    elseif s.phase_frame==300 then s.phase_frame=0;for i=0,3 do m.bits[i].speed=W.word(-m.bits[i].speed)end end
    local f=s.phase_frame;if f>70 and math.fmod(f,5)==0 then
        out('sound',10);for i=0,3 do local b=m.bits[i];local q=b.pos[c.page_back];if b.state==0 then pellet(out,q.x+12,q.y+12,b.angle+b.spin,32,bit.arshift(f,2)+25);b.spin=(b.spin+b.speed*2)%256 end end
        if m.state_sum==8 and m.byte89%2==0 then pellet(out,m.x+44,m.y+44,f,37,50)end;m.byte89=(m.byte89+1)%256
    end
end
function M.pattern_1bc43(m,s,p,c,r,out)
    if s.phase_frame<50 then return end;if s.phase_frame>=150 then M.animate(m,s,out,120)end
    if s.phase_frame==50 then out('sound',9);s.patnum=130;s.special.u1,s.special.u2,s.special.u3=m.drift_sign,0,64;m.drift_sign=W.byte(-m.drift_sign);speeds(m,2,-2)
    elseif s.phase_frame==70 then speeds(m,3,-3)elseif s.phase_frame==80 then speeds(m,4,-4)elseif s.phase_frame==200 then speeds(m,2,-2);s.phase_frame=0 end
    local f=s.phase_frame;if f>70 and math.fmod(f,14)==0 then
        out('sound',10)
        if f<=120 then for i=0,3 do local b=m.bits[i];local q=b.pos[c.page_back];if b.state==0 then bullet(out,q.x+8,q.y+8,192,255,85,70)end end;bullet(out,m.x+40,m.y+40,192,255,85,70)
        else
            local edge=m.drift_sign==1 and 400 or 32
            for i=0,s.b71-1 do
                local a=(r:next8()%8+m.drift_sign*16+64)%256
                -- 原版1BDD7/1BDEF：坐标WORD先于速度BYTE消耗随机数。
                local x=r:next16()%368+32;local speed=r:next8()%32+16;bullet(out,x,16,a,255,85,speed)
                local y=r:next16()%320+16;speed=r:next8()%32+16;bullet(out,edge,y,a,255,85,speed)
            end
        end
        if m.state_sum==8 then for i=0,3 do bullet(out,m.x+40,m.y+40,i*64+f*2,133,85,70)end end
    end
end
function M.move(m,s,p,c,r)
    local f=s.phase_frame;if f==1 then return end
    if f==2 then m.dx=m.x+32<p.x and 1 or -1;m.dy=m.y<72 and 1 or m.y>108 and -1 or 1-r:next8()%3 end
    if f<50 then local b=s.pos[c.page_back];b.x,b.y=W.word(b.x+m.dx),W.word(b.y+m.dy);m.x,m.y=b.x,b.y end
end
function M.hittest(m,s,p,c,r,out,h)
    if s.killed==0 then
        local d=assert(h.hittest)(W.word(m.x+24),W.word(m.y+24),48,48)
        if d~=0 then
            if m.state_sum>=8 then out('sound',4);s.b6b,s.damage=1,W.word(s.damage+m.vulnerable*d)else out('sound',11)end
            if s.damage>=900 then s.killed=1;out('score',20000);out('invincibility',200)end
        end
        local q=p.pos[c.page_front];if q.x>W.word(m.x-16)and q.x<W.word(m.x+48)and q.y>W.word(m.y-16)and q.y<W.word(m.y+48)then p.hit=1 end
    end
    p.shots.bomb_mask=3
    for i=0,3 do local b=m.bits[i];local q=b.pos[c.page_back];if b.state==0 then
        if h.hittest(W.word(q.x+4),q.y,24,32,b)~=0 then
            b.hit,b.hits=1,W.word(b.hits+1)
            if b.hits>=110 then if r:next8()%80>=p.power then out('item',{x=W.word(q.x+8),y=W.word(q.y+8),type=3})end;out('sound',2);b.state=1;out('score',5000)end
        end
        local f=p.pos[c.page_front];if f.x>W.word(q.x-16)and f.x<W.word(q.x+16)and f.y>W.word(q.y-16)and f.y<W.word(q.y+16)then p.hit=1 end
    end end;p.shots.bomb_mask=1
end
function M.defeat(m,s,c,out)
    local f=m.defeat_frame;out('explode',{x=W.word(m.x+40),y=W.word(m.y+40),frame=f})
    if f>=24 then
        if f==56 then s.angle_1e510=32 end;out('explode',{x=W.word(m.x+40),y=W.word(m.y+40),frame=W.word(f-24)})
        if f>=48 then if f==80 then s.angle_1e510=0 end;out('explode',{x=W.word(m.x+40),y=W.word(m.y+40),frame=W.word(f-48)})
            if f>=64 and f%16==0 then out('sparks',{x=W.word(m.x+48),y=(m.y+48)%65536,speed=136,count=24,unused=true})end
        end
    end
    local zoom=10+bit.arshift(W.word(f-32),4);m.defeat_frame=W.word(f+1)
    if m.defeat_frame<32 then m.patnum=s.patnum;body(m,out)else out('zoom',{x=m.x,y=m.y,zoom=3,patnum=zoom})end
    if m.defeat_frame>=100 then m.defeat_frame,s.killed=0,3;return 1 end;return 0
end
function M.bit_defeat(m,s,i,c,out)
    local b=m.bits[i];local q=b.pos[c.page_back];out('sparks',{x=W.word(q.x+16),y=(q.y+16)%65536,speed=60,count=2,unused=false})
    local pattern=10+trunc(b.flash_frame/6);b.flash_frame=W.word(b.flash_frame+1)
    if b.flash_frame>=48 then
        b.flash_frame,b.state=0,2;out('access_page',c.page_front);out('grcg',0);local f=b.pos[c.page_front];local x=bit.arshift(f.x,3)
        out('byte_box',{left=x,top=f.y,right=W.word(x+5),bottom=W.word(f.y+32)});out('grcg_off');out('access_page',c.page_back);b.hits=0;return 1
    end;draw(out,'draw_rect',q.x,q.y,pattern);return 0
end
function M.bits_render(m,s,c,out)
    out('grcg',3);local alive={};for i=0,3 do if m.bits[i].state==0 then alive[#alive+1]=i end end
    for k=1,#alive do local a=m.bits[alive[k]].pos[c.page_back];local b=m.bits[alive[k%#alive+1]].pos[c.page_back];out('line',{x1=W.word(a.x+16),y1=W.word(a.y+16),x2=W.word(b.x+16),y2=W.word(b.y+16)})end;out('grcg_off')
    for i=0,3 do local b=m.bits[i];local q=b.pos[c.page_back];if b.state<1 then
        if b.hit~=0 then if q.x>0 and q.x<416 and q.y>=0 and q.y<=368 then out('draw_plane',{x=q.x,y=q.y,patnum=i+138,color=0,mode=0xffc0})end;b.hit=0 else draw(out,'draw_rect',q.x,q.y,i+138)end
    end end
end
local keys={[-3]='1b35f',[-2]='1b2e9',[-1]='1b24a',[0]='1b477',[1]='1b555',[2]='1b6da',[3]='1baff',[4]='1bc43',[5]='1b7d3',[6]='1b996'}
function M.update(m,s,p,c,r,out,h)
    m.state_sum=0;for i=0,3 do m.state_sum=W.word(m.state_sum+m.bits[i].state)end
    s.shot_target_left,s.shot_target_top=m.state_sum==8 and W.word(m.x+40)or -1,m.state_sum==8 and W.word(m.y+40)or -1
    s.phase_frame=W.word(s.phase_frame+1)
    if c.stage_frame%2==1 and(not c.reduce_effects or c.stage_frame%4~=0)then local x=r:next16()%384+32;assert(h.dot_add)(x,16,(trunc((224-x)/3)+64)%256)end
    if c.stage_frame%32==0 then m.bg_col=W.byte(m.bg_col+1);if m.bg_col>=6 then m.bg_col=0 end;assert(h.dots).color=({10,12,13,13,12,10})[m.bg_col+1]end
    assert(h.dots_update)(c,out)
    if s.killed==0 then
        if m.phase==0 then M.pattern_1b24a(m,s,p,c,r,out);if s.phase_frame==0 then m.phase=W.word(m.phase+1)end
        elseif m.phase==1 then M.pattern_1b477(m,s,p,c,r,out);if s.phase_frame==0 then m.phase,m.pattern,m.rounds=W.word(m.phase+1),1,0 end
        elseif m.phase==2 then
            if m.pattern==127 then
                M.move(m,s,p,c,r)
                if s.phase_frame>30 then
                    if m.state_sum<8 then if m.rounds>=4 then m.pattern=6 else m.pattern=r:next8()%5+1;m.rounds=(m.rounds+1)%256 end
                    elseif m.cycle>=2 then
                        m.rounds,m.pattern,m.cycle=0,0,0;m.patterns_seen=(m.patterns_seen+1)%256;if m.patterns_seen>=2 then m.vulnerable=1 end;if m.patterns_seen>=7 then s.killed=1 end
                    else m.cycle=W.byte(m.cycle+1);m.pattern=W.byte(255-r:next8()%3)end;s.phase_frame=1
                end
            else local key=assert(keys[m.pattern],'TH02魔理沙攻击编号越界');M['pattern_'..key](m,s,p,c,r,out);if m.pattern~=0 and m.pattern~=1 then M.move(m,s,p,c,r)end end
            if s.phase_frame==0 then m.pattern=127 end
        end
    end
    M.hittest(m,s,p,c,r,out,h)
    if s.killed~=0 then if M.defeat(m,s,c,out)~=0 then return 2 end
    elseif s.b6b~=0 then out('grcg',4);out('marisa_flash',{x=m.x,y=m.y,patnum=s.patnum});out('grcg_off');s.b6b=0
    else m.patnum=s.patnum;body(m,out)end
    for i=0,3 do if m.bits[i].state==1 then M.bit_defeat(m,s,i,c,out)end end
    for i=0,3 do local b=m.bits[i];if b.state==0 then b.angle=(b.angle+b.speed)%256;local dx,dy=W.polar(b.angle,b.radius);local q=b.pos[c.page_back];q.x,q.y=W.word(m.x+dx+32),W.word(m.y+dy+32)end end
    M.bits_render(m,s,c,out);return 1
end
function M.bg(m,s,c,out,h)
    out('egc_off');out('grcg',0);out('byte_box',{left=4,top=16,right=51,bottom=383});assert(h.dots_invalidate)(c,out)
    local b,f=s.pos[c.page_back],s.pos[c.page_front];b.x,b.y=f.x,f.y
    for i=0,3 do local e=m.bits[i];if e.state<2 then local q,r=e.pos[c.page_back],e.pos[c.page_front];q.x,q.y=r.x,r.y end end;out('grcg_off')
end
function M.sidebars(m,c,out)
    local y=roll(320,c);local y2=W.word(y+32);if y2>=400 then y2=W.word(y2-400)end
    for _,q in ipairs({{32,34,42},{64,35,43},{96,36,44}})do draw(out,'draw32',q[1],y,q[2]);draw(out,'draw32',q[1],y2,q[3])end
    for i=0,7 do draw(out,'draw32',i*32+128,y,37);draw(out,'draw32',i*32+128,y2,45)end;draw(out,'draw32',384,y,38);draw(out,'draw32',384,y2,46)
end
function M.intro_player(m,s,p,c,out,h)
    p.pos[c.page_front].y=p.y;c.scroll_line,c.scroll_line_vo=0,0
    for page=0,1 do out('access_page',page);out('graph_clear')end;out('vsync_reset');assert(h.frame_delay)(1);out('graph_scroll',0);out('access_page',c.page_front);draw(out,'draw32',p.x,p.y,0)
    local x,y=W.word(p.x-16),W.word(p.y+16);for page=0,1 do p.option[page].x,p.option[page].y=x,y end;draw(out,'draw16',x,y,72);draw(out,'draw16',x+48,y,72)
end
function M.intro_vortex(m,s,p,c,out,h)
    out('clip',{left=32,top=16,right=416,bottom=320});out('sound',9)
    for i=150,1,-1 do
        out('grcg',10);out('circle_fill',{x=224,y=144,radius=i});out('grcg',13);out('circle',{x=224,y=144,radius=i%50*4});out('grcg',15);out('circle',{x=224,y=144,radius=i%30*7});h.frame_delay(1)
        out('grcg',0);out('circle_fill',{x=224,y=144,radius=i});out('circle',{x=224,y=144,radius=i%50*4});out('circle',{x=224,y=144,radius=i%30*7});c.palette_tone=trunc((150-i)/3)*2+100;out('palette',{tone=c.palette_tone,colors=c.palette});h.sound_update()
    end
    out('grcg',0);out('grcg_fill');out('grcg_off');for row=0,7 do for col=0,7 do draw(out,'draw_unrolled',96+col*32,row*32,128+row*8+col)end end;h.draw_player();M.sidebars(m,c,out)
    for i=0,9 do c.palette_tone=200-i*10;out('palette',{tone=c.palette_tone,colors=c.palette});h.frame_delay(3)end;c.palette_tone=100;out('palette',{tone=100,colors=c.palette})
end
function M.init(m,s,p,c,out,h)
    assert(h and h.dialog and h.fade and h.dots and h.frame_delay and h.sound_update and h.draw_player and h.clear_shots,'TH02魔理沙缺少原入场服务')
    M.intro_player(m,s,p,c,out,h);h.dialog('pre');out('patterns_clean',{first=128,last=192});out('patterns_load',{first=128,filename='mima.bft'});h.dialog('stage4_pre_intro');out('vsync_reset');h.frame_delay(10)
    M.intro_vortex(m,s,p,c,out,h);h.dialog('preboss');out('patterns_clean',{first=128,last=511});out('patterns_load',{first=128,filename='stage3_b.bft'});out('patterns_append','stage3_b.btt')
    for page=0,1 do s.pos[page].x,s.pos[page].y=176,64 end;m.x,m.y,s.patnum=176,64,128
    h.fade('white_out',1);out('grcg',0);out('grcg_fill');out('grcg_off');out('clip',{left=32,top=0,right=416,bottom=399});m.patnum=s.patnum;body(m,out);h.draw_player();out('sound',10);h.sound_update();M.sidebars(m,c,out);h.fade('white_in',1)
    out('music_command',{command=1,argument=0});out('music_load',{filename='boss3.m',mode=0x600});out('music_command',{command=0,argument=0});h.dialog('stage4_pre_marisa');out('graph_clear');body(m,out);h.draw_player();out('copy_page',c.page_front);out('access_page',c.page_back);out('show_page',c.page_front)
    out('tile_mode','none');h.clear_shots();s.damage,s.killed,s.phase_frame,s.b6b,m.phase,m.vulnerable=0,0,0,0,0,0
    for i=0,3 do local b=m.bits[i];b.hits,b.state,b.hit=0,2,0 end
    m.initial_fan=1;h.dots.color,h.dots.size_speed,h.dots.initial_speed,h.dots.accel=9,24,24,4
    m.dir,m.bg_col,m.pattern,m.cycle,m.patterns_seen,s.angle_1e510=0,0,0,0,0,224;M.config(s,c)
end
function M.finish(m,s,c,out,h)h.dialog('pre');h.dialog('stage4_post');assert(h.stage_bonus)();out('overlay_leave');c.stage_id=W.word(c.stage_id+1)end
return M
