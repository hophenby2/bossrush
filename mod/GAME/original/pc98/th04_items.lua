-- TH04 port64/item_system.cpp、item_pool.cpp，N0zoM1z0 MIT。
-- 原作32槽、8槽拾取扩散、WORD坐标与按槽计分/事件顺序；分数单位仍为十点。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local I={}
local score_fields={'power','power_overflow','dream_items_collected','dream_score','item_playperf_raise','item_playperf_lower','score_delta',
    'max_valued_point_items','total_point_items_collected','stage_point_items_collected','items_collected','remaining_bombs','remaining_lives'}
I.score_fields=score_fields
local dream={0,100,200,400,600,800,1000,1280}
local overflow={1,1,2,3,4,5,6,7,8,9,10,20,30,40,50,60,70,80,90,100,150,200,250,300,350,400,450,500,550,600,
    650,700,750,800,850,900,950,1000,1050,1100,1200,1250,1280}
local drops={0,1,0,0,1,1,0,1,0,1,1,1,0,0,0,2,1,0,1,1,0,0,1,0,1,0,0,0,1,1,1,2,
    0,1,0,0,1,1,0,1,0,1,1,1,0,0,0,2,1,0,1,1,0,0,1,0,1,0,0,0,1,1,1,3}
local miss_velocity={{{0,-48},{12,-56},{24,-64},{36,-72},{48,-80}},{{-24,-48},{-12,-56},{0,-64},{12,-56},{24,-48}},
    {{0,-48},{-12,-56},{-24,-64},{-36,-72},{-48,-80}}}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
function I.score()local s={};for _,name in ipairs(score_fields)do s[name]=0 end;return s end
function I.drop_next(s)
    s.cycle=(s.cycle+1)%256;if s.cycle%2==0 then return drops[math.floor(s.cycle/2)%64+1]end
end
function I.drop_initialize(s,generator)s.cycle=generator:next15()%16 end
local function invariant(s)
    assert(s.power<=128 and s.power_overflow>=0 and s.power_overflow<=42 and s.dream_items_collected<=7,'TH04道具计分状态越界')
end
function I.collection()
    return{base_points=0,awarded_points=0,yellow_point_number=false,shot_level_changed=false,bullets_cleared=false,
        hud_bombs_changed=false,hud_lives_changed=false,hud_point_items_changed=false,hud_dream_changed=false,extend_sound=false,playperf_raised=0}
end
function I.collect(s,kind,y,doubled)
    invariant(s);local e=I.collection()
    local function raise(n)s.item_playperf_raise=(s.item_playperf_raise+n)%256 end
    if kind==0 then
        if s.power<128 then
            e.bullets_cleared=s.power==127;s.power=s.power+1;e.shot_level_changed=true;e.base_points=1
        else
            s.power_overflow=math.min(s.power_overflow+1,42);e.yellow_point_number=s.power_overflow==42;e.base_points=overflow[s.power_overflow+1]
            if doubled then raise(1)end
        end
    elseif kind==1 then
        if y<=832 then e.base_points=5120;raise(doubled and 8 or 4);s.max_valued_point_items=(s.max_valued_point_items+1)%65536;e.yellow_point_number=true
        else e.base_points=(3300-trunc(y/2))%65536;raise(doubled and 4 or 2)end
        s.total_point_items_collected=(s.total_point_items_collected+1)%65536;e.base_points=(e.base_points+s.dream_score)%65536
        s.stage_point_items_collected=(s.stage_point_items_collected+1)%256;e.hud_point_items_changed=true
    elseif kind==2 then
        if s.dream_items_collected<=6 then s.dream_items_collected=s.dream_items_collected+1 end
        s.dream_score=dream[s.dream_items_collected+1];e.base_points=s.dream_score;e.hud_dream_changed=true;raise(doubled and 4 or 2)
    elseif kind==3 then
        if s.power<128 then
            if s.power+10>=128 then s.power=128;e.bullets_cleared=true else s.power=s.power+10 end
            e.shot_level_changed=true;e.base_points=1
        elseif s.power_overflow+5>=42 then s.power_overflow=42;e.base_points=2560;e.yellow_point_number=true
        else s.power_overflow=s.power_overflow+5;e.base_points=overflow[s.power_overflow+1]end
    elseif kind==4 then s.remaining_bombs=(s.remaining_bombs+1)%256;e.base_points=100;e.hud_bombs_changed=true
    elseif kind==5 then
        s.remaining_lives=(s.remaining_lives+1)%256;e.base_points=100;e.hud_lives_changed=true;e.extend_sound=true;e.playperf_raised=3
    elseif kind==6 then s.power=128;e.base_points=100;e.shot_level_changed=true;e.bullets_cleared=true end
    e.awarded_points=e.base_points*(doubled and 2 or 1);s.score_delta=(s.score_delta+e.awarded_points)%4294967296
    if s.item_playperf_raise>=32 then s.item_playperf_raise=(s.item_playperf_raise-32)%256;e.playperf_raised=e.playperf_raised+1 end
    s.items_collected=(s.items_collected+1)%65536;return e
end
function I.miss(s,kind)
    local e={playperf_lowered=0};local n=0
    if kind==0 or kind==3 then n=1 elseif kind==1 then n=2 elseif kind==2 then n=4
    elseif kind==4 then e.playperf_lowered=2 elseif kind==5 then e.playperf_lowered=4 end
    s.item_playperf_lower=(s.item_playperf_lower+n)%256
    if s.item_playperf_lower>=64 then s.item_playperf_lower=(s.item_playperf_lower-48)%256;e.playperf_lowered=e.playperf_lowered+1 end
    return e
end
function I.overlaps(px,py,x,y)return(px+384-x)%65536<=768 and(py+384-y)%65536<=608 end
function I.splashes()
    local s={entities={},cursor=0};for i=0,7 do s.entities[i]={flag=0,time=0,x=0,y=0,radius=0,previous_radius=0}end;return s
end
function I.splash_add(s,x,y)
    local e=s.entities[s.cursor];s.cursor=(s.cursor+1)%8
    if e.flag~=0 then return false end
    e.flag,e.time,e.x,e.y,e.radius,e.previous_radius=1,16,x,y,32,32;return true
end
function I.splash_update(s)
    for i=0,7 do local e=s.entities[i]
        if e.flag==2 then e.flag=0
        elseif e.flag~=0 then e.previous_radius=e.radius;e.radius=V.wrap(e.radius+32);if e.radius>=512 then e.flag=2 end end
    end
end
function I.splash_dots(s)
    local out={};for i=0,7 do local e=s.entities[i]
        if e.flag==1 then for angle=0,252,4 do local dx,dy=V.polar(angle,e.radius);local x,y=V.wrap(e.x+dx),V.wrap(e.y+dy)
            if x>=0 and x<6144 and y>=0 and y<5888 then out[#out+1]={x=32+math.floor(x/16),y=16+math.floor(y/16)}end
        end end
    end;return out
end
function I.reset_stage(s)
    s.entities={};for i=0,31 do s.entities[i]={flag=0,x=0,y=0,px=0,py=0,vx=0,vy=0,type=0,pulled_to_player=false,unused=0,unknown=0,pattern=0}end
    s.splashes=I.splashes()
end
function I.new()local s={spawned=0};I.reset_stage(s);return s end
local function spawn(s,i,x,y,kind,vx,vy)
    assert(kind>=0 and kind<=6,'TH04道具类型无效');local e=s.entities[i]
    e.flag,e.x,e.y,e.vx,e.vy,e.type,e.unknown,e.pattern,e.pulled_to_player=1,x,y,vx,vy,kind,0,44+kind,false
    s.spawned=(s.spawned+1)%65536
end
function I.add(s,x,y,kind)
    for i=0,31 do if s.entities[i].flag==0 then spawn(s,i,x,y,kind,0,-48);I.splash_add(s.splashes,x,y);return true end end;return false
end
function I.add_enemy_drop(s,x,y,sequence)local kind=I.drop_next(sequence);return kind~=nil and I.add(s,x,y,kind)or false end
function I.add_miss(s,random,x,y,lives)
    local result={spawns={},count=0,big_power_slot=random:next16()%5,ring_samples_consumed=1}
    repeat result.discarded_distinct_slot=random:next16()%5;result.ring_samples_consumed=result.ring_samples_consumed+1
    until result.discarded_distinct_slot~=result.big_power_slot
    local field=x<2048 and 1 or(x<=4096 and 2 or 3)
    for i=0,31 do if s.entities[i].flag==0 then
        local slot=result.count;local kind
        if slot==result.big_power_slot then kind=3 else kind=random:next16()%2;result.ring_samples_consumed=result.ring_samples_consumed+1 end
        if lives==1 then kind=6 end
        local velocity=miss_velocity[field][slot+1];spawn(s,i,x,y,kind,velocity[1],velocity[2])
        result.spawns[#result.spawns+1]={pool_index=i,drop_slot=slot,type=kind,vx=velocity[1],vy=velocity[2]};result.count=slot+1
        if result.count>=5 then break end
    end end;return result
end
function I.update(s,score,px,py,pull,miss_time,collected,sound)
    local events={}
    for i=0,31 do local e=s.entities[i]
        if e.flag==2 then e.flag=0
        elseif e.flag~=0 then
            if pull then e.pulled_to_player=true;e.vx,e.vy=V.polar(V.angle(e.x,e.y,px,py),160)
            elseif e.pulled_to_player then e.vx,e.vy,e.pulled_to_player=0,0,false end
            e.px,e.py=e.x,e.y;e.x,e.y=V.wrap(e.x+e.vx),V.wrap(e.y+e.vy);local x,y=e.x,e.y
            if x<=-128 or x>=6272 or y>=6016 then e.flag=2;events[i]={missed=true,collected=false,x=x,y=y,miss=I.miss(score,e.type)}
            else
                if y< -128 then e.y=-128 end;if e.vy>=0 then e.vx=0 end
                if miss_time==0 and I.overlaps(px,py,x,y)then
                    local effect=I.collect(score,e.type,e.y,pull);events[i]={collected=true,missed=false,x=e.x,y=e.y,collection=effect}
                    if collected then collected(effect,score)end;if sound then sound(11)end;e.flag=2
                else e.vy=V.wrap(e.vy+1)end
            end
        end
    end
    I.splash_update(s.splashes);return events
end
return I
