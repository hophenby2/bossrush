-- 与上游demo_pool_wire.hpp相同的九池25KB原始记录，包括未激活槽保留字节。
local Q={}
function Q.bytes(w)
    local out={}
    local function b(n)if type(n)=='boolean'then n=n and 1 or 0 end;out[#out+1]=string.char(n%256)end
    local function word(n)b(n);b(math.floor(n/256))end
    local function point(e,x,y)word(e[x or'x']);word(e[y or'y'])end
    local function motion(e)point(e);point(e,'px','py');point(e,'vx','vy')end
    local function bullet(e)b(e.spawn_type);b(e.pattern);point(e);point(e,'vx','vy');for _,k in ipairs({'group','angle','speed','count','delta','unused_1','special_motion','unused_2'})do b(e[k])end end
    word(0);word(w.frame)
    for i=0,67 do local e=w.shots.entities[i];b(e.flag);b(e.age);motion(e);word(e.pattern);b(e.damage);b(e.unused_angle)end
    for i=0,31 do local e=w.enemies.entities[i];b(e.flag);b(e.age);motion(e);b(e.pattern);b(e.unused_1);word(e.hp);word(e.unused_2);word(e.score)
        word(e.script==65535 and 0 or w.data.scripts[e.script+1].offset);word(e.ip);b(e.instruction_frame);b(e.loop);word(e.speed)
        for _,k in ipairs({'angle','angle_delta','clip_x','clip_y','unused_3','item','damaged','animation_cels','frames_per_cel','cel','can_be_damaged','autofire','player_collision','left_half'})do b(e[k])end
        bullet(e.bullet);b(e.autofire_frame);b(e.autofire_interval)
    end
    for i=0,95 do local e=w.sparks.entities[i];b(e.flag);b(e.age);motion(e);word(e.angle)end
    for i=0,439 do local e=w.bullets.entities[i];b(e.flag);b(e.age);motion(e)
        for _,k in ipairs({'group','unused','speed','angle','phase','movement','special','final_speed','timer_or_turns','delta_or_angle'})do b(e[k])end;word(e.pattern)
    end
    local custom_begin=#out
    for i=0,31 do local e=w.y6entities.slots[i];b(e.flag);b(e.angle);point(e);for j=0,3 do b(e.unused_position[j])end;point(e,'vx','vy')
        for _,k in ipairs({'age','filled_radius','ring_distance','hp','damage'})do word(e[k])end;b(e.speed);b(e.padding)
    end
    if w.boss_active and w.boss_name=='kurumi'then
        local backing=out;out={}
        for i=0,5 do local e=w.actor.rays[i];b(e.flag);b(e.unused);point(e);point(e,'ox','oy');point(e,'vx','vy');for j=0,11 do b(e.padding[j])end end
        for i,value in ipairs(out)do backing[custom_begin+i]=value end;out=backing
    end
    for i=0,15 do local e=w.circles.entities[i];b(e.flag);b(e.age);point(e);word(e.radius);word(e.delta)end
    for i=0,31 do local e=w.items.entities[i];b(e.flag);b(e.unused);motion(e);b(e.type);b(e.unknown);word(e.pattern);word(e.pulled_to_player and 1 or 0)end
    for i=0,399 do local e=w.points.entities[i];b(e.flag);b(e.age);point(e);word(e.previous_y);for j=0,3 do b(e.decimal[j])end;word(e.width);b(e.times_two);b(e.padding)end
    for i=0,15 do local e=w.gathers.entities[i];b(e.flag);b(e.color);motion(e);word(e.radius);word(e.ring_points);b(e.angle);b(e.angle_delta);bullet(e.bullet);word(e.previous_radius);word(e.radius_delta)end
    local bytes=table.concat(out);assert(#bytes==24956,'TH04九池布局长度错误');return bytes
end
return Q
