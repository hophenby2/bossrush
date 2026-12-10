local M=dofile('mod/GAME/original/pc98/th04_marisa.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local function signed(n)n=n%256;return n<128 and n or n-256 end
local function bit(w,q)
    w:byte(q.flag);w:byte(q.angle);w:point(q);w:word(q.pattern);for j=0,7 do w:byte(q.padding[j])end
    for _,k in ipairs({'distance','moveout_speed','hp','damage'})do w:word(q[k])end;w:byte(q.unused);w:byte(q.angle_speed)
end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=M.new();local s=m.boss;local c,b,g,sp,random,at=W.fixture(t,s)
    for _,k in ipairs({'previous_mode','previous_alive','palette_direction','angle_speed','alive','bitless_cycle','variant','player_hit'})do m[k]=t[at]%256;at=at+1 end
    m.fire=t[at]%65536;at=at+1;for _,values in ipairs({m.center_x,m.center_y,m.hp_table})do for i=0,3 do values[i]=V.wrap(t[at]);at=at+1 end end
    local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    for i=0,31 do local q=m.bits[i];q.flag,q.angle,q.x,q.y,q.pattern=byte(),byte(),word(),word(),word()
        for j=0,7 do q.padding[j]=byte()end;for _,k in ipairs({'distance','moveout_speed','hp','damage'})do q[k]=word()end;q.unused,q.angle_speed=byte(),signed(byte())
    end
    c.bullets.player_x,c.bullets.player_y=V.wrap(t[at]),V.wrap(t[at+1]);local duration=V.wrap(t[at+2]);c.bit_hit=c.hit
    for step=1,t[2]do
        local events,finished,result={},false,0;local function sink(kind,x,y,value,n)events[#events+1]={kind,x,y,value,n};if kind==9 then finished=true end end
        local op=t[1]
        if op=='U'or op=='S'or op=='P'then M.update(m,c,b,g,sp,random,sink)
        elseif op=='A'then M.pattern(m,c,b,g,random,sink)elseif op=='I'then M.initialize_bits(m,random)
        elseif op=='O'then M.update_bits(m,c,sp,random,sink)elseif op=='F'then M.fire_bits(m,c,b,random)
        elseif op=='E'then result=M.phase_entry(m,g,b.scratch,sink)elseif op=='M'then M.move(m,random)
        elseif op=='Y'then result=M.flystep(m,duration)and 1 or 0 elseif op=='H'then result=M.hittest_phase(m,c,sink)and 1 or 0 else error(op)end
        local out=W.output(s,b,g,sp,random);local private,pool=W.writer(),W.writer()
        for _,k in ipairs({'previous_mode','previous_alive','palette_direction','angle_speed','alive','bitless_cycle','variant','player_hit'})do private:byte(m[k])end
        private:word(m.fire);for _,values in ipairs({m.center_x,m.center_y,m.hp_table})do for i=0,3 do private:word(values[i])end end
        for i=0,31 do bit(pool,m.bits[i])end
        for _,n in ipairs({W.hex(private),W.hex(pool),b.special_parameter,b.special_angle,result})do out[#out+1]=n end;W.print(out,events)
        c.frame=(c.frame+1)%65536;if(op=='P'and s.mode==255)or(finished and op=='S')then break end
    end
end
