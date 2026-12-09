-- TH04 道中脚本执行器。来源：N0zoM1z0/th04 port64/enemy_system.cpp、motion.cpp。
-- 以原作1/16像素和字节角运行；宿主绘制/碰撞在桥接层转换，不能在此改时间或坐标。
local V={}
local tables=dofile('mod/GAME/original/4/motion_tables.lua')
local function wrap(n) return (n+32768)%65536-32768 end
local function trunc(n) return n<0 and math.ceil(n) or math.floor(n) end
V.wrap=wrap
local function sine(a)
    a=a%256
    local q,p=math.floor(a/64),a%64
    local n=tables.sine_quarter[(q%2==1 and 64-p or p)+1]
    return q>=2 and -n or n
end
function V.polar(angle,length)
    return wrap(math.floor(sine(angle+64)*length/256)),wrap(math.floor(sine(angle)*length/256))
end
function V.angle(x,y,tx,ty)
    x,y=wrap(tx-x),wrap(ty-y)
    local ax,ay=math.abs(x),math.abs(y)
    if ax==0 and ay==0 then return 0 end
    local a
    if ax==ay then a=32
    else
        local major=wrap(ax)<wrap(ay)
        local num,den=(major and ax or ay)*256,major and ay or ax
        assert(den~=0 and math.floor(num/den)<=65535,'TH04 iatan2除法溢出')
        a=tables.atan_ratio[math.floor(num/den)%256+1]
        if major then a=64-a end
    end
    if x<0 then a=128-a end
    if y<0 then a=256-a end
    return a%256
end
function V.random(bytes)
    assert(#bytes==256,'TH04随机环必须为256字节')
    local r={bytes=bytes,cursor=0,samples=0}
    function r:next16()
        local i=self.cursor
        local n=self.bytes[i+1]+(i==255 and 255 or self.bytes[i+2])*256
        self.cursor=(i+1)%256;self.samples=self.samples+1
        return n
    end
    return r
end
local function velocity(e) e.vx,e.vy=V.polar(e.angle,e.speed) end
local function move(e,c)
    e.px,e.py=e.x,e.y
    e.x,e.y=wrap(e.x+e.vx),wrap(e.y+e.vy)
    if (e.clip_x and (e.x+256)%65536>=6656) or (e.clip_y and (e.y+256)%65536>=6400) then
        c.gone=(c.gone+1)%65536;e.flag=2;return true
    end
    return false
end
local function fire(e,sink)
    local b={}
    for k,v in pairs(e.bullet) do b[k]=v end
    b.x,b.y=wrap(b.x+e.x),wrap(b.y+e.y)
    sink('fire',b.x,b.y,0,0,b)
end
function V.entity(x,y)
    return {flag=3,age=0,x=x,y=y,px=0,py=0,vx=0,vy=0,pattern=0,hp=0,score=0,ip=0,
        instruction_frame=0,loop=0,speed=0,angle=0,angle_delta=0,clip_x=false,clip_y=false,
        can_be_damaged=false,player_collision=false,left_half=x<3072,autofire=false,
        animation_cels=1,frames_per_cel=4,autofire_interval=128,
        bullet={spawn_type=1,pattern=0,x=0,y=0,group=65,angle=0,speed=42,count=0,delta=0}}
end
function V.run(e,script,c,random,sink)
    assert(sink,'TH04道中事件接收器缺失')
    for budget=1,4096 do
        local function byte(d) return assert(script[e.ip+d+1],'TH04道中操作数越界') end
        local function word(d) return wrap(byte(d)+byte(d+1)*256) end
        local function signed(d) local n=byte(d);return n>=128 and n-256 or n end
        local op=byte(0)
        local length,duration,timed=0,0,false
        if op==0 then e.flag=2;return true
        elseif op==1 then
            if e.instruction_frame==0 then e.angle,e.speed=byte(1),byte(2);velocity(e) end
            if move(e,c) then return true end
            length,duration,timed=4,byte(3),true
        elseif op==2 or op==3 then
            if e.instruction_frame==0 then if op==3 then e.speed=byte(1) end;velocity(e) end
            if move(e,c) then return true end
            length,duration,timed=op==2 and 2 or 3,byte(op==2 and 1 or 2),true
        elseif op==4 or op==5 then
            if e.instruction_frame==0 then e.angle,e.speed,e.angle_delta=byte(1),byte(2),byte(3) end
            velocity(e)
            if op==5 then e.vx,e.vy=wrap(e.vx+signed(4)),wrap(e.vy+signed(5));length,duration=7,byte(6)
            else length,duration=5,byte(4) end
            if move(e,c) then return true end
            e.angle=(e.angle+e.angle_delta)%256;timed=true
        elseif op==6 then
            if e.instruction_frame==0 then e.px,e.py=e.x,e.y end
            length,duration,timed=2,byte(1),true
        elseif op==7 or op==8 then
            if e.instruction_frame==0 then e.angle,e.angle_delta=0,byte(2) end
            e.vx=V.polar(e.angle,byte(1));e.vy=signed(3)
            if op==8 then e.vx,e.vy=e.vy,e.vx end
            if move(e,c) then return true end
            e.angle=(e.angle+e.angle_delta)%256;length,duration,timed=5,byte(4),true
        elseif op==9 then
            e.angle=(byte(1)+V.angle(e.x,e.y,c.player_x,c.player_y))%256
            e.speed=byte(2);velocity(e);length=3
        elseif op==10 then e.angle=(e.angle+byte(1))%256;velocity(e);length=2
        elseif op==11 then
            if e.instruction_frame==0 then e.vx=0 end
            e.vy=c.scroll_delta
            if move(e,c) then return true end
            length,duration,timed=2,byte(1),true
        elseif op==12 then e.speed=wrap(e.speed+signed(1));velocity(e);length=2
        elseif op==13 or op==14 then
            velocity(e)
            if op==14 then e.vx,e.vy=wrap(e.vx+signed(1)),wrap(e.vy+signed(2));length,duration=4,byte(3)
            else length,duration=2,byte(1) end
            if move(e,c) then return true end
            e.angle=(e.angle+e.angle_delta)%256;timed=true
        elseif op==16 then
            e.flag,e.pattern,e.hp,e.score=1,byte(1),word(2),word(4)
            e.can_be_damaged,e.player_collision=true,true;length=6
        elseif op==17 then e.angle=random:next16()%256;length=1
        elseif op==18 or op==19 then
            e.angle,e.speed=byte(1),byte(2)
            if op==19 and not e.left_half then e.angle=(128-e.angle)%256 end
            velocity(e);length=3
        elseif op==20 then e.speed=byte(1);velocity(e);length=2
        elseif op==32 then fire(e,sink);length=1
        elseif op==33 then
            e.autofire=false
            local b=e.bullet
            b.spawn_type,b.x,b.y,b.group,b.angle,b.speed,b.pattern,b.count=byte(1),word(2),word(4),byte(6),byte(7),byte(8),byte(9),byte(10)
            length=11
        elseif op==34 then e.bullet.spawn_type=byte(1);length=2
        elseif op==35 then
            if e.instruction_frame==0 then e.px,e.py=e.x,e.y end
            e.bullet.x,e.bullet.y=word(1),word(3);length=5
        elseif op==36 then e.bullet.angle=byte(1);length=2
        elseif op==37 then e.bullet.angle=(e.bullet.angle+byte(1))%256;length=2
        elseif op==38 then e.bullet.speed=byte(1);length=2
        elseif op==39 then e.bullet.speed=(e.bullet.speed+byte(1))%256;length=2
        elseif op==40 then e.bullet.group=byte(1);length=2
        elseif op==41 then e.bullet.count=byte(1);length=2
        elseif op==42 then e.bullet.pattern=byte(1);length=2
        elseif op==43 then e.autofire=true;length=1
        elseif op==44 then
            local n=byte(1)
            if c.performance>16 then n=math.max(16,n-trunc(wrap((c.performance-16)*n)/32))
            elseif c.performance<16 then n=math.min(255,n+trunc(wrap((16-c.performance)*n)/32)) end
            e.autofire_interval=c.rank==0 and 255 or n%256;length=2
        elseif op==45 then e.bullet.angle=random:next16()%256;length=1
        elseif op==46 then e.autofire=false;length=1
        elseif op==48 then e.bullet.delta=byte(1);length=2
        elseif op==128 or op==129 then
            if e.loop>=byte(2) then e.loop=0;length=3
            else e.loop=(e.loop+1)%256;e.ip=op==128 and byte(1) or wrap(e.ip-byte(1)) end
        elseif op==130 then e.clip_x=true;length=1
        elseif op==131 then e.clip_y=true;length=1
        elseif op==132 then e.clip_x,e.clip_y=true,true;length=1
        elseif op==133 then e.animation_cels,e.frames_per_cel=byte(1),byte(2);length=3
        elseif op==134 then sink('sound',0,0,byte(1),0);length=2
        elseif op==135 then e.pattern=byte(1);length=2
        elseif op==136 then e.can_be_damaged,e.autofire=false,false;length=1
        elseif op==137 then e.can_be_damaged,e.autofire=true,c.rank==3;length=1
        elseif op==138 or op==139 then
            e.px,e.py=e.x,e.y
            if op==138 then e.x,e.y=word(1),word(3)
            else e.x,e.y=wrap(e.x+word(1)),wrap(e.y+word(3)) end
            length,timed=5,true
        elseif op==140 then e.player_collision=false;length=1
        elseif op==141 then e.player_collision=true;length=1
        elseif op==142 then e.pattern=(e.pattern+byte(1))%256;length=2
        elseif op==143 then sink('tile_ring',e.x,e.y,byte(1),0);length=2
        else error('未实现的TH04道中指令：'..op) end
        if timed then
            if e.instruction_frame>=duration then e.instruction_frame=0;e.ip=wrap(e.ip+length)
            else e.instruction_frame=(e.instruction_frame+1)%256 end
            return false
        end
        e.ip=wrap(e.ip+length)
    end
    error('TH04道中即时指令未收敛')
end
function V.schedule(data)
    local s={data=data,cursor=1,stopped=#data.waves==0}
    function s:run(frame,midboss)
        local w=self.data.waves[self.cursor]
        if self.stopped or w.frame~=frame then return {} end
        self.cursor=self.cursor+1;self.stopped=self.cursor>#self.data.waves
        return midboss and {} or w.spawns
    end
    return s
end
return V
