local R=dofile('mod/GAME/original/pc98/th04_reimu.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local function signed(n)n=n%256;return n<128 and n or n-256 end
local function orb(w,q)
    w:byte(q.flag);w:byte(q.angle);w:point(q);w:point(q,'ox','oy');w:point(q,'vx','vy');w:word(q.spin_time);w:word(q.distance);w:word(q.unknown)
    for j=0,3 do w:byte(q.padding[j])end;w:byte(q.move_speed);w:byte(q.angle_speed)
end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=R.new(t[3]);local s=m.boss;local c,b,g,sp,random,at=W.fixture(t,s)
    m.angle_delta,m.orb_pattern,m.trail_visible=signed(t[at]),t[at+1]%256,t[at+2]%256;at=at+3
    local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    local function read(q)
        q.flag,q.angle=byte(),byte();for _,k in ipairs({'x','y','ox','oy','vx','vy'})do q[k]=word()end
        q.spin_time,q.distance,q.unknown=word()%65536,word(),word();for j=0,3 do q.padding[j]=byte()end;q.move_speed,q.angle_speed=byte(),signed(byte())
    end
    read(m.scratch);for i=0,31 do read(m.orbs[i])end
    m.pattern8_angle,m.pulse_direction,m.player_hit=t[at]%256,signed(t[at+1]),t[at+2]%256;c.bullets.player_x,c.bullets.player_y=V.wrap(t[at+3]),V.wrap(t[at+4]);c.orb_hit=c.hit
    local offset,count=t[at+5]%256,V.wrap(t[at+6]);if t[1]=='P'then s.palette_zero[1]=t[at+7]%256 end
    for step=1,t[2]do
        local events,finished={},false;local function sink(kind,x,y,value,n)events[#events+1]={kind,x,y,value,n};if kind==9 then finished=true end end
        if t[1]=='U'or t[1]=='S'then R.update(m,c,b,g,sp,random,sink)
        elseif t[1]=='M'then R.add_moving(m)elseif t[1]=='I'then R.add_spinning(m,offset,count)
        elseif t[1]=='O'then R.update_orbs(m,c,sink)elseif t[1]=='P'then R.pulse(m)else error(t[1])end
        local out=W.output(s,b,g,sp,random);local flags=W.writer();flags:byte(m.angle_delta);flags:byte(m.orb_pattern);flags:byte(m.trail_visible)
        local scratch,pool=W.writer(),W.writer();orb(scratch,m.scratch);for i=0,31 do orb(pool,m.orbs[i])end
        for _,n in ipairs({W.hex(flags),W.hex(scratch),W.hex(pool),m.pattern8_angle,m.pulse_direction,m.player_hit,b.special_parameter,b.special_angle})do out[#out+1]=n end;W.print(out,events)
        c.frame=(c.frame+1)%65536;if finished and t[1]=='S'then break end
    end
end
