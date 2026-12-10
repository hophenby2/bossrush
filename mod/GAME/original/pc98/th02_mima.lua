-- TH02 boss/mima.cpp + b5_.cpp：魅魔两形态、八球池和最终战原状态机。
local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local M={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function add(m,key,n)m[key]=W.word(m[key]+n)end
local function byteadd(m,key,n)m[key]=(m[key]+n)%256 end
local function pellet(o,x,y,a,g,v)o('pellet',{x=W.word(x),y=W.word(y),angle=a%256,group=g,speed=W.word(v)})end
local function bullet(o,x,y,a,g,p,v)o('bullet16',{x=W.word(x),y=W.word(y),angle=a%256,group=g,patnum=p,speed=W.word(v)})end
local function rect(o,x,y,p)o('draw_rect',{x=W.word(x),y=W.word(y),patnum=p})end
local function circle(o,x,y,r)o('circle',{x=x,y=y,radius=r})end
local function palette(c,o,r,g,b)local p=c.palette[0];p.r,p.g,p.b=r%256,g%256,b%256;o('palette',{tone=c.palette_tone,colors=c.palette})end
local function pos(s,c)return s.pos[c.page_back]end
function M.new()
    local m={angle_1ee54=0,word_1ee56=0,spheres={},point_26cd6={x=0,y=0},point_26cde={x=0,y=0},finished=false}
    for _,key in ipairs({'left_26c56','word_26c58','left_26c5a','x_26c5c','top_26c5e','word_26c60','top_26c62','y_26c64','word_26c66','word_26c68','word_26c6a','word_26cbc','word_26cbe','word_26ccc','word_26cce','word_26cd0','word_26ce6','word_26ce8','word_26cea','word_26cf0','word_26cf2','word_26cf4','word_26cf6'})do m[key]=0 end
    for _,key in ipairs({'byte_26cc0','byte_26cc1','byte_26cc2','byte_26cc3','byte_26cc4','byte_26cc5','byte_26cc6','byte_26cc7','byte_26cc8','byte_26cc9','byte_26cca','angle_26cd2','byte_26cd3','byte_26cd4','angle_26cda','speed_26cdb','angle_26cdc','angle_26ce2','direction_26ce3','angle_26ce4','angle_26cec','angle_26ced','angle_26cee','byte_26cef','byte_26cf8','byte_26cf9','byte_26cfa'})do m[key]=0 end
    for i=0,7 do m.spheres[i]={active=0,pos={[0]={x=0,y=0},[1]={x=0,y=0}}}end;return m
end
function M.config(s,c)s.b6e,s.b6f,s.group,s.b71,s.b72=37,c.rank~=0 and 23 or 25,c.rank~=0 and 39 or 5,c.rank~=0 and 33 or 34,c.rank~=0 and 6 or 8 end
function M.put(m,s,c,o)local q=pos(s,c);for i=0,2 do rect(o,q.x+i*48,q.y,s.patnum+i)end end
function M.bg_ribbon(m,s,c,o,color,offset,step,disc,start)
    o('grcg',color);local size=math.floor(m.byte_26cc1/64)+1
    for i=start,start+127,step do local dx=W.polar(i,m.byte_26cc1);local _,dy=W.polar(i+offset,m.byte_26cc1);local x,y=W.word(224+dx),W.word(200+dy)
        if x<416 and x>24 and y>8 and y<384 then o('circle_dot',{x=x,y=y,size=size})end
        if disc and i==256 then o('grcg',m.byte_26cc5);o('circle_fill',{x=224,y=200,radius=m.byte_26cc2});o('grcg',color)end
    end;o('grcg_off')
end
function M.spheres_invalidate(m,c,o)
    for i=0,7 do local e=m.spheres[i];local q=e.pos[c.page_back];if e.active~=0 and q.y> -16 and q.y<382 then
        o('invalidate',{x=q.x,y=q.y,width=32,height=32});if e.active==2 then e.active=0 end
    end end
end
function M.bg(m,s,c,o)
    M.spheres_invalidate(m,c,o);local b,f=pos(s,c),s.pos[c.page_front];b.x,b.y=f.x,f.y;o('egc_off');o('grcg',0);o('byte_box',{left=4,top=16,right=51,bottom=383})
    local step=c.reduce_effects and 4 or 1
    for _,q in ipairs({{m.byte_26cc4,m.angle_1ee54-16,128,false},{m.byte_26cc4,m.angle_1ee54-8,128,false},{m.byte_26cc3,m.angle_1ee54,128,false},{m.byte_26cc4,m.angle_1ee54-16,256,true},{m.byte_26cc4,m.angle_1ee54-8,256,false},{m.byte_26cc3,m.angle_1ee54,256,false}})do M.bg_ribbon(m,s,c,o,q[1],q[2]%256,step,q[4],q[3])end
    byteadd(m,'angle_1ee54',1);o('grcg_off')
end
function M.hittest(m,s,p,c,r,o,h)
    if s.killed~=0 then return end;local q=pos(s,c);local d=assert(h.hittest)(W.word(q.x+48),W.word(q.y+32),64,64)
    if d~=0 then s.b6b,s.damage=1,W.word(s.damage+m.word_26c66*d);if s.damage>=6000 then o('sound',2);s.killed=1;o('score_direct',500000);o('invincibility',200)end end
    local f=p.pos[c.page_front];if f.x>W.word(q.x+16)and f.x<W.word(q.x+112)and f.y>q.y and f.y<W.word(q.y+80)then p.hit=1 end
end
function M.render(m,s,c,o)
    if s.b6b~=0 then byteadd(m,'byte_26cc6',1);if m.byte_26cc6%4==0 then s.b6b=0;o('grcg',4);local q=pos(s,c);o('mima_flash',{x=q.x,y=q.y,patnum=s.patnum});o('grcg_off');return end end;M.put(m,s,c,o)
end
function M.spheres_render(m,s,p,c,o,h)
    m.word_26cbc=0
    for i=0,7 do local e=m.spheres[i];local q=e.pos[c.page_back]
        if e.active~=1 then add(m,'word_26cbc',1)
        else
            assert(h.hittest)(W.word(q.x+4),q.y,24,32,e);local f=p.pos[c.page_front]
            if f.x>W.word(q.x-16)and f.x<W.word(q.x+16)and f.y>W.word(q.y-16)and f.y<W.word(q.y+16)then p.hit=1 end;rect(o,q.x,q.y,i%4+137)
        end
    end
end
local function follow(s,p,c)local q=pos(s,c);q.x=W.word(q.x+(W.word(q.x+64)<p.x and 2 or -2))end
function M.pattern_180ec(m,s,p,c,r,o)
    local f=s.phase_frame;if f<10 then return end;local q=pos(s,c)
    if f==10 then o('stack_multiplier',0);s.patnum=131 end
    if f<66 then q.x=W.word(q.x-2);if q.x<=32 then s.phase_frame=66 end
    elseif f<178 then q.x=W.word(q.x+2);if q.x>=256 then s.phase_frame=178 end
    elseif f<234 then q.x=W.word(q.x-2);if q.x<=144 then s.phase_frame=234 end
    else s.phase_frame,s.patnum=0,128;o('stack_multiplier',1)end
    if math.fmod(s.phase_frame,32)==0 then pellet(o,m.word_26c58,m.word_26c60,r:next8()%16+56,s.b6e,60);pellet(o,m.word_26c58,m.word_26c60,0,m.byte_26cc0==0 and s.b6f or s.group,40)end
end
function M.pattern_181b3(m,s,p,c,r,o)
    local f=s.phase_frame;if f<20 then return end;local q=pos(s,c)
    if f<70 then s.patnum=128;follow(s,p,c)
    elseif f==70 then o('sound',9);s.patnum,m.byte_26cc7,m.byte_26cc8,m.byte_26cc9=131,48,0,100
    elseif f<170 then
        o('grcg',13);local step=math.floor((64-m.byte_26cc8)%256/4);local a=m.byte_26cc8
        for i=0,8 do local dx,dy=W.polar(a,400);o('line',{x1=m.word_26c58,y1=m.word_26c60,x2=W.word(m.word_26c58+dx),y2=W.word(m.word_26c60+dy)});a=(a+step)%256 end
        if f>=36 then byteadd(m,'byte_26cc8',1)end;o('grcg_off');if f%2==1 then byteadd(m,'byte_26cc9',1)end;c.palette_tone=m.byte_26cc9;o('palette',{tone=c.palette_tone,colors=c.palette})
    elseif f==170 then o('sound',5);s.patnum=134
    elseif f<=198 then
        q.y=272-f%4*60;o('grcg',13);local x=W.word(r:next8()%128+q.x+8);o('line',{x1=x,y1=16,x2=x,y2=383});o('grcg_off')
        if W.word(q.x+16)<p.x and W.word(q.x+96)>p.x then p.hit=1 end;m.byte_26cc9,c.palette_tone=100,100;o('palette',{tone=100,colors=c.palette})
    elseif f<=262 then s.patnum=128;q.y=W.word(q.y-4);if q.y<=64 then s.phase_frame=263 end
        if c.rank~=0 and math.fmod(s.phase_frame,16)==0 then pellet(o,m.left_26c56,m.top_26c5e,0,m.byte_26cc0==0 and 37 or 39,60)end
    else s.phase_frame=0 end
end
local function place4(m,c,cx,cy,radius,angle,both)
    for i=0,3 do local e=m.spheres[i];local dx,dy=W.polar(angle+i*64,radius);if both then for page=0,1 do e.pos[page].x,e.pos[page].y=W.word(cx+dx),W.word(cy+dy)end;e.active=1 else local q=e.pos[c.page_back];q.x,q.y=W.word(cx+dx),W.word(cy+dy)end end
end
function M.pattern_183d0(m,s,p,c,r,o,velocity)
    local f=s.phase_frame
    if f==40 then o('sound',9);s.patnum=131;local q=pos(s,c);m.word_26ccc,m.word_26cce,m.word_26cd0,m.byte_26cd3,m.byte_26cd4=W.word((q.x+80)*16),W.word((q.y+64)*16),4,-1,0
    elseif f<80 then return
    elseif f==80 then o('sound',10);s.patnum=134;place4(m,c,bit.arshift(m.word_26ccc,4),bit.arshift(m.word_26cce,4),m.word_26cd0,m.angle_26cd2,true)
    elseif f<96 then add(m,'word_26cd0',4);place4(m,c,bit.arshift(m.word_26ccc,4),bit.arshift(m.word_26cce,4),m.word_26cd0,m.angle_26cd2,false)
    else
        add(m,'word_26ccc',velocity.x);add(m,'word_26cce',velocity.y);add(m,'word_26cd0',m.byte_26cd3);local remove,bounce=false,false
        if m.byte_26cca==0 then
            if m.byte_26cc0==0 then bounce=true
            else
                if m.word_26cd0==196 then s.phase_frame=0 end
                if m.word_26cd0<20 then m.byte_26cd4=0;o('sound',3);o('stack_multiplier',0)
                    for i=0,3 do local q=m.spheres[i].pos[c.page_back];for j=0,15 do pellet(o,q.x+12,q.y+12,i*64+m.angle_26cd2-64+j*8,32,35)end;for j=0,15 do pellet(o,q.x+12,q.y+12,i*64+m.angle_26cd2-60+j*8,32,35-j)end;m.spheres[i].active=2 end
                    o('stack_multiplier',1);m.word_26cd0,s.patnum=320,128
                end
            end
        else
            if m.byte_26cd4~=0 then byteadd(m,'angle_26cd2',m.byte_26cc0~=0 and -3 or -5)end
            if m.word_26cd0>=400 then remove=true
            elseif m.word_26cd0<20 then
                velocity.x,velocity.y,m.byte_26cd4=0,0,1;o('sound',3)
                for i=0,3 do local q=m.spheres[i].pos[c.page_back];for j=0,47,12 do pellet(o,q.x+12,q.y+12,m.angle_26cd2+8+i*64+j,32,j+35)end end;s.patnum,m.byte_26cd3=128,5
            end
        end
        if bounce then if m.word_26cd0<32 then m.byte_26cd3=2 elseif m.word_26cd0>128 then m.byte_26cd3=-2 end end
        if not remove then local x,y=bit.arshift(m.word_26ccc,4),bit.arshift(m.word_26cce,4);remove=W.word(x+m.word_26cd0)<0 or W.word(x-m.word_26cd0)>416 or W.word(y+m.word_26cd0)< -16 or W.word(y-m.word_26cd0)>386 or s.phase_frame>500 end
        if remove then for i=0,3 do m.spheres[i].active=2 end;s.phase_frame,s.patnum=0,128 end
        place4(m,c,bit.arshift(m.word_26ccc,4),bit.arshift(m.word_26cce,4),m.word_26cd0,m.angle_26cd2,false)
    end;byteadd(m,'angle_26cd2',5)
end
local function moving4(m,s,p,c,r,o,key,speed,kind)
    if s.phase_frame<40 then return end;if s.phase_frame==40 then m.byte_26cca=kind;local q=pos(s,c);local a=W.angle(W.word(q.x+80),W.word(q.y+64),p.x,p.y);m[key].x,m[key].y=W.polar(a,speed)end;M.pattern_183d0(m,s,p,c,r,o,m[key])
end
function M.pattern_188aa(m,s,p,c,r,o)moving4(m,s,p,c,r,o,'point_26cd6',48,0)end
function M.pattern_18b4b(m,s,p,c,r,o)moving4(m,s,p,c,r,o,'point_26cde',52,1)end
function M.pattern_18905(m,s,p,c,r,o)
    local f=s.phase_frame;if f<10 then return end
    if f<70 then s.patnum=128;follow(s,p,c)
    elseif f==70 then o('sound',9);s.patnum,m.speed_26cdb=131,20
    elseif f<100 then return
    elseif f==100 then o('sound',10);s.patnum,m.angle_26cda=134,r:next8()
    elseif f<=160 then byteadd(m,'angle_26cda',-1)
    elseif f<=240 then byteadd(m,'angle_26cda',1);byteadd(m,'speed_26cdb',1)
    elseif m.byte_26cc0~=0 then
        if f<=320 then byteadd(m,'angle_26cda',1);byteadd(m,'speed_26cdb',-1)elseif f<=400 then byteadd(m,'angle_26cda',-1);byteadd(m,'speed_26cdb',1)else s.phase_frame,s.patnum=0,128 end
    else s.phase_frame,s.patnum=0,128 end
    if s.phase_frame>100 and math.fmod(s.phase_frame,8-c.rank)==0 then pellet(o,m.left_26c5a,m.top_26c62,m.angle_26cda,s.b71,m.speed_26cdb);o('sound',3)end
end
function M.pattern_18a1b(m,s,p,c,r,o)
    local f=s.phase_frame;if f<10 then return end
    if f<70 then s.patnum=128;follow(s,p,c)
    elseif f==70 then o('sound',9);s.patnum,m.angle_26cdc=131,216
    elseif f<100 then return elseif f==100 then o('sound',10);s.patnum=134
    elseif f<=132 then pellet(o,m.left_26c5a,m.top_26c62,m.angle_26cdc,35,90);byteadd(m,'angle_26cdc',3)
    elseif f<=150 then pellet(o,m.left_26c5a,m.top_26c62,m.angle_26cdc,35,90);byteadd(m,'angle_26cdc',-3)
    elseif f<=226 then if f%8==1 then if m.byte_26cc0==0 then pellet(o,m.left_26c5a,m.top_26c62,64,7,90)else for i=1,2 do pellet(o,m.left_26c5a,m.top_26c62,r:next8()%64+32,32,80)end end end
    else s.phase_frame,s.patnum=0,128 end
end
function M.pattern_18ba6(m,s,p,c,r,o)
    local f=s.phase_frame;if f<10 then return end
    if f==10 then o('sound',9);s.patnum=131 elseif f<40 then return
    elseif f==40 then o('sound',10);s.patnum=134;o('item',{x=m.left_26c5a,y=m.top_26c62,type=m.word_26c68==6 and 2 or 3})
    elseif f==60 then o('sound',10);o('item',{x=m.left_26c5a,y=m.top_26c62,type=3})
    elseif f==80 then o('sound',10);s.patnum=128;o('item',{x=m.left_26c5a,y=m.top_26c62,type=m.word_26c68==2 and 4 or 3})end
end
function M.pattern_18c4a(m,s,p,c,r,o)
    local f=s.phase_frame;if f<10 then return end
    if f<70 then s.patnum=128;follow(s,p,c)
    elseif f==70 then o('sound',9);s.patnum=131 elseif f<100 then return
    elseif f==100 then o('sound',10);s.patnum=134;m.angle_26ce2=W.angle(m.left_26c5a,m.top_26c62,p.x,p.y);m.direction_26ce3=p.x<=208 and -1 or 1;s.special.u3=m.byte_26cc0
    elseif f<=300 then
        if f%8==0 then o('sound',10);local deltas=c.rank~=0 and {10,-10,30,-30}or {15,-15};for _,a in ipairs(deltas)do bullet(o,m.left_26c5a,m.top_26c62,m.angle_26ce2+a,136,85,80)end end
        if f>=150 and f%2==1 then byteadd(m,'angle_26ce2',f<210 and m.direction_26ce3 or -m.direction_26ce3)end
    else s.phase_frame,s.patnum=0,128 end
end
function M.pattern_18de0(m,s,p,c,r,o)
    local f=s.phase_frame;if f<30 then return end
    if f<70 then s.patnum=128;follow(s,p,c)elseif f==70 then o('sound',9);s.patnum=131 elseif f<120 then return
    elseif f==120 then o('sound',3);s.patnum,m.angle_26ce4=134,4;pellet(o,m.left_26c5a,m.top_26c62,m.angle_26ce4+8,7,80);pellet(o,m.left_26c5a,m.top_26c62,120-m.angle_26ce4,7,80);byteadd(m,'angle_26ce4',10)
    elseif f<=160 then if f%10==0 then o('sound',3);pellet(o,m.left_26c5a,m.top_26c62,m.angle_26ce4+8,7,80);pellet(o,m.left_26c5a,m.top_26c62,120-m.angle_26ce4,7,80);byteadd(m,'angle_26ce4',10)end
    else s.phase_frame,s.patnum=0,128 end
end
function M.pattern_18eb8(m,s,p,c,r,o)
    local f=s.phase_frame;if f<40 then return end;local q=pos(s,c)
    if f==40 then o('sound',9);s.patnum,m.word_26ce6,m.word_26ce8,m.word_26cea,m.angle_26cec=131,W.word(q.x+80),W.word(q.y+80),4,r:next8()
    elseif f<80 then return
    elseif f==80 then o('sound',10);s.patnum=134;place4(m,c,bit.arshift(m.word_26ce6,4),bit.arshift(m.word_26ce8,4),m.word_26cea,m.angle_26cec,true)
    else
        add(m,'word_26cea',2);place4(m,c,m.word_26ce6,m.word_26ce8,m.word_26cea,m.angle_26cec,false)
        for i=0,3 do if 180-c.rank*16<m.word_26cea and f%4==0 then
            o('sound',3);local e=m.spheres[i].pos[c.page_back];if e.x>0 and e.x<416 and e.y>0 and e.y<400 then pellet(o,e.x,e.y,i*64+m.angle_26cec+(m.byte_26cc0==0 and 64 or 96),32,128)end
        end end
        if m.word_26cea>460 then for i=0,3 do m.spheres[i].active=0 end;s.phase_frame,s.patnum=0,128 end
    end;byteadd(m,'angle_26cec',-3)
end
function M.pattern_19173(m,s,p,c,r,o)
    local f=s.phase_frame;if f<50 then return end;if f==50 then m.angle_26ced=0
    elseif f<150 then if f%2==1 then o('sound',3);bullet(o,m.x_26c5c,m.y_26c64,m.angle_26ced,35,86,50);byteadd(m,'angle_26ced',s.b72)end else s.phase_frame=0 end
end
function M.pattern_191cc(m,s,p,c,r,o)
    local f=s.phase_frame;if f<50 then return end
    if f==50 then m.angle_26cee=W.angle(m.x_26c5c,m.y_26c64,W.word(p.x+12),W.word(p.y+12));m.byte_26cef=30;o('sound',9)
    elseif f<=80 then if f%2==1 then o('grcg',0);for _,n in ipairs({1,2,4})do circle(o,m.x_26c5c,m.y_26c64,m.byte_26cef*n)end;byteadd(m,'byte_26cef',-2)
        if f~=80 then o('grcg',13);for _,n in ipairs({1,2,4})do circle(o,m.x_26c5c,m.y_26c64,m.byte_26cef*n)end;o('grcg_off')end end
    elseif f<200 then
        local function pair()bullet(o,m.x_26c5c,m.y_26c64,2,28,86,60);pellet(o,m.x_26c5c,m.y_26c64,2,28,60)end
        if f%8==0 then pair()end;if c.rank>0 and f%8==4 then pair()end;if f%8==0 then o('sound',3)end
    else s.phase_frame=0 end
end
function M.pattern_19353(m,s,p,c,r,o)
    local f=s.phase_frame;if f<50 then return end;if f<190 then if f%32==0 then bullet(o,m.x_26c5c,m.y_26c64,0,23,86,90)elseif f%32==16 then bullet(o,m.x_26c5c,m.y_26c64,0,17,86,90)end else s.phase_frame=0 end
end
function M.advance(m,s,p,c,r)
    local q=pos(s,c)
    if s.phase_frame==0 then
        if s.damage>=m.word_26cf0 or m.word_26cbe>m.word_26cf2 then add(m,'word_26c68',1);m.word_26c66,m.word_26cbe=0,0
        else add(m,'word_26cbe',1);if m.word_26cbe>=m.word_26cf6 then m.word_26c66=1 end
            local pattern=W.word(m.word_26c6a+1);if m.byte_26cc0==0 then if pattern>=m.word_26cf4 then pattern=0 end elseif pattern>7 then pattern=0 end;m.word_26c6a=pattern
            m.word_1ee56=q.y<48 and 1 or q.y>64 and -1 or 1-r:next8()%3
        end
    end;if s.phase_frame<10 then q.y=W.word(q.y+m.word_1ee56)end
end
local patterns={[1]={'180ec','181b3','188aa'},[3]={'18905','18a1b','18b4b'},[5]={'18c4a','18de0','18eb8'},[7]={'18c4a','188aa','18905','181b3','18a1b','18b4b','180ec','18de0','18eb8'},[9]={'19173','191cc','19353'}}
function M.update(m,s,p,c,r,o,h)
    s.phase_frame=W.word(s.phase_frame+1);local q=pos(s,c);s.shot_target_left,s.shot_target_top=W.word(q.x+72),W.word(q.y+56)
    m.left_26c56,m.word_26c58,m.left_26c5a,m.x_26c5c=W.word(q.x+32),W.word(q.x+40),W.word(q.x+64),W.word(q.x+64)
    m.top_26c5e,m.word_26c60,m.top_26c62,m.y_26c64=W.word(q.y+96),W.word(q.y+16),W.word(q.y+114),W.word(q.y+44)
    if c.stage_frame%2==0 then
        if not c.reduce_effects then byteadd(m,'byte_26cf8',8);o('grcg',3);for i=0,1 do o('circle_dots',{x=224,y=200,radius=(m.byte_26cf8+i*128)%256,step=16})end;o('grcg_off')end
        if m.word_26c68%2==1 then byteadd(m,'byte_26cfa',1);if m.byte_26cfa>=64 then m.byte_26cfa=0 end;m.byte_26cc2=(m.byte_26cf9-math.floor(m.byte_26cfa/4))%256 end
    end
    local phase,f=m.word_26c68,s.phase_frame
    if phase==0 then
        m.byte_26cc1,m.byte_26cc2=trunc(f/2)%256,trunc(f/3)%256;palette(c,o,bit.arshift(f,1),0,bit.arshift(f,1))
        if f>100 then m.byte_26cf9,m.byte_26cfa,m.word_26c68,s.phase_frame=m.byte_26cc2,0,1,0;m.word_26c6a,m.word_26cbe,m.word_26cf0,m.word_26cf6,m.word_26cf2,m.word_26cf4,s.damage=r:next8()%3,0,600,2,10,3,0 end
    elseif phase==2 or phase==4 or phase==6 then
        local base=(phase/2-1)*25;m.byte_26cc1,m.byte_26cc2=(trunc(f/4)+50+base)%256,(trunc(f/5)+30+(phase/2-1)*20)%256;M.pattern_18ba6(m,s,p,c,r,o)
        if phase==2 then palette(c,o,51-bit.arshift(f,1),bit.arshift(f,1),50)elseif phase==4 then palette(c,o,bit.arshift(f,1),51-bit.arshift(f,1),51-bit.arshift(f,1))else palette(c,o,51-bit.arshift(f,1),0,0)end
        if f>100 then
            m.byte_26cf9,m.word_26c68,s.phase_frame,m.word_26cbe,s.damage=m.byte_26cc2,phase+1,0,0,0
            if phase==6 then m.word_26c6a,m.word_26cf0,m.word_26cf6,m.word_26cf2,m.word_26cf4,m.byte_26cc0,m.byte_26cc4=r:next8()%8,1500,3,200,9,1,2
            else m.word_26c6a,m.word_26cf0,m.word_26cf6,m.word_26cf2,m.word_26cf4=r:next8()%3,phase==2 and 700 or 800,2,12,3 end
        end
    elseif patterns[phase]then
        local key=patterns[phase][m.word_26c6a+1];if key then M['pattern_'..key](m,s,p,c,r,o)end;M.advance(m,s,p,c,r)
        if phase==9 then if s.phase_frame==1 then q.y=64 end;if s.phase_frame<30 then q.x=W.word(q.x+(m.x_26c5c<p.x and 1 or -1))end end
    end
    M.hittest(m,s,p,c,r,o,h);M.render(m,s,c,o);M.spheres_render(m,s,p,c,o,h)
    if m.word_26c68==8 then
        if M.form1_end(m,s,p,c,r,o,h)==0 then
            m.word_26c68,s.patnum,m.word_26cbe,s.phase_frame,m.word_26c6a,s.damage,m.word_26cf0,m.word_26cf6,m.word_26cf2,m.word_26cf4=9,128,0,0,r:next8()%3,0,1100,2,200,3
            m.byte_26cc5,m.byte_26cc4,m.byte_26cc1,m.byte_26cc2,m.byte_26cf9=1,2,200,150,150
        end
    elseif m.word_26c68==10 then M.finish(m,s,p,c,r,o,h)end;return 1
end
function M.init(m,s,p,c,o,h)
    assert(h and h.intro_player and h.intro_vortex and h.sidebars and h.dialog and h.frame_delay and h.sound_update and h.draw_player and h.fade and h.clear_shots,'TH02魅魔缺少原入场服务')
    h.intro_player();h.dialog('pre');o('patterns_clean',{first=128,last=192});o('patterns_append','mima.bft');h.dialog('stage5_pre_intro');o('vsync_reset');h.frame_delay(10);h.intro_vortex()
    o('patterns_clean',{first=128,last=192});o('patterns_load',{first=128,filename='mima1.bft'});o('patterns_append','stage3_b.btt');for page=0,1 do s.pos[page].x,s.pos[page].y=144,64 end;s.patnum=128
    h.dialog('stage5_pre_unsealed');h.fade('white_out',1);o('clip',{left=32,top=0,right=416,bottom=399});o('grcg',0);o('grcg_fill');o('grcg_off');M.put(m,s,c,o);h.draw_player();o('sound',10);h.sound_update();h.sidebars();h.fade('white_in',3)
    o('music_command',{command=1,argument=0});o('music_load',{filename='mima.m',mode=0x600});o('music_command',{command=0,argument=0});h.dialog('stage5_pre_winged');h.dialog('post');h.clear_shots()
    s.damage,s.killed,s.phase_frame,s.b6b,m.word_26c68,m.word_26c66,m.word_26cbe=0,0,0,0,0,0,0;o('tile_mode','none');m.byte_26cc1,m.byte_26cc2,m.byte_26cc3,m.byte_26cc5,m.byte_26cc4=0,0,13,3,12
    o('access_page',c.page_front);o('graph_clear');o('access_page',c.page_back);o('graph_clear');o('grcg',11);o('clip',{left=416,top=0,right=639,bottom=399});o('access_page',c.page_front);o('grcg_fill');o('access_page',c.page_back);o('grcg_fill');o('grcg_off');o('clip',{left=32,top=0,right=416,bottom=399})
    m.word_26c6a=0;for i=0,7 do m.spheres[i].active=0 end;m.byte_26cc0=0;M.config(s,c)
end
function M.skill(c,stats)
    local v=math.max(0,W.word(50-stats.total_misses*3-stats.total_bombs));stats.item_skill=math.max(0,math.min(25,stats.item_skill));stats.skill=W.word(c.rank*20+10-stats.continues*3+v+stats.item_skill);return stats.skill
end
function M.game_end(m,s,p,c,r,o,h)
    c.palette_tone=0;o('palette',{tone=0,colors=c.palette});assert(h.game_clear,'TH02魅魔缺少原结束/记录服务');h.game_clear(m,s,p,c);m.finished=true
end
function M.form1_end(m,s,p,c,r,o,h)
    h.clear_shots();assert(h.clear_bullets)();M.put(m,s,c,o);h.dialog('pre');h.dialog('stage5_form1defeat')
    if assert(h.stats).continues~=0 then o('music_command',{command=2,argument=10});h.fade('white_out',10);h.frame_delay(50);o('score_direct',50000);M.game_end(m,s,p,c,r,o,h);return 1 end
    o('patterns_clean',{first=128,last=192});o('patterns_load',{first=128,filename='mima2.bft'});h.dialog('post');o('access_page',c.page_front);o('grcg',0);o('grcg_fill');o('access_page',c.page_back);o('grcg_fill');o('grcg_off');m.byte_26cc0=0;return 0
end
function M.finish(m,s,p,c,r,o,h)
    M.put(m,s,c,o);h.dialog('stage5_post');o('score_direct',100000);if assert(h.stats).continues==0 then assert(h.save_clear)()end;M.game_end(m,s,p,c,r,o,h)
end
return M
