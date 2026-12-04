-- 以下发射器在原脚本中用拉伸普通弹绘制光束/预警，不能仅凭a47把它们判成普通弹。
-- 名称对应本地原作同名txt；这里只标记词条显示类别，不改运动、判定或消弹规则。
local phases={
    ['L/stage5/boss2/6']={
        ['guang1.txt']=true,['guang2.txt']=true,
        ['yujing1.txt']=true,['yujing2.txt']=true,['yujing1_line.txt']=true,
    },
    ['L/stage5/boss2/8']={
        ['dam0.txt']=true,['dam1.txt']=true,
        ['line0.txt']=true,['line1.txt']=true,['line2.txt']=true,['line3.txt']=true,
        ['line_yujing0.txt']=true,['line_yujing1.txt']=true,['ball_yujing.txt']=true,
    },
}
return function(e)
    local rows=phases[e.c.key]
    return rows and rows[e.name] or false
end
