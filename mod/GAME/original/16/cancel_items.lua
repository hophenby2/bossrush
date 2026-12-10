-- TH16 gen_items_from_cancel(416A00)：计数、屏外门及各取消模式的掉落。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local R=dofile('mod/GAME/original/16/random.lua')
local C={}
local pi=f(math.pi)
function C.emit(pool,world,pos,mode,random,spawn)
    if mode==0 then return end
    local x,y=pos[1],pos[2]
    if f(x+32)<=-192 or f(x-32)>=192 or f(y+32)<=0 or f(y-32)>=448 then return end
    pool.cancel_count=bit.tobit(pool.cancel_count+1)
    if mode==1 or mode==3 then return end
    local function item(kind,stagger,angle)
        if not angle then angle=f(f(R.signed(random)*f(f(pi/180)*10))-f(pi/2))end
        spawn(kind,pos,angle,f(2.2),stagger)
    end
    if mode==2 then
        if bit.band(world.spell.flags,1)==0 then
            if pool.cancel_count%5==0 then item(1,0,f(-pi/2))end
            item(10,0)
        end
    elseif mode==5 then
        if pool.bullet_count_canceled_by_bombs%3==0 then item(16,1)end
        pool.bullet_count_canceled_by_bombs=bit.tobit(pool.bullet_count_canceled_by_bombs+1)
    elseif mode==4 then
        item(16,1)
        if world.subseason_bomb.in_use==1 then item(world.subseason_bomb.season_level+8,0)end
    end
end
return C
