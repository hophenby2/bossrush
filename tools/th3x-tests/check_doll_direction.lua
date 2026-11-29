-- TH07 Sub29：MOVE_DIR_TIME 使用源角 a，随后取反 a 发弹/激光；宿主 y 轴向上。
local f=assert(io.open('tools/check_original_ecl_fidelity.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('-- 使用实际构造器，才能发现',1,true))-1)
local start,tick,objects=assert(loadstring(setup..'\nreturn start,tick,function()return objects end'))()
lstg.PlaySound=PlaySound
player.protect,player.death,player.nextspell=0,0,0
local init=bullet.init
bullet.init=function(o,style,index,...)
    init(o,style,index,...);style.init(o,index)
end
for _,seed in ipairs({29,4431,20261130})do
    math.randomseed(seed)
    local owner,card=start(4431)
    local birth,checked={},{}
    local count=0
    for _=1,430 do
        tick(owner,card)
        for _,o in ipairs(objects())do
            if o._native_anm then OriginalBulletVisual.step_anm(o)end
            if o.th07_doll and not birth[o]then birth[o]={o.x,o.y}end
            if o.th07_doll_laser and not checked[o]then
                local origin=assert(birth[o]);local dx,dy=o.x-origin[1],o.y-origin[2]
                local a=o.th07_doll_laser.pl_ang
                assert(dy>0,'Sub29初始突进没有按原作向上')
                assert(math.abs(math.atan2(-dy,dx)-a)<1e-6,'激光方向未对应原作突进角的取反')
                assert(math.sin(a)<0,'人形激光应向场地下方')
                checked[o]=true;count=count+1
            end
        end
    end
    assert(count==16,'未覆盖Sub28首次生成的16只人形：'..count)
    card.del(owner);task.Clear(owner)
    print(('PASS 少女文乐 seed=%d：16只人形的初始运动及反向激光'):format(seed))
end
