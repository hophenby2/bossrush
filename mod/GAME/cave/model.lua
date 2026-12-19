-- 每次练习创建独立的原作工作区。构造器、任务表、发射队列和子弹更新共享随机状态。
local create=dofile('mod/GAME/cave/logic.lua')
local slow=dofile('mod/GAME/cave/slow.lua')
local scroll=dofile('mod/GAME/cave/scroll.lua')
local M={unit=65536,scale=448/320}
local U=M.unit
local floor,mask=math.floor,require('bit').band
local event=0xd80000
local function offset(p) return mask(p,0xffffff) end
function M.project(x,y) return (floor(x/U)-120)*M.scale,(floor(y/U)-160)*M.scale end
function M.input(x,y) return floor((x/M.scale+120)*U),floor((y/M.scale+160)*U) end
local function hooks(s)
    local v=s.vm
    local c,pc,host,W,w=v.cfg,v.pc,v.host,v.W,v.w
    -- 外围的成绩、音效、背景、计分道具接口不进入练习场。记录调用来源供核对。
    for _,address in ipairs(c.external) do
        host[address]=host[address] or function()
            s.external[address]=(s.external[address] or 0)+1
            return 0
        end
    end
    for i=pc and 0 or 30,pc and 223 or 291 do
        local ptr=offset(W(c.shots+i*4))
        if ptr~=0 then v.shotFunctions[ptr]=true end
    end
    local work=0x880000
    host[c.alloc]=function(a,n,fn)
        local p=work
        work=work+floor((n+63)/64)*64
        assert(work<0xc00000 and n>=0,'Boss 工作区不足')
        w(a+(pc and 0x998 or 0x900),p)
        if not pc then w(a+0x90c,n) w(a+0x910,fn) end
        s.works[a]={addr=p,size=n,actor=a}
        return 1
    end
    host[c.draw]=function(id,x,y,z)
        if pc then slow.sprite(s,id,x) end
        s.drawCount=s.drawCount+1
        local p=0xe00000+s.drawCount*0x60
        assert(p<0xf00000,'单帧绘制队列溢出')
        w(p,0) w(p+0x30,0x808080)
        local row={id=id,x=x,y=y,z=z,ptr=p,order=s.drawCount}
        if v.bullet then
            s.visual[v.bullet]=row
        else s.body[#s.body+1]=row end
        return p
    end
    if pc then
        -- dat12 在更新任务时登记本帧参与碰撞的框，按数组顺序清除命中记录。
        host[0x103f0]=function(p,n)
            for i=0,n-1 do
                local q=p+i*0x50
                s.registered[#s.registered+1]=q
                v.h(q+6,0)
            end
        end
        -- dat12 的显示服务分别接收翻转、调色和混合模式。
        host[0x102110]=function(p,flip)
            if p~=0 then w(p,require('bit').bor(mask(W(p),0xf3ffffff),mask(flip,3)*0x4000000)) end
        end
        host[0x102170]=function(p,rgb) if p~=0 then w(p+0x30,rgb) end end
        host[0x1021a0]=function(p,mode,kind,alpha)
            if p~=0 then w(p,mask(W(p),0xc000000)+0x2000000+mask(mode,3)*0x100000+
                mask(kind,15)*0x10000+mask(alpha,255)*256) end
        end
        host[0x102d2c]=host[0x101ce0]
        host[0x101d00]=function() return v.r[0] end
        -- 显示、音效服务表与脚本任务的空指针分开处理。
        w(0x6c2aac,0xdb0000)
        for i=0,0x500,4 do w(0xdb0000+i,0xdb1000+i) host[0xdb1000+i]=function() return 0 end end
        host[0x101c50]=function(n)
            assert(n==0x6601c,'弹池长度不匹配')
            return 0x810000
        end
        host[0x50f30]=function(_,fn,a)
            if offset(fn)==0x11370 then w(a+12,s.player) w(a+16,1)
            elseif offset(fn)==0x7110 then w(a+0x2c,s.player) w(a+0x30,1) end
            return 1
        end
        host[0x102c80]=function() return v.envTrunc() end
        return
    end
    local box=0xc00000
    host[c.box]=function(n,kind)
        local a=box
        -- 敌弹判定随原版弹池槽位复用，不能放入 Boss 的受弹部位列表。
        local slot=s.pool and (v.r[31]-s.pool)/0x94
        if kind==20 and n==1 and slot and slot>=0 and slot<2000 then
            a=0xd20000+slot*0xa0
            w(a+8,0)
        else
            s.boxes[#s.boxes+1]=a
            box=a+0x30+n*0x64
        end
        assert(n>=0 and box<event,'判定框池溢出')
        w(a+12,1) w(a+16,kind) w(a+20,n)
        if n>0 then w(a+28,a+0x30) end
        for j=0,n-1 do
            local p=a+0x30+j*0x64
            w(p,j<n-1 and p+0x64 or 0)
            w(p+4,j>0 and p-0x64 or 0)
            w(p+8,1) w(p+12,1) w(p+16,1)
        end
        return a
    end
    host[c.players]=function(_,fn,a)
        if offset(fn)==(s.black and 0x94c20 or 0x94c48) then w(a+16,s.player) w(a+20,1) end
        return 1
    end
    local numbers=dofile('mod/GAME/futari15/model.lua').math
    host[c.aim]=function(a,x,y)
        w(a+16,s.player) w(a+20,1)
        return numbers.angle(s.px,s.py,x,y)
    end
end
local function player(s,x,y)
    local w=s.vm.w
    s.px,s.py=x,y
    local a=s.player+(s.vm.pc and 0x48 or 0x40)
    w(a,x) w(a+4,y)
end
function M.new(f,seed)
    local v=create(f.ver)
    local c,w=v.cfg,v.w
    local pc,black=v.pc,f.ver=='black'
    local s={fight=f,vm=v,black=black,t=0,shots={},visual={},body={},boxes={},works={},
        registered={},external={},drawCount=0,targets={},pending={},cancel={},rate=1}
    hooks(s)
    local G=pc and 0x6affe8 or 0x800000
    s.player=G+(pc and 0x458 or black and 0x6a4 or 0x5a8)
    player(s,120*U,40*U)
    w(c.ctx,G) w(c.seed,seed)
    w(G+(pc and 0x74 or 0x54),2)
    w(G+(pc and 0x78 or 0x58),f.stage)
    if pc then
        w(0x6affc8,G)
        w(G+0x68,4) w(G+0x12c,1)
        w(0x6affc0,0xb) w(0x6b43c4,f.stage+1)
        s.art=dofile('mod/GAME/cave/steam/art.lua')
    else w(black and 0x4cc13c or 0x4d6884,1) end
    v.run(c.init,G)
    s.pool=v.W(c.pool)
    s.first=pc and 0x101accb8 or black and 0x88515988 or 0x8851fb70
    s.first=require('bit').tobit(s.first)
    s.main=s.first
    s.stride=pc and 0x9ac or 0x920
    if pc then scroll.start(s) else v.run(c.spawn,f.id,120*U,320*U,0) end
    return s
end
local function pcTargets(s,k)
    local v=s.vm
    local W,H=v.W,v.H
    local out={}
    for _,p in ipairs(s.registered) do
        if H(p)~=0 and W(p+40)~=0 and W(p+8)>0 then
            local r,l,t,b=W(p+20),W(p+24),W(p+28),W(p+32)
            if r+l>0 and t+b>0 then
                out[#out+1]={x=W(p+12)+(r-l)/2,y=W(p+16)+(t-b)/2,a=(r+l)/2/U,b=(t+b)/2/U,
                    fn=W(p+40),context=W(p+44),addr=p,hp=W(p+8)}
            end
        end
    end
    s.targets=out
end
local function xboxTargets(s)
    local W=s.vm.W
    local out={}
    for _,a in ipairs(s.boxes) do
        local actor,fn=W(a+36),W(a+32)
        if actor~=0 and fn~=0 and W(actor)~=0 and W(a+8)~=0 and W(a+12)~=0 then
            local p=W(a+28)
            for i=1,W(a+20) do
                if p==0 then break end
                local pos=W(p+60)
                if pos~=0 and W(p+8)~=0 and W(p+12)~=0 then
                    local r,l,t,b=W(p+32),W(p+36),W(p+40),W(p+44)
                    if r+l>0 and t+b>0 then
                        out[#out+1]={x=W(pos)+W(p+52)+(r-l)*U/2,y=W(pos+4)+W(p+56)+(t-b)*U/2,
                            a=(r+l)/2,b=(t+b)/2,fn=fn,context=actor,addr=p+24,owner=a}
                    end
                end
                p=W(p)
            end
        end
    end
    s.targets=out
end
-- 命中回调实际扣除的总耐久及紧随其后的上限，偏移相对各自 Boss 工作区。
local healthOffset={
    [128]=0xebc,[136]=0x2288,[140]=0x1d08,[144]=0x1ad0,[152]=0x395c,
    [160]=0x2030,[176]=0x8668,[192]=0x3b94,[208]=0x3bc4,[216]=0x266c,[243]=0x500,[248]=0x508,
}
local function health(s)
    local v=s.vm
    if v.pc then
        -- 第三面巨虫是独立部件，不能把单个炮台的耐久当作整战血量。
        if s.fight.id==144 then return end
        local main=s.works[s.main]
        for _,q in ipairs(s.targets) do
            if main and main.addr==q.context then
                s.health=q.hp
                s.capacity=math.max(s.capacity or 0,s.health)
                return
            end
        end
        s.health=nil
    else
        local work=s.works[s.main]
        if not work then return end
        local p=work.addr+healthOffset[s.fight.id]
        s.health,s.capacity=v.W(p),v.W(p+4)
    end
end
function M.damage(s,q,amount)
    if not q or amount<=0 then return end
    s.pending[#s.pending+1]={target=q,damage=amount}
end
local function damage(s)
    local v=s.vm
    for _,hit in ipairs(s.pending) do
        local q=hit.target
        if v.pc then
            v.h(q.addr+2,require('bit').bor(v.H(q.addr+2),1))
            v.w(event+8,hit.damage)
            v.run(q.fn,event,q.addr,q.context)
        else
            v.w(event+4,hit.damage) v.w(event+8,0)
            v.run(q.fn,event,q.addr,q.context)
        end
    end
    s.pending={}
end
local function updateActor(s,a)
    local v=s.vm
    local c,W,w,run=v.cfg,v.W,v.w,v.run
    local pc=v.pc
    local flag,update=pc and 20 or 24,pc and 68 or 64
    w(a+(pc and 12 or 16),s.player)
    w(a+(pc and 16 or 20),1)
    if W(a+flag)==0 then
        run(W(a+update),a)
        w(a+flag,1)
    else
        if pc and W(a+72)~=0 then
            v.r[6]=a
            if run(0x12020)==0 then return end
        end
        local m=W(a+(pc and 0x990 or 0x8f8))
        if m~=0 then run(c.sched,a,m) end
        if W(a+update)~=0 then run(W(a+update),a) end
        if not pc and W(a+0x70)==0 then
            if W(a+72)~=0 then run(W(a+72),a) end
            if W(a+68)~=0 then run(W(a+68),a) end
        end
    end
    if pc then run(c.post,a) run(c.post2,a)
    elseif W(a+0x708)~=0 then run(c.post,a) end
    if not pc and W(a+0x70)~=0 then
        if W(a+84)~=0 then run(W(a+84),a) end
        w(a,0)
    end
end
local function bullets(s)
    local v=s.vm
    local pc,W=v.pc,v.W
    for p in pairs(s.cancel) do
        if s.shots[p] then
            if pc then v.h(p+0x76,1) else v.run(v.cfg.cancel,s.pool,p) end
        end
    end
    s.cancel={}
    v.run(v.cfg.step)
    local p=W(s.pool+(pc and 0x66004 or 0x48440))
    local n=0
    while p~=0 do
        n=n+1
        assert(n<4097,'子弹链表循环')
        local b=s.shots[p] or {ptr=p}
        b.x,b.y=W(p+(pc and 16 or 20)),W(p+(pc and 20 or 24))
        b.kind=pc and v.H(p+10) or v.B(p+9)
        b.state=pc and v.H(p+8) or v.B(p+8)
        b.sprite,b.tick=s.visual[p],s.t
        b.active=b.state==2 and (pc or (b.kind~=135 and b.kind~=136))
        s.shots[p]=b
        p=W(p)
    end
    s.count=n
    for k,b in pairs(s.shots) do
        if b.tick~=s.t then b.dead=true s.shots[k]=nil end
    end
end
local function drawOrder(a,b)
    if a.shadow~=b.shadow then return a.shadow end
    if a.z==b.z then return a.order<b.order end
    return a.z>b.z
end
function M.step(s,x,y)
    local v=s.vm
    s.t=s.t+1
    s.visual,s.body,s.drawCount={},{},0
    player(s,x,y)
    if not v.pc then v.w(s.black and 0x4cbff4 or 0x4d673c,s.t) end
    if s.layers and s.t>1 then scroll.advance(s) end
    damage(s)
    s.registered={}
    -- dat12 另有一条用于可消弹部件的登记队列，按原作同样逐帧归零。
    if v.pc then v.w(0x1734ac,0) end
    for i=0,127 do
        local a=s.first+i*s.stride
        if v.W(a)~=0 then updateActor(s,a) end
    end
    if v.pc then pcTargets(s) else xboxTargets(s) end
    health(s)
    for _,r in ipairs(s.body) do
        r.shadow=mask(v.W(r.ptr),0x23f0000)==0x2060000
    end
    table.sort(s.body,drawOrder)
    bullets(s)
    s.rate=slow.step(s)
    -- 第二面由演出对象 195 放出关底 192，演出对象会先行退出。
    if v.pc and s.fight.id==192 and v.W(s.main+4)~=192 then
        for i=0,127 do
            local a=s.first+i*s.stride
            if v.W(a)~=0 and v.W(a+4)==192 then s.main=a break end
        end
    end
    -- 关底击破演出结束会写入过关标志，原版舞台切换时才销毁主对象。
    s.done=v.W(s.main)==0 or (not v.pc and s.fight.id>=160 and v.B(s.black and 0x346356 or 0x353036)~=0)
end
return M
