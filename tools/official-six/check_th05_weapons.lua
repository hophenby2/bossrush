-- 四机体10级原武器，真实18帧射击周期、分配耗尽、复用和共享随机环。
local W=dofile('mod/GAME/original/pc98/th05_weapons.lua');local S=W.shots;local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function record(s)return string.char(s.flag,s.age)..w(s.x,s.y,s.px,s.py,s.vx,s.vy)..string.char(s.pattern,s.type,s.damage,s.angle)end
for character=0,3 do for level=0,9 do for variant=0,3 do
    local m=S.new();local bytes={};for i=0,255 do bytes[i+1]=(i*73+variant*29+19)%256 end;local random=S.math.random(bytes,variant*79%256)
    for i=0,67 do local s=m.entities[i];s.flag=variant==0 and 0 or i%3;s.age=i*7%256;s.x,s.y,s.px,s.py=i*53,i*71,i*13,i*17;s.vx,s.vy=i-32,32-i;s.pattern,s.type,s.damage,s.angle=i*3%256,i%5,i*19%256,i*13%256 end
    m.shot_ptr,m.last_id=63*18,17
    for frame=0,179 do
        local events={};local p={x=(frame*29+variant*919)%6400-128,y=(frame*37+variant*1301)%6144-128,shot_time=18-frame%18}
        W.fire(m,p,character,level,random,function(kind,n)assert(kind=='sound');events[#events+1]=w(n)end)
        S.update(m,{homing_x=variant%2==0 and -15984 or p.x,homing_y=p.y})
        local body={};for i=0,67 do body[#body+1]=record(m.entities[i])end
        body[#body+1]=w(0xba8e+m.shot_ptr)..string.char(m.last_id)..w(random.cursor,m.alive_count)
        for _,a in ipairs(m.alive)do body[#body+1]=w(a.x,a.y,0xba8e+a.index*18)end
        body[#body+1]=table.concat(events);local data=table.concat(body);io.write(u32(#data),data)
    end
end end end
