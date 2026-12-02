-- 混沌在正常运动之后扰动位置；下次逻辑开始前还原，不把上一帧的偏移积分进弹道。
return function(A,Effects)
local C={}
local pending,free={},{}
local function release(r)
    r.object,r.state=nil,nil
    free[#free+1]=r
end
function C.restore(force)
    if #pending==0 then return end
    local count=0
    for _,r in ipairs(pending) do
        local o=r.object
        -- 弹池会复用Lua表；只有仍绑定这次扰动的实例才能还原。
        if IsValid(o) and o._affix_chaos==r then
            if r.applied then
                o.x,o.y=r.x,r.y
                local s=r.state
                if r.kind=='mhj' and o.mhj==s then s.fx,s.fy=r.sx,r.sy
                elseif r.kind=='asl' and o.asl==s then s.x,s.y=r.sx,r.sy
                elseif r.kind=='summer' then o.cx,o.cy=r.sx,r.sy end
                r.applied=false
            end
            if force then
                o._affix_chaos=nil
                release(r)
            else count=count+1;pending[count]=r end
        else release(r) end
    end
    for i=#pending,count+1,-1 do pending[i]=nil end
end
function C.clear()
    if #pending==0 and #free==0 then return end
    C.restore(true)
    free={}
end
local function shift(o,dx,dy)
    local r=o._affix_chaos
    if not r then
        local n=#free;r=free[n] or {};free[n]=nil
        pending[#pending+1]=r;o._affix_chaos=r
    end
    r.object,r.x,r.y,r.kind,r.state=o,o.x,o.y,nil,nil
    r.dx,r.dy,r.applied,r.used=dx,dy,true,true
    local s=o.mhj
    if s then
        -- 春雪/永夜保留向下的原作坐标，永夜再以2/3投影到宿主。
        local scale=o._affix_source_scale or 1
        r.kind,r.state,r.sx,r.sy='mhj',s,s.fx,s.fy
        s.fx,s.fy=s.fx+dx/scale,s.fy-dy/scale
    elseif o.asl then
        s=o.asl
        r.kind,r.state,r.sx,r.sy='asl',s,s.x,s.y
        s.x,s.y=s.x+dx/48,s.y+dy/48
    elseif o.mode=='bullet' and o.cx then
        r.kind,r.sx,r.sy='summer',o.cx,o.cy
        o.cx,o.cy=o.cx+dx,o.cy-dy
    end
    o.x,o.y=r.x+dx,r.y+dy
end
function C.apply()
    local run=lstg.var.rogue_run
    local s=run and run.affixes
    if not A.chaos or not A.enabled(run) or not s or not s.active then
        if #pending>0 then C.clear() end
        return
    end
    if pending[1] and pending[1].applied then C.restore() end
    for _,r in ipairs(pending)do r.used=false end
    s.chaos_frame=(s.chaos_frame or 0)+1
    -- 独立且可重建的随机流，不消费关卡、发弹和词条抽取所用的随机数。
    -- Park–Miller的乘积小于2^53，各平台使用同一组整数结果。
    local seed=1+((run.seed or 0)+(run.current or 0)*104729+s.chaos_frame*13007)%2147483646
    local paused=GetCurrentSuperPause and GetCurrentSuperPause()>0
    for _,group in ipairs({GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.INDES,GROUP.PLAYER_BULLET}) do
        if group then for _,o in ObjList(group) do
            if IsValid(o) then
            local sweep,sweepState=o._affix_chaos_sweep,o._affix_chaos_sweep_state
            o._affix_chaos_sweep,o._affix_chaos_sweep_state=nil,nil
            local old=o._affix_chaos
            if Effects.isBullet(o,true) and not (old and old.used) then
                if paused and not o.nopause then
                    -- 暂停可能由本帧回调触发；运动前仍还原，运动后重新显示上次扰动。
                    if old then shift(o,old.dx,old.dy) end
                else
                    -- sqrt(U)给圆面积均匀采样，不是分别给X/Y加减1造成方形扰动。
                    seed=seed*48271%2147483647
                    local radius=math.sqrt(seed/2147483647)
                    seed=seed*48271%2147483647
                    local angle=seed*(2*math.pi/2147483647)
                    shift(o,radius*math.cos(angle),radius*math.sin(angle))
                end
                if sweep and sweepState and o.mhj==sweepState then sweep(o) end
            end
            end
        end end
    end
    local count=0
    for _,r in ipairs(pending)do
        if r.used then count=count+1;pending[count]=r
        else
            local o=r.object
            if IsValid(o) and o._affix_chaos==r then o._affix_chaos=nil end
            release(r)
        end
    end
    for i=#pending,count+1,-1 do pending[i]=nil end
end
return C
end
