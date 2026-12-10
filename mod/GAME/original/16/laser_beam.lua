-- TH16 LaserBeamInf：原EXE本类的tick/draw/接触均为空，仅保存参数与714低位，强制取消标记删除。
local ffi,bit=require('ffi'),require('bit')
local L=dofile('mod/GAME/original/16/laser_line.lua')
local P=dofile('mod/GAME/original/16/laser_packets.lua')
local B={point=L.point}
function B.new(host)local l=L.new(host);l.kind=3;return l end
function B.initialize(l,packet)
    l.inner=ffi.new(P.types[3]);ffi.copy(l.inner,packet,ffi.sizeof(l.inner));local p=l.inner
    l.position={x=tonumber(p.start_pos.x),y=tonumber(p.start_pos.y),z=tonumber(p.start_pos.z)}
    l.hit_length,l.angle,l.bullet_color,l.state,l.kind,l.id,l.width=tonumber(p.length),tonumber(p.ang_aim),tonumber(p.color),3,3,tonumber(p.id),1
    l.length_history={};for i=0,511 do l.length_history[i]=l.hit_length end
    l.unknown_f24,l.vm_flags_lo,l.vm_flags_hi=0,39,16384;return 0
end
function B.set_beam_flag(l,n)l.inner.flags=bit.bor(bit.band(l.inner.flags,bit.bnot(1)),bit.band(n,1))end
function B.cancel(l,mode,skip)if skip==0 then l.pending_delete=1 end;return 0 end
function B.tick()return 0 end
function B.draw()return 0 end
function B.destroy()return 0 end
function B.contact()return 0 end
function B.touches_circle()return 0 end
function B.cancel_circle()return 0 end
function B.cancel_rectangle()return 0 end
function B.sum_rect_damage()return 0 end
return B
