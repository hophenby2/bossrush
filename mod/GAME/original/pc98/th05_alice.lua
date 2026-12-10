-- TH05三面Alice：两个26字节custom覆盖人偶、15阶段与原横向光束。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local bit=require('bit');local A={}
local wave_patterns={{1,2,3},{2,3,5},{3,4,5},{4,5,6}}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
function A.initialize(c)c.alice_puppet_patterns={[0]=0,[1]=0};c.alice_pattern,c.alice_beam_frame,c.alice_beam_window=0,0,0 end
function A.entrance(c)
    for i=0,1 do local p=c.custom[i];local dx,dy=M.polar(p.angle,p.val2);p.x,p.y=M.word((i==0 and 1536 or 4608)+dx),M.word(1536+dy);p.angle=(p.angle+(i==0 and -2 or 2))%256;p.val2=M.word(p.val2-32);p.px,p.py=p.x,p.y end
end
function A.puppet_pattern(p,c,pattern,random,host,out)
    local frame,t=p.val1,c.bullet_template
    if pattern==6 then return frame>=96 elseif pattern==7 then return false end
    if frame==16 then out('circle_shrinking',{x=p.x,y=p.y})end
    if frame>=32 then
        if pattern~=1 then p.sprite=194 end
        local fire=false
        if pattern==1 then if frame<64 and c.frame_mod2~=0 then t.pattern,t.spawn_type,t.speed,t.group,t.x,t.y,t.angle=0,16,32,0,p.x,p.y,random:next16()%256;fire=true;p.sprite=194 end
        elseif pattern==2 then if frame==32 then t.pattern,t.x,t.y,t.spawn_type,t.speed,t.group,t.spread,t.spread_delta,t.stack,t.stack_delta,t.angle=0,p.x,p.y,16,24,9,3,18,5,5,0;fire=true end
        elseif pattern==3 or pattern==4 then
            if frame<64 and frame%8==0 then t.pattern,t.x,t.y,t.spawn_type,t.speed,t.group,t.spread,t.spread_delta,t.angle=0,p.x,p.y,16,32,pattern==3 and 3 or 5,pattern==3 and 5 or 12,pattern==3 and 16 or 8,0;fire=true end
        elseif pattern==5 then if c.frame%32==0 then t.pattern,t.x,t.y,t.spawn_type,t.speed,t.group,t.spread,t.spread_delta,t.angle=0,p.x,p.y,16,24,3,7,12,0;fire=true end
        else error('TH05 Alice人偶攻击回调未知')end
        if fire then host.tune(t);emit(c,0,out)end
        if pattern~=5 and frame>=96 then p.sprite=190;return true end
    end;return false
end
function A.puppets_update(m,c,random,host,out)
    c.shot_box_rx,c.shot_box_ry=320,320
    for i=0,1 do local p=c.custom[i]
        if p.flag==1 then
            if p.x~=p.px or p.y~=p.py then
                for _,axis in ipairs({'x','y'})do local target=axis=='x'and p.px or p.py;local value=M.word(target-p[axis]);local step=trunc(value/32)
                    if step~=0 then p[axis]=M.word(p[axis]+step)else step=trunc(value/4);if step~=0 then p[axis]=M.word(p[axis]+step)else p[axis]=target end end
                end;p.sprite=192
            else
                p.sprite=190
                if A.puppet_pattern(p,c,c.alice_puppet_patterns[i],random,host,out)then p.px,p.py=random:next16()%5120+512,random:next16()%2560+256;c.alice_puppet_patterns[i]=bit.band(random:next16(),3)+1;p.val1=0
                else p.val1=(p.val1+1)%65536 end
            end
            if(p.x-c.player_x+192)%65536<384 and(p.y-c.player_y+192)%65536<384 then c.player_hit=1 end
            if c.boss_state[9]~=3 then
                c.shot_box_x,c.shot_box_y=p.x,p.y;p.damage=M.word(assert(host.shots_hittest(c)));if p.damage~=0 then out('sound',4)end;p.val3=M.word(p.val3-p.damage)
                if p.val3<0 then p.flag=(p.flag+1)%256;p.sprite,p.damage=4,0;out('sound',12);c.score_delta=(c.score_delta+100)%4294967296 end
            else p.damage=0 end
        elseif p.flag~=0 then
            if p.flag%4==0 then p.sprite=M.word(p.sprite+1)
                if p.sprite>=12 then p.flag,p.x,p.y,p.px,p.py,p.val3,p.sprite=0,3072,-4096,3072,-256,500,192;c.alice_puppet_patterns[i]=6;m.hp=M.word(m.hp-300)end
            end;p.flag=(p.flag+1)%256
        end
    end
end
function A.beam(m,c,host,out)
    local p0,p1=c.custom[0],c.custom[1];if p0.x~=p0.px or p0.y~=p0.py or p1.x~=p1.px or p1.y~=p1.py then return end
    c.alice_beam_frame=(c.alice_beam_frame+1)%65536;local frame,state,t=c.alice_beam_frame,c.boss_state,c.bullet_template
    if frame<16 then return end
    if frame==16 then state[9],p0.val2,p1.val2,state[8]=1,64,64,196;c.alice_beam_window=(c.alice_beam_window+32)%65536;return end
    if frame<32 then return end
    if frame<64 then state[9]=2;p0.val2,p1.val2=M.word((64-frame)*2),M.word((64-frame)*2);return end
    if frame<80 then if frame==64 then out('sound',8)end;state[9]=3;if frame==71 or frame==79 then state[8]=(state[8]+2)%256 end;return end
    t.spawn_type,t.pattern,t.speed,t.group=18,0,24,0;host.tune(t)
    c.shot_box_rx,c.shot_box_ry,c.shot_box_x,c.shot_box_y=896,128,M.word(p0.x+1024),p0.y
    if assert(host.shots_hittest_laser(c))%65536~=0 then out('sound',9)end
    if(c.player_x-p0.x)%65536<2048 and(p0.y-c.player_y+64)%65536<128 then c.player_hit=1 end
    if m.phase_frame%16==0 and m.phase_frame%256<c.alice_beam_window then t.pattern,t.group,t.angle,t.x,t.y,t.stack,t.stack_delta,t.speed=44,7,0,m.x,M.word(m.y-128),8,6,32;host.tune(t);emit(c,0,out);out('sound',3)end
end
local function charge(m,out)
    out('gather_3stack',{frame=M.word(m.phase_frame-40),first=9,other=8});m.sprite=184;if m.phase_frame==40 then out('sound',8)end
end
function A.opening(m,c,random,host,out)
    if m.phase_frame<64 then charge(m,out);return end
    if m.phase_frame~=64 then return end
    local t=c.bullet_template;t.spawn_type,t.group,t.spread=2,13,2;host.tune(t)
    for i=0,31 do t.pattern=i%2~=0 and 44 or 0;t.speed=bit.band(random:next16(),63)+12;t.x=M.word(random:next16()%768+m.x-384);t.y=M.word(random:next16()%768+m.y-512);emit(c,0,out)end
    m.sprite=182;out('sound',15)
end
function A.pattern(m,c,random,host,out)
    local pattern,frame,t=c.alice_pattern,m.phase_frame,c.bullet_template
    if pattern==1 then A.opening(m,c,random,host,out)
    elseif pattern==2 or pattern==3 then
        if frame<64 then charge(m,out);return end
        if frame==64 then
            t.spawn_type,t.group,t.pattern,t.spread,t.spread_delta,t.stack,t.stack_delta,t.speed,t.angle=18,pattern==2 and 11 or 9,pattern==2 and 48 or 44,pattern==2 and 28 or 7,8,pattern==2 and 4 or 5,pattern==2 and 8 or 7,24,0
            host.tune(t);emit(c,0,out);m.sprite=180;out('sound',15);return
        end
    elseif pattern>=4 and pattern<=6 then
        if frame<64 then charge(m,out);if pattern==5 or pattern==6 then c.boss_state[15]=pattern==5 and 8 or 0 end;return end
        if pattern==4 and frame==64 then
            local l=c.lasers.template;l.color,l.width,l.x,l.y,l.active_age,l.speed=6,8,t.x,t.y,40,80;l.angle=M.angle(l.x,l.y,c.player_x,c.player_y)
            L.shootout(c.lasers,c,out);l.angle=(l.angle+16)%256;L.shootout(c.lasers,c,out);l.angle=(l.angle-32)%256;L.shootout(c.lasers,c,out)
            t.spawn_type,t.group,t.pattern,t.spread,t.spread_delta,t.speed,t.angle=18,13,44,20,8,24,0;host.tune(t);emit(c,0,out);m.sprite=180;return
        elseif pattern==5 and frame%4==0 then
            t.spawn_type,t.group,t.pattern,t.stack,t.stack_delta,t.speed=18,7,44,8,7,24;host.tune(t);t.angle=c.boss_state[15];emit(c,0,out);t.angle=(-t.angle)%256;emit(c,0,out);c.boss_state[15]=(c.boss_state[15]+5)%256;m.sprite=180;out('sound',15)
        elseif pattern==6 and frame%4==0 then
            t.spawn_type,t.group,t.pattern,t.spread,t.spread_delta,t.speed=18,4,48,20,7,40;host.tune(t);t.angle=c.boss_state[15];emit(c,0,out);c.boss_state[15]=(c.boss_state[15]+2)%256;m.sprite=180;out('sound',3)
        end
    else error('TH05 Alice本体攻击回调未知')end
    if frame==96 then m.phase_frame,m.mode=0,0 end
end
local function targets(c,left,right,y,pattern,reset_frame)
    for i=0,1 do local p=c.custom[i];p.px,p.py=(i==0 and left or right)*16,y*16;p.val3=500;c.alice_puppet_patterns[i]=pattern;if reset_frame then p.val1=0 end end
end
function A.update(m,p,c,score_digits,random,host,out)
    c.homing_x,c.homing_y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1);local t,g,state=c.bullet_template,c.gather_template,c.boss_state;t.spawn_type,t.x,t.y=0,m.x,M.word(m.y-128);g.x,g.y=t.x,t.y
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp,g.radius,g.angle_delta,g.ring_points=9600,7400,1024,2,8 end
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=128 then m.phase,m.phase_frame=1,0;out('sound',13);c.bg_bombing_func=c.alice_bg_func end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.phase,m.phase_frame,m.mode,m.phase_state,state[10],state[9]=2,0,1,0,24,0 end
    elseif m.phase==2 then
        A.opening(m,c,random,host,out);B.hittest(m,c,host,out)
        if m.phase_frame==128 then
            for i=0,1 do local e=c.custom[i];e.flag,e.sprite,e.val2,e.angle,e.val3,e.x=1,190,4096,i==0 and 96 or 32,500,-15984;c.alice_puppet_patterns[i]=1 end
        elseif m.phase_frame>128 then A.entrance(c);if c.custom[0].val2==0 then m.phase,m.mode,m.phase_frame,m.phase_state,state[7],c.alice_beam_window=3,0,0,0,0,160 end end
    elseif m.phase==3 or m.phase==6 or m.phase==9 or m.phase==12 then
        local timed_out=false
        if m.mode==0 then
            if B.fly_random(m,c,M.word(m.phase_frame-8),random)then m.mode,m.phase_frame=1,0;m.phase_state=(m.phase_state+1)%256
                if m.phase_state>=24 then timed_out=true else c.alice_pattern=assert(wave_patterns[state[7]+1])[random:next16()%3+1]end
            end
        elseif m.mode==1 then A.pattern(m,c,random,host,out)end
        local hit=false;if not timed_out then hit=B.hittest(m,c,host,out)end
        if timed_out or hit then
            if hit then Mid.bonus(m,c,7,true,random,out);B.items_drop(m,p,random,out)end
            state[7]=(state[7]+1)%256;if c.bullet_clear_time<20 then c.bullet_clear_time=20 end;out('explosion_small',1);m.phase=(m.phase+1)%256;m.phase_frame,m.phase_state,m.mode,m.hp=0,0,0,m.end_hp;m.end_hp=m.phase<12 and M.word(m.end_hp-2200)or 0;c.alice_beam_frame=0
        end
    elseif m.phase==4 or m.phase==7 or m.phase==10 or m.phase==13 then
        if m.phase==13 then targets(c,64,320,128,5,false)else targets(c,128,256,128,7,false)end
        if B.fly_towards(m,c,3072,1024)then m.phase_frame=0;m.phase=(m.phase+1)%256 end;B.hittest(m,c,host,out)
    elseif m.phase==5 or m.phase==8 or m.phase==11 then
        targets(c,128,256,128,7,false);A.beam(m,c,host,out);B.hittest(m,c,host,out)
        if m.phase_frame>=600 then
            Mid.bonus(m,c,5,true,random,out);out('explosion_small',1);if c.bullet_clear_time<20 then c.bullet_clear_time=20 end;m.phase=(m.phase+1)%256;m.phase_frame,state[9]=0,0;targets(c,320,64,96,2,true)
        end
    elseif m.phase==14 then
        -- 末段只改目标与回调，原作不再给人偶补HP。
        for i=0,1 do local e=c.custom[i];e.px,e.py=(i==0 and 64 or 320)*16,2048;c.alice_puppet_patterns[i]=5 end
        t.spawn_type,t.group,t.angle,t.pattern=16,2,64,84;if m.phase_frame%32==0 then t.speed,t.spread,t.spread_delta=32,13,10;host.tune(t);emit(c,0,out);out('sound',3)end
        local finish=m.phase_frame>=1000;if not finish and B.hittest(m,c,host,out)then m.phase_state=1;finish=true end
        if finish then m.phase_frame,m.phase=0,253;c.custom[0].flag,c.custom[1].flag=2,2 end
    else B.defeat_update(m,p,c,10,score_digits,random,out)end
    out('hud_hp',{current=m.hp,maximum=9600})
    if m.phase>=3 and m.phase<254 then A.puppets_update(m,c,random,host,out)end
end
function A.puppets_render(c,out)
    local centers={};local last_top
    for i=0,1 do local p=c.custom[i]
        if p.flag~=0 then
            local left,top=math.floor(p.x/16)+16,math.floor(p.y/16)
            if left>0 and left<416 and top> -16 and top<384 then
                local bob=math.floor((c.frame%32<16 and c.frame_mod16 or 16-c.frame_mod16)/2);local pattern=p.sprite+(p.flag==1 and c.frame_mod2 or 0)
                out('puppet_sprite',{left=left,top=top+bob,pattern=pattern,white=p.damage~=0});top=math.floor(p.y/16)+16
                if c.boss_state[9]==1 and c.frame_mod2~=0 then out('grcg_setcolor',{mode=192,color=15});out('grcg_circle',{x=left+16,y=top,radius=p.val2%65536});out('outport',{port=124,value=0})
                elseif c.boss_state[9]==2 then out('grcg_setcolor',{mode=192,color=15});out('grcg_circlefill',{x=left+16,y=top,radius=p.val2%65536});out('outport',{port=124,value=0})end
                centers[i],last_top=left+16,top
            end
        end
    end
    if c.boss_state[9]==2 or c.boss_state[9]==3 then
        assert(centers[0]and centers[1]and last_top,'TH05 Alice光束读取了未初始化的屏幕中心')
        if c.boss_state[9]==2 then out('grcg_setcolor',{mode=192,color=9});out('grcg_hline',{left=centers[0],right=centers[1],top=last_top});out('outport',{port=124,value=0})
        else out('beam_sprite',{left=centers[0],top=last_top,pattern=c.boss_state[8]});out('beam_sprite',{left=centers[0]+64,top=last_top,pattern=c.boss_state[8]+1})end
    end
end
function A.render(m,c,out)
    local large=m.phase==254;local pattern=m.sprite
    if not large then pattern=pattern+(pattern==180 and math.floor(c.frame_mod16/4)or pattern==184 and c.frame_mod2 or math.floor(c.frame_mod8/4))end
    out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=pattern,large=large,white=not large and m.damage~=0})
    if not large then A.puppets_render(c,out)end;out('explosions_small_update',0);out('explosions_big_update',0)
end
return A
