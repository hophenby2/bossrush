-- TH16 BombInf公共调度：40DB20/40DD00/40DDA0/40E040。
-- 机体Bomb和季节释放的begin/tick由各自实现提供，缺失时明确报错。
local bit=require('bit')
local Timer=dofile('mod/GAME/original/16/timer.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local B={}
function B.init_season(w)
    w.season_deltas={[0]=0,100,130,160,200,250,300,0};w.season_thresholds={[0]=0}
    local total=0;for n=0,7 do total=bit.tobit(total+w.season_deltas[n]);w.season_thresholds[n]=total end
    w.max_season_power=w.season_thresholds[7]
end
function B.season_level(w)
    local thresholds=assert(w.season_thresholds,'TH16季节阈值未初始化');local level=0
    for n=1,6 do if w.season_power<thresholds[n]then break end;level=level+1 end
    return level
end
function B.new(w,is_season,host)
    local b={world=assert(w),host=assert(host),is_season=is_season and 1 or 0,flags=2,in_use=0,pos={0,0,0},speed=0,angle=0,
        timer=Timer.new(),anm_id=0,anm_id_secondary=0,started_during_spell=0,season_level=0,release_bonus=0,release_bonus_shown=-1,release_bonus_timer=Timer.new(),release_bonus_level=0,release_bonus_pos={0,0,0}}
    Timer.set(b.timer,0);Timer.set(b.release_bonus_timer,0);return b
end
function B.can_activate(b)
    local w=b.world
    if b.is_season==0 then if w.bombs<=0 then return false end
    elseif B.season_level(w)<=0 or b.timer.current<0 then return false end
    if not w.main_bomb or w.main_bomb.in_use==1 or not w.subseason_bomb or w.subseason_bomb.in_use==1 then return false end
    if not w.gui or w.gui.msg~=nil and w.gui.msg~=0 then return false end
    if not w.manager or w.manager.enemy_count_real==0 then return false end
    return true
end
function B.activate(b)
    if b.in_use~=0 then return -1 end
    local w,h=b.world,b.host;b.in_use=1;Timer.set(b.timer,0)
    if b.is_season==0 then
        w.bombs=math.max(0,math.min(8,bit.tobit(w.bombs-1)))
        if w.gui then assert(h.resource,'TH16 Bomb资源显示未接入')('bombs')end
    end
    b.started_during_spell=b.is_season==0 and bit.band(w.spell.flags,1)~=0 and w.spell.time.current>=60 and 1 or 0
    assert(h.sound,'TH16 Bomb声音未接入')(b.is_season~=0 and 77 or 44,w.player.pos.x)
    assert(h.begin,'TH16 Bomb/季节释放启动未接入')(b)
    if b.is_season~=0 then
        if b.release_bonus_timer.current>60 then
            Timer.set(b.release_bonus_timer,60);b.release_bonus_shown=b.release_bonus
            local pos=w.player.pos;b.release_bonus_pos={pos.x,f(pos.y-32),pos.z}
        end
        b.season_level=B.season_level(w);b.release_bonus=0
        if w.subseason==1 or w.subseason==4 then w.season_power=math.max(0,bit.tobit(w.season_power-assert(w.season_deltas)[b.season_level]))
        else w.season_power=math.min(0,w.max_season_power)end
        assert(h.repopulate_options,'TH16释放子机重建未接入')()
        assert(h.update_season_gauge,'TH16释放季节条未接入')()
    else w.manager.can_still_capture_spell=0 end
    return 0
end
function B.update(b,scale)
    if b.timer.current<0 then Timer.tick(b.timer,scale)end
    if b.in_use~=0 then
        if assert(b.host.tick,'TH16 Bomb/季节释放逐帧未接入')(b)~=0 then b.in_use=0;return 1 end
        Timer.tick(b.timer,scale)
    end
    return 1
end
function B.cooldown(b)
    b.release_bonus_shown=-1;b.release_bonus_level=b.season_level
    Timer.set(b.release_bonus_timer,180);Timer.set(b.timer,-45)
end
-- 40DE30属于每个原作游戏帧的绘制边界；先缓存本帧文本，再推进原时钟。
-- 无头跳过宿主绘制或重复重绘时，不重复修改释放奖励的显示时钟。
function B.prepare_render(b,scale)
    b.release_text=nil
    if b.release_bonus_timer.current<=0 then b.release_bonus_shown=-1;return end
    if b.release_bonus_timer.current<=60 then
        if b.release_bonus_shown<0 then
            b.release_bonus_shown=b.release_bonus;local pos=b.world.player.pos;b.release_bonus_pos={pos.x,f(pos.y-32),pos.z}
        end
        local level=b.release_bonus_level;assert(level>=0 and level<=6 and level%1==0,'TH16释放奖励色阶越界')
        local shown=b.release_bonus_shown;local integer
        if shown~=shown or shown>=2147483648 or shown< -2147483648 then integer=-2147483648
        else integer=shown<0 and math.ceil(shown)or math.floor(shown)end
        local tens=integer<0 and math.ceil(integer/10)or math.floor(integer/10)
        b.release_text={value='+'..string.format('%.0f',tens*10),pos={unpack(b.release_bonus_pos)},font=2,group=1,align_h=0,align_v=2,
            color=({0x60606060,0xa0b0b080,0xb0b8b880,0xc0c0c080,0xd0d0d080,0xe0e0e080,0xffffff30})[level+1]}
    end
    Timer.decrement(b.release_bonus_timer,scale)
end
return B
