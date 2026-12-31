-- Enable only local imports with both matching runtime code and a catalogue.
local games={
    {game=1,level=52,code='TH54',title='连缘无现里',routes={'藪雨','玄鳥','雀巳'}},
    {game=2,level=53,code='TH55',title='连缘蛇丛剑',routes={'藪雨','玄鳥','黒巫鳥','雀巳'}},
    {game=3,level=54,code='TH56',title='连缘灵烈传',routes={'藪雨＆玄鳥','八尾呂智＆宿禰','黒巫鳥＆蛇穴丸','雀巳'}},
}
local installed={}
local api
for _,g in ipairs(games) do
    g.path=('Resources/LenEn/Le%02d/catalog.lua'):format(g.game)
    g.rewards=('Resources/LenEn/Le%02d/rewards.lua'):format(g.game)
    if FileExist and FileExist(g.path) and FileExist(g.rewards)
        and FileExist(('Resources/LenEn/Le%02d/media/ready.lua'):format(g.game)) then
        api=api or dofile('mod/GAME/ports/lenen/api.lua')
        if api.available(g.game) then
            g.ranks={'Easy','Normal','Hard','Unreal','Extra 1','Extra 2','Extra 3'}
            installed[#installed+1]=g
        end
    end
end
return installed
