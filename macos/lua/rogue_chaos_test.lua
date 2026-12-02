-- 通过实际战记入口、ObjFrame积分和永夜弹池检查混沌；存档须由宿主隔离。
local T={}
function T.install()
    local frame,render=FrameFunc,RenderFunc
    local started=false
    local probes={}
    local report={samples=0,source_samples=0,max_radius=0,restores=0}
    local probeClass=Class(object,{
        init=function(o,group,vx,vy)
            o.group,o.layer,o.bound,o.colli=group,LAYER.ENEMY_BULLET,false,false
            o.img='ball_huge16';o.x,o.y=0,100;o.vx,o.vy=vx,vy
            o.baseX,o.baseY,o.steps=0,100,0
        end,
        frame=function(o)
            assert(math.abs(o.x-o.baseX)<1e-5 and math.abs(o.y-o.baseY)<1e-5,
                ('上帧扰动泄漏到实际引擎积分：%d帧，%.9f/%.9f，%.9f/%.9f'):format(o.steps,o.x,o.baseX,o.y,o.baseY))
            o.baseX,o.baseY=o.baseX+o.vx,o.baseY+o.vy;o.steps=o.steps+1
            report.restores=report.restores+1
        end,
        render=function(o)Render(o.img,o.x,o.y,0,.2,.2)end,
    },true)
    function FrameFunc()
        if IsValid(player)then player.protect=60000 end
        local result=frame()
        if not started and stage.current_stage.stage_name=='menu'and stage.current_stage.timer>60 then
            RogueAffixes.draw=function()return {'chaos'}end
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH39=true}
            plus.CreateDirectory('snapshot')
            assert(RogueTen.start('affixed',filters));started=true
        end
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if s and s.active then
            if #probes==0 then
                probes={New(probeClass,GROUP.ENEMY_BULLET,.25,-.125),New(probeClass,GROUP.PLAYER_BULLET,0,0)}
            end
            for _,b in ipairs(probes)do if b.steps>0 then
                local dx,dy=b.x-b.baseX,b.y-b.baseY;local r2=dx*dx+dy*dy
                assert(r2>0 and r2<=1.00001,'实际敌弹/自机弹超出半径1圆形或没有扰动')
                report.samples=report.samples+1;report.max_radius=math.max(report.max_radius,math.sqrt(r2))
            end end
            for _,b in ObjList(GROUP.ENEMY_BULLET)do
                local state=b.mhj
                if state and b._affix_chaos then
                    assert(math.abs((state.fx-481)*2/3-b.x)<1e-4 and math.abs((360-state.fy)*2/3-b.y)<1e-4,'永夜实际弹池源坐标与碰撞/显示不一致')
                    report.source_samples=report.source_samples+1
                end
            end
            if s.combatAge>=400 then
                assert(report.samples>=600 and report.source_samples>0,'没有覆盖实际弹池和双方弹体')
                RogueAffixes.clear(run)
                for _,b in ipairs(probes)do assert(b.x==b.baseX and b.y==b.baseY,'实际切卡未恢复基准坐标')end
                report.passed=true
                local f=assert(io.open('User/rogue-chaos.json','wb'));f:write(Serialize(report));f:close()
                return true
            end
        end
        return result
    end
    function RenderFunc()
        render()
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if s and s.active and s.combatAge==200 then Snapshot('snapshot/rogue-chaos.png')end
    end
end
return T
