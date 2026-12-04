-- Boss报幕与常驻姓名共用来源；隐藏流程主控不重复占一行。
local N={}
local actors=dofile('THlib/enemy/boss_actors.lua')
local function append(out,seen,text)
    if type(text)~='string' then return end
    text=text:gsub(' / ','\n'):gsub('&','\n'):gsub('、','\n')
    for name in text:gmatch('[^\r\n]+') do
        name=name:match('^%s*(.-)%s*$')
        if name~='' and not seen[name] then out[#out+1]=name;seen[name]=true end
    end
end
function N.entry(entry)
    local out,seen={},{}
    local unit=_sc_pr_table and _sc_pr_table[entry.level] and _sc_pr_table[entry.level][entry.index]
    for _,part in ipairs(unit and unit.sc_group or {}) do
        local list=part.card and part.card.boss_names
        -- 预告只使用明确登记的显示名单；注册类名可能在原作入场后换成另一位角色。
        if list then for _,name in ipairs(list) do append(out,seen,name) end end
    end
    return out
end
local function appendActor(out,seen,b)
    -- 祈华梦的显示名保存在ui.name，双人组另有原作ui_names，不能从类名猜测。
    if b.ui_names and #b.ui_names>0 then
        for _,name in ipairs(b.ui_names) do append(out,seen,name) end
    else
        local name=b.name
        if type(name)~='string' or not name:find('%S') then name=b.ui and b.ui.name end
        append(out,seen,name)
    end
end
function N.actor(b)
    if b.__death_names and b.is_exploding then return b.__death_names end
    local out,seen={},{}
    local bodies=actors(b)
    if not b.hide and not b.mhj3_hidden then appendActor(out,seen,b) end
    for _,o in ipairs(bodies) do appendActor(out,seen,o) end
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
