-- 穷举每个同类组及组内变体，核对公开抽取入口的权重与筛选，不读写玩家数据。
local f=assert(io.open('tools/check_rogue_affixes.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('for _,test in ipairs',1,true))-1)
local checks=[=[
local negative={
    {'bullet_fast'},{'player_fast','player_slow'},{'hp_more'},{'power_less'},
    {'laser_array','laser_array_2','laser_array_3','laser_array_4'},
    {'poor_visibility','poor_visibility_2','poor_visibility_3'},
    {'gravity','antigravity'},{'black_bullets','white_bullets'},
    {'fast_only','slow_only'},{'high_fire_1'},{'oil_leak'},
}
local calamity={{'slippery'},{'immortal'},{'reverse_x','reverse_y','reverse_xy'},
    {'giant_bullets'},{'chaos'},{'bomb_seal'},{'delay_barrier'}}
local drawCounts,random=A.counts,Rand
local function draws(pool,kind,entry)
    A.counts=function()return 0,kind=='negative'and 1 or 0,kind=='calamity'and 1 or 0 end
    for index,group in ipairs(pool)do for variant,id in ipairs(group)do
        local calls=0
        Rand=function()return {Seed=function()end,Int=function(_,low,high)
            calls=calls+1
            check(low==1 and high==(calls==1 and #pool or #group),'先等权抽类型，再等权抽组内等级/变体')
            return calls==1 and index or variant
        end}end
        local rows=A.draw(1,1,7,entry)
        check(#rows==1 and rows[1]==id and A.terms[id].kind==kind,'每个类型只占一份权重且全部变体可到达')
        check(calls==(#group>1 and 2 or 1),'单项不追加无意义的等级抽取')
    end end
end
draws(negative,'negative');draws(calamity,'calamity')
table.remove(negative,6)
draws(negative,'negative',{level=29,cardId=468})
Rand=random;A.counts=drawCounts
check(A.terms.bomb_seal.kind=='calamity','bomb封印只属于灾厄')
check(A.terms.player_fast.kind=='negative','飞毛腿只属于负面池，和减速慢行共享类型权重')
check(A.terms.delay_barrier.kind=='calamity','延迟结界只属于灾厄池')
check(A.terms.high_fire_1.text=='一石二鸟'and A.terms.high_fire_1.rate==2,'保留一级扣2残并使用新名字')
for level=2,4 do check(not A.terms['high_fire_'..level],'移除旧高火力二至四级')end
local tech=dofile('mod/war_chronicle_tech.lua')
local node=assert(tech.byId.n22)
check(node.effect=='miss_relief'and node.value==1 and node.description=='一石二鸟的残机消耗由2减为1。','科技节点仅改描述，保留原效果')
A.begin(run,7,{'bomb_seal'});A.activate(run)
check(run.affixes.calamity and A.bomb_seal and A.lifeRewards(run)==1,'封印实际生效并按灾厄奖励一残')
A.begin(run,7,{'delay_barrier'});A.activate(run)
check(run.affixes.calamity and A.delay_barrier and A.lifeRewards(run)==1,'延迟结界实际生效并按灾厄奖励一残')
for seed=1,300 do
    local rows=A.draw(seed,10,7);local axes={}
    for _,id in ipairs(rows)do
        local axis=A.terms[id].axis or id
        check(not axes[axis],'多次抽取后仍不可重复或抽到矛盾词条');axes[axis]=true
    end
end
A.counts=drawCounts;Rand=random
local possible=false
for seed=1,2000 do
 for _,id in ipairs(A.draw(seed,1,6,{no_timeout=true}))do check(id~='immortal','没有原生时限的攻击不能抽到不死')end
 for _,id in ipairs(A.draw(seed,1,6,{}))do if id=='immortal'then possible=true end end
end
check(possible,'有原生时限的攻击仍保留不死词条')
print('词条权重、组内等级、夜盲筛选、灾厄封印与一石二鸟检查通过：'..n..'项')
]=]
assert(loadstring(setup..checks))()
