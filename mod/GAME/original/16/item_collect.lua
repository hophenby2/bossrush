-- TH16 Item.cpp 430100/4303A0/4304A0/430620及42F4E0的拾取结算。
local bit=require('bit')
local G=dofile('mod/GAME/original/16/resources.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local C={}
local piv_values={5,10,20,30,40,50}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function div(n,d)return trunc(bit.tobit(n)/d)end
local function call(m,name,...)return assert(m.host[name],'TH16物品服务未接入：'..name)(...)end
function C.line(w)return w.player.character==3 and 148 or 128 end
local function popup(m,item,value,color)call(m,'popup',item.position,value,color)end
local function full(m,item)return C.line(m.world)>=m.world.player.pos.y or item.state==4 end
local function record(m,value)
    local w=m.world;w.full_value_item_count=bit.tobit(w.full_value_item_count+1);w.full_value_item_score=bit.tobit(w.full_value_item_score+value)
    local p=w.player.pos;w.last_collect_pos={x=p.x,y=p.y,z=p.z}
end
local function value(m,item)
    local base=G.piv_rounded(m.resources);local result=base
    if not full(m,item)then
        local a=div(bit.tobit(base*3),4)
        result=bit.tobit(a-div(bit.tobit(a*bit.tobit(trunc(m.world.player.pos.y)-C.line(m.world))),450))
    end
    return math.max(10,div(result,10)*10)
end
local function raised(m,item)
    call(m,'repopulate_options');popup(m,item,-1,0xffffff40);call(m,'sound',13,item.position.x)
end
function C.collect(m,item)
    local w,g=m.world,m.resources;local kind=item.kind
    if kind==8 then
        if w.power>=w.max_power then w.piv=math.min(w.max_piv,bit.tobit(w.piv+10000));popup(m,item,100,0xff40ff40);call(m,'sound',13,item.position.x)end
        if G.add_power(g,w.max_power)then raised(m,item)end
    elseif kind==1 then
        local amount
        if w.power>=w.max_power then
            amount=value(m,item)
            if full(m,item)then popup(m,item,amount,0xffffff00);record(m,amount);popup(m,item,amount,-1)
            else popup(m,item,amount,-1);popup(m,item,amount,-1)end
        else if G.add_power(g,1)then raised(m,item)end;amount=100 end
        G.score(g,amount);if full(m,item)then record(m,amount)end
    elseif kind==3 then
        local amount
        if w.power>=w.max_power then
            amount=20000;G.score(g,20000);popup(m,item,20000,0xff808080);call(m,'sound',13,item.position.x)
        else amount=100;if G.add_power(g,w.power_per_level)then
            call(m,'repopulate_options');call(m,'sound',13,item.position.x);popup(m,item,-1,0xffffff40)
        end end
        G.score(g,amount);if full(m,item)then record(m,amount)end
    elseif kind==2 then
        local amount=value(m,item);popup(m,item,amount,full(m,item)and 0xffffff00 or -1)
        if full(m,item)then record(m,amount)end
        G.score(g,amount);w.num_point_items_collected=bit.tobit(w.num_point_items_collected+1)
    elseif kind==5 then if G.extend(g)then call(m,'centered_sound',17,0);call(m,'notice',0,4)end
    elseif kind==6 then G.bomb_fragment(g)
    elseif kind==7 then G.bomb(g)
    elseif kind>=9 and kind<=14 then
        local amount=piv_values[kind-8];G.piv(g,amount);w.subseason_bomb.release_bonus=f(w.subseason_bomb.release_bonus+amount)
        G.score(g,div(G.piv_rounded(g),100)*10)
    elseif kind==16 then
        if G.season_item(g)then call(m,'repopulate_options');popup(m,item,-1,0xffffff40);call(m,'sound',63,item.position.x)end
        G.score(g,10);call(m,'update_season_gauge')
    end
end
return C
