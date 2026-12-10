-- 实际 ECL/ANM 与六机体交互诊断；没有引擎绘制，不能代替游戏内验收。
dofile('THlib/anm/original.lua')
local S=dofile('mod/GAME/original/12/scene.lua')
local P=dofile('mod/GAME/original/12/player.lua')
local F=dofile('mod/GAME/original/12/practice.lua')
local case;for _,c in ipairs(F.catalog.cases)do if c.id==101001 then case=c end end
assert(case)
for selection=0,5 do
    local p,s
    s=S.new('stage01',{player=function()return{p and p.x or 0,p and p.y or 400,0}end,
        power=function()return 400 end,rank=function()return 0 end,character=function()return selection end,
        retention_value=function()return 0 end,dialogue_active=function()return false end,
        sample_damage=function(_,a,x,y,w,h)return P.sample_damage(p,x,y,w,h)end,
        adjust_damage=function(_,_,damage)return damage end,actor_contact=function()return 0 end,
        bullet_collision=function()return 0 end,laser_collision=function()return 0 end,
        animation_global=function(id)local camera={0,0,-600,0,300,600};return assert(camera[id-10015],id)end,
        event=function()return true end},{seed=12345,scene_seed=45678,difficulty=0})
    p=P.new(selection,{animation_random=s.primary_random,random32=function()return s.text_random:U32()end,
        animation_context=function(origin,layer,embedded)return S.animation_context(s,origin,layer,embedded)end,
        release_animation=function(vm)S.release_animation(s,vm)end,scene=function()return s end,
        special_active=function()return false end,special_damage=function()return 0 end,event=function()return true end},{power=400})
    local root={scene=s};root.root=S.spawn(s,case.entry,{x=0,y=128,life=1000})
    local function preroll()S.update_animations(s);S.update(s);S.update_bullets(s);S.update_lasers(s)end
    F.prepare(root,case,preroll)
    local frames=0
    repeat
        S.update_animations(s)
        P.move(p,{shoot=true,slow=frames%120>=60},1);P.update_offsets(p)
        P.update_embedded(p,1);P.fire(p,true,1);P.advance_shots(p,1)
        S.update(s);S.update_bullets(s);S.update_lasers(s);frames=frames+1
        assert(frames<=3000,'TH12 自机持续射击未结束首个非符')
    until F.finished(root)
    print(string.format('TH12 selection=%d first nonspell ended=%s frames=%d shots=%d',selection,root.selected_phase.reason,frames,p.shot_count))
    P.stop(p);collectgarbage('collect')
end
print('TH12 六机体实际 ECL/ANM/射击诊断通过；不是原生游戏验收')
