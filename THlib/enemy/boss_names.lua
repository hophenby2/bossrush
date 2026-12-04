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
        if list then for _,name in ipairs(list) do append(out,seen,name) end
        else append(out,seen,part.boss and part.boss.name) end
    end
    return out
end
function N.actor(b)
    if b.__death_names and b.is_exploding then return b.__death_names end
    local out,seen={},{}
    local bodies=actors(b)
    if not b.hide and not b.mhj3_hidden then append(out,seen,b.name) end
    for _,o in ipairs(bodies) do append(out,seen,o.name) end
    if #out==0 then append(out,seen,b.name) end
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
