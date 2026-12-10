-- TH02 midboss/m3.cpp：三面GDC/调色板背景与共用stone_flag/damage的双道中Boss。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local T={}
local function rolled(y,c)y=M.word(y+c.scroll_line);return y>=400 and M.word(y-400)or y end
local function draw(sink,kind,x,y,pattern)sink(kind,{x=M.word(x),y=M.word(y),patnum=pattern})end
local function palette(c,sink)local colors={};for i=0,15 do local p=assert(c.palette[i]);colors[i]={r=p.r,g=p.g,b=p.b}end;sink('palette',{tone=c.palette_tone,colors=colors})end
local function pellet(sink,x,y,angle,group,speed)sink('pellet',{x=M.word(x),y=M.word(y),angle=angle%256,group=group,speed=speed})end
function T.new()
    local m={radius=0,cx=0,cy=0,angle=0,dots={[0]={},[1]={}},mid_kill={[0]=0,[1]=0},mid_angle={[0]=0,[1]=0},rounds=0}
    for page=0,1 do for i=0,63 do m.dots[page][i]={x=0,y=0}end end;return m
end
function T.bg_invalidate(m,c,sink)
    for i=0,63 do local q=m.dots[c.page_back][i];sink('invalidate',{x=q.x,y=q.y,width=1,height=2})end
end
function T.bg_update(m,s,c,sink)
    s.word_20686=(s.word_20686+1)%65536;local f=s.word_20686
    if f<168 then return end
    if f==168 then sink('sound',14)
    elseif f<200 then
        if f<=180 then c.palette_tone=f%2*70+100;palette(c,sink)end
        local i=f%2;sink('graph_scroll',{lines=400-c.scroll_line,address1=c.scroll_line*40+i,address2=i});c.slowdown=3;m.cx,m.cy,m.radius,m.angle=224,200,0,0
    elseif f<400 then
        if f==200 then c.slowdown=1 end;local p=c.palette[0];p.r,p.g,p.b=(200-math.floor(f/2))%256,0,0;m.radius,m.angle=f-200,(m.angle+1)%256
    elseif f<600 then local p=c.palette[0];p.r,p.g,p.b=0,(44-math.floor(f/2))%256,0;m.radius,m.angle=f-400,(m.angle-1)%256
    elseif f<800 then local p=c.palette[0];p.r,p.g,p.b=0,0,(144-math.floor(f/2))%256;m.radius,m.angle=f-600,(m.angle+1)%256
    elseif f<1000 then local p=c.palette[0];p.r,p.g,p.b=(244-math.floor(f/2))%256,0,(244-math.floor(f/2))%256;m.radius,m.angle=f-800,(m.angle-1)%256
    else s.word_20686=200 end
    palette(c,sink);sink('egc_off');sink('grcg',7)
    for i=0,63 do local dx,dy=M.polar(m.angle+i*4,m.radius);local q=m.dots[c.page_back][i];q.x,q.y=M.word(m.cx+dx),M.word(m.cy+dy);sink('pset',{x=q.x,y=rolled(q.y,c)})end;sink('grcg_off')
end
function T.mid_invalidate(m,s,c,sink)
    local removed=0
    for i=0,1 do local e=s.stones[i]
        if e.flag==2 then removed=removed+1 else local p=e.mid_pos[c.page_back];sink('invalidate',{x=p.x,y=p.y,width=64,height=32});local front=e.mid_pos[1-c.page_back];p.x,p.y=front.x,front.y end
    end;return removed==2 and 0 or 1
end
function T.mid_hit_put(m,s,i,c,sink)
    local p=s.stones[i].mid_pos[c.page_back];sink('sound',4);draw(sink,'draw_white',p.x,rolled(p.y,c),s.stones[0].patnum)
end
function T.mid_put(m,s,i,c,sink)local p=s.stones[i].mid_pos[c.page_back];draw(sink,'draw32',p.x,rolled(p.y,c),s.stones[0].patnum)end
function T.mid_kill(m,s,i,c,sink)
    local e=s.stones[i];local p=e.mid_pos[c.page_back];sink('sparks',{x=M.word(p.x+32),y=(p.y+16)%65536,speed=60,count=1,unused=false})
    local pattern=10+(m.mid_kill[i]<0 and math.ceil(m.mid_kill[i]/6)or math.floor(m.mid_kill[i]/6));m.mid_kill[i]=M.word(m.mid_kill[i]+1)
    if m.mid_kill[i]>=48 then
        sink('sparks',{x=M.word(p.x+32),y=(p.y+16)%65536,speed=128,count=32,unused=true});m.mid_kill[i],e.flag,s.shot_target_left,s.shot_target_top=0,2,-1,-1
    else local y=rolled(p.y,c);draw(sink,'draw32',p.x,y,pattern);draw(sink,'draw32',p.x+32,y,pattern)end
end
function T.mid_fire(m,s,i,c,sink)
    local velocity=i==0 and 8 or-8;local p=s.stones[i].mid_pos[c.page_back];local top=M.word(p.y+12);local f=s.phase_frame
    if f<152 then
        -- 原调用发生在两个实体各自fire内，128帧会重新写两次共享角度。
        if f==128 then m.mid_angle[0],m.mid_angle[1]=0,128 end
        if f%4==0 then m.mid_angle[i]=(m.mid_angle[i]+velocity)%256;pellet(sink,p.x+28,top,m.mid_angle[i],32,40)end
    elseif f<192 then
        p.x=M.word(p.x+velocity);if f%8==0 then m.mid_angle[i]=(m.mid_angle[i]+velocity*2)%256;pellet(sink,p.x+28,top,128-m.mid_angle[i],c.rank~=0 and 14 or 2,40)end
    elseif f<352 then p.y=M.word(p.y+2);if p.y>=400 then p.y=M.word(p.y-400)end
    elseif f<376 then if f%4==0 then m.mid_angle[i]=(m.mid_angle[i]-velocity)%256;pellet(sink,p.x+28,top,m.mid_angle[i],32,50)end
    elseif f<416 then p.x=M.word(p.x-velocity);if f%4==0 then m.mid_angle[i]=(m.mid_angle[i]-velocity)%256;pellet(sink,p.x+28,top,m.mid_angle[i],32,50)end
    elseif f<576 then
        p.y=M.word(p.y-2);if p.y<0 then p.y=M.word(p.y+400)end;if math.fmod(f,60)==0 then pellet(sink,p.x+28,top,0,25,40)end
    else s.phase_frame=127 end
end
function T.mid_update(m,s,c,sink,host)
    local target=s.stones[s.stones[0].flag==0 and 0 or 1].mid_pos[c.page_back];s.shot_target_left,s.shot_target_top=M.word(target.x+24),M.word(target.y+16);s.phase_frame=M.word(s.phase_frame+1)
    if s.phase_frame==1 then
        for i=0,1 do local e=s.stones[i];for page=0,1 do e.mid_pos[page].x,e.mid_pos[page].y=i==0 and 32 or 352,-16 end;e.damage=0 end;m.rounds=0
    elseif s.phase_frame<128 then
        s.stones[0].patnum=c.scroll_line%4+144;assert(host and host.hittest,'TH02三面道中缺少原命中服务')
        for i=0,1 do local e=s.stones[i];local p=e.mid_pos[c.page_back];p.y=M.word(p.y+c.scroll_speed_this_frame);local damage=host.hittest(M.word(p.x+12),p.y,40,30,e)
            if damage~=0 then e.damage=M.word(e.damage+damage);T.mid_hit_put(m,s,i,c,sink)else T.mid_put(m,s,i,c,sink)end
        end
    else
        s.stones[0].patnum=c.scroll_line%4+144;if s.phase_frame==128 then m.rounds=(m.rounds+1)%256 end
        assert(host and host.hittest,'TH02三面道中缺少原命中服务')
        for i=0,1 do local e=s.stones[i]
            if e.flag==1 then T.mid_kill(m,s,i,c,sink)
            elseif e.flag==0 then
                T.mid_fire(m,s,i,c,sink);local p=e.mid_pos[c.page_back];local damage=host.hittest(M.word(p.x+12),p.y,40,30,e)
                if damage~=0 then e.damage=M.word(e.damage+damage);if e.damage<=280 then T.mid_hit_put(m,s,i,c,sink)else sink('sound',2);e.flag=1;sink('score',20000)end
                else T.mid_put(m,s,i,c,sink)end
                if m.rounds>=4 then e.flag=1 end
            end
        end
    end
end
return T
