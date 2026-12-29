-- 关卡练习与符卡练习共用来源范围；显示序号与实际关卡level分开。
local P={stages={
    {code='TH31',level=29,title='永夜抄原作'},
    {code='TH32',level=30,title='红魔乡原作'},
    {code='TH33',level=31,title='文花帖原作'},
    {code='TH34',level=32,title='妖妖梦原作'},
    {code='TH35',level=33,title='风神录原作'},
    {code='TH37',level=35,title='幕华祭春雪篇'},
    {code='TH38',level=36,title='雪莲华'},
    {code='TH39',level=37,title='幕华祭永夜篇'},
    {code='TH40',level=38,title='夏夜祭原作'},
    {code='TH41',level=39,title='祈华梦原作'},
    {code='TH42',level=40,title='Like Dreamer'},
    {code='TH43',level=41,title='栖霞园原作'},
    {code='TH44',level=42,title='地灵殿原作'},
    {code='TH45',level=43,title='星莲船原作'},
    {code='TH46',level=44,title='天空璋原作'},
    {code='TH47',level=45,title='封魔录原作'},
    {code='TH48',level=46,title='幻想乡原作'},
    {code='TH49',level=47,title='怪绮谈原作'},
    {code='TH50',level=48,title='秋霜玉原作'},
    {code='TH51',level=49,title='魔宝城原作'},
}}
if dofile('mod/GAME/original/hsob/installed.lua') then P.stages[#P.stages+1]={code='TH52',level=50,title='真珠岛原作'} end
if dofile('mod/GAME/original/sp/installed.lua') then P.stages[#P.stages+1]={code='TH53',level=51,title='潮圣书原作'} end
for _,game in ipairs(dofile('mod/GAME/ports/lenen/installed.lua'))do
    P.stages[#P.stages+1]={code=game.code,level=game.level,title=game.title}
end
function P.allowed(level)
    for _,entry in ipairs(P.stages) do if entry.level==level then return true end end
    return false
end
function P.canStart(name,spell)
    if spell then
        local group=lstg.var.sc_group
        return name=='Spell Practice@Spell Practice' and type(group)=='table' and P.allowed(group[1])
    end
    for _,entry in ipairs(P.stages) do if name==entry.code..'@BossRush' then return true end end
    return false
end
function P.cards(level)
    local rows={}
    if OriginalStageFlow then rows=OriginalStageFlow.units(level)
    else for index,unit in ipairs(_sc_pr_table[level] or {}) do rows[#rows+1]={index=index,unit=unit} end end
    local out={}
    for _,row in ipairs(rows) do
        local card=row.unit.sc_group[1].card
        local motion=level==32 and _editor_class.TH34.th07_motion_source[card.card_id]
        -- 保留原注册索引；空过渡与妖妖梦Normal/Hard分支不作为独立练习候选。
        if not card.random_empty and not (motion and motion.difficulty and motion.difficulty~=3) then
            out[#out+1]=row
        end
    end
    return out
end
function P.chapters(level)
    local out,seen={},{}
    local catalog=OriginalSequence.catalog
    for _,route in ipairs(catalog.entries) do if route.level==level then
        for _,row in ipairs(OriginalStageFlow.units(level)) do
            local allowed=catalog.chapterAllowed(route,row.chapter,'reimu_player') or catalog.chapterAllowed(route,row.chapter,'marisa_player')
            if route.native=='thbdb' then allowed=allowed and row.difficulty==(route.difficulty=='extra' and 5 or 4) end
            if route.native=='lenen' then
                allowed=allowed and row.character==route.character and row.difficulty==route.rank and not row.extension
            end
            local key=(route.native=='lenen' and route.key or route.difficulty)..':'..row.chapter
            if allowed and not row.practiceOnly and not seen[key] then
                seen[key]=true
                local label=tonumber(row.chapter) and '第 '..row.chapter..' 面' or row.chapter
                out[#out+1]={key=route.key..':'..row.chapter,route=route.key,chapter=row.chapter,level=level,
                    title=route.title..' · '..label}
            end
        end
    end end
    return out
end
return P
