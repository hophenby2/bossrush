-- 固定上游Boss向量的原始布局。仅用于检查，不进入游戏入口。
local W={}
function W.writer()
    local w={}
    function w:byte(n)self[#self+1]=string.format('%02x',n%256)end
    function w:word(n)self:byte(n);self:byte(math.floor(n/256))end
    function w:point(e,x,y)self:word(e[x or'x']);self:word(e[y or'y'])end
    function w:motion(e)self:point(e);self:point(e,'px','py');self:point(e,'vx','vy')end
    function w:bullet(t)
        self:byte(t.spawn_type);self:byte(t.pattern);self:point(t);self:point(t,'vx','vy')
        for _,k in ipairs({'group','angle','speed','count','delta','unused_1','special_motion','unused_2'})do self:byte(t[k])end
    end
    function w:explosion(e)
        self:byte(e.alive);self:byte(e.age);self:point(e);self:point(e,'rx','ry');self:point(e,'dx','dy');self:byte(e.unused);self:byte(e.angle_offset)
    end
    return w
end
function W.hex(w)return table.concat(w)end
function W.snapshot(s)
    local w=W.writer();w:motion(s);w:word(s.hp);w:byte(s.sprite);w:byte(s.phase);w:word(s.phase_frame)
    for _,k in ipairs({'damage','mode','angle','patterns_or_bonus'})do w:byte(s[k])end;w:word(s.end_hp);return W.hex(w)
end
function W.bullets(pool)
    local w=W.writer();for i=0,439 do local e=pool.entities[i];w:byte(e.flag);w:byte(e.age);w:motion(e)
        for _,k in ipairs({'group','unused','speed','angle','phase','movement','special','final_speed','timer_or_turns','delta_or_angle'})do w:byte(e[k])end;w:word(e.pattern)
    end;return W.hex(w)
end
function W.gathers(pool)
    local w=W.writer();for i=0,15 do local e=pool.entities[i];w:byte(e.flag);w:byte(e.color);w:motion(e);w:word(e.radius);w:word(e.ring_points)
        w:byte(e.angle);w:byte(e.angle_delta);w:bullet(e.bullet);w:word(e.previous_radius);w:word(e.radius_delta)
    end;return W.hex(w)
end
function W.sparks(pool)
    local w=W.writer();for i=0,95 do local e=pool.entities[i];w:byte(e.flag);w:byte(e.age);w:motion(e);w:word(e.angle)end;return W.hex(w)
end
function W.shape(t)local w=W.writer();w:point(t);w:point(t,'vx','vy');w:word(t.radius);w:word(t.ring_points);w:byte(t.color);w:byte(t.angle_delta);return W.hex(w)end
function W.explosions(s)local w=W.writer();w:explosion(s.small[0]);w:explosion(s.small[1]);w:explosion(s.big);return W.hex(w)end
function W.bullet(t)local w=W.writer();w:bullet(t);return W.hex(w)end
function W.fixture(t,s)
    local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
    local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
    local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
    local at=10;local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    for _,k in ipairs({'x','y','px','py','vx','vy','hp'})do s[k]=word()end
    s.sprite,s.phase,s.phase_frame=byte(),byte(),word()
    for _,k in ipairs({'damage','mode','angle','patterns_or_bonus'})do s[k]=byte()end;s.end_hp=word()
    for i=0,15 do s.additional[i]=byte()end
    s.homing_x,s.homing_y,s.palette_zero,s.circle_color,s.tile_column,s.invincibility=111,222,{17,29,41},13,7,77
    s.shake_x,s.shake_y,s.slowdown,s.point_times_two,s.timed_out=17,-19,3,1,t[9]
    s.small[0].unused,s.small[1].unused,s.big.unused=-7,19,61
    local b,g,sp=B.new(),F.gather.new(),F.spark.new()
    local values={1,52,2048,1024,17,-19,46,129,42,3,6,123,128,19}
    for i,k in ipairs({'spawn_type','pattern','x','y','vx','vy','group','angle','speed','count','delta','unused_1','special_motion','unused_2'})do b.scratch[k]=values[i]end
    g.scratch={x=2048,y=1024,vx=17,vy=-19,radius=1024,ring_points=8,color=13,angle_delta=129}
    if t[8]~=0 then for _,row in ipairs({{b,440},{g,16},{sp,96}})do for i=0,row[2]-1 do row[1].entities[i].flag=(t[8]==1 or i%2==1)and 1 or 0 end end end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end
    return {frame=t[5],power=t[6],bullets={rank=t[3],performance=t[4],player_x=3072,player_y=5120},hit=function()return t[7]%65536 end},b,g,sp,V.random(bytes),at
end
function W.output(s,b,g,sp,random)
    local additional=W.writer();for i=0,15 do additional:byte(s.additional[i])end
    return{W.snapshot(s),W.hex(additional),s.hitbox_x,s.hitbox_y,s.homing_x,s.homing_y,s.timed_out,
        s.palette_zero[1],s.palette_zero[2],s.palette_zero[3],s.palette_changed,s.circle_color,s.tile_column,s.invincibility,s.background,s.shake_x,s.shake_y,s.slowdown,
        s.bombing_disabled,s.point_times_two,s.score_delta,random.cursor,b.clear_time,b.zap_frame,W.bullet(b.scratch),W.bullets(b),W.shape(g.scratch),W.gathers(g),W.sparks(sp),sp.ring_offset,W.explosions(s)}
end
function W.print(out,events)
    out[#out+1]=#events;for _,e in ipairs(events)do for _,n in ipairs(e)do out[#out+1]=n end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
end
return W
