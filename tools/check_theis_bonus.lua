-- 祈华梦的符卡分同时承载收卡资格；随机模式没有原作资源系统，不能因此把资格清零。
local f=assert(io.open('tools/check_theis_entry.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('local savedDrops=GameDrops',1,true))-1)
local W,E=assert(loadstring(setup..'\nreturn W,E'))()
local card=E._editor_class['stage4bossScpr:Lunatic'].cards[12]
assert(card.name:find('Luminous Orb',1,true),'未使用实际不明夜光珠')
lstg.var.player_name='bonus-fixture'
local results={}
E.EISlib.Effect.SpellCardFinishEffect=function(score)results[#results+1]=score end
E.ext.replay.IsReplay=function()return true end
E.New=function()return {_live=true}end -- 结算消弹器的构造不属于本专项。
for _,mode in ipairs({'capture','miss','host-miss','host-bomb','prior-bomb','timeout'})do
    player.death,player.nextspell=0,0
    local b={ui={sc_left=1},sc_bonus_base=-1,sc_bonus_max=-1,difficulty='Lunatic',timer=600,
        hp=0,x=0,y=144,timeout=mode=='timeout' and 1 or 0}
    local sys=setmetatable({boss=b,GetCurrentCard=function()return card end},{__index=E.BossSystem})
    E.BossSystem.CastCard(sys,card)
    assert(b.sc_bonus>0,'没有原作资源系统时开卡就丢失收卡资格')
    E.lstg.tmpvar._ex_bosss={b}
    if mode=='miss' then E.boss.ClearBonus(true,true)end
    if mode=='host-miss' then player.death=90 end
    if mode=='host-bomb' then player.nextspell=30 end
    if mode=='prior-bomb' then b.sc_pro,player.nextspell=30,30 end
    E.BossSystem.UpdateScore(sys)
    E.boss.PopSpellResult(b,card)
    local capture=mode=='capture' or mode=='prior-bomb'
    assert(#results>0 and (results[#results]>0)==capture,'收卡结果错误：'..mode)
    assert(b.spell_get==capture,'实际spell_get错误：'..mode)
end
print('PASS 不明夜光珠实际结算：击破收卡，原作/宿主miss、扔雷及超时失败，开卡前的雷保留sc_pro保护')
