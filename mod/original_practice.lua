-- 关卡练习与符卡练习共用来源范围；显示序号与实际关卡level分开。
local solo=dofile('mod/GAME/solo/catalog.lua')
local cave=dofile('mod/GAME/cave/catalog.lua')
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
    {code='stagetest',level=100,title='原创符卡试验场',stageName='stagetest@MathTest'},
    {code='solo',level=solo.level,title=solo.title,stageName=solo.stageName},
    cave.levels[102],cave.levels[103],cave.levels[104],
}}
-- 练习目录包含原创试验关；原作路线与随机卡池仍由各自目录控制。
function P.allowed(level)
    for _,entry in ipairs(P.stages) do if entry.level==level then return true end end
    return false
end
function P.canStart(name,spell)
    if spell then
        local group=lstg.var.sc_group
        return name=='Spell Practice@Spell Practice' and type(group)=='table' and P.allowed(group[1])
    end
    for _,entry in ipairs(P.stages) do if name==(entry.stageName or entry.code..'@BossRush') then return true end end
    return false
end
function P.cards(level)
    local rows={}
    if level==100 or level==solo.level or cave.levels[level] then
        for index,unit in ipairs(_sc_pr_table[level] or {}) do rows[#rows+1]={index=index,unit=unit} end
    elseif OriginalStageFlow then rows=OriginalStageFlow.units(level)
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
    if cave.levels[level] then
        local rows={}
        for _,f in ipairs(cave.levels[level].rows) do
            local old=level==102 and f.id==216
            rows[#rows+1]={key=old and 'futari15:5' or f.key,cave=f.key,title=f.title,level=level}
        end
        return rows
    end
    if level==solo.level then
        local rows={}
        for _,f in ipairs(solo.fights) do
            rows[#rows+1]={key='solo:'..f.key,solo=f.key,title=f.title,level=level}
        end
        return rows
    end
    if level==100 then return dofile('mod/GAME/stagetest_patterns.lua').chapters() end
    local out,seen={},{}
    local catalog=OriginalSequence.catalog
    for _,route in ipairs(catalog.entries) do if route.level==level then
        for _,row in ipairs(OriginalStageFlow.units(level)) do
            local allowed=catalog.chapterAllowed(route,row.chapter,'reimu_player') or catalog.chapterAllowed(route,row.chapter,'marisa_player')
            if route.native=='thbdb' then allowed=allowed and row.difficulty==(route.difficulty=='extra' and 5 or 4) end
            local key=route.difficulty..':'..row.chapter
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
