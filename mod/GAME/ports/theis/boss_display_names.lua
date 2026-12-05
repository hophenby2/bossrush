-- boss_index.lua的内部键映射到左上角实际姓名贴图；不能用键名或注释别名代替显示姓名。
-- 原图：Resources/ports/theis/res/ui/ui_item_16_9_2.png，y=1520，每列64×346。
local names={
    Unknown='？？？',Kaguya='蓬莱山辉夜',Keine='上白泽慧音',Mokou='藤原妹红',
    Emitsu='神光月绘光',Egg='大型妖精',Reimu='博丽灵梦',Yukari='八云紫',
    Marisa='雾雨魔理沙',Yuyuko='西行寺幽幽子',Hisoka='虚城妃奏华',
    Jinguuji='神宫寺祈',Oukain='樱华院静',Iwabuchi='岩渊永',['Lily White']='莉莉白',
}
local M={names=names}
function M.get(key)
    if not key or key=='' then return '' end
    -- 与原作GetImageByName一致：未登记的非空键使用Unknown姓名图。
    return names[key] or names.Unknown
end
function M.list(keys)
    local out={}
    for _,key in ipairs(keys) do out[#out+1]=M.get(key) end
    return out
end
return M
