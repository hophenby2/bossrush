local E=dofile('mod/GAME/original/pc98/th04_yuuka6_entities.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local function reader(hex)
    local p={at=1};function p:byte()local n=assert(tonumber(hex:sub(self.at,self.at+1),16));self.at=self.at+2;return n end
    function p:word()return V.wrap(self:byte()+self:byte()*256)end;return p
end
local function slots(s)
    local w=W.writer();for i=0,31 do local q=s.slots[i];w:byte(q.flag);w:byte(q.angle);w:point(q);for j=0,3 do w:byte(q.unused_position[j])end;w:point(q,'vx','vy');w:word(q.age)
        for _,k in ipairs({'filled_radius','ring_distance','hp','damage'})do w:word(q[k])end;w:byte(q.speed);w:byte(q.padding)
    end;return W.hex(w)
end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=n end;for i=2,19 do t[i]=assert(tonumber(t[i]))end
    local s,b,sp=E.new(),B.new(),F.spark.new();s.hit_x,s.hit_y,s.hit_rx,s.hit_ry,s.player_hit,s.score_delta=111,222,333,444,t[8],t[9]
    local p=reader(t[20]);for i=0,31 do local q=s.slots[i];q.flag,q.angle,q.x,q.y=p:byte(),p:byte(),p:word(),p:word()
        for j=0,3 do q.unused_position[j]=p:byte()end;q.vx,q.vy,q.age=p:word(),p:word(),p:word()%65536
        for _,k in ipairs({'filled_radius','ring_distance','hp','damage'})do q[k]=p:word()end;q.speed,q.padding=p:byte(),p:byte()
    end
    p=reader(t[21]);local a=b.scratch;a.spawn_type,a.pattern,a.x,a.y,a.vx,a.vy=p:byte(),p:byte(),p:word(),p:word(),p:word(),p:word()
    for _,k in ipairs({'group','angle','speed','count','delta','unused_1','special_motion','unused_2'})do a[k]=p:byte()end;b.clear_time,b.zap_frame=t[18],t[19]
    local density=t[7];for i=0,439 do b.entities[i].flag=(density==1 or(density==2 and i%2==1))and 1 or 0 end;sp.ring_offset=t[10]
    for i=0,95 do local q=sp.entities[i];q.flag,q.age=(density==1 or(density==2 and i%2==1))and 1 or 0,37;q.x,q.y,q.px,q.py,q.vx,q.vy,q.angle=900,1200,777,888,17,-19,(i*257+0xab13)%65536 end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;local random=V.random(bytes);for i=1,t[11]do random:next16()end
    local c={frame=t[5],boss_x=t[14],boss_y=t[15],bullets={player_x=t[16],player_y=t[17],rank=t[3],performance=t[4]},hit=function()return t[6]end}
    for frame=0,t[2]-1 do
        local events={};local function sink(...)events[#events+1]={...}end;c.bullets.frame_mod2=c.frame%2
        local op=t[1]
        if op=='A'then E.add_cross(s,c.boss_x,c.boss_y,t[12],t[13])elseif op=='G'then E.add_safety_circle(s,c.bullets.player_x,c.bullets.player_y,sink)
        elseif op=='R'then E.prepare_render(s)
        else
            if op=='L'and frame==0 then E.add_safety_circle(s,c.bullets.player_x,c.bullets.player_y,sink)end
            E.update(s,c,b,sp,random,sink);if op=='L'then E.prepare_render(s)end
        end
        local out={slots(s),s.hit_x,s.hit_y,s.hit_rx,s.hit_ry,s.player_hit,s.score_delta,random.cursor,sp.ring_offset,b.clear_time,b.zap_frame,b.special_parameter,b.special_angle,W.bullet(b.scratch),W.bullets(b),W.sparks(sp),#events}
        for _,e in ipairs(events)do for _,n in ipairs(e)do out[#out+1]=n end end
        out[#out+1]=#s.draws;for _,d in ipairs(s.draws)do for _,n in ipairs({d.kind,d.x,d.y,d.value})do out[#out+1]=n end end
        for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '));c.frame=(c.frame+1)%65536
    end
end
