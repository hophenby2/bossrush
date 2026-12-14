-- TH04 player_motion.cpp/player_lifecycle.cpp：方向锁存、死亡Bomb窗口、复活与逐帧Bomb显示状态。
local bit=require('bit')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local Shots=dofile('mod/GAME/original/pc98/th04_shots.lua')
local P={}
local function move(p)p.px,p.py=p.x,p.y;p.x,p.y=V.wrap(p.x+p.vx),V.wrap(p.y+p.vy)end
local directions={[0]={0,0},[1]={0,-1},[2]={0,1},[4]={-1,0},[8]={1,0},[5]={-1,-1},[9]={1,-1},[6]={-1,1},[10]={1,1},
    [0x100]={-1,-1},[0x200]={1,-1},[0x400]={-1,1},[0x800]={1,1}}
function P.movement()
    return{x=3072,y=5120,px=3072,py=5120,vx=0,vy=0,previous_input=0}
end
function P.reset_stage_position(p)p.x,p.y,p.px,p.py=3072,5120,3072,5120 end
function P.move(p,held,shift)
    local input=bit.band(held,0x0f0f);p.vx,p.vy=0,0;local retry=true
    local function set(keys)
        local d=directions[keys];if not d then return false end
        local speed=d[1]~=0 and d[2]~=0 and 48 or 64;p.vx,p.vy=d[1]*speed,d[2]*speed;return true
    end
    if not set(input)and p.previous_input~=input then input=bit.band(input,bit.bnot(p.previous_input));retry=false;set(input)end
    if shift then p.vx,p.vy=p.vx/2,p.vy/2 end
    if p.touch_motion then
        local dx,dy=p.touch_motion(p.x,p.y,shift and 32 or 64)
        if dx then p.vx,p.vy=dx<0 and math.ceil(dx)or math.floor(dx),dy<0 and math.ceil(dy)or math.floor(dy)end
    end
    move(p);p.x,p.y=math.max(128,math.min(6016,p.x)),math.max(128,math.min(5632,p.y))
    if retry then p.previous_input=input end
end
function P.input_from_host_actions(keys)
    return bit.bor(bit.band(keys,15),bit.band(keys,0x20),bit.band(keys,0x800)~=0 and 0x10 or 0,
        bit.band(keys,0x1000)~=0 and 0x2000 or 0,bit.band(keys,0x2000)~=0 and 0x1000 or 0)
end
function P.life()
    return{invincibility=64,hit=0,miss_time=0,respawn_time=0,explosion_radius=0,explosion_angle=0,misses=0,bombs_used=0,quit=0,
        bombing=0,bomb_frame=0,bombing_disabled=0,clear_time=0,pull_items=0,scroll_active=1,background=0,circle_color=13,
        palette_tone=100,palette_changed=0,palette14={0,0,0},palette_backup={0,0,0},options={x=0,y=0},previous_options={x=0,y=0},suspended=false}
end
local function emit(c,kind,value)if c.event then c.event(kind,value or 0)end end
function P.prepare_stage(s)
    assert(not s.suspended,'TH04 Game Over期间不能切关')
    s.miss_time,s.hit,s.invincibility,s.bombing_disabled,s.scroll_active,s.bombing,s.background=0,0,64,0,1,0,0
end
function P.resolve_game_over(s,quit)
    assert(s.suspended,'TH04没有待返回的Game Over调用');s.quit,s.suspended=quit,false
end
function P.bomb(s,c)
    local score=c.score
    if s.bombing~=0 or score.remaining_bombs==0 or s.bombing_disabled~=0 then return end
    if s.miss_time~=0 then
        if s.miss_time<=32 then return end;s.miss_time,s.hit,s.respawn_time=0,0,0
    end
    score.remaining_bombs=(score.remaining_bombs-1)%256;emit(c,'hud_bombs')
    s.bombing,s.bomb_frame,s.invincibility,s.background,s.clear_time=1,0,255,1,192
    emit(c,'sound',13);s.pull_items=1;s.bombs_used=(s.bombs_used+1)%256
end
function P.miss_update(s,c)
    local score,p=c.score,c.movement;s.miss_time=(s.miss_time-1)%256
    if s.miss_time>32 then return end
    if s.miss_time==32 then
        p.vx,p.vy,score.power_overflow,s.explosion_radius=0,0,0,0;emit(c,'miss_items')
        score.power=(score.power-math.min(math.floor(score.power/4),16))%256
        if score.dream_items_collected~=0 then score.dream_items_collected=(score.dream_items_collected-1)%256 end
        assert(score.dream_items_collected<8,'TH04死亡Dream索引无效')
        score.dream_score=({0,100,200,400,600,800,1000,1280})[score.dream_items_collected+1]
        emit(c,'hud_dream');emit(c,'shot_level');emit(c,'sound',2)
        if c.performance>=22 then c.performance=21 end;emit(c,'performance_lower',4)
        local lowered=(c.performance-4)%256;local signed=lowered<128 and lowered or lowered-256
        c.performance=signed<c.minimum and c.minimum or lowered;s.misses=(s.misses+1)%256
    end
    s.explosion_radius=(s.explosion_radius+112)%65536;s.explosion_angle=(s.explosion_angle+8)%256
    if s.miss_time>=4 then return end
    if score.remaining_lives>1 then s.palette_tone,s.palette_changed=s.miss_time%2==1 and 150 or 100,1 end
    if s.miss_time~=0 then return end
    p.x,p.y,p.px,p.py,p.vx,p.vy=3072,5888,3072,5888,0,-32
    if score.remaining_lives>1 then
        score.remaining_lives=(score.remaining_lives-1)%256;emit(c,'hud_lives');score.remaining_bombs=c.credit_bombs;emit(c,'hud_bombs');s.clear_time=32;return
    end
    emit(c,'game_over');local quit=assert(c.game_over,'TH04最后一命需要Game Over宿主')()
    if quit~=nil then s.quit=quit else s.suspended=true end
end
function P.update(s,keys,shift,c)
    assert(not s.suspended,'TH04 Game Over尚未返回，自机不能继续更新')
    local p=c.movement
    if s.invincibility~=0 then s.invincibility=(s.invincibility-1)%256 end
    if s.hit~=0 then
        s.hit=0
        if s.invincibility==0 then
            Shots.limit_laser_time(c.shots,33);s.miss_time,s.invincibility,s.respawn_time=40,192,72;p.vx,p.vy=0,0
        end
    end
    if s.respawn_time==0 then
        P.move(p,keys,shift)
        if Shots.advance_trigger(c.shots,bit.band(keys,0x20)~=0)then emit(c,'fire');emit(c,'sound',1)end
    else move(p);s.respawn_time=(s.respawn_time-1)%256 end
    s.previous_options=s.options;s.options={x=V.wrap(p.x-p.vx),y=V.wrap(p.y-p.vy)};c.shots.options={x=s.options.x,y=s.options.y}
    if bit.band(keys,0x10)~=0 then P.bomb(s,c)end
    if s.miss_time~=0 then P.miss_update(s,c)end
end
-- 原作在一次游戏帧的绘制链推进这些状态；宿主应每逻辑帧调用一次，再消费显示请求。
function P.render_bomb(s,c)
    if s.bombing==0 then return end
    local frame=s.bomb_frame
    if frame<32 then emit(c,'bomb_tiles',math.floor(frame/4))
    elseif frame<48 then emit(c,'bomb_tiles',math.floor(frame/2)-8)
    elseif frame<176 then
        if frame==48 then s.scroll_active=0;emit(c,'scroll',0);s.background=2;s.palette_backup={unpack(s.palette14)};s.palette14={240,176,192}end
        emit(c,'character_bomb');if c.character_bomb then c.character_bomb(s)end
    elseif frame<226 then
        if frame==176 then emit(c,'sound',15);s.scroll_active,s.pull_items=1,0 end
        s.palette14={unpack(s.palette_backup)};s.background=1;s.palette_tone=(200-(frame-176)*2)%65536;s.palette_changed=1
        if frame==177 then emit(c,'scroll',c.scroll_line)end
    else s.bombing,s.palette_tone,s.palette_changed,s.circle_color=0,100,1,13 end
    s.bomb_frame=(s.bomb_frame+1)%256
end
return P
