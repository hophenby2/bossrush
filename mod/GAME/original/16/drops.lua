-- TH16 EnemyDrop：41A720/41D700，包含空掉落的随机数消耗及季节物品顺序。
local V=dofile('mod/GAME/original/modern_vm.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local D={}
function D.extra(d,pos,random,spawn)
    local pi=f(math.pi);local angle=f(R.signed(random)*pi)
    for kind=1,16 do
        for _=1,d.extra_counts[kind-1]do
            if kind==16 then
                -- x86参数从右向左求值：先速度，再方向。
                local speed=f(f(R.float01(random)*f(1.9))+f(.2))
                spawn(16,{pos.x,pos.y,pos.z},R.angle(random),speed)
            else
                local x,y=f(math.cos(angle)*d.area[1]),f(math.sin(angle)*d.area[2])
                local distance=f(f(R.float01(random)*.5)+.5)
                spawn(kind,{f(pos.x+f(distance*x)),f(pos.y+f(y*distance)),pos.z},f(-pi/2),f(2.2))
                angle=V.normalize(f(f(angle+f(pi/2))+f(f(R.signed(random)*pi)*.25)))
            end
        end
    end
    for i=0,16 do d.extra_counts[i]=0 end
end
function D.all(d,pos,random,spawn)
    if d.main_type~=0 then spawn(d.main_type,{pos.x,pos.y,pos.z},f(-f(math.pi)/2),f(2.2))end
    D.extra(d,pos,random,spawn);d.main_type=0
end
return D
