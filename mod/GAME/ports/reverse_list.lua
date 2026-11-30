-- 原列表按尾到头更新；相邻的失效项之间没有回调，可一次搬移它们后面的尾部。
-- valid须为纯有效性检查。每次update看到的列表及本轮新生对象的推进时机保持不变。
return function(valid,update)
    return function(list)
        local i=#list
        while i>0 do
            if valid(list[i]) then
                update(list[i]);i=i-1
            else
                local last=i
                repeat i=i-1 until i==0 or valid(list[i])
                local count=last-i
                local size=#list
                for read=last+1,size do list[read-count]=list[read] end
                for tail=size-count+1,size do list[tail]=nil end
            end
        end
    end
end
