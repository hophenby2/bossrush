-- TH02 boss/b3.cpp：五颗魔法石完整九阶段、图块开合与全部攻击。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local B={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function long(n)return(n+2147483648)%4294967296-2147483648 end
local function rolled(y,c)y=M.word(y+c.scroll_line);return y>=400 and M.word(y-400)or y end
local function draw(sink,kind,x,y,pattern)sink(kind,{x=M.word(x),y=M.word(y),patnum=pattern})end
local function pellet(sink,x,y,a,g,v)sink('pellet',{x=M.word(x),y=M.word(y),angle=a%256,group=g,speed=M.word(v)})end
local function bullet(sink,x,y,a,g,p,v)sink('bullet16',{x=M.word(x),y=M.word(y),angle=a%256,group=g,patnum=p,speed=M.word(v)})end
local function pillar(sink,x,y,duration,pattern)sink('pillar',{x=M.word(x),y=M.word(y),duration=duration,patnum=pattern})end
function B.new()
    local m={frames=0,phase=0,pattern=0,pattern_frame=0,bullet_x=0,bullet_y=0,ring_y=0,kill_frame={},angle_1eb28=0,pillar_x=0,pillar_state=0,angle_faf=0,angle_fb0=0,angles_fb1={},ring_flags={},ring_phase=0,ring_i=0,ring_done=0,ring_tiles={0,0,0}}
    for i=0,4 do m.kill_frame[i],m.angles_fb1[i]=0,0 end;for i=0,23 do m.ring_flags[i]=0 end;return m
end
function B.bg(m,s,c,sink)
    for i=0,4 do local e=s.stones[i];if e.flag<4 then sink('invalidate',{x=e.left,y=e.top,width=32,height=32});if e.flag==3 then e.flag=4 end end end
end
function B.render(m,s,c,sink)
    for i=0,4 do local e=s.stones[i];if e.flag<2 then
        if e.unknown~=0 then sink('sound',4);draw(sink,'draw_white',e.left,rolled(e.top,c),e.patnum);e.unknown=0 else draw(sink,'draw32',e.left,rolled(e.top,c),e.patnum)end
    end end
end
function B.kill(m,s,stone,c,sink)
    local e=s.stones[stone];local f=m.kill_frame[stone];local duration,pattern=64,10
    sink('sparks',{x=M.word(e.left+16),y=(e.top+12)%65536,speed=80,count=2,unused=false});local top=rolled(e.top,c)
    if stone==4 then
        duration=96;sink('explode',{x=M.word(e.left+8),y=M.word(e.top+8),frame=f})
        if f>=24 then sink('explode',{x=M.word(e.left+8),y=M.word(e.top+8),frame=M.word(f-24)})end
        if f<32 then draw(sink,'draw32',e.left,top,e.patnum);m.kill_frame[4]=M.word(f+1);return 0 end
        if f==56 then s.angle_1e510=224 end;pattern=pattern+trunc(M.word(f-32)/8)
    else pattern=pattern+trunc(f/8)end
    m.kill_frame[stone]=M.word(f+1);if m.kill_frame[stone]>=duration then m.kill_frame[stone]=0;e.flag=3;return 1 end
    draw(sink,'draw_unrolled',e.left,top,pattern);return 0
end
function B.hittest(m,s,p,c,random,sink,host)
    m.pattern_frame=M.word(m.pattern_frame+1);assert(host and host.hittest,'TH02魔法石缺少原命中服务')
    for i=0,4 do local e=s.stones[i]
        if e.flag<=1 then
            -- dormant也实际调用shots_hittest并消费自机弹，然后才排除伤害。
            local damage=host.hittest(e.left,e.top,32,40,e)
            if damage~=0 and e.flag==1 then
                e.unknown,e.damage=1,M.word(e.damage+damage);local hp=i==4 and 930 or i<=1 and 140 or 120
                if hp<=e.damage then
                    e.flag=2;sink('score',30000)
                    if i<=3 then sink('item',{x=M.word(e.left+8),y=M.word(e.top+12),type=i==0 and 2 or i<=2 and 3 or 2});sink('sound',2)
                    else sink('invincibility',200)end
                end
            end
        end
    end
    for i=0,4 do local e=s.stones[i];if e.flag==1 then s.shot_target_left,s.shot_target_top=M.word(e.left+8),M.word(e.top+8);break end end
    if p.y<96 then pellet(sink,m.bullet_x,m.bullet_y,random:next8()%16-7,25,77)end
end
function B.config(s,c)s.b6e,s.b6f,s.group,s.b71=c.rank~=0 and 24 or 12,c.rank~=0 and 0 or 2,c.rank~=0 and 36 or 33,c.rank~=0 and 33 or 34 end
function B.pattern_119cd(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<30 then return end
    if f<180 then
        if math.fmod(f,24)==0 then for i=0,1 do local e=s.stones[i];if e.flag==1 then pellet(sink,e.left+12,e.top+8,0,s.b6e,38)end end end
    elseif f>=200 then
        if f<310 then if f%16==0 then for i=0,1 do local e=s.stones[i];if e.flag==1 then bullet(sink,e.left+12,e.top+8,0,25,81,80)end end end
        elseif f>350 then s.phase_frame=0 end
    end
end
local function outer(s,sink)
    for stone=2,3 do local e=s.stones[stone];if e.flag==1 then for i=0,5 do bullet(sink,e.left+12,e.top+8,i*42,130,82,56)end end end
end
function B.pattern_11a87(m,s,p,c,r,sink,removed)
    local f=s.phase_frame;if f<30 then return end;local period=(f<200 and 110 or 90)-removed*20;assert(period~=0,'TH02魔法石外圈原周期为零');if math.fmod(f,period)==0 then outer(s,sink)end
end
function B.pattern_11b5d(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<50 then return end
    if f==50 then s.pillar_frames_new=36;for _,x in ipairs({48,192,240,384})do pillar(sink,x,96,16,103)end
    elseif f==80 then for _,x in ipairs({80,160,272,352})do pillar(sink,x,96,16,103)end;s.phase_frame=0 end
end
function B.pattern_11bfe(m,s,p,c,r,sink)
    if s.phase_frame%4==0 then pellet(sink,m.bullet_x,m.bullet_y,m.angle_1eb28,35,70);m.angle_1eb28=(m.angle_1eb28+8)%256;if m.angle_1eb28>130 then s.phase_frame,m.angle_1eb28=0,0 end end
end
function B.pattern_11c37(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<24 then return end;local period=28-c.rank*3;assert(period~=0,'TH02魔法石追踪柱周期为零')
    if math.fmod(f,period)==0 then s.pillar_frames_new=30;pillar(sink,bit.band(M.word(p.x+16),0xfff0),96,16,103)end;if f>=140 then s.phase_frame=0 end
end
function B.pattern_11c8a(m,s,p,c,r,sink)
    local f=s.phase_frame
    if f<102 then if math.fmod(f,6)==0 then
        local a=M.angle(0,0,M.word(p.x-s.stones[4].left),M.word(p.y-32));local d=f<40 and r:next8()%32+16 or(95-f)%256
        pellet(sink,m.bullet_x,m.bullet_y,a+d,32,80);pellet(sink,m.bullet_x,m.bullet_y,a-d,32,80)
    end else s.phase_frame=0 end
end
function B.pattern_11d30(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<16 then return end;if f==16 then m.pillar_x,m.pillar_state=32,0 end
    if m.pillar_state==0 and f%8==0 then
        s.pillar_frames_new=16;pillar(sink,m.pillar_x,96,3,111);pillar(sink,432-m.pillar_x,96,3,111);m.pillar_x=M.word(m.pillar_x+16)
        if m.pillar_x>176 then m.pillar_state=1;m.pillar_x=M.word(m.pillar_x+16)end
    end
    if m.pillar_state>36 then
        if f%8==0 then pillar(sink,m.pillar_x,96,1,111);pillar(sink,432-m.pillar_x,96,1,111);m.pillar_x=M.word(m.pillar_x-16);if m.pillar_x<64 then m.pillar_state,s.phase_frame,m.pillar_x=0,0,32 end end
    elseif m.pillar_state~=0 then m.pillar_state=(m.pillar_state+1)%256 end
end
function B.pattern_11df6(m,s,p,c,r,sink)
    if s.phase_frame%16==0 then for i=s.b6f,3 do local e=s.stones[i];bullet(sink,e.left,e.top,r:next8(),131,82,32)end end;if s.phase_frame>110 then s.phase_frame=0 end
end
function B.pattern_11e40(m,s,p,c,r,sink)
    if s.phase_frame%4==0 then pellet(sink,m.bullet_x,m.bullet_y,r:next8(),s.b71,math.floor(s.phase_frame/2)+30)end;if s.phase_frame>130 then s.phase_frame=0 end
end
function B.pattern_11e76(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<16 then return end
    if f<80 then
        if math.fmod(f,36)==0 then s.pillar_frames_new=30;pillar(sink,(r:next8()%24+2)*16,96,12,111)end
        if math.fmod(f,40)==0 and c.rank~=0 then pellet(sink,m.bullet_x,m.bullet_y,0,25,70)end
    elseif f<120 then if f==100 then s.pillar_frames_new=30;for i=0,2 do pillar(sink,(r:next8()%24+2)*16,96,12,111)end end
    else s.phase_frame=0 end
end
function B.pattern_11f2f(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<16 then return end;if f==16 then m.angle_faf=41 end
    if math.fmod(f,30)==0 then for i=0,3 do local e=s.stones[i];bullet(sink,e.left,e.top,m.angle_faf,25,82,60);bullet(sink,e.left,e.top,-m.angle_faf,25,82,60)end;m.angle_faf=(m.angle_faf-3)%256 end
    if m.angle_faf>=200 then s.phase_frame=0 end
end
function B.pattern_11fb5(m,s,p,c,r,sink)
    if s.phase_frame==2 then m.angle_fb0=62 end
    if s.phase_frame%8==0 then pellet(sink,m.bullet_x,m.bullet_y,-m.angle_fb0,s.group,64);pellet(sink,m.bullet_x,m.bullet_y,m.angle_fb0,s.group,64);m.angle_fb0=(m.angle_fb0-3)%256;if m.angle_fb0>200 then s.phase_frame=0 end end
end
function B.pattern_1200f(m,s,p,c,r,sink)
    local f=s.phase_frame;if f<60 then return end
    if math.fmod(f,64)==0 then for i=0,4 do m.angles_fb1[i]=M.angle(0,0,M.word(p.x-s.stones[i].left),M.word(p.y-32))end end
    if f%4==0 then
        if f<384 then
            if math.floor(math.fmod(f,64)/4)<=8 then for i=0,4 do local e=s.stones[i];pellet(sink,e.left+12,e.top+12,m.angles_fb1[i],32,112)end;sink('sound',3)end
        else sink('stack_multiplier',0);for i=0,4 do local e=s.stones[i];bullet(sink,e.left+8,e.top+8,m.angles_fb1[4],33,86,112)end;sink('sound',3)end
    end
    if f>=447 then s.phase_frame=0;sink('stack_multiplier',1)end
end
function B.open(m,s,stone)
    local e=s.stones[stone]
    if stone<=1 then e.patnum=M.word(e.patnum+1);if e.patnum>=155 then e.flag=1;return 1 end
    elseif stone<=3 then
        if e.patnum<152 then e.patnum=M.word(e.patnum+1)end;if e.patnum==152 then e.patnum=156 else e.patnum=M.word(e.patnum+1)end
        if e.patnum>=159 then e.flag=1;return 1 end
    elseif stone==4 then
        if e.patnum<152 then e.patnum=M.word(e.patnum+1)end;if e.patnum==152 then e.patnum=160 else e.patnum=M.word(e.patnum+1)end
        if e.patnum>=163 then e.flag=1;return 1 end
    end;return 0
end
function B.close(m,s)
    local e=s.stones[4];if e.patnum>=160 then e.patnum=M.word(e.patnum-1)end
    if e.patnum==159 then e.flag,e.patnum=0,151 else e.patnum=M.word(e.patnum-1)end;return e.patnum<=148 and 1 or 0
end
function B.ring_step(m,s,flag)
    if s.phase_frame%2==1 then assert(m.ring_i>=0 and m.ring_i<12,'TH02魔法石图块圈游标越界');m.ring_flags[m.ring_i],m.ring_flags[23-m.ring_i]=flag%256,flag%256;m.ring_i=(m.ring_i+1)%256
        if m.ring_i>=12 then m.ring_phase,m.ring_i=(m.ring_phase+1)%256,0 end
    end
end
function B.ring_put(m,s,c,sink)
    sink('egc_start_noframe')
    for i=0,23 do local flag=m.ring_flags[i]
        if flag>=1 and flag<=3 then sink('tile',{x=32+i*16,y=m.ring_y,patnum=m.ring_tiles[flag]});m.ring_flags[i]=0;if flag==3 then m.ring_done=(m.ring_done+1)%256 end end
    end;sink('egc_off')
end
function B.ring_animate(m,s,c,sink,t1,t2,t3)
    local f=s.phase_frame;if f<49 then return 0 end
    if f==49 then for i=0,23 do m.ring_flags[i]=0 end;m.ring_i,m.ring_phase,m.ring_done=0,0,0;m.ring_tiles[1],m.ring_tiles[2],m.ring_tiles[3]=t1,t2,t3
    elseif m.ring_phase<=2 then B.ring_step(m,s,m.ring_phase+1)end
    B.ring_put(m,s,c,sink);return m.ring_done>=24 and 1 or 0
end
local patterns4={'11b5d','11bfe','11c37','11df6','11e40','11e76'}
local patterns6={'11fb5','11f2f','11fb5','1200f'}
local patterns8={'11d30','11bfe','11c8a','11df6','11e40','11e76'}
local function dispatch(list,m,s,p,c,r,sink)local key=assert(list[m.pattern+1],'TH02魔法石攻击索引越界');B['pattern_'..key](m,s,p,c,r,sink)end
function B.update(m,s,p,c,random,sink,host)
    s.phase_frame=M.word(s.phase_frame+1);m.frames=long(m.frames+1);B.hittest(m,s,p,c,random,sink,host);B.render(m,s,c,sink);local removed=0
    for i=0,4 do local e=s.stones[i];if e.flag==2 then B.kill(m,s,i,c,sink)elseif e.flag==4 then removed=removed+1 end end
    if removed>=5 then return 2 end
    local f=s.phase_frame
    if m.phase==0 then
        if f==50 or f==52 or f==54 or f==58 or f==60 or f==62 then for i=0,1 do s.stones[i].patnum=M.word(s.stones[i].patnum+1)end
        elseif f==64 then for i=0,1 do local e=s.stones[i];e.patnum,e.flag=M.word(e.patnum+1),1 end;s.phase_frame,m.phase,m.pattern_frame=0,1,0 end
    elseif m.phase==1 then
        B.pattern_119cd(m,s,p,c,random,sink)
        if m.frames>1300 then for i=0,1 do if s.stones[i].flag==1 then s.stones[i].flag=2 end end end
        if removed>=2 and math.fmod(s.phase_frame,3)==0 then B.open(m,s,2);if B.open(m,s,3)==1 then m.phase,s.phase_frame,m.pattern_frame=2,0,0 end;m.frames=0 end
    elseif m.phase==2 then
        if m.frames>1300 then for i=2,3 do if s.stones[i].flag==1 then s.stones[i].flag=2 end end end
        if removed>=4 then m.phase,s.phase_frame,m.pattern,m.pattern_frame,s.shot_target_left,s.shot_target_top=3,0,0,0,M.word(s.stones[4].left+8),32
        else B.pattern_11a87(m,s,p,c,random,sink,removed)end
    elseif m.phase==3 then
        if B.ring_animate(m,s,c,sink,41,42,43)==1 and math.fmod(s.phase_frame,3)==0 and B.open(m,s,4)==1 then m.phase,s.phase_frame,m.pattern_frame,m.frames=4,0,0,0 end
    elseif m.phase==4 then
        dispatch(patterns4,m,s,p,c,random,sink)
        if s.phase_frame==0 then m.pattern,m.pattern_frame=(m.pattern+1)%256,0;if m.pattern>5 then m.phase,m.pattern=5,0 end end
        if s.stones[4].damage>=500 then s.stones[4].damage=500 end
    elseif m.phase==5 then
        if math.fmod(s.phase_frame,3)==0 and m.pattern==0 then m.pattern=B.close(m,s)end
        if B.ring_animate(m,s,c,sink,42,41,40)==1 then m.phase,s.phase_frame,m.pattern_frame,m.frames,m.pattern=6,0,0,0,0 end
    elseif m.phase==6 then
        dispatch(patterns6,m,s,p,c,random,sink)
        if s.phase_frame==0 then m.pattern,m.pattern_frame=(m.pattern+1)%256,0;if m.pattern>3 then m.phase=7 end end
    elseif m.phase==7 then
        if B.ring_animate(m,s,c,sink,41,42,43)==1 and math.fmod(s.phase_frame,3)==0 and B.open(m,s,4)==1 then m.phase,s.phase_frame,m.pattern_frame,m.frames,m.pattern=8,0,0,0,0 end
    elseif m.phase==8 then
        dispatch(patterns8,m,s,p,c,random,sink)
        if s.phase_frame==0 then m.pattern,m.pattern_frame=(m.pattern+1)%256,0;if m.pattern>5 then m.pattern=1 end;if m.frames>2000 then s.stones[4].flag=2 end end
    else error('TH02魔法石阶段越界')end
    return 1
end
function B.finish(m,s,c,sink,host)
    assert(host and host.dialog and host.stage_bonus,'TH02魔法石离场缺少原对话/结算服务');host.dialog('pre',c,sink);host.dialog('postboss',c,sink);host.stage_bonus(c,sink);sink('overlay_leave');c.stage_id=c.stage_id+1
end
function B.reset(m,s,c,sink)
    s.phase_frame=0;local xs={128,288,48,368,208};local ys={32,32,48,48,32}
    for i=0,4 do local e=s.stones[i];e.flag,e.damage,e.patnum,e.unknown,e.left,e.top=0,0,148,0,xs[i+1],ys[i+1]end
    m.bullet_y,m.bullet_x=40,220;sink('clear_enemies');s.pillar_frames_new=12;m.pattern_frame,m.frames,m.phase,m.pattern,s.angle_1e510=0,0,0,0,32;m.ring_y=rolled(96,c);B.config(s,c)
end
function B.init(m,s,c,sink,host)
    assert(host and host.dialog,'TH02魔法石出场缺少原对话服务');host.dialog('pre',c,sink);host.dialog('preboss',c,sink);host.dialog('post',c,sink)
    sink('music_command',{command=1,argument=0});sink('music_load',{filename='boss2.m',mode=0x600});sink('music_command',{command=0,argument=0});B.reset(m,s,c,sink);sink('enable_pillars')
end
return B
