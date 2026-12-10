-- TH04 port64/marisa.cpp、marisa_render.cpp，N0zoM1z0 MIT：四面魔理沙与四个实际Bit。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local K=dofile('mod/GAME/original/pc98/th04_kurumi.lua')
local M={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
local function signed(n)n=n%256;return n<128 and n or n-256 end
local function emit(sink,kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
function M.new(previous)
    local s=previous and C.copy(previous)or C.snapshot();s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.damage,s.vx,s.vy=0,0,0,0,0,0,0
    s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1;s.x,s.y,s.px,s.py,s.hp,s.sprite,s.hitbox_x,s.hitbox_y=3072,1024,3072,1024,6000,128,384,384
    local m={boss=s,bits={},hp_table={[0]=220,400,280,450},center_x={[0]=0,0,0,0},center_y={[0]=0,0,0,0},previous_mode=0,previous_alive=0,palette_direction=0,
        angle_speed=0,alive=0,bitless_cycle=0,variant=0,player_hit=0,fire=0}
    for i=0,31 do m.bits[i]={flag=0,angle=0,x=0,y=0,pattern=0,padding={[0]=0,0,0,0,0,0,0,0},distance=0,moveout_speed=0,hp=0,damage=0,unused=0,angle_speed=0}end;return m
end
function M.initialize_bits(m,random)
    local angle=random:next16()%256;for i=0,3 do local q=m.bits[i]
        q.flag,q.angle_speed,q.angle=1,signed(m.angle_speed),angle;angle=(angle+64)%256;q.pattern,q.distance,q.hp,q.moveout_speed=136+i,0,m.hp_table[i],32
    end
end
function M.update_bits(m,c,sparks,random,sink)
    m.alive=0;for i=0,3 do local q=m.bits[i]
        if q.flag~=0 then
            if q.flag>=128 then q.flag=(q.flag+1)%256;q.pattern=trunc((q.flag-128)/4)+4;if q.pattern>=12 then q.flag=0 end
            else
                q.angle,q.distance=(q.angle+q.angle_speed)%256,V.wrap(q.distance+q.moveout_speed);local dx,dy=V.polar(q.angle,q.distance)
                q.x,q.y=V.wrap(m.boss.x+dx),V.wrap(m.boss.y+dy)
                if q.flag==1 and q.distance>=1024 then q.flag,q.moveout_speed=(q.flag+1)%256,0 elseif q.flag==2 and q.distance>=64 then q.flag=(q.flag+1)%256 end
                emit(sink,1,q.x,q.y,192,192);q.damage=V.wrap(c.bit_hit and c.bit_hit(q.x,q.y,192,192)or 0);q.hp=V.wrap(q.hp-q.damage)
                if q.hp<=0 then
                    q.pattern,q.flag=4,128;emit(sink,0,0,0,3);m.boss.score_delta=(m.boss.score_delta+5120)%4294967296;F.spark.add_random(sparks,q.x,q.y,64,8,random)
                else
                    local left,top=V.wrap(q.x-192),V.wrap(q.y-192)
                    if(c.bullets.player_x-left)%65536<384 and(c.bullets.player_y-top)%65536<384 then m.player_hit=1 end
                    if q.y<m.boss.homing_y then m.boss.homing_x,m.boss.homing_y=q.x,q.y end
                    m.center_x[m.alive],m.center_y[m.alive]=V.wrap(math.floor(q.x/16)+32),V.wrap(math.floor(q.y/16)+16);m.alive=(m.alive+1)%256
                end
            end
        end
    end
end
function M.fire_bits(m,c,bullets,random)
    local t=bullets.scratch;for i=0,3 do local q=m.bits[i]
        if q.flag~=0 and q.flag<128 then
            if m.fire==0x3494 then if m.alive<=2 then t.count=5 end;t.angle=(q.angle+(q.angle_speed>=0 and -64 or 64))%256
            else assert(m.fire==0x35d1,'魔理沙Bit发弹回调未知')end
            t.x,t.y=q.x,q.y;B.add(bullets,t,c.bullets,random)
        end
    end
end
function M.phase_entry(m,gathers,t,sink)
    local s,g=m.boss,gathers.scratch
    if s.mode>=1 and s.mode<=6 then
        if s.phase_frame==32 then g.x,g.y,g.ring_points,g.angle_delta,g.color,g.radius=V.wrap(s.x-320),V.wrap(s.y-128),16,254,3,4096;F.gather.add(gathers,g,t,true)
        elseif s.phase_frame==34 or s.phase_frame==36 then if s.phase_frame==34 then g.color=2 end;F.gather.add(gathers,g,t,true)end
    end
    if s.phase_frame==16 then s.sprite=130;emit(sink,0,0,0,8)
    elseif s.phase_frame==30 then emit(sink,2,V.wrap(s.x-320),V.wrap(s.y-128))
    elseif s.phase_frame>=44 and s.phase_frame<64 then s.sprite=(trunc((s.phase_frame-32)/4)+128)%256
    elseif s.phase_frame==64 then s.sprite=130;emit(sink,0,0,0,15);return 2 end;return s.phase_frame<64 and 0 or 1
end
function M.move(m,random)
    local s=m.boss
    if s.phase_frame%32==1 then
        s.vx=s.x<=1792 and 32 or(s.x>=4352 and -32 or(random:next16()%2~=0 and 16 or -16))
        if s.y<=1280 then s.vy=16 elseif s.y>=2304 then s.vy=-16
        else local d=random:next16()%4;s.vy=({16,-16,24,-24})[d+1]end
    end;C.move(s)
end
function M.flystep(m,duration)
    local s=m.boss;local tick=s.additional[13]
    if tick==0 then
        local divisor=V.wrap(trunc(duration/2)-6)
        local function divide(n)
            assert(divisor~=0,'原作魔理沙flystep除数为零');local q=trunc(n/divisor);assert(q>=-32768 and q<=32767,'原作魔理沙flystep除法溢出');return q
        end
        s.vx=divide(V.wrap(3072-s.x));s.vy=divide(V.wrap(1792-s.y))
    end
    tick=(tick+1)%256;s.additional[13]=tick
    if tick>=V.wrap(duration-12)then s.vx,s.vy=trunc(s.vx/2),trunc(s.vy/2)end
    if tick>=duration then return true end;C.move(s);return false
end
function M.hittest_phase(m,c,sink)
    local s=m.boss;s.phase_frame=V.wrap(s.phase_frame+1);s.hitbox_x,s.hitbox_y=384,384;emit(sink,1,s.x,s.y,384,384)
    local damage=c.hit and c.hit(s.x,s.y,384,384)%65536 or 0;if damage~=0 then emit(sink,0,0,0,4)end
    s.damage=damage%256;s.hp=V.wrap(s.hp-math.floor(s.damage/(m.alive+1)));return s.hp<=s.end_hp
end
-- 攻击选择保留独立源文件，便于逐个对照原作mode。
M.pattern=dofile('mod/GAME/original/pc98/th04_marisa_patterns.lua')(M,V,B,F,C,trunc,signed)
function M.update(m,c,bullets,gathers,sparks,random,sink)
    local s,t=m.boss,bullets.scratch
    local function sound(id)emit(sink,0,0,0,id)end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function increment()s.phase_frame=V.wrap(s.phase_frame+1)end
    local function invulnerable()increment();emit(sink,1,s.x,s.y,s.hitbox_x,s.hitbox_y);if c.hit and c.hit(s.x,s.y,s.hitbox_x,s.hitbox_y)%65536~=0 then sound(10)end end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(sink,3,math.max(0,math.min(x,6144)),y,1280)end;s.timed_out=0
    end
    local function items()
        local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024);for i=0,4 do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(sink,4,x,y,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
    end
    t.x,t.y=V.wrap(s.x-320),V.wrap(s.y-128)
    if s.phase==0 then
        if s.phase_frame==0 then s.hp,m.angle_speed=6000,2 end;invulnerable()
        if s.phase_frame>96 then s.phase,s.palette_zero,s.palette_changed,s.phase_frame=(s.phase+1)%256,{0,0,7},1,0;sound(13);s.background,s.tile_column,m.palette_direction=4,15,0 end
    elseif s.phase==1 then
        increment();invulnerable()
        if s.phase_frame>=128 then
            s.phase,s.vx,s.patterns_or_bonus,s.mode,s.phase_frame,s.sprite=(s.phase+1)%256,0,0,10,0,129
            m.bitless_cycle,m.variant,m.previous_mode,m.previous_alive,s.additional[13]=1,0,10,0,0
        end
    elseif s.phase==2 then
        local complete=false
        if s.mode==255 then
            M.move(m,random)
            if s.phase_frame>=64 then
                s.patterns_or_bonus=(s.patterns_or_bonus+1)%256;s.additional[13]=0
                if m.previous_alive==0 and m.alive==0 then
                    m.bitless_cycle=(m.bitless_cycle+1)%256
                    if m.bitless_cycle>=2 then s.mode,m.bitless_cycle=0,0 else s.mode=random:next16()%2+10 end
                else
                    local candidate;repeat candidate=random:next16()%7+1 until candidate~=m.previous_mode
                    s.mode,m.previous_mode,m.previous_alive=candidate,candidate,m.alive
                end;s.phase_frame=0
                if s.patterns_or_bonus>=52 then s.patterns_or_bonus=0;complete=true end
            end
        elseif s.mode<=7 or s.mode==10 or s.mode==11 then M.pattern(m,c,bullets,gathers,random,sink)end
        if not complete and M.hittest_phase(m,c,sink)then s.patterns_or_bonus=1;complete=true end
        if complete then small(3);s.phase,s.phase_frame=(s.phase+1)%256,0 end
        if c.frame%4==0 then
            if m.palette_direction==0 then s.palette_zero[3]=(s.palette_zero[3]+2)%256;if s.palette_zero[3]>=192 then m.palette_direction=1 end
            else s.palette_zero[3]=(s.palette_zero[3]-2)%256;if s.palette_zero[3]<=38 then m.palette_direction=0 end end;s.palette_changed=1
        end
        if(s.hp<=4500 and m.variant==0)or(s.hp<=2500 and m.variant==1)or(s.hp<=1000 and m.variant==2)then items();if bullets.clear_time<20 then B.clear(bullets)end;bonus(10);small(m.variant);m.variant=(m.variant+1)%256 end
    elseif s.phase==3 then
        increment();if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,2);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(40)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_zero[1],s.palette_zero[3],s.palette_changed,s.invincibility=0,0,1,255
        end
    else C.update_defeat(s,c,sink);return end
    s.homing_x,s.homing_y=s.x,s.y;M.update_bits(m,c,sparks,random,sink);emit(sink,5,0,0,s.hp,6000)
end
function M.prepare_render(m)
    local s=m.boss;s.draws={};local left,top=math.floor(s.x/16),math.floor(s.y/16)-16
    if s.phase<254 then
        C.draw(s,s.damage~=0 and 1 or 0,left,top,s.sprite);if s.damage~=0 then s.damage=0 end
        assert(m.alive<=4,'魔理沙Bit绘制数量超出四个')
        for i=1,m.alive-1 do C.draw(s,5,m.center_x[i-1],m.center_y[i-1],0,9,m.center_x[i],m.center_y[i])end
        if m.alive>=3 then C.draw(s,5,m.center_x[m.alive-1],m.center_y[m.alive-1],0,9,m.center_x[0],m.center_y[0])end
        for i=0,3 do local q=m.bits[i];if q.flag~=0 and q.x> -256 and q.x<6144 and q.y> -256 and q.y<5888 then
            C.draw(s,q.damage~=0 and 8 or 7,math.floor(q.x/16)+16,math.floor(q.y/16),q.pattern);if q.damage~=0 then q.damage=0 end
        end end
    elseif s.phase==254 then C.draw(s,2,left,top,s.sprite)end;C.prepare_explosions(s)
end
function M.line_pixels(ax,ay,bx,by,put)
    ay,by=V.wrap(ay-16),V.wrap(by-16)
    local function code(x,y)return(x<32 and 1 or(x>415 and 2 or 0))+(y<0 and 8 or(y>367 and 4 or 0))end
    local first,last=code(ax,ay),code(bx,by);local bit=require('bit')
    if bit.band(first,last)~=0 then return end
    local function intersect(border,other,delta,divisor)
        assert(divisor~=0,'魔理沙线段裁剪除数为零');local q=trunc((border-other)*delta/divisor);assert(q>=-32768 and q<=32767,'魔理沙线段裁剪除法溢出');return V.wrap(q)
    end
    local function clip(x,y,ex,ey,c)
        if c==0 then return x,y,c end
        local border
        if bit.band(c,3)~=0 then
            border=bit.band(c,1)~=0 and 32 or 415;local dx=x-ex;if dx==0 then return x,y,c end
            y,x=V.wrap(intersect(border,ex,y-ey,dx)+ey),border
            if y>=0 and y<=367 then return x,y,0 end;border=y<0 and 0 or 367
        else border=bit.band(c,4)~=0 and 367 or 0 end
        local dy=y-ey;if dy==0 then return x,y,c end
        x,y=V.wrap(intersect(border,ey,x-ex,dy)+ex),border;c=x<32 and 1 or(x>415 and 2 or 0);return x,y,c
    end
    if bit.bor(first,last)~=0 then
        ax,ay,first=clip(ax,ay,bx,by,first);if bit.bor(first,last)~=0 then bx,by,last=clip(bx,by,ax,ay,last)end
        if bit.bor(first,last)~=0 then return end
    end
    K.ray_pixels(ax,V.wrap(ay+16),bx,V.wrap(by+16),put)
end
return M
