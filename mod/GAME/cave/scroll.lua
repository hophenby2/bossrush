-- dat12 101526b8 的五面索引。这里只取舞台上的敌机事件和卷轴指令，
-- 不生成道中杂兵。第 3 面的巨型虫体按卷轴格而非出生帧调度各组炮台。
local data={
    [176]={0x10a768,0x10a8a0,0x10a990,2},
    [136]={0x10b8f4,0x10c210,0x10c340,2},
    [192]={0x10c008,0x10c210,0x10c340,2},
    [144]={0x10d12c,0x10da50,0x10db40,3},
    [152]={0x10f028,0x10fc28,0x10ff68,2},
    [224]={0x10fc04,0x10fc28,0x10ff68,2},
    [128]={0x112d9c,0x114000,0x114170,3},
    [240]={0x113f78,0x114000,0x114170,3},
}
local tab={
    {0x104550,0x1048c0,0x104d38,0x105130},
    {0x1054a0,0x105550,0x105688},
    {0x105948,0x1059d0,0x105a58},
    {0x106e78,0x106f28,0x107060},
    {0x107110,0x1071f0,0x1072f8,0x107400},
}
local G,U=0x6affe8,65536
local function signed(a) if a>=32768 then return a-65536 end return a end
local function advance(s)
    local W,w=s.vm.W,s.vm.w
    local moving=false
    for i,l in ipairs(s.layers) do
        local pos=math.floor(l.y/(8*U))
        local q=l.ptr
        while W(q+8)>=0 and W(q)<=pos do
            local code=W(q+8)
            if code==6 then
                local p=G+0xf8+W(q+12)*8
                w(p,W(q+16)) w(p+4,-W(q+20))
            elseif code==0 then
                w(G+0xf8+(i-1)*8,0) w(G+0xfc+(i-1)*8,0)
            end
            q=q+44
        end
        l.ptr=q
        local k=i-1
        local vx,vy=W(G+0xf8+8*k),W(G+0xfc+8*k)
        l.y=l.y-vy
        l.x=l.x+vx
        w(G+0xd8+k*4,vx)
        w(G+0xb8+k*4,math.floor(l.y/(8*U)))
        w(G+0xc8+k*4,math.floor(l.x/(8*U)))
        if vy~=0 then moving=true end
    end
    return moving
end
local function start(s)
    local v,f=s.vm,s.fight
    local rec=data[f.id]
    if not rec then return v.run(v.cfg.spawn,f.id,120*U,320*U,0) end
    local p=rec[1]
    local W,H=v.W,v.H
    local id=math.floor(H(p+4)/256)
    local flags=math.floor(H(p+6)/4096)
    local block=rec[3]+H(rec[2]+H(p+6)%4096*2)
    local x=signed(H(block+2))*1024+(math.floor(H(p+10)/64)-40)*U
    local y=signed(H(block))*1024+math.floor(H(p+8)/64)*U
    s.layers={}
    for i,q in ipairs(tab[f.stage+1]) do s.layers[i]={ptr=q,y=0,x=0} end
    local row=rec[4]
    for _=1,65536 do
        if not advance(s) or W(G+0xb8+(row-1)*4)>=W(p) then break end
    end
    local a=v.run(v.cfg.spawn,id,x,y,0)
    v.w(a+0x60,flags>=4 and 3 or flags>=2 and 2 or flags)
    v.w(a+0x38,0x10000000+block+4)
    v.w(a+0x6c,W(p))
    return a
end
return {start=start,advance=advance}
