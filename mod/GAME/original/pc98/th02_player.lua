-- TH02原player.cpp及main_01e.cpp：移动/双发周期/受弹锁存、68帧死亡复活和绘制。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local S=dofile('mod/GAME/original/pc98/th02_shots.lua');local bit=require('bit')
local P={};local power_reset={1,1,4,8,16,24,32,40,52,64}
function P.new(shots)
    return {pos={[0]={x=0,y=0},[1]={x=0,y=0}},option={[0]={x=0,y=0},[1]={x=0,y=0}},x=0,y=0,
        shots=shots or S.new(),kind=0,patnum=0,option_patnum=72,power=1,power_overflow=0,shot_level=0,hit=0,invincibility=0,bomb_invincible=false,
        miss_active=false,miss_frame=0,stage_misses=0,total_misses=0,lives=0,bombs=0,start_bombs=0,playperf=0,quit=false,
        cycle1=255,cycle2=255,cooldown1=0,cooldown2=0,aligned_x=0,aligned_y=0,diagonal_x=0,diagonal_y=0}
end
function P.setup(p,kind)
    S.setup(p.shots,kind);p.kind,p.invincibility,p.bomb_invincible,p.quit,p.stage_misses,p.miss_frame,p.hit,p.miss_active=kind,0,false,false,0,0,0,false
    p.option_patnum=72+kind;p.aligned_x,p.aligned_y=5-kind,5-kind;p.diagonal_x,p.diagonal_y=kind==0 and 4 or 3,kind==0 and 4 or 3
end
function P.stage_position(p)for i=0,1 do p.pos[i].x,p.pos[i].y=208,336 end end
local function negate(p)if p.bomb_invincible or p.invincibility>0 and not p.miss_active then p.hit=0 end end
local function vram(y,c)y=M.word(y+c.scroll_line);if y>=400 then y=M.word(y-400)end;return y end
local function draw(sink,kind,x,y,patnum)sink(kind,{x=x,y=y,patnum=patnum})end
function P.invalidate(p,c,sink)
    S.invalidate(p.shots,c,sink);local back,front=p.pos[c.page_back],p.pos[1-c.page_back];local o=p.option[c.page_back]
    sink('invalidate',{x=back.x,y=back.y,width=32,height=48})
    sink('invalidate',{x=o.x,y=o.y,width=16,height=16});sink('invalidate',{x=M.word(o.x+48),y=o.y,width=16,height=16})
    back.x,back.y=front.x,front.y
end
function P.move(p,c,dx,dy)
    local back=p.pos[c.page_back];p.y=math.max(16,math.min(344,M.word(back.y+dy)));p.x=math.max(28,math.min(390,M.word(back.x+dx)))
    back.x,back.y=p.x,p.y
end
function P.controls(p,c,random,sink,host)
    negate(p);if p.hit~=0 then return end
    local keys=c.keys or 0;local diagonal=bit.band(keys,0xf000);local aligned=bit.band(keys,15);local dx,dy=0,0
    local direction=diagonal==0x1000 and 5 or diagonal==0x2000 and 9 or diagonal==0x4000 and 6 or diagonal==0x8000 and 10 or aligned
    if direction==5 or direction==9 or direction==6 or direction==10 then
        dx=(direction==5 or direction==6)and-p.diagonal_x or p.diagonal_x;dy=(direction==5 or direction==9)and-p.diagonal_y or p.diagonal_y
        -- 原动画由按键方向决定，即使速度配置为负也不反转。
        p.patnum=(direction==5 or direction==6)and 2 or 3
    elseif direction==1 then dy=-p.aligned_y;p.patnum=0
    elseif direction==2 then dy=p.aligned_y;p.patnum=0
    elseif direction==4 then dx=-p.aligned_x;p.patnum=2
    elseif direction==8 then dx=p.aligned_x;p.patnum=3
    else p.patnum=0 end
    if p.aligned_x==5 then if dx<0 then dx=dx+c.page_back elseif dx>0 then dx=dx-c.page_back end;if dy<0 then dy=dy+c.page_back elseif dy>0 then dy=dy-c.page_back end end
    if p.touch_motion then
        local back=p.pos[c.page_back];local tx,ty=p.touch_motion(back.x,back.y,p.aligned_x==5 and 5-c.page_back or p.aligned_x)
        if tx then dx,dy=tx<0 and math.ceil(tx)or math.floor(tx),ty<0 and math.ceil(ty)or math.floor(ty);p.patnum=dx<0 and 2 or dx>0 and 3 or 0 end
    end
    P.move(p,c,dx,dy);local o=p.option[c.page_back];o.x,o.y=M.word(p.x-16-dx),M.word(p.y+16-dy)
    if bit.band(keys,16)~=0 then
        if p.cycle1==255 then p.cycle1,p.cooldown1=0,0 elseif p.cycle2==255 then p.cycle2,p.cooldown2=0,0 end
    elseif p.cycle1>=3 then p.cycle1,p.cycle2=255,4 elseif p.cycle2>=2 then p.cycle2=255 end
    local shot=p.shots;local bomb_only=false
    local function fire()
        shot.param1,shot.param2=p.shot_level==9 and shot.max_param1 or 52,p.shot_level==9 and shot.max_param2 or 63
        assert(shot.param1 and shot.param2,'TH02武器参数未初始化')
        local q={page_back=c.page_back,player_x=p.x,player_y=p.y,option_x=o.x,option_y=o.y};S.fire(shot,p.kind,p.shot_level,q,random)
    end
    if p.cycle1~=255 then
        if p.cooldown1==0 then fire();sink('sound',1);p.cooldown1,p.cycle1,bomb_only=8,(p.cycle1+1)%256,true else p.cooldown1=(p.cooldown1-1)%256 end
    end
    if not bomb_only and p.cycle2<2 then
        if p.cooldown2==0 then
            if p.shot_level==9 then
                if bit.band(keys,0xc002)~=0 then shot.spread=math.min(26,M.byte(shot.spread+5))
                elseif bit.band(keys,0xf00f)==0 then shot.spread=math.max(0,M.byte(shot.spread-5))end
            end
            fire();p.cooldown2,p.cycle2=8,(p.cycle2+1)%256
        else sink('sound',1);p.cooldown2=(p.cooldown2-1)%256 end
    end
    if bit.band(keys,32)~=0 then assert(host and host.bomb,'TH02控制器缺少Bomb服务');host.bomb(p,c,sink)end
end
local function miss_sparks(p,c,sink,count)
    local back=p.pos[c.page_back];sink('sparks',{x=M.word(back.x+16),y=(back.y+24)%65536,speed=128,count=count,unused=true})
end
function P.miss(p,c,sink,host)
    if p.miss_frame==0 then
        sink('sound',2);p.miss_active=true;p.stage_misses=(p.stage_misses+1)%256
        assert(host and host.score_commit,'TH02死亡缺少原计分提交服务');host.score_commit(p)
        p.total_misses=(p.total_misses+1)%256;miss_sparks(p,c,sink,16)
    end
    local back=p.pos[c.page_back];p.x,p.y=back.x,back.y;p.miss_frame=(p.miss_frame+1)%256
    if p.miss_frame<24 then draw(sink,'draw32',back.x,vram(back.y,c),4+math.floor(p.miss_frame/4))
    elseif p.miss_frame==24 then
        p.invincibility=220;p.playperf=p.playperf>2 and 0 or math.max(-6,M.word(p.playperf-2));miss_sparks(p,c,sink,32)
        assert(host and host.miss_items,'TH02死亡缺少原掉落服务')
        if p.lives==0 then p.miss_frame=0;host.miss_items(p,back.x,back.y,true);p.hit=255
        else p.power=assert(power_reset[p.shot_level+1]);assert(host.power_update,'TH02死亡缺少原火力等级服务');host.power_update(p,sink);host.miss_items(p,back.x,back.y,false)end
    elseif p.miss_frame<43 then back.y=M.word(back.y+4)
    elseif p.miss_frame==43 then
        p.lives=M.byte(p.lives-1);sink('hud_lives');p.bombs=M.byte(p.start_bombs);if p.lives==0 then p.bombs=M.byte(p.bombs+2)end;sink('hud_bombs');miss_sparks(p,c,sink,16)
        for page=0,1 do p.pos[page].x,p.pos[page].y=208,366 end
    elseif p.miss_frame<68 then back.y=M.word(back.y-2);draw(sink,'draw32',back.x,vram(back.y,c),0)
    else p.miss_frame,p.miss_active,p.hit=0,false,0 end
end
function P.update(p,c,sink,host)
    negate(p);if p.invincibility>0 then p.invincibility=p.invincibility-1 end
    S.update(p.shots,c,sink)
    if p.hit~=0 then P.miss(p,c,sink,host);if p.hit==255 then p.quit,p.hit=true,0 end;return end
    if p.invincibility%4<3 then draw(sink,'draw32',p.x,vram(p.y,c),p.patnum)end
    if p.power>=8 then local o=p.option[c.page_back];local y=vram(o.y,c);draw(sink,'draw16',o.x,y,p.option_patnum);draw(sink,'draw16',M.word(o.x+48),y,p.option_patnum)end
end
return P
