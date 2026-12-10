-- 正式自机完整更新/死亡流程；武器、Bomb、物品、UI为显式可变服务边界。
local P=dofile('mod/GAME/original/pc98/th05_player.lua');local ffi=require('ffi');local requests=dofile(arg[1])
local function w(...)local a={...};local q=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do q[i-1]=n%65536 end;return ffi.string(q,#a*2)end
for series,row in ipairs(requests)do
    local p=P.new();for k,n in pairs(row.p)do p[k]=n end
    local c=row.c;local frame=0;local events={}
    local function event(k,...)events[#events+1]=k..w(...)end
    local host={shot=function(p,c)event('s',p.shot_time)end,bomb=function(p,c)
        event('b',p.bombs,p.miss_time);if p.bombs>0 and frame%3==0 then p.bombs=p.bombs-1;p.miss_time=0;c.bullet_clear_time=32 end
    end,items_miss=function(p,c)event('i',p.power)end,shot_level=function(p,c)event('l',p.power)end,lower_playperf=function(perf,delta)event('p',perf,delta);return math.max(1,perf-delta)end,gameover=function(p,c)event('g',p.lives);return 1 end}
    local function out(k,n)event(k=='sound'and'e'or k=='hud_dream'and'd'or k=='hud_lives'and'v'or'm',n)end
    for f=0,2047 do
        frame=f;events={};c.keys=(f*317+series*911)%65536;c.shift=f%7==0 and 1 or 0;c.frame_mod2=f%2;c.boss_phase=math.floor(f/53)%3
        if f%97==0 then p.hit=1 end
        if f%211==0 then p.power=f%256;c.playperf=f%256;c.dream=f%129;p.lives=math.floor(f/211)%4;p.bombs=f%6 end
        P.update(p,c,host,out)
        local data=w(p.x,p.y,p.px,p.py,p.vx,p.vy,p.option_x,p.option_y,p.option_px,p.option_py,p.input_prev)..string.char(p.invincibility,p.hit,p.respawn_time,p.shot_time,p.miss_time,p.power)..w(p.power_overflow)..string.char(p.lives,p.bombs)..w(p.explosion_radius)..string.char(p.explosion_angle,c.dream,c.playperf)..w(c.palette_tone)..string.char(c.palette_changed,c.bullet_clear_time,c.quit,c.resident.miss_count)..table.concat(events)
        io.write(ffi.string(ffi.new('uint32_t[1]',#data),4),data)
    end
end
