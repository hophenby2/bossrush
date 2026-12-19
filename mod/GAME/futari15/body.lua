-- 881edec0、881ed148：本体先积分，再更新部件缓动和延迟位置。
-- 880a5590、880a5238：发弹点从部件位置算出，无需依赖宿主是否实际绘图。
return function(M,T)
local U,dx,dy,trunc=M.unit,M.dx,M.dy,M.trunc
local floor,abs,max,min=math.floor,math.abs,math.max,math.min
local S={}
local function dist(x,y) return max(abs(x),abs(y))+floor(min(abs(x),abs(y))/2) end
local timings={[1]=8,[2]=4,[4]=2,[6]=0}
function S:move(y,speed,mode,radius)
    self.target=y*U
    self.radiusX,self.radiusY=radius*U,radius*U
    self.v,self.angle=speed,M.angle(120*U,self.target,self.x,self.y)
    self.period=assert(timings[mode])
    self.delay=self.period
    self.brake=floor(dist(self.x-120*U,self.y-self.target)/2)
    self.slow,self.idle,self.turning=false,false,nil
end
function S:drift(y,speed,rx,ry)
    self.idle,self.turning=true,nil
    self.v,self.target=speed,y*U
    self.radiusX,self.radiusY=rx*U,ry*U
end
local function move(s)
    if s.idle then
        if s.turning then
            s.angle=M.turn(s.turning,s.angle,8)
            if s.angle==s.turning then s.turning=nil end
        end
        local a
        if s.x<120*U-s.radiusX then a=120
        elseif s.x>120*U+s.radiusX then a=376
        elseif s.y>s.target+s.radiusY then a=248
        elseif s.y<s.target-s.radiusY then a=-8 end
        if a then s.turning=(a+M.random(s,16))%512 end
    end
    s.x,s.y=s.x+dx(s.angle)*s.v,s.y+dy(s.angle)*s.v
    if s.idle then return end
    local d=dist(s.x-120*U,s.y-s.target)
    if not s.slow then
        local a=M.angle(120*U,s.target,s.x,s.y)
        s.angle=M.turn(a,s.angle,4)
        if d>s.brake then
            s.delay=s.delay-1
            if s.delay<0 then
                s.delay=s.period
                if abs((a-s.angle+256)%512-256)<64 then s.v=s.v+1 end
            end
        end
        s.slow=d<=s.brake or d<=8*U
    end
    if s.slow then
        s.delay=s.delay-1
        if s.delay<0 then s.delay,s.v=s.period,s.v-1 end
    end
    if s.v<=0 or d<4*U then s:drift(s.target/U,3,s.radiusX/U,s.radiusY/U) end
end

local phase={256,148,220,210,218,294,302,292,328,256,260,268,296,304,294,302,294,302,258,266,292,328}
local xscale={0,0,0,-16,16,-16,16,0,0,0,-16,16,-14,14,68,-68,68,-68,16,-16,0,0}
local yscale={64,32,64,64,64,64,64,64,64,64,64,64,56,56,34,34,34,34,64,64,48,32}
local function sway(s)
    local x,y=s.ox,s.oy
    -- 每节保留五个延迟位置。25 仅为表中分隔不同延迟层的步长。
    for i=125,25,-25 do
        for j=1,23 do x[i+j],y[i+j]=x[i+j-25],y[i+j-25] end
    end
    for i,a in ipairs(phase) do
        a=a+6*s.t
        local vx=dx(a)*xscale[i]
        local vy=dy(a)*yscale[i]
        if i>=15 and i<=18 then vx=trunc(vx/3) end
        if i==19 or i==20 then vy=trunc(vy/3) end
        x[i],y[i]=x[i]+vx,y[i]+vy
    end
end
local function clamp(a,l,h) return min(h,max(l,a)) end
local function angleAt(s,x,y,l,h,old)
    return M.turn(clamp(s:aim(x,y),l,h),old,2)
end
local function aimHead(s)
    local i=(s.t-18)%19
    local tx,ty=s.hx[i],s.hy[i]-128*U
    local d=min(23,floor(dist(tx-s.ex,ty-s.ey)/U))
    local a=M.angle(tx,ty,s.ex,s.ey)
    local v=max(1,d*2)
    s.ex,s.ey=s.ex+dx(a)*v,s.ey+dy(a)*v
    local aim=clamp(s:aim(s.ex,s.ey),192,320)
    if abs(aim-s.look)>=5 then s.look=M.turn(aim,s.look,2) end
    s.head=16-floor((s.look-188)/8)
    local j=2*s.head
    s.eyeX=s.ex+(T.eye[j+1]-14)*U
    s.eyeY=s.ey+(T.eye[j+2]-8)*U+trunc(s.oy[2]/10)
    s.arm=angleAt(s,s.x-74*U+trunc(s.ox[56]/14),s.y-20*U+trunc(s.oy[56]/14),192,320,s.arm)
end
local ports={
    [0x274c]={-85,48,17},[0x2754]={85,48,18},
    [0x275c]={-72,-16,8},[0x2764]={74,-16,8},
    [0x276c]={2,-76,9},[0x2774]={-36,-40,8},[0x277c]={36,-40,8},
    [0x2784]={-62,28,15},[0x278c]={62,32,16},
    [0x27a4]={-58,-8,13},[0x27ac]={58,-8,14},
    [0x27cc]={-70,-88,106},[0x27d4]={70,-88,107},
}
function S:port(id)
    if id==0x27bc then return self.x,self.y-36*U+trunc(self.oy[22]/10)+trunc(self.oy[23]/10) end
    if id==0x27c4 then return self.eyeX,self.eyeY end
    local p=assert(ports[id])
    local x=self.x+p[1]*U+trunc(self.ox[p[3]]/10)
    local y=self.y+p[2]*U+trunc(self.oy[p[3]]/10)
    if self.bar==3 then
        if id==0x27cc then
            local vx=dx(self.arm)*512
            return x+vx+trunc(vx*2/3),y+40*U+dy(self.arm)*512
        elseif id==0x27d4 then y=y+16*U end
    end
    return x,y
end
function S:aim(x,y)
    if self.down then return 256 end
    return M.angle(self.px,self.py,x,y)
end
function S:initBody()
    self.ox,self.oy,self.hx,self.hy={},{},{},{}
    for i=0,148 do self.ox[i],self.oy[i]=0,0 end
    for i=0,18 do self.hx[i],self.hy[i]=self.x,self.y end
    self.look,self.arm,self.left,self.right,self.head=256,256,256,256,8
    self.ex,self.ey=self.x,self.y-56*U
    self.eyeX,self.eyeY=self.ex,self.ey
    self.jaw,self.jawStep,self.angle=0,0,0
    self.rider,self.poseStart=0,0
    self:drift(self.y/U,0,24,24)
end
-- 880aac98、880aac18。举手和放下分别有 8 张和 4 张图。
function S:raise()
    self.rider,self.poseStart=1,self.t
end
function S:lower()
    self.rider,self.poseStart,self.lowerAt=3,self.t,nil
end
function S:tickBody()
    if self.recoil and self.recoil>0 then
        self.x=self.x+dx(self.recoilAngle)*self.recoil
        self.y=self.y+dy(self.recoilAngle)*self.recoil
        self.recoil=self.recoil-2
    end
    if not self.stationary then move(self) end
    if self.lowerAt==self.t then self:lower() end
    if self.rider==1 and self.t-self.poseStart>=16 then
        self.rider,self.poseStart=2,self.t
    elseif self.rider==3 and self.t-self.poseStart>=8 then
        self.rider,self.poseStart=0,self.t
    end
    sway(self)
    local i=self.t%19
    self.hx[i],self.hy[i]=self.x,self.y
    if self.bar==3 then aimHead(self) end
    self.left=angleAt(self,self.x-34*U,self.y-40*U+trunc(self.oy[8]/10),256,320,self.left)
    self.right=angleAt(self,self.x+38*U,self.y-40*U+trunc(self.oy[8]/10),192,256,self.right)
    if self.jawStep~=0 and (self.t-self.jawStart)%2==0 then
        self.jaw=self.jaw+self.jawStep
        if self.jaw==15 or self.jaw==0 then self.jawStep=0 end
    end
end
return S
end
