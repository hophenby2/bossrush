-- 二面关底用普通弹绘制的预警线；编号对应patterns原始parentid/id，不影响攻击属性。
local warnings={
    ['2421']={['1:10']=true,['1:11']=true},
    ['2422']={['1:10']=true,['1:11']=true},
    ['243']={['2:2']=true,['2:21']=true},
    ['247']={['1:7']=true},
    ['248']={['0:2']=true,['0:7']=true,['1:0']=true,['1:1']=true,
        ['1:6']=true,['1:7']=true,['1:10']=true,['1:11']=true,['3:0']=true,['3:2']=true},
    ['249001']={['3:15']=true,['3:30']=true},
}
return function(pattern,e,p)
    if e.kind~='batch' then return false end
    -- 原图2BOSS-fw左上40×550为整根光柱，原作通过普通Batch发射。
    if p and p[16]=='2BOSS-fw' and p[1]==0 and p[2]==0 and p[3]==40 and p[4]==550 then return true end
    local rows=warnings[pattern.id]
    return rows and rows[e.parentid..':'..e.id] or false
end
