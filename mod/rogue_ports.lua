-- 随机池读取正式注册的原作元数据，不从翻译后的卡名推断难度。
local M={sources={
    {level=35,code='TH37',title='幕华祭春雪'}, {level=36,code='TH38',title='雪莲华'},
    {level=37,code='TH39',title='幕华祭永夜'}, {level=38,code='TH40',title='夏夜祭'},
    {level=39,code='TH41',title='祈华梦'}, {level=40,code='TH42',title='Like Dreamer'},
    {level=41,code='TH43',title='栖霞园'},
    {level=42,code='TH44',title='地灵殿'}, {level=43,code='TH45',title='星莲船'},
    {level=44,code='TH46',title='天空璋'}, {level=45,code='TH47',title='封魔录'},
    {level=46,code='TH48',title='幻想乡'}, {level=47,code='TH49',title='怪绮谈'}, {level=48,code='TH50',title='秋霜玉'},
    {level=49,code='TH51',title='魔宝城'},
}}
local difficulties={[4]='lunatic',[5]='extra',[6]='phantasm'}
-- 原作可选机体完整低速输出的活跃TTK中位数；保留原HP域，见生成表及报告。
local calibration=dofile('mod/rogue_ttk_hp.lua')
M.damageUnits,M.bossDamageUnits=calibration.damageUnits,calibration.bossDamageUnits
-- 六作与正式练习共用同一满火力标定；随机受伤桥完成换算后，各作桥不再重复除倍率。
for index,game in ipairs({11,12,16,2,4,5})do
    local hp=dofile('mod/GAME/original/th'..string.format('%02d',game)..'_low_speed_hp.lua')
    M.damageUnits[41+index]=1/(type(hp.scale)=='table'and hp.scale.normal or hp.scale)
end
M.damageUnits[48]=dofile('mod/GAME/original/ssg/hp.lua').unit
M.damageUnits[49]=1
if dofile('mod/GAME/original/hsob/installed.lua') then
    M.sources[#M.sources+1]={level=50,code='TH52',title='真珠岛'}
    M.damageUnits[50]=1
end
if dofile('mod/GAME/original/sp/installed.lua') then
    M.sources[#M.sources+1]={level=51,code='TH53',title='潮圣书'}
    M.damageUnits[51]=1
end
local lenen=dofile('mod/GAME/ports/lenen/installed.lua')
for _,g in ipairs(lenen) do
    M.sources[#M.sources+1]={level=g.level,code=g.code,title=g.title}
    M.damageUnits[g.level]=1
end
function M.tags()
    local out={}
    local function add(code,id,difficulty,role,survival,chapter,lastword)
        if not difficulty then return end
        out[code]=out[code] or {}
        assert(not out[code][id],'新作随机卡池来源重复：'..code..':'..id)
        out[code][id]={difficulty=difficulty,kind=role=='road' and 'road' or 'boss',survival=survival,stage=tonumber(chapter),lastword=lastword==true}
    end
    for _,pair in ipairs({{'TH37',TH37},{'TH39',TH39}}) do
        local code,work=unpack(pair)
        if work then for _,chapter in ipairs(work.data.chapters) do
            local diff=difficulties[chapter.difficulty]
            for _,road in ipairs(chapter.roads) do add(code,road.id,diff,'road',false,chapter.stage) end
            for _,group in ipairs(chapter.bosses) do for _,meta in ipairs(group.cards) do
                add(code,meta.id,diff,group.role,nil,chapter.stage,code=='TH39' and meta.kind==2)
            end end
        end end
    end
    if TH38 then
        for id,entry in pairs(TH38.cards) do
            local source=entry.card.asl_source
            local key=source.key or ''
            add('TH38',id,key:match('^L/') and 'lunatic' or key:match('^EXA/') and 'extra',entry.card.phase_kind,nil,key:match('^L/stage(%d+)/'))
        end
    end
    local summer=_editor_class.TH40
    if summer then for _,meta in ipairs(summer.data.phases) do
        -- 本后端只导出了原作 L 与 EX；FSC 是对应难度的原生攻击，仍保留。
        add('TH40',meta.id,meta.chapter=='EX' and 'extra' or 'lunatic',meta.kind=='road' and 'road' or meta.role,meta.survival==true,meta.chapter)
    end end
    for _,unit in ipairs(_sc_pr_table[39] or {}) do
        local card=unit.sc_group[1].card
        local source=card.port_source
        if source and (source.stage==7 or source.class and source.class:match(':Lunatic$') or card.phase_kind=='road') then
            local c=source.card
            add('TH41',card.card_id,source.stage==7 and 'extra' or 'lunatic',card.phase_kind,
                c and c.t1==c.t3 or false,source.stage)
        end
    end
    for _,unit in ipairs(_sc_pr_table[40] or {}) do
        local card=unit.sc_group[1].card
        local source=card.port_source
        -- 原作 Nightmare=3；仅收单个攻击，排除重复的整场关底包装入口。
        if source and (source.phase or card.phase_kind=='road') then
            add('TH42',card.card_id,'lunatic',card.phase_kind,false)
        end
    end
    if TH43 then for _,row in ipairs(TH43.rows) do
        add('TH43',row.id,difficulties[row.difficulty],row.role,nil,row.chapter)
    end end
    for index,work in ipairs({TH44,TH45,TH46,TH47,TH48,TH49})do
        if work then for _,row in ipairs(work.validation_manifest.cases)do
            local chapter=row.chapter or(row.stage==6 and'EX'or tostring(row.stage+1))
            local extra=chapter=='EX'or row.rank==4 or index<=3 and row.difficulty==4
            add('TH'..(43+index),row.id,extra and'extra'or'lunatic',row.role or row.kind,
                row.survival==true,chapter)
        end end
    end
    for _,g in ipairs(lenen) do
        local work=_G[g.code]
        if work then for _,row in ipairs(work.validation_manifest.cases) do
            if (row.rank==3 or row.rank==4) and not row.extension then
                add(g.code,row.id,row.rank==4 and 'extra' or 'lunatic',row.role,row.survival,row.stage)
            end
        end end
    end
    if TH53 then for _,row in ipairs(TH53.validation_manifest.cases)do
        if row.rank==3 or row.rank==4 or row.rank==5 then
            add('TH53',row.id,row.rank>=4 and 'extra' or 'lunatic',row.role,row.survival,row.stage,row.lastword)
        end
    end end
    if TH52 then for _,row in ipairs(TH52.validation_manifest.cases)do
        if row.rank==3 or row.rank==4 then
            add('TH52',row.id,row.rank==4 and 'extra' or 'lunatic',row.role,row.survival,row.stage,row.lastword)
        end
    end end
    if TH51 then for _,row in ipairs(TH51.validation_manifest.cases)do
        if row.rank==3 then add('TH51',row.id,'lunatic',row.role,row.survival,row.chapter,row.source:find('spelllw',1,true)~=nil)end
    end end
    if TH50 then for _,row in ipairs(TH50.validation_manifest.cases)do
        if row.rank>=3 then add('TH50',row.id,row.rank==4 and'extra'or'lunatic',row.role,false,row.chapter)end
    end end
    return out
end
return M
