-- TH05 player/move.cpp、position.cpp、update.cpp及miss.cpp。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local P={}
local directions={[4]={-1,0},[6]={-1,1},[1024]={-1,1},[2]={0,1},[10]={1,1},[2048]={1,1},[8]={1,0},[9]={1,-1},[512]={1,-1},[1]={0,-1},[5]={-1,-1},[256]={-1,-1}}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function move(p)p.px,p.py=p.x,p.y;p.x,p.y=M.word(p.x+p.vx),M.word(p.y+p.vy)end
function P.new()
    return{x=3072,y=5120,px=3072,py=5120,vx=0,vy=0,option_x=0,option_y=0,option_px=0,option_py=0,input_prev=0,invincibility=64,hit=0,respawn_time=0,shot_time=0,miss_time=0,power=1,power_overflow=0,lives=3,bombs=3,explosion_radius=0,explosion_angle=0}
end
function P.move(p,c,input)
    input=bit.band(input,4095);if input==0 then return 2 end
    local d=directions[input];if not d then return 0 end
    local x,y=d[1],d[2]
    if x~=0 and y~=0 then p.vx,p.vy=M.word(x*c.diagonal_speed),M.word(y*c.diagonal_speed)
    elseif x~=0 then p.vx=M.word(x*c.aligned_speed)else p.vy=M.word(y*c.aligned_speed)end
    return 1
end
function P.clamp(p)
    move(p);p.x=math.max(128,math.min(6016,p.x));p.y=math.max(128,math.min(5632,p.y))
end
function P.miss(p,c,host,out)
    p.miss_time=(p.miss_time-1)%256;if p.miss_time>32 then return end
    if p.miss_time==32 then
        p.vx,p.vy,p.power_overflow,p.explosion_radius=0,0,0,0
        host.items_miss(p,c);p.power=(p.power-math.min(math.floor(p.power/4),16))%256;host.shot_level(p,c);out('sound',2)
        if c.playperf>38 then c.playperf=38 end;c.playperf=assert(host.lower_playperf(c.playperf,4));c.resident.miss_count=(c.resident.miss_count+1)%256
    end
    if c.dream>2 then if c.boss_phase==0 or c.frame_mod2~=0 then c.dream=(c.dream-2)%256 end else c.dream=1 end
    out('hud_dream',c.dream);p.explosion_radius=(p.explosion_radius+112)%65536;p.explosion_angle=(p.explosion_angle+8)%256
    if p.miss_time>=4 then return end
    if p.lives>1 then c.palette_tone=p.miss_time%2~=0 and 150 or 100;c.palette_changed=1 end
    if p.miss_time~=0 then return end
    p.x,p.px,p.y,p.py,p.vx,p.vy=3072,3072,5888,5888,0,-32
    if p.lives>1 then
        p.lives=p.lives-1;out('hud_lives',p.lives);p.bombs=c.resident.credit_bombs;out('hud_bombs',p.bombs);c.bullet_clear_time=32
    else c.quit=assert(host.gameover(p,c))%256 end
end
function P.update(p,c,host,out)
    assert(type(host.shot)=='function'and type(host.bomb)=='function'and type(out)=='function','TH05自机原武器/Bomb服务缺失')
    if p.invincibility~=0 then p.invincibility=(p.invincibility-1)%256;p.hit=0
    elseif p.hit~=0 then p.miss_time,p.hit,p.invincibility,p.respawn_time,p.vx,p.vy=40,0,192,72,0,0 end
    if p.respawn_time==0 then
        p.vx,p.vy=0,0;local input=bit.band(c.keys,0x0f0f);local retry=true
        while true do
            if P.move(p,c,input)~=0 or not retry or p.input_prev==input then break end
            input=bit.band(input,bit.bnot(p.input_prev));retry=false
        end
        if c.shift~=0 then p.vx,p.vy=trunc(p.vx/2),trunc(p.vy/2)end
        if p.touch_motion then
            local dx,dy=p.touch_motion(p.x,p.y,c.shift~=0 and trunc(c.aligned_speed/2)or c.aligned_speed)
            if dx then p.vx,p.vy=trunc(dx),trunc(dy)end
        end
        P.clamp(p);if retry then p.input_prev=input end
        if bit.band(c.keys,32)~=0 and p.shot_time==0 then p.shot_time=18 end
        if p.shot_time>18 then p.shot_time=0 end
        if p.shot_time~=0 then host.shot(p,c);p.shot_time=(p.shot_time-1)%256 end
    else move(p);p.respawn_time=(p.respawn_time-1)%256 end
    p.option_px,p.option_py=p.option_x,p.option_y;p.option_x,p.option_y=M.word(p.x-p.vx),M.word(p.y-p.vy)
    if bit.band(c.keys,16)~=0 then host.bomb(p,c)end
    if p.miss_time~=0 then P.miss(p,c,host,out)end
end
P.math=M
return P
