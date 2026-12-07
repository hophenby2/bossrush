-- 原作清场/计数只能看见原作对象，不能误删宿主的隐藏练习与顺序载体。
return function(list,owns,groups)
    return function(group)
        if not groups[group] then return list(group) end
        local iter,state,first=list(group)
        return function(_,last)
            local index,o=iter(state,last)
            while o and not owns(o) do index,o=iter(state,index) end
            return index,o
        end,state,first
    end
end
