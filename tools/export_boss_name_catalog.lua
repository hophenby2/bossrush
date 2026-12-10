-- 在正式内容全部注册后导出预告名单。只读现有演员/入场数据，不创建Boss或推进攻击。
-- 用法：assert(loadfile('tools/export_boss_name_catalog.lua'))()(输出路径)
-- Windows：python tools/profile_windows_cases.py --case catalogue --out <独立目录> --export-boss-names mod/boss_name_catalog.lua
return function(output)
    local V=assert(OriginalStageVisual)
    local names=V.boss_names
    local function imageRole(fn,seen)
        if type(fn)~='function' or seen[fn] then return end
        seen[fn]=true
        for i=1,math.huge do
            local key,value=debug.getupvalue(fn,i)
            if not key then break end
            if key=='img' and names[value] then return value end
            if type(value)=='function' then
                local role=imageRole(value,seen)
                if role then return role end
            end
        end
    end
    local prism={[4447]=true,[4448]=true,[4476]=true}
    local function resolve(level,card,class)
        if card.phase_kind=='road' then return {} end
        if card.boss_names then return card.boss_names end
        local id=card.card_id
        if level==32 then
            if prism[card.source_card_id] then return {names.Lunasa,names.Merlin,names.Lyrica} end
            local cfg=_editor_class.TH34.th07_motion_source[id]
            local entry=cfg and V.th07_boss_entries[cfg.key]
            assert(entry,'妖妖梦卡片没有演员入口：'..id)
            return {assert(names[entry[1]])}
        elseif level==33 then
            local cfg=_editor_class.TH35.t10_boss_entry[id]
            local entry=cfg and V.th10_boss_entries[cfg.key]
            assert(entry,'风神录卡片没有演员入口：'..id)
            return {assert(names[entry[1]])}
        elseif level>=29 and level<=31 then
            local role=imageRole(class.init,{})
            assert(role,'原作卡片没有角色行走图入口：'..id)
            return {names[role]}
        elseif level==35 then
            return {assert(card.mhj_source.actor)}
        elseif level==38 then
            return {assert(card.th38_source.boss_name)}
        elseif level==40 then
            -- Like Dreamer的姓名是原作位图，左上角没有文本姓名，不补占位名字。
            return {}
        elseif level==41 then
            -- createFullCardBoss把同一份本地化姓名传给boss.Define/boss.init。
            return {assert(class.name)}
        elseif level>=42 and level<=47 then
            return {assert(class.name)}
        end
        error('卡片没有明确登记的Boss名单：'..level..'/'..id)
    end
    local catalog,levels={},{}
    local function append(out,seen,text)
        for name in text:gsub(' / ','\n'):gsub('&','\n'):gsub('、','\n'):gmatch('[^\r\n]+') do
            name=name:match('^%s*(.-)%s*$')
            if name~='' and not seen[name] then out[#out+1]=name;seen[name]=true end
        end
    end
    for level,units in pairs(_sc_pr_table) do if GameContent.levels[level] then
        local entries={};levels[#levels+1]=level;catalog[level]=entries
        for _,unit in ipairs(units) do
            local out,seen={},{}
            for _,part in ipairs(unit.sc_group) do
                for _,name in ipairs(resolve(level,part.card,part.boss)) do append(out,seen,name) end
            end
            local id=unit.sc_group[1].card.card_id
            assert(not entries[id],'卡片编号重复：'..id)
            entries[id]=out
        end
    end end
    table.sort(levels)
    local file=assert(io.open(output,'wb'))
    file:write('-- 每张卡的Boss预告名单；键为内部level及稳定card_id，空表表示不显示姓名。\n',
        '-- 来源：原作演员入场表、各作卡片元数据与原作HUD姓名；多Boss保持显示顺序。\n',
        '-- 由tools/export_boss_name_catalog.lua在正式内容注册后导出；增补卡片时同步更新。\nreturn {\n')
    local count=0
    for _,level in ipairs(levels) do
        local ids={};for id in pairs(catalog[level]) do ids[#ids+1]=id end;table.sort(ids)
        file:write('    [',level,']={\n')
        for _,id in ipairs(ids) do
            file:write('        [',id,']={')
            for i,name in ipairs(catalog[level][id]) do
                if i>1 then file:write(',') end
                file:write(('%q'):format(name))
            end
            file:write('},\n');count=count+1
        end
        file:write('    },\n')
    end
    file:write('}\n');file:close()
    return count
end
