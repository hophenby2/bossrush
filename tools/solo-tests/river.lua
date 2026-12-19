-- 使用现有无头注册桩，逐帧走真实卡片回调和 Shot 同步。全程不读写玩家目录。
local file=assert(io.open('tools/sequence_registry.lua','rb'))
local source=file:read('*a');file:close()
assert(loadstring(source:sub(1,assert(source:find('for _,id in ipairs({3400',1,true))-1)))()
dofile('tools/stagetest-tests/register.lua')
local P=dofile('mod/GAME/solo/river/score.lua')
local M=dofile('mod/GAME/solo/patterns.lua')
local fight=assert(SoloBoss.byKey.river)
local actor=fight.actor
local card=actor.cards[1]
assert(#actor.cards==1 and card.card_id==922001)
assert(card.t1==card.t3 and card.t2==card.t3 and card.t3==P.duration+60)
assert(#P.lines==18 and P.span==420)
for i,row in ipairs(P.lines) do
    assert(#row[1]==21 and #row[2]==21)
    local a,p=P.clock(i*420-1)
    assert(a==i and p==419 and P.clock(i*420)==math.min(i+1,18))
end

-- 只替代宿主对象创建与销毁。使用真实的弹体类和卡片生命周期。
local scene={solo_bg={}}
stage.current_stage=scene
boss.init=function(b)
    b.ui={};b._bosssys={aura={}}
end
local b={}
actor.init(b,actor.cards)
assert(not b.colli and b.no_killeff and b.ui.no_pointer and b._bosssys.aura.hide)
actor.render(b)
local objects={}
function IsValid(o) return o and not o.removed end
function object.RawDel(o) o.removed=true end
function New(class,data)
    local o={class=class}
    class.init(o,data)
    objects[o]=true
    return o
end
player={x=0,y=-176}
PlaySound=function() end
card.init(b)
local s=b.solo_state
assert(s==scene.solo_state and not b.colli)
for i=1,60 do card.frame(b);assert(s.t==-1 and not next(objects)) end
local moon
local peak=0
for t=0,P.duration-1 do
    card.frame(b)
    assert(s.t==t and not b.colli and b.solo_state==s)
    local count=0
    for o in pairs(objects) do
        o.class.frame(o)
        if o.removed then
            objects[o]=nil
        else
            local data=o.solo_shot
            assert(o.x==data.x and o.y==data.y and o.colli==(data.age>=12))
            count=count+1
        end
    end
    assert(count==#s.live)
    peak=math.max(peak,count)
    if t==0 then moon=s.rim[1] end
    assert(s.rim[1]==moon and (moon.dead or moon.age==t))
    if t<17*P.span+225 then
        assert(not moon.dead and moon.track)
        local x,y,r=P.moon(t)
        assert(math.abs((moon.x-x)^2+(moon.y-y)^2-r*r)<.00001)
    end
end
for _,pearl in ipairs(s.rim) do assert(not pearl.track) end
card.del(b)
assert(not scene.solo_state and not b.solo_state and #s.live==0)
for o in pairs(objects) do assert(o.removed) end
objects={}
card.init(b)
assert(b.solo_state~=s and b.solo_state.t==-1 and not b.solo_state.rim)
card.del(b)

-- 消除一颗月珠时减掉它的外环子弹，下一联才补齐。鱼头消除则没有入水的涟漪。
local function before(k,p)
    local state=M.new(fight.phases[1])
    state.t=(k-1)*P.span-1
    for i=1,p do M.step(state,0,-176) end
    return state
end
local function step(state) return M.step(state,0,-176) end
local lone=before(5,12)
lone.rim[2].dead=true
assert(step(lone)==29 and step(before(5,12))==30)
for i=13,419 do step(lone) end
assert(lone.rim[2].dead)
step(lone)
assert(not lone.rim[2].dead and lone.rim[2].age==0 and lone.rim[1].age==420)
local pool=before(14,115)
local burst=step(before(14,115))
local removed=0
for _,v in ipairs(pool.live) do
    if v.age==103 and v.burst then v.dead=true;removed=removed+1 end
end
assert(removed==1 and step(pool)==burst-18)
print(('春江花月夜 18 联、%d 帧、%d 粒、峰值 %d，计时、判定、消弹、清场与重试通过'):format(card.t3,s.spawned,peak))
