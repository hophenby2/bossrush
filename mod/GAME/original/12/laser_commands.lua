-- TH12原EXE：428B00直线、42C1A0持续、42D030曲线激光的18槽程序。
-- 只有曲线实现8/400运动虚函数；直线仍会置相同标志，随后进入原始空虚函数。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/12/emitters.lua')
local M=dofile('mod/GAME/original/12/bullet_motion.lua')
local f=V.f32
local Controls=ffi.typeof('struct{union{int32_t integer;uint32_t bits;float real;}values[4];uint32_t type;int32_t concurrent;}*')
local C={}
local function set(t,n,method)t.previous=method and n or n-1;t.current=method and 0 or n;t.fraction=f(t.current);t.flags=bit.bor(t.flags,1)end
local function event(p,name,...)return assert(p.host.event,'TH12激光事件未接入：'..name)(name,...)end
function C.rows(l)return ffi.cast(Controls,l.params.controls)end
function C.run(p,l)
    local rows=C.rows(l)
    for _=1,65536 do
        local index=l.command_index;if index>=18 then return end;assert(index>=0,'TH12激光变换索引为负')
        local c=rows[index];local op=tonumber(c.type)
        if op==0 or c.concurrent==0 and l.flags~=0 or l.kind==2 and bit.band(op,l.flags)~=0 then return end
        local a,b,x,y=tonumber(c.values[2].integer),tonumber(c.values[3].integer),tonumber(c.values[0].real),tonumber(c.values[1].real)
        local advance=true
        if l.kind==1 and op~=0x200 and op~=0x2000 and op~=0x10000000 then
        elseif op==1 or op==4 or op==8 or op==0x800000 then M.apply(l,c)
        elseif op==0x10 or op==0x20 or op==0x40 then
            local t=l.patterns[3];t.angle,t.speed,t.duration,t.limit,t.count=x,y> -999 and y or l.speed,a,b,0;set(t.timer,-1,true);l.flags=bit.bor(l.flags,op)
        elseif op==0x100 and a>0 then
            local t=l.patterns[4];t.speed=x>=0 and x or l.speed;c.values[2].integer=a-1;t.duration,t.limit,t.count=0,a-1,b;l.flags=bit.bor(l.flags,op)
        elseif op==0x200 then l.protection=a
        elseif op==0x400 and l.kind==2 then local t=l.patterns[12];l.flags=bit.bor(l.flags,op);set(t.timer,a);t.duration=b
        elseif op==0x800 then event(p,'rebind',l,a,b)
        elseif op==0x1000 then l.flags=bit.bor(l.flags,op);set(l.patterns[5].timer,a)
        elseif op==0x2000 then l.state=3
        elseif op==0x4000 then event(p,'sound',a,l.x)
        elseif op==0x20000 or op==0x40000 then l.flags=bit.bor(l.flags,op);set(l.patterns[6].timer,a)
        elseif op==0x200000 then l.id=a;l.command_index=index+1;advance=false
        elseif op==0x400000 then l.command_index=a;advance=false
        elseif op==0x10000000 then l.vm.blend=a~=0 and'mul+add'or''
        elseif op==0x80000 then
            local r=ffi.new(G.Record);r.followupSound=-1
            r.position.x,r.position.y,r.position.z=f(l.x+f(math.cos(l.angle)*l.length)),f(l.y+f(math.sin(l.angle)*l.length)),0
            r.speed,r.minimumSpeed=x,y;local packed=tonumber(c.values[2].bits)
            r.pattern,r.firstControl=bit.band(bit.rshift(packed,24),127),bit.band(packed,255)
            r.variant,r.descriptor=bit.band(bit.rshift(packed,8),255),bit.band(bit.rshift(packed,16),255);r.columns=c.values[3].integer
            l.command_index=index+1;assert(l.command_index<18,'TH12激光派生发弹缺少下条记录')
            local next=rows[l.command_index];r.rows=next.values[2].integer;r.angle,r.spread,r.flags=next.values[0].real,next.values[1].real,next.values[3].bits
            ffi.copy(r.controls,l.params.controls,432);assert(p.host.emit)(r);l.command_index=l.command_index+1
            if bit.band(packed,0x80000000)~=0 then assert(p.host.transition)(l,false,false)else advance=false end
        end -- 本作命令switch的default分支直接跳过；运动虚函数是否为空由family决定。
        if advance then l.command_index=l.command_index+1 end
    end
    error('TH12激光变换同帧未收敛')
end
return C
