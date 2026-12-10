-- TH12 掉落奖励、火力、残机/Bomb碎片和三色队列；保留原始整数单位。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local tables=dofile('mod/GAME/original/12/system_tables.lua')
local R={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function event(r,name,...)return assert(r.host.event,'TH12 资源事件未接入：'..name)(name,...)end
local function popup(r,a,n,color)return event(r,'popup',n,a.position,color)end
local function rank(r,n)r.controller.rank=math.max(-1024,math.min(1024,bit.tobit(r.controller.rank+n)))end
function R.new(controller,difficulty,host)
    return{controller=assert(controller),difficulty=difficulty,host=assert(host),score=0,displayed_score=0,score_step=0,highscore=0,
        continue_count=0,highscore_continue_count=0,source_flags=0,host_flags=0,extend_index=0,
        point_value=assert(tables.point_initial[difficulty+1])*100,point_limit=assert(tables.point_limit[difficulty+1])*100,
        life_fragments=0,bomb_fragments=0,queue={[1]=0,[2]=0,[3]=0,count=0,phase=0,reset=0,result=0},graze=0}
end
-- RuntimeSessionUpdate优先级10的420E70：显示分数逐步追赶，记录最高分。
function R.update_score(r)
    if r.score~=r.displayed_score then
        local difference=bit.tobit(r.score-r.displayed_score);local step=trunc(difference/32)
        if step>=0x8d55e then step=0x8d55e elseif step==0 then step=1 end
        if r.score_step<step then r.score_step=step end
        if r.score_step>difference then r.score_step=difference end
        r.displayed_score=bit.tobit(r.displayed_score+r.score_step)
        if r.displayed_score>=r.score then r.score_step=0 end
    end
    if r.highscore<r.displayed_score then
        r.highscore,r.highscore_continue_count=r.displayed_score,r.continue_count;r.source_flags=bit.bor(r.source_flags,4)
    end
    -- 两张原表的首项均为10亿，原作内部得分上限为999999999，正常游戏不会触发得分奖残。
    if bit.band(r.host_flags,0x20)==0 then
        local limit=r.difficulty==4 and tables.extra_extend_threshold or tables.extend_threshold
        assert(r.extend_index==0 and r.displayed_score<limit,'TH12 得分扩展索引超出已确认的原表范围')
    end
end
function R.score(r,amount)
    r.score=bit.tobit(r.score+trunc(amount/10));if r.score>=1000000000 then r.score=999999999 end
    event(r,'score',r.score)
end
function R.point(r,amount)r.point_value=math.min(r.point_limit,bit.tobit(r.point_value+trunc(f(amount)*100)))end
function R.point_base(r)local n=trunc(r.point_value/100);return trunc(n/10)*10 end
function R.power(r,amount)
    local p=r.controller.player;if p.power>=p.maximum_power then return false end
    p.power=bit.tobit(p.power+amount)
    if p.power>p.maximum_power then p.power=p.maximum_power;event(r,'host_event',2,0)end
    return trunc((p.power-amount)/p.power_unit)~=trunc(p.power/p.power_unit)
end
function R.life(r)
    local c=r.controller;c.lives=c.lives+1
    if c.lives>8 then c.lives=8 else event(r,'sound',18);event(r,'host_event',4,0)end
    event(r,'lives',c.lives,r.life_fragments)
end
function R.life_fragment(r,amount)
    if r.controller.lives>=9 then r.life_fragments=0;return end
    r.life_fragments=r.life_fragments+amount
    if r.life_fragments>=5 then r.life_fragments=0;R.life(r)end
    event(r,'lives',r.controller.lives,r.life_fragments)
end
function R.bomb(r)
    local c=r.controller;c.bombs=c.bombs+1;if c.bombs>9 then c.bombs=9 else event(r,'sound',48)end
    event(r,'bombs',c.bombs,r.bomb_fragments)
end
function R.bomb_fragment(r)
    if r.controller.bombs>=9 then r.bomb_fragments=0;return end
    r.bomb_fragments=r.bomb_fragments+2
    if r.bomb_fragments>=5 then r.bomb_fragments=0;R.bomb(r)end
    event(r,'bombs',r.controller.bombs,r.bomb_fragments)
end
function R.small_power(r,a)
    local p=r.controller.player
    if p.power>=p.maximum_power then
        r.score=bit.tobit(r.score+1);if r.score>=1000000000 then r.score=999999999 end
        event(r,'score',r.score);popup(r,a,100,0xffffffff)
    elseif R.power(r,1)then
        assert(r.host.refresh,'TH12 道具火力更新未接入')(p);popup(r,a,-1,0xffffff40);event(r,'sound',13,a.position[1]);rank(r,12)
    end
end
function R.push(r,value)
    local q=r.queue
    if value<=0 then return 0 end;q.reset=0;if q[3]~=0 then return 0 end
    if q[1]==0 then q[1],q.count,q.phase=value,1,1;return 0 end
    if q[2]==0 then q[2],q.count,q.phase=value,2,2;return 0 end
    q[3],q.count,q.phase=value,3,3
    if q[1]==value and q[2]==value then q.result=value;return value end
    if q[1]~=value and q[2]~=value and q[1]~=q[2]then q.result=-1;return -1 end
    event(r,'rotate_token_animations');q[1],q[2],q[3],q.count,q.phase=q[2],value,0,2,4;return 0
end
function R.token(r,a,color)
    local q=r.queue;local index=q.count
    if index>=3 then r.point_value=math.min(r.point_limit,bit.tobit(r.point_value+100000));popup(r,a,1000,0xff80ff80);return end
    if a.vm then a.vm.visible=false end;if a.secondary_vm then a.secondary_vm.visible=false end
    local vm=assert(r.host.animation,'TH12 碎片收取动画未接入')(200+color,nil)
    R.push(r,color);if q.phase==4 then index=index-1 end
    local position=assert(a.vm,'TH12 UFO碎片缺少内嵌动画').position
    vm.position={position[1],position[2],position[3]}
    vm.interps.position={from={unpack(position)},target={52+index*21,440,0},time=0,duration=15,mode=4}
    event(r,'token_hud',index)
end
function R.pickup(r,a)
    local kind,p=a.type,r.controller.player
    if kind==1 then R.small_power(r,a)
    elseif kind==2 then
        local value=R.point_base(r);local color=0xffffff00
        if p.y>128 and a.state~=3 then
            local base=trunc(bit.tobit(value*3)/4);value=base-trunc(bit.tobit((trunc(p.y)-128)*base)/450);color=0xffffffff
        end
        value=math.max(10,trunc(value/10)*10);popup(r,a,value,color);R.score(r,value)
    elseif kind==3 or kind==8 then
        if p.power>=p.maximum_power then
            local amount=kind==3 and 200 or 100;R.point(r,amount);popup(r,a,amount,0xff40ff40)
            event(r,'sound',13,a.position[1])
        end
        if R.power(r,kind==3 and p.power_unit or p.maximum_power)then
            assert(r.host.refresh,'TH12 道具火力更新未接入')(p);popup(r,a,-1,0xffffff40);event(r,'sound',13,a.position[1]);rank(r,kind==3 and 24 or 12)
        end
    elseif kind>=4 and kind<=7 then
        if kind==4 then R.life_fragment(r,r.life_fragments==0 and 2 or 1)
        elseif kind==5 then R.bomb_fragment(r)elseif kind==6 then R.life(r)else R.bomb(r)end
        rank(r,256)
    elseif kind==9 then R.point(r,f(.1));R.score(r,10)
    elseif kind>=10 and kind<=15 then R.token(r,a,(kind-10)%3+1)
    elseif kind>=16 and kind<=18 then
        event(r,'sound',39,a.position[1]);local mode=assert(a.reward_kind,'TH12 UFO奖励缺少模式')
        if mode>=-1 and mode<=3 and mode~=0 then
            local first,second,factor=assert(a.power_count),assert(a.point_count),assert(a.reward_factor)
            for _=1,first do R.small_power(r,a)end
            local base=R.point_base(r);local value
            if mode==1 then value=bit.tobit(trunc(bit.tobit(base*first)*factor)+bit.tobit(base*second))
            else value=trunc(bit.tobit(base*second)*factor);value=trunc(value/10)*10 end
            value=math.max(10,value);popup(r,a,value,0xffffff00);R.score(r,value)
        end
    else assert(kind==0,'TH12 掉落物奖励类型未接入：'..kind)end
end
function R.graze(r)
    if r.graze<9999999 then r.graze=r.graze+1 end
    r.point_value=math.min(r.point_limit,bit.tobit(r.point_value+100))
end
return R
