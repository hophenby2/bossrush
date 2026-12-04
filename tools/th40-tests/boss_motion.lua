-- 琴引山之神弓的完整时间窗：词条只缩放弹速，不能改变Boss上下浮动。
arg={'th40-boss-motion'}
local f=assert(io.open('tools/check_stage.lua','rb'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local N=dofile('mod/GAME/th40/native.lua');N.load()
for name in pairs(dofile('mod/GAME/th40/sounds.lua'))do N.sounds[name]=name end
N.presentation=assert(loadfile('mod/GAME/th40/presentation.lua'))(N)
local meta
for _,m in ipairs(dofile('mod/GAME/th40/phases.lua').phases)do if m.id==68011 then meta=m end end
assert(meta and meta.source=='SpellCard_SSS02_02')
local baseline={}
for _,rate in ipairs({1,.8,1.2})do
    RogueAffixes={bulletRate=rate}
    local owner={_live=true,x=0,y=104,hp=meta.hp}
    local run=N.new(owner,meta)
    local lo,hi=math.huge,-math.huge
    for t=1,meta.time do
        N.tick(owner,meta)
        lo,hi=math.min(lo,owner.y),math.max(hi,owner.y)
        local row={owner.x,owner.y,run.host.dest[2],run.host.speed}
        if rate==1 then baseline[t]=row else
            for i,value in ipairs(row)do
                assert(math.abs(value-baseline[t][i])<1e-8,
                    ('子弹倍率%s改变了Boss运动，第%d帧字段%d'):format(rate,t,i))
            end
        end
    end
    assert(lo>=103.9 and hi<=114.1,'Boss持续漂移而不是在原目标上下浮动')
    -- 使用正式弹体运动入口，确认排除Boss后仍保留敌弹速度倍率。
    local shot=N.spawn(run,{mode='bullet',p={},type=1,cx=320,cy=240,
        speed=2,direction=90,life=60},false)
    N.update(shot)
    assert(math.abs(shot.cy-240-2*rate)<1e-8,'弹速词条被一并移除或重复应用')
    N.stop(owner)
    assert(not owner.th38_run and #run.objects==0,'阶段结束没有回收对象')
    print(('琴引山之神弓：弹速倍率%s，全程%d帧，Boss范围%.3f～%.3f'):format(rate,meta.time,lo,hi))
end
