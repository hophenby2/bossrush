-- ECL337固定创建mode1；ScreenEffectUpdate1先推进计时，再消费两个原始U32。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local M={}
function M.new(scene,duration,initial,final)
    scene.screen_effects[#scene.screen_effects+1]={duration=duration,initial=initial,final=final,time=0,fraction=0}
end
function M.update(scene,scale)
    local list=scene.screen_effects
    scene.camera_shake={0,0}
    for n=#list,1,-1 do
        local effect=list[n]
        effect.fraction=f(effect.fraction+(scale>f(.99)and scale<f(1.01)and 1 or scale))
        effect.time=effect.fraction<0 and math.ceil(effect.fraction)or math.floor(effect.fraction)
        if effect.time>=effect.duration then
            table.remove(list,n)
        else
            local amplitude=f((effect.final-effect.initial)*effect.fraction)
            amplitude=f(amplitude/effect.duration);amplitude=f(amplitude+effect.initial)
            local x,y=scene.text_random:U32()%3,scene.text_random:U32()%3
            scene.camera_shake={x==0 and 0 or x==1 and amplitude or-amplitude,y==0 and 0 or y==1 and amplitude or-amplitude}
        end
    end
end
return M
