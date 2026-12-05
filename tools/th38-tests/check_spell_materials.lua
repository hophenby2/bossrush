-- 驱动双子星实际背景节点，检查原作PS混合、烘焙染色、淡入和原始精灵尺寸。
arg={'th38-spell-materials'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
local cut=assert(source:find('if path == "--all" then',1,true))
assert(loadstring(source:sub(1,cut-1)))()
local data=dofile('mod/GAME/th38/actors.lua')
local materials=dofile('mod/GAME/th38/spell_material_data.lua')
local A={data=data,picture=function(key)return key,data.sprites[key].scale end}
local B=assert(loadfile('mod/GAME/th38/spell_background.lua'))(A)
local make=New;local scene
New=function(cls,...)scene=make(cls,...);return scene end
local loaded,images,states,draws={},{},{},{}
LoadTexture=function(id,path)loaded[id]=path end
LoadImage=function(id,tex,x,y,w,h)images[id]={w,h}end
CheckRes=function(kind,id)return kind=='img' and images[id]~=nil end
SetImageState=function(id,blend,a,r,g,b)states[id]={blend,a,r,g,b}end
Render=function(id)draws[id]=states[id]end
setting={displayBG=true}
lstg.world={l=-192,r=192,b=-224,t=224}
for _,path in ipairs({'L/stage4/bossA/6','L/stage4/bossB/6'}) do
    B.prepare(path);B.open(path)
    local count=0
    for _=1,150 do scene.class.frame(scene) end
    scene.class.render(scene)
    for _,n in ipairs(scene.nodes) do
        local m=materials.fuka_beijing6[n.name]
        if m then
            count=count+1
            assert(n.blend=='mul+rev','专用减色/线性加深被当作普通Alpha图')
            local id=m.file and 'asl_spell_material_'..n.sprite or n.sprite
            local draw=assert(draws[id],'未覆盖实际背景绘制')
            assert(draw[1]=='mul+rev' and draw[2]==255,'原作PS节点的混合/淡入不正确')
            if m.baked_color then
                assert(loaded[id]==m.file and draw[3]==255 and draw[4]==255 and draw[5]==255,
                    '线性加深没有使用等价图，或重复乘以0.85染色')
                local p=data.sprites[n.sprite]
                assert(images[id][1]==p.w and images[id][2]==p.h,'替代图改变了原精灵尺寸')
            end
        end
    end
    assert(count==4,'未覆盖双子星四个PS材质节点')
    B.close()
end
print('PASS 双子星A/B实际背景、四个PS节点、300tick淡入、线性加深图及原始尺寸')
