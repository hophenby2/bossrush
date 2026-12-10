-- TH16 PopupManager 449EA0/44A460/44A000：十槽小数字、上升减速和逐位消失。
local bit=require('bit')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local P={}
function P.new(animations,draw)
    local v=VM.new(A.load(animations,'ascii').data,0,animations.services);v.flags_lo=3;v.flags_hi=0x380000;v.scale={1,1};A.bind(animations,v,259)
    return{animations=animations,draw=assert(draw),rows={},next_index=0,vm=v}
end
function P.add(p,pos,value,color)
    if p.next_index>=10 then p.next_index=0 end
    local e={pos={x=pos.x,y=pos.y,z=pos.z},digits={},color=color,speed=1,time=T.new()};T.reset(e.time)
    if value<0 then e.digits[1]=10 else repeat e.digits[#e.digits+1]=value%10;value=math.floor(value/10)until value==0 end
    p.rows[p.next_index]=e;p.next_index=p.next_index+1
end
function P.update(p,scale)
    for n=0,12 do local e=p.rows[n];if e then
        e.pos.y=f(e.pos.y-f(e.speed*scale));e.speed=f(e.speed*f(.95));T.tick(e.time,scale)
        if e.time.current>60 then p.rows[n]=nil end
    end end
end
function P.draw(p,player)
    local v=p.vm
    for n=0,12 do local e=p.rows[n];if e then
        local spacing=e.time.current<8 and f(8/e.time.fraction)or 8
        -- 创建当帧原公式为Inf/NaN，无有限覆盖；保留时钟，下一原作tick再提交。
        if spacing~=math.huge then
            local x=f(e.pos.x-f(f(#e.digits*spacing)*.5));local dx,dy=f(player.pos.x-e.pos.x),f(player.pos.y-e.pos.y)
            local distance=math.floor(f(f(dy*dy)+f(dx*dx)));local alpha=distance>16384 and 255 or distance>4096 and math.floor((distance-4096)*128/12288)+128 or 128
            local color=e.color;v.color_1={bit.band(bit.rshift(color,16),255),bit.band(bit.rshift(color,8),255),bit.band(color,255),alpha}
            for j=#e.digits,1,-1 do
                local digit=e.digits[j];local age=e.time.current;local sprite
                if age<52-j*2 or digit==10 then sprite=digit+259 elseif age<56-j*2 then sprite=digit+270 elseif age<60-j*2 then sprite=digit+280 end
                if sprite then A.bind(p.animations,v,sprite);v.entity_pos={x,e.pos.y,e.pos.z};p.draw(v)end;x=f(x+spacing)
            end
        end
    end end
end
return P
