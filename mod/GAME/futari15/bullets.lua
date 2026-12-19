-- 8815c948 / 8815d770 为队列与两层扇形，8815d0d0 创建单弹。
-- 控制器给的是相对速度。8815cb78 的 Ultra 基准为 56，最低速度为 2。
return function(M)
local U,dx,dy=M.unit,M.dx,M.dy
local B={}
local function append(s,k,x,y,v,a,z,acc,delay,interval,color,split)
    local q=s.queue
    q[#q+1]={kind=k,x=x,y=y,v=math.max(v+56,2),a=a%512,z=z or 0,
        acc=acc,delay=delay,interval=interval,color=color,split=split,age=0}
end
local function enqueue(s,...)
    if s.commands>=500 then return end
    s.commands=s.commands+1
    append(s,...)
end
local function offset(n,d)
    return -math.floor((n-1)/2)*d-(n%2==0 and math.floor(d/2) or 0)
end
function B.fire(s,k,x,y,v,a,n,d,z,n2,d2,rows,dv,color,split)
    if s.commands>=500 then return end
    n,d,n2,d2,rows,dv=n or 1,d or 0,n2 or 1,d2 or 0,rows or 1,dv or 0
    a=a+offset(n,d)+offset(n2,d2)
    -- 一个扇形只占一项发射命令，展开后的单弹另受弹池容量限制。
    s.commands=s.commands+1
    for j=0,n2-1 do
        for i=0,n-1 do
            for r=0,rows-1 do
                append(s,k,x,y,v+r*dv,a+j*d2+i*d,z,nil,nil,nil,color,split)
            end
        end
    end
end

local function init(s,b)
    local k,a=b.kind,b.a
    -- 弹型初始化先做一次沿发射方向的 4 像素偏移，这一帧只显示发射光。
    b.x,b.y=b.x+dx(a)*64,b.y+dy(a)*64
    if k~=135 and k~=136 then
        b.flash=s.flash
        s.flash=(s.flash+1)%4
    end
    if k==137 then
        b.phi=M.random(s,512)
        b.spin=M.random(s,2)==0 and 16 or -16
    elseif k==138 then b.left=80
    elseif k==139 then b.left=500
    elseif k==26 then
        b.color=s.cycle
        s.cycle=(s.cycle+1)%8
    elseif k==135 then b.z=b.z-3
    elseif k==136 then b.z=b.z+1
    end
end
local function advance(s,b)
    local k,a=b.kind,b.a
    local t=b.age+1
    b.age=t
    if b.acc then
        b.delay=b.delay-1
        if b.delay<=0 then
            b.v=b.v+b.acc
            b.delay=b.interval
        end
    end
    b.x,b.y=b.x+dx(a)*b.v,b.y+dy(a)*b.v
    local x,y=b.x,b.y
    if k==139 or k==138 then
        -- 88157128、88157460。子弹入下一帧的队列，母弹继续运动。
        if y<=8*U then b.left=0 end
        if b.left>0 and t%2==1 then
            if k==139 then
                local i=500-b.left
                for sign=-1,1,2 do
                    enqueue(s,45,x,y,-40,a+sign*(64+i*16),0,1,48+i*3,4)
                end
            else
                local i=80-b.left
                enqueue(s,26,x,y,-56,a+(b.left%2==1 and 96 or -96),0,1,112-i*4,3)
            end
            b.left=b.left-1
        end
    elseif k==137 and b.split then
        -- 88156b30 只在倒数为零的那一轮开启三向发射。
        for j=0,2 do
            local phi=(b.phi+170*j)%512
            local back=phi>=128 and phi<=384
            enqueue(s,back and 136 or 135,x,y,-56,a+phi,back and 2 or -1,2,16,0)
        end
        b.phi=(b.phi+b.spin)%512
    elseif k==135 or k==136 then
        if t==33 then enqueue(s,17,x,y,-56,a+256,k==135 and -2 or 1,1,16,7) end
        if t==35 then b.dead=true end
    end
end
function B.step(s)
    local live,q=s.live,s.queue
    s.queue,s.commands={},0
    local n=0
    for _,b in ipairs(live) do
        if not b.dead then n=n+1;live[n]=b end
    end
    for i=#live,n+1,-1 do live[i]=nil end
    local old=n
    for i=1,math.min(#q,2000-n) do
        local b=q[i]
        init(s,b)
        n=n+1
        live[n]=b
    end
    for i=1,n do
        local b=live[i]
        if i<=old then advance(s,b) end
        -- 8815dcb4 检查的是中心点，包含四条边。
        if b.x<0 or b.x>240*U or b.y<0 or b.y>320*U then b.dead=true end
        if i>old and not b.dead then s.spawn(b) end
    end
end
return B
end
