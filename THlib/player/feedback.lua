-- 库存和状态提示独立命名并驻留全局池，避免切作品后音效失效。
local F={}
local sounds={
    bomb_ready={'Resources/UI/le04_effects/bomb_ready.wav',.65},
    bomb_seal={'Resources/UI/le04_effects/bomb_seal.wav',.65},
    auto_bomb={'Resources/ports/dreamer/res/likedreamer/se/Guard.wav',1.0},
}
function F.prepare()
    local pool=GetResourceStatus();SetResourceStatus('global')
    for key,spec in pairs(sounds) do
        local id='player_feedback_'..key
        if not CheckRes('snd',id) then LoadSound(id,spec[1]) end
    end
    SetResourceStatus(pool)
end
function F.play(key,x)
    if key=='bomb_lost' then PlaySound('invalid',.65,0,true);return end
    if key=='life' then PlaySound('extend',.65,0,true);return end
    local spec=assert(sounds[key],'未登记的自机提示音：'..key)
    F.prepare()
    PlaySound('player_feedback_'..key,spec[2],math.max(-1,math.min(1,(x or 0)/192)),true)
end
GameFeedback=F
return F
