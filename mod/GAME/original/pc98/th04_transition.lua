-- TH04 port64/stage_transition.cpp，N0zoM1z0 MIT：阻塞对话边界与原帧号转场。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local T={}
function T.overlay(s)
    local out={};local function fill(attribute)
        for row=1,23 do for left=4,51 do out[#out+1]={kind=0,left=left,row=row,value=32,attribute=attribute}end end
    end
    local function fade()
        if s.time%8~=0 or s.time==0 then return end
        for row=1,23 do for left=4,50,2 do out[#out+1]={kind=1,left=left,row=row,value=(64-math.floor(s.time/8))%256,attribute=1}end end
    end
    if s.callback==1 then if s.time>=72 then fill(0xe1);s.callback=3 else fade();s.time=(s.time+1)%256 end
    elseif s.callback==2 then if s.time==0 then fill(5);s.callback=0 else s.time=(s.time-1)%256;fade()end end
    return out
end
function T.departure()return{frame=0,graze=0,stage_graze=0,stage=0,stage_ascii=48,quit=0,palette_tone=100,palette_changed=0,homing_x=0,homing_y=0,blocked=false}end
function T.update(s,overlay,suspend,sink,mode)
    local function emit(kind,value)if sink then sink(kind,value or 0)end end
    if mode=='extra'and s.blocked then
        if suspend then return false end;s.blocked=false;emit(6);s.frame=V.wrap(s.frame+1);return false
    end
    if mode~='final'and mode~='extra'and s.blocked then
        if suspend then return end;s.blocked=false;emit(2)
    else
        s.palette_tone,s.palette_changed=60,1;emit(0,60)
        if s.frame==0 then
            s.graze=(s.graze+s.stage_graze)%65536
            if mode=='final'then emit(6)
            else emit(1);if suspend then s.blocked=true;return false end
                if mode=='extra'then emit(6);s.frame=1;return false else emit(2)end
            end
        elseif s.frame==416 then
            if mode=='final'then emit(7);return true elseif mode=='extra'then emit(8);return true
            else overlay.callback=2;emit(3,10)end
        elseif s.frame==488 and mode~='final'and mode~='extra'then
            s.stage,s.stage_ascii,s.quit=(s.stage+1)%256,(s.stage_ascii+1)%256,2;emit(4);emit(5,1)
        end
    end
    s.frame=V.wrap(s.frame+1);s.homing_x,s.homing_y=-15984,-15984;return false
end
return T
