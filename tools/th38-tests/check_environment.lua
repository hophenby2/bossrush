-- 来源：发行包RenderSettings/Camera、st6_speed.FixedUpdate与Sincos的0.04度正弦表。
local env=dofile('mod/GAME/th38/scenes/environment.lua')
local count=0
local expected={['1']={0,0,5},['2']={1,10,22},['3']={1,15,34},['4']={1,5,30},
    ['5']={1,10,25},['6']={0,0,9999},EXA={1,75,145}}
for key,scene in pairs(env)do
    count=count+1
    local base=key:match('^[^_]+')
    local fog=expected[base]
    if base=='6'and key~='6'then fog={1,10,22}end
    assert(scene.fog.enabled==fog[1]and scene.fog.start==fog[2]and scene.fog.finish==fog[3],key..'雾边界')
    assert(scene.fog.mode==1)
    local main,far=scene.cameras.main,scene.cameras.far
    assert(main and far and main.enabled==1 and far.enabled==1,key..'远景相机')
    if base=='EXA'then assert(main.depth<far.depth and main.clearFlags==1 and far.clearFlags==3)
    else assert(far.depth<main.depth and far.clearFlags==1 and main.clearFlags==3)end
    for _,node in pairs(scene.nodes)do
        local m=node.sprite or node.particles
        if m and m.shader=='Sprites/Default'then assert(m.fog==0)end
        if m and m.shader=='Clouds/2D Dynamic Clouds'then
            assert(m.opaque==1 and m.queue==2000 and m.fog==0 and m.cloud.noise_size==1024)
        end
    end
end
assert(count==20)
local source=dofile('mod/GAME/ports/source_mesh.lua')
local batch=source.newBatch()
local t={1,0,0,0,1,0,0,0,1,0,0,0}
source.queue(batch,{},t,{},t,3,1,false,0,{10,22,.1,.2,.3,0,0,0,2})
assert(batch.list[1][9][9]==2)
batch.count=0
source.queue(batch,{},t,{},t,3,1,false,0,{10,22,.1,.2,.3,0,0,0})
assert(batch.list[1][9][9]==nil,'复用命令不能把前向雾带给旧的径向雾')
local sky=dofile('mod/GAME/th38/sky.lua')
local cfg
for _,n in ipairs(dofile('mod/GAME/th38/scenes/6.lua').nodes)do
    if n.scripts and n.scripts.st6_speed then cfg=n.scripts.st6_speed end
end
local o={waterSpeed=assert(cfg)}
-- 独立按C#float运算顺序生成的转场边界值，不使用运行时作为期望值。
local samples={
    {0,0,.30000001192092896,.8500000238418579,1},
    {1500,0,.30000001192092896,.8500000238418579,1},
    {7799,18.624897003173828,.30000001192092896,.8500000238418579,.9100029468536377},
    {8600,21.264028549194336,.15713557600975037,-.0014572213403880596,.28631627559661865},
    {8850,21.970125198364258,.30213579535484314,.8519999980926514,1.0063165426254272},
    {14500,20.871784210205078,.30213579535484314,.8519999980926514,1.0063165426254272},
}
for _,v in ipairs(samples)do
    o.story=v[1];local s=sky.state(o)
    for i,x in ipairs({s.speed,s.empty,s.sharp,s.color[1]})do assert(math.abs(x-v[i+1])<1e-6,v[1]..'天空转场字段'..i)end
end
o.story=7799;local restarted=sky.state(o)
assert(math.abs(restarted.speed-samples[3][2])<1e-6,'重试/回退要重建天空状态')
print('PASS 雪莲华20场景相机/雾/材质，前向雾命令复用，天空float转场边界及回退')
