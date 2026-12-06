-- 真正扣除残机后锁定输入；入场参考TH10的60帧、从场地下方升回固定位置。
local R={PROTECT_FRAMES=280}
function R.locked(p)
    return p and (p.__respawn~=nil or p.original_entry~=nil) or false
end
function R.hidden(p)
    -- 原作自机保留各自死亡演出；共用自机确认扣命后立即隐藏，入场时才恢复。
    return p and not p.native_level and not p.original_game and p.__respawn~=nil and p.__respawn.age==nil or false
end
function R.commit(p)
    local replay=ext and ext.replay
    local playing=replay and replay.IsReplay and replay.IsReplay()
    local version=playing and (lstg.var.__miss_protect_version or 0) or 2
    p.__respawn={protect_version=version};p._miss_protect_version=version
    p.__shoot_flag,p.__spell_flag,p.__special_flag=false,false,false
    p.__shoot_count=0
    p.native_shoot_pending,p.native_bomb_pending=nil,nil
    local keys=p._playersys and p._playersys.keyState
    if keys then for _,key in ipairs({'up','down','left','right','slow','shoot','spell','special'}) do keys[key]=false end end
    p.__move_dx,p.__move_dy=0,0
    p._affix_slide=nil
end
function R.enter(p,targetY,duration)
    local s=p.__respawn
    if not s or s.age then return end
    local w=lstg.world
    s.x=((w.pl or w.l)+(w.pr or w.r))/2
    s.from=(w.pb or w.b)-32;s.to=targetY or (w.pb or w.b)+48
    s.duration=duration or 60;s.age=-1
    p.x,p.y=s.x,s.from
    p.supportx,p.supporty=p.x,p.y
    p.vx,p.vy=0,0
    if s.protect_version>=2 then
        -- TH10.exe 0x425CEB：复活入场开始设置280，包含入场；不是结束后再补时。
        p.protect=R.PROTECT_FRAMES
        if p.invulnerableFrames~=nil then p.invulnerableFrames=R.PROTECT_FRAMES end
    else p.protect=math.max(p.protect or 0,s.duration+1) end
    if AndroidInput and AndroidInput.rebaseMovementTarget then AndroidInput.rebaseMovementTarget(p) end
end
function R.frame(p)
    local s=p.__respawn
    if not s or not s.age then return end
    s.age=s.age+1
    local t=math.min(s.duration,s.age)
    if t==0 and s.protect_version>=2 then
        -- 原作同一更新的0x425E46继续递减；兼容宿主在enter前后递减protect的不同顺序。
        p.protect=R.PROTECT_FRAMES-1
        if p.invulnerableFrames~=nil then p.invulnerableFrames=R.PROTECT_FRAMES-1 end
    end
    p.x=s.x;p.y=s.from+math.floor((s.to-s.from)*t*100/s.duration)/100
    p.vx,p.vy=0,0;p.__move_dx,p.__move_dy=0,0
    p._affix_slide=nil
    if t==s.duration then p.y=s.to end
    if AndroidInput and AndroidInput.rebaseMovementTarget then AndroidInput.rebaseMovementTarget(p) end
    if t==s.duration then
        -- 仅兼容6.12.06.11录像的旧规则；新局此处不重置任何无敌计时。
        if s.protect_version==1 then
            p.protect=210
            if p.invulnerableFrames~=nil then p.invulnerableFrames=210 end
        end
        p.__respawn=nil
    end
end
function R.cancel(p) p.__respawn=nil end
return R
