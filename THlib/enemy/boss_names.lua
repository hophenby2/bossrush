-- Boss报幕与常驻姓名共用来源；隐藏流程主控不重复占一行。
local N={}
local actors=dofile('THlib/enemy/boss_actors.lua')
local theisNames=dofile('mod/GAME/ports/theis/boss_display_names.lua')
-- 多个显示入口和死亡回调都会载入本模块，固定名单只解析一次。
local catalog=package.loaded['mod.boss_name_catalog']
if not catalog then
    catalog=dofile('mod/boss_name_catalog.lua')
    package.loaded['mod.boss_name_catalog']=catalog
end
local function append(out,seen,text)
    if type(text)~='string' then return end
    text=text:gsub(' / ','\n'):gsub('&','\n'):gsub('、','\n')
    for name in text:gmatch('[^\r\n]+') do
        name=name:match('^%s*(.-)%s*$')
        if name~='' and not seen[name] then out[#out+1]=name;seen[name]=true end
    end
end
-- 返回只读来源；空表明确表示无姓名，不回退到宿主类名。
function N.card(level,card,id)
    if not card then return end
    local list=catalog[level] and catalog[level][id or card.card_id]
    if list==nil then list=card.boss_names end
    return list
end
function N.register(class,level,card,id)
    local list=N.card(level,card,id)
    if not list then return end
    local names,seen={},{}
    for _,name in ipairs(list) do append(names,seen,name) end
    local text=table.concat(names,'&')
    local entries=class.boss_names_by_card
    if not entries then entries={};class.boss_names_by_card=entries end
    entries[id]=text
    if text~='' then
        if class._boss_name_common and class._boss_name_common~=text then class._boss_name_multiple=true end
        class._boss_name_common=class._boss_name_common or text
    end
    -- 多角色共用的类是流程宿主，没有唯一姓名；每张卡仍各自保存明确绑定。
    class.name=class._boss_name_multiple and '' or class._boss_name_common or ''
end
function N.initial(class,cards,fallback)
    local entries=class.boss_names_by_card
    if not entries then return fallback end
    for _,card in ipairs(cards or {}) do
        local text=entries[card.card_id]
        if text~=nil then return text end
    end
    return class.name
end
function N.entry(entry)
    local out,seen={},{}
    local unit=_sc_pr_table and _sc_pr_table[entry.level] and _sc_pr_table[entry.level][entry.index]
    for _,part in ipairs(unit and unit.sc_group or {}) do
        local card=part.card
        local list=N.card(entry.level,card)
        -- 创建Boss之前直接读取卡片名单；空名单保持为空，不用注册类名补占位。
        if list then for _,name in ipairs(list) do append(out,seen,name) end end
    end
    return out
end
local function appendActor(out,seen,b,level)
    local theis=level==39 or b.theis_port_object
    -- 祈华梦的显示名保存在ui.name，双人组另有原作ui_names，不能从类名猜测。
    if b.ui_names and #b.ui_names>0 then
        for _,name in ipairs(b.ui_names) do append(out,seen,theis and theisNames.get(name) or name) end
    else
        if theis and b.ui then
            append(out,seen,theisNames.get(b.ui.name))
            return
        end
        local name=b.name
        if type(name)~='string' or not name:find('%S') then name=b.ui and b.ui.name end
        append(out,seen,name)
    end
end
function N.actor(b,level)
    -- 切场景可能先释放引擎对象、再绘制最后一帧；失效对象不能读取任何字段。
    if not b or not IsValid(b) then return {} end
    if b.__death_names and b.is_exploding then return b.__death_names end
    local out,seen={},{}
    local bodies=actors(b)
    if not b.hide and not b.mhj3_hidden then appendActor(out,seen,b,level) end
    for _,o in ipairs(bodies) do appendActor(out,seen,o,level) end
    return out
end
function N.append(out,seen,list)
    for _,name in ipairs(list) do append(out,seen,name) end
end
function N.header(index)
    local w=lstg.world
    local inset=AndroidPortrait and AndroidPortrait.enabled() and AndroidPortrait.TOP_INSET or 0
    return {x=w.scrl+7,y=w.scrt-2-inset-22*((index or 1)-1),size=1}
end
return N
