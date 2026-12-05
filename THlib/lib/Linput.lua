---=====================================
---luastg input
---=====================================

----------------------------------------
---按键状态更新

local KeyState = {}
local KeyStatePre = {}
local keys = setting.keys
_G.KeyState = KeyState
_G.KeyStatePre = KeyStatePre
---刷新输入
function GetInput()
    local GetKeyState = GetKeyState
    local rep = ext.replay
    if stage.next_stage then
        KeyStatePre = {}
    else
        -- 刷新KeyStatePre
        for k in pairs(keys) do
            KeyStatePre[k] = KeyState[k]
        end
    end
    if GameNet and GameNet.host() then GameNet.readKeys(KeyState);_G.KeyStatePre=KeyStatePre;return end
    if SaveResume and SaveResume.readInput(KeyState) then
        return
    end
    if rep.IsRecording() then
        -- 更新按键状态

        for k, v in pairs(keys) do
            KeyState[k] = GetKeyState(v)
        end
        local PAD = { GetKeyState(97), GetKeyState(99), GetKeyState(103), GetKeyState(105) }
        KeyState["left"] = (PAD[1] or PAD[3] or GetKeyState(100)) or KeyState["left"]
        KeyState["right"] = (PAD[2] or PAD[4] or GetKeyState(102)) or KeyState["right"]
        KeyState["up"] = (PAD[3] or PAD[4] or GetKeyState(104)) or KeyState["up"]
        KeyState["down"] = (PAD[1] or PAD[2] or GetKeyState(98)) or KeyState["down"]
        if not GetKeyState(keys.shoot) and GetKeyState(KEY.CTRL) then
            KeyState["shoot"] = not KeyStatePre["shoot"]
        end
        KeyState.touch_x,KeyState.touch_y,KeyState.touch_unlimited=nil,nil,nil
        if AndroidInput then AndroidInput.readMovement(KeyState) end
        if SequenceResources and SequenceResources.continueInput then SequenceResources.continueInput(KeyState) end
        -- 记录当前帧的按键
        replayWriter:Record(KeyState)
    elseif rep.IsReplay() then
        -- 载入按键状态
        replayReader:Next(KeyState)
    end
end

function LoadSaveInputState(saved)
    for key in pairs(KeyState) do KeyState[key]=nil end
    for key in pairs(KeyStatePre) do KeyStatePre[key]=nil end
    for key,value in pairs(saved or {}) do KeyState[key]=value;KeyStatePre[key]=value end
    _G.KeyStatePre=KeyStatePre
end

---是否按下
function KeyIsDown(key)
    if RogueAffixes then return RogueAffixes.inputKey(key,KeyState[key]) end
    return KeyState[key]
end

---是否在当前帧按下
function KeyIsPressed(key)
    return KeyState[key] and (not KeyStatePre[key])
end

---将按键二进制码转换为字面值，用于设置界面
function KeyCodeToName()
    local key2name = {}
    --按键code（参见launch和微软文档）作为索引，名称为值
    for k, v in pairs(KEY) do
        key2name[v] = k
    end
    --似乎是按照keycode从0到255重新排列keyname
    for i = 0, 255 do
        key2name[i] = key2name[i] or '?'
    end
    return key2name
end

-- 拖动按触点增量缩放，停时不积攒目标；键盘和原作逻辑的时间倍率仍由各后端处理。
function TouchInputTimeScale(p)
    if PlayerRespawn and PlayerRespawn.locked(p) then return 0 end
    if p.time_stop or GetCurrentSuperPause and GetCurrentSuperPause()>0 then return 0 end
    local time=NativeTime
    local scale=time and time.owner and not time.owner.closed and time.scale or 1
    if scale<=.01 then return 0 end
    if scale<1 or (p.th08_move_time_scale or 1)<1 or (lstg.var.timeslow or 1)>1 then return 1/3 end
    return 1
end

-- 返回一帧拖动输入；通常追随目标，小心地滑由词条把输入转为惯性。
function TouchInputMovement(p,key,speed)
    if PlayerRespawn and PlayerRespawn.locked(p) then p._touch_movement_used=true;return 0,0 end
    if not key or type(key.touch_x)~='number' or type(key.touch_y)~='number' then return end
    p._touch_movement_used=true
    if TouchInputTimeScale(p)==0 then return 0,0 end
    local dx,dy=key.touch_x-p.x,key.touch_y-p.y
    local sliding=RogueAffixes and RogueAffixes.slippery
    if sliding then
        -- 目标以1/16单位记录，自机也按同一精度取基准，静止触点不能产生量化噪声加速度。
        dx,dy=key.touch_x-math.floor(p.x*16+.5)/16,key.touch_y-math.floor(p.y*16+.5)/16
    end
    local unlimited=key.touch_unlimited
    if unlimited==nil then unlimited=lstg.var and lstg.var.__touch_unlimited end
    -- 小心地滑的触屏输入也只提供当前档位的加速度，不能用拖动距离放大原作惯性上限。
    if unlimited and not sliding then return dx,dy end
    if sliding then speed=speed*RogueAffixes.playerRate end
    local distance=math.sqrt(dx*dx+dy*dy)
    -- 目标增量已在拖动输入处减半；同时限制追赶速度，避免大幅拖动仍以全速追赶。
    if RogueAffixes and RogueAffixes.barrier then speed=speed*RogueAffixes.playerBarrierRate(p) end
    if distance>speed and distance>0 then dx=dx*speed/distance;dy=dy*speed/distance end
    return dx,dy
end

-- 常规锁定仍可按移动端选项拖动；真正死亡后的等待/入场必须先完成，不能绕过输入锁。
function ApplyPendingTouchMovement(p)
    if PlayerRespawn and PlayerRespawn.locked(p) then p._touch_movement_used=true;return end
    if not lstg.var or not lstg.var.__touch_always or p._touch_movement_used then return end
    local key=p.key or KeyState
    local speed=p.slow==2 and p.llspeed or p.slow==1 and p.lspeed or p.hspeed
    local dx,dy=TouchInputMovement(p,key,speed or 4)
    if not dx then return end
    if RogueAffixes then dx,dy=RogueAffixes.playerMotion(p,dx,dy) end
    local w=lstg.world
    local x,y=p.x,p.y
    p.x=math.max(w.pl+8,math.min(w.pr-8,x+dx))
    p.y=math.max(w.pb+16,math.min(w.pt-32,y+dy))
    p.__move_dx,p.__move_dy=p.x-x,p.y-y
end
