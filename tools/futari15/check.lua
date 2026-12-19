-- 在项目根目录用 LuaJIT 执行。只读工程内的表与控制器，验证发弹不依赖渲染。
local Model=dofile('mod/GAME/futari15/model.lua')
local Art=dofile('mod/GAME/futari15/art.lua')(Model)
local M=Model.math
local U=M.unit
local valid={}
for id in pairs(Model.tables.sprites) do valid['futari15_ultra_'..id]=true end
function SetImageState(name) assert(valid[name],'未导出贴图 '..tostring(name)) end
function Render(name,x,y,rot,u,v)
    assert(valid[name] and x==x and y==y and u~=0 and v~=0,'无效绘制 '..tostring(name))
end
assert(Model.hp[1]+Model.hp[2]+Model.hp[3]==0x2c3c80)
assert(Model.hp[2]+Model.hp[3]==1677824 and Model.hp[3]==983680)
assert(M.angle(0,10*U,0,0)==0 and M.angle(0,-10*U,0,0)==256)
assert(M.angle(10*U,0,0,0)==128 and M.angle(-10*U,0,0,0)==384)
local seen={}
local function run(i,duration,px,draw)
    local shots,peak,mask,hash=0,0,0,0
    local s=Model.new(i,123456,function(b)
        shots=shots+1
        seen[b.kind]=true
        hash=(hash*65599+b.kind*512+b.a+b.x+b.y+b.v)%2147483647
        if draw then Art.bullet(b,Art.project(b.x,b.y)) end
    end)
    for t=1,duration do
        local x=px or 120+math.floor(100*math.sin(t/135))
        Model.step(s,x*U,32*U,not px and t%1400<60)
        if s.attack then mask=bit.bor(mask,bit.lshift(1,s.attack-1)) end
        local n=#s.live
        assert(n<=2000 and s.commands<=500)
        peak=math.max(n,peak)
        if draw then
            Art.body(s)
            if t%13==0 then
                for _,b in ipairs(s.live) do
                    if not b.dead then
                        assert(b.x>=0 and b.x<=240*U and b.y>=0 and b.y<=320*U)
                        Art.bullet(b,Art.project(b.x,b.y))
                    end
                end
            end
        end
    end
    return hash,shots,peak,mask,s
end
local required={15,3,7}
for i=1,3 do
    local a,n,peak,mask,s=run(i,18000,nil,true)
    assert(mask==required[i] and n>0)
    local b,m=run(i,18000,nil,false)
    assert(a==b and n==m,'省略渲染后弹幕变化')
    assert(run(i,1000,55,false)~=run(i,1000,185,false),'瞄准没有响应自机')
    if i<3 then
        local steps=0
        Model.transition(s,function(body)
            steps=steps+1
            assert(steps<1000)
            Art.body(body)
        end)
        local nextBar=Model.new(i+1,0,function() end,s)
        assert(nextBar.x==s.x and nextBar.y==s.y and nextBar.seed==s.seed)
        assert(#nextBar.live==0 and #nextBar.queue==0)
        for j=1,320 do Model.step(nextBar,120*U,32*U,false) end
        assert(nextBar.attack==1 and #nextBar.live>0)
    end
    print(i,n,peak,mask)
end
for _,id in ipairs({15,17,18,19,20,26,35,45,46,48,51,58,61,135,136,137,138,139}) do
    assert(seen[id],'未覆盖弹型 '..id)
end
-- 关闭发射任务后，末段母弹仍可产生子弹，所有子代最终由各自的出界或寿命规则回收。
local _,_,_,_,s=run(3,3740,120,false)
s.gun=nil
assert(coroutine.status(s.task)=='dead' and #s.live>0)
for i=1,2400 do Model.step(s,120*U,32*U,false) end
assert(#s.live==0 and #s.queue==0,'停火后仍有弹幕')
print('通过')
