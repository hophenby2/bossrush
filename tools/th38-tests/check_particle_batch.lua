-- 同一原作粒子组分别走逐片和批次路径，核对颜色、四角顺序、UV及停止后回收。
local function noop() end
GetResourceStatus=function()return 'global'end
SetResourceStatus,LoadTexture,LoadImage=noop,noop,noop
local colors,quads={},{}
SetImageState=function(id,blend,a,r,g,b)colors[#colors+1]={id,blend,a,r,g,b}end
Render4V=function(id,...)quads[#quads+1]={...}end
FindResSprite=function(id)return id end
GetImageTextureRegion=function()return '纹理',11,17,128,128 end
local batches,draws=0,0
local api={}
function api.AndroidUpdateQuadBatch(batch,packets)return packets end
function api.AndroidRenderQuadBatch(packets,x,y,z,ox,oy,oz,flip,count,tint)
    assert(not tint and count==#quads and count==#packets,'粒子批次必须使用逐片颜色及当前实际数量')
    for i,packet in ipairs(packets) do
        local q,c=quads[i],colors[i]
        assert(packet[1]==c[1] and packet[2]==c[2],'图像或混合模式改变')
        local pc=packet[4]
        for j,name in ipairs({'a','r','g','b'}) do assert(pc[name]==c[j+2],'颜色曲线或Alpha改变') end
        for j=1,12 do assert(math.abs(packet[j+10]-q[j])<1e-9,'四角坐标或顺序改变') end
        assert(packet[23]==11 and packet[24]==17 and packet[25]==139 and packet[26]==145,'图集UV偏移丢失')
    end
    batches=batches+1;draws=draws+count
end
local P=dofile('mod/GAME/th38/particles.lua')
local transform={position={x=4.5,y=-4.8,z=0},lossyScale={x=1.3,y=.7,z=1},eulerAngles={z=23}}
local function check(ps)
    lstg=nil;colors,quads={},{};ps:Render()
    lstg=api;ps:Render();lstg=nil
end
for _,rows in pairs(P.data.prefabs) do for _,cfg in pairs(rows) do
    local ps=P.new(cfg,transform);ps:Play()
    for tick=1,120 do ps:FixedUpdate();check(ps) end
    ps:Stop()
    for tick=1,600 do ps:FixedUpdate();if tick%30==0 then check(ps)end end
    assert(#ps.particles==0,'停止发射后残留粒子')
    ps:Dispose();check(ps);ps:Play();ps:FixedUpdate();check(ps);ps:Dispose()
end end
assert(draws>0 and batches>0 and batches<draws)
print('PASS 原作64组粒子：逐片与批次颜色/顶点/图集UV一致，'..draws..'片合并为'..batches..'批，停止/重用无残片')
