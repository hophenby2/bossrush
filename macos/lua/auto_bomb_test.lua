-- 隔离数据目录的战记实测：真实碰撞、决死、库存、封印科技及自动雷对象。
local T={}
function T.install()
    local frame=FrameFunc
    local started,index,waiting,cooldown=false,0,nil,0
    local cases={
        {stock=3,auto=true,spent=1},
        {stock=2,auto=true,sealed=true,miss=true},
        {stock=3,auto=true,sealed=true,bypass=true,spent=2},
        {stock=1,auto=true,sealed=true,bypass=true,spent=1},
        {stock=8,auto=false,miss=true},
    }
    local report={cases={}}
    local hazard=Class(object,{
        init=function(o,p)
            o.group=GROUP.ENEMY_BULLET;o.x,o.y=p.x,p.y
            o.a,o.b,o.colli,o.bound=3,3,true,false
        end,
    },true)
    ext.Debugging=function()end;AndroidFocus=function()end
    function FrameFunc()
        if IsValid(player) and not waiting then player.protect=60000 end
        AndroidInput.toggles.shoot=false;AndroidInput.keys[setting.keys.shoot]=false
        local done=frame()
        if not started and stage.current_stage.stage_name=='menu' and stage.current_stage.timer>60 then
            RogueAffixes.draw=function()return {'hp_more'}end
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH35=true}
            assert(RogueTen.start('affixed',filters));started=true
        end
        local run=lstg.var.rogue_run
        local s=run and run.affixes
        if not (s and s.active and IsValid(player)) then return done end
        if cooldown>0 then cooldown=cooldown-1;return done end
        if not waiting then
            index=index+1
            local case=cases[index]
            if not case then
                assert(lstg.var.dead==2 and ui.RunHUD.spareLives()==0,'初始2残应仍允许0残继续')
                run.tech={id=0,effects={bomb_unseal=1}};s.rows={'bomb_seal'};RogueAffixes.activate(run)
                local p=lstg.var.upgrades.players[1];p.bombs=1
                assert(GameDrops.bombInput(player,{spell=true},{}) and p.bombs==0,'手动破封最后一雷未生效')
                local bomb=player._original_bomb
                assert(IsValid(bomb) and bomb.class==Circle_Attack and not bomb.auto_owner and bomb.dmg==1,
                    '主动雷未使用共用圆环类或攻击参数变化')
                report.manual=true;report.passed=true
                local f=assert(io.open('User/auto-bomb.json','wb'));f:write(Serialize(report));f:close()
                return true
            end
            if index==1 then assert(ui.RunHUD.spareLives()==2,'初始残机不是2')end
            run.filters.rules.auto_bomb=case.auto
            run.tech={id=0,effects=case.bypass and {bomb_unseal=1} or {}}
            s.rows=case.sealed and {'bomb_seal'} or {'hp_more'};RogueAffixes.activate(run)
            local stock=lstg.var.upgrades.players[1];stock.bombs,stock.bomb_fraction=case.stock,0
            waiting={ticks=0,misses=lstg.var.dead,bombs=run.affix_bombs or 0}
            player.protect=0;New(hazard,player)
        else
            waiting.ticks=waiting.ticks+1
            if player.__deathbomb_pending then waiting.hit=true end
            if waiting.hit and not player.__deathbomb_pending then
                local case=cases[index];local stock=GameDrops.bombState(player)
                assert(waiting.ticks>=9,'未完整保留8帧决死窗口')
                assert(lstg.var.dead==waiting.misses+(case.miss and 1 or 0),'原生Miss统计不符')
                assert(stock==(case.miss and 3 or case.stock-case.spent),'原生自动雷库存/重置不符')
                assert((run.affix_bombs or 0)==waiting.bombs+(case.miss and 0 or 1),'原生Bomb统计不符')
                if not case.miss then
                    local bomb=player._original_bomb
                    assert(IsValid(bomb) and bomb.class==Circle_Attack and bomb.auto_owner==player and bomb.dmg==.25 and player.death==0,
                        ('原生短防护雷状态不符：case=%s valid=%s owner=%s damage=%s death=%s'):format(
                            index,tostring(IsValid(bomb)),tostring(bomb and IsValid(bomb) and bomb.auto_owner==player),
                            bomb and IsValid(bomb) and tostring(bomb.dmg) or '无对象',player.death))
                end
                report.cases[#report.cases+1]={stock=stock,miss=not not case.miss,ticks=waiting.ticks}
                waiting=nil;cooldown=150
            elseif waiting.ticks>20 then error('真实碰撞或自动雷结算没有完成')end
        end
        return done
    end
end
return T
