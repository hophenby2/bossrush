-- 处理落以逻辑更新为单位，绘制帧不推进控制器。没有原作背景和计分特效的
-- 计数不作补偿。保留原机台的负载分项，便于以后逐项补入实测计数。
local floor=math.floor
local M={}
function M.futari(row,bullets,sprites,cancel,alpha,tasks)
    -- reco_normal 881694b4、kiniro_normal 8816b110。导出表中下标比字段编号多 1。
    local draw=row[8]+row[13]*bullets+row[12]*(alpha or 0)+row[16]*sprites+row[21]*(tasks or 0)
    local logic=row[2]*0x2010+row[5]*0x36c6
    local extra=0
    if draw>=row[9] or (draw>=row[10] and logic>=row[11]) then extra=1 end
    if logic>=23000 and draw>=18000 then extra=extra+1 end
    if cancel>1000 then extra=floor(cancel/120) end
    return 1+math.max(extra,floor(logic/row[1]))
end
-- dat12 10008d40 按 32 像素纹理块计费。原作以低分辨率分图尺寸计算。
function M.sprite(s,id,x)
    local r=s.art[id]
    if not r then return end
    local w,h=r[4]/2,r[5]/2
    local blocks=(1+floor((r[2]/2%32+w-1)/32))*(1+floor((r[3]/2%32+h-1)/32))
    local D,d=s.vm.D,s.vm.d
    d(0x6b42f0,D(0x6b42f0)+blocks)
    d(0x6b42f8,D(0x6b42f8)+1)
    d(0x6b4300,D(0x6b4300)+w*h)
    local pos=floor(x/65536)
    if pos-floor(w/2)>272 or pos+floor(w/2)<-32 or pos-floor(h/2)>352 or pos+floor(h/2)<-32 then
        d(0x6b4308,D(0x6b4308)+blocks)
    end
end
function M.step(s)
    local V=s.vm
    if V.pc then
        -- 100862c0 读取本面计数，根据模式、负载及特殊阶段决定等待帧数并清零。
        V.w(0x6b43f4,1)
        V.run(0x862c0)
        return math.max(1,V.W(0x6b43f4))
    end
    local c=V.cfg
    local count=c.ctx+16
    local row=c.weights[s.fight.stage*2+(s.fight.id<160 and 1 or 2)]
    local slow=M.futari(row,V.W(count),s.drawCount,V.W(count+0x48))
    V.w(count+0x48,0)
    return slow
end
return M
