-- 真实 ANM/场景链/自机伤害区的六 Bomb 生命周期诊断；不是原生客户端验收。
dofile('THlib/anm/original.lua')
local S=dofile('mod/GAME/original/12/scene.lua')
local C=dofile('mod/GAME/original/12/controller.lua')
local B=dofile('mod/GAME/original/12/special.lua')
local Mesh=dofile('mod/GAME/original/12/mesh.lua')
for selection=0,5 do for _,scale in ipairs({.5,.995,1,1.5})do
    local c,b;local counts={};local d={flags=0,time={current=0}}
    local s=S.new('stage01',{event=function()return true end,rank=function()return 0 end,player=function()return{0,400,0}end,
        animation_global=function(id)local a={0,0,-600,0,300,600};return assert(a[id-10015])end},{difficulty=0})
    local function event(name)counts[name]=(counts[name]or 0)+1;return true end
    c=C.new(selection,{scene=function()return s end,animation_random=s.primary_random,random32=function()return s.text_random:U32()end,
        animation_context=function(...)return S.animation_context(s,...)end,release_animation=function(vm)S.release_animation(s,vm)end,
        special_damage=function(_,...)return B.damage(b,...)end,dialogue_active=function()return false end,scene_active=function()return true end,
        start_special=function()assert(B.start(b))end,event=event},{power=400,lives=2,bombs=2})
    b=B.new(c,{scene=function()return s end,random32=function()return s.text_random:U32()end,animation_random=s.primary_random,
        distortion=function()return d end,mesh_animation_context=function()return S.animation_context(s,nil,28,true)end,
        release_animation=function(vm)S.release_animation(s,vm)end,event=event})
    assert(B.start(b));local frame=0
    repeat
        frame=frame+1;s.scale=scale;S.update_animations(s)
        C.update(c,{shoot=true,left=frame%80<40,right=frame%80>=40},scale);B.update(b,scale)
        if b.mesh then Mesh.update_animations(b.mesh,scale)end
        C.sample_damage(c,0,128,64,64)
        assert(frame<1200,'TH12 Bomb 未结束：'..selection)
    until b.gate==0
    for _=1,80 do S.update_animations(s);C.update(c,{},scale)end
    assert(c.special_active==false)
    B.stop(b);S.update_animations(s)
    print('TH12 Bomb ANM runtime',selection,scale,frame,'clear',counts.record_rectangle or counts.record_circle or 0)
end end
print('TH12 六 Bomb、四倍率与真实 ANM/伤害区生命周期诊断通过；不含渲染、消弹宿主和整游戏验收')
