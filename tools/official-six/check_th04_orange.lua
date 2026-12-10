local O=dofile('mod/GAME/original/pc98/th04_orange.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local function parse(t,at)
    local p={at=at};function p:byte()local n=t[self.at];self.at=self.at+1;return n%256 end
    function p:word()return V.wrap(self:byte()+self:byte()*256)end;return p
end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local op,steps,rank,perf,frame,power,damage,density,timed_out=unpack(t,1,9)
    local s=O.new();local p=parse(t,10)
    for _,k in ipairs({'x','y','px','py','vx','vy','hp'})do s[k]=p:word()end
    s.sprite,s.phase,s.phase_frame=p:byte(),p:byte(),p:word()
    for _,k in ipairs({'damage','mode','angle','patterns_or_bonus'})do s[k]=p:byte()end;s.end_hp=p:word()
    for i=0,15 do s.additional[i]=t[p.at+i]%256 end
    s.homing_x,s.homing_y,s.palette_zero,s.circle_color,s.tile_column,s.invincibility=111,222,{17,29,41},13,7,77
    s.shake_x,s.shake_y,s.slowdown,s.point_times_two,s.timed_out=17,-19,3,1,timed_out
    s.small[0].unused,s.small[1].unused,s.big.unused=-7,19,61
    local bullets,gathers,sparks=B.new(),F.gather.new(),F.spark.new()
    local values={1,52,2048,1024,17,-19,46,129,42,3,6,123,128,19}
    for i,k in ipairs({'spawn_type','pattern','x','y','vx','vy','group','angle','speed','count','delta','unused_1','special_motion','unused_2'})do bullets.scratch[k]=values[i]end
    gathers.scratch={x=2048,y=1024,vx=17,vy=-19,radius=1024,ring_points=8,color=13,angle_delta=129}
    if density~=0 then for _,row in ipairs({{bullets,440},{gathers,16},{sparks,96}})do for i=0,row[2]-1 do row[1].entities[i].flag=(density==1 or i%2==1)and 1 or 0 end end end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;local random=V.random(bytes)
    local c={frame=frame,power=power,bullets={rank=rank,performance=perf,player_x=3072,player_y=5120},hit=function()return damage%65536 end}
    for step=1,steps do
        local events,finished={},false
        O.update(s,c,bullets,gathers,sparks,random,function(kind,x,y,value,count)events[#events+1]={kind,x,y,value,count};if kind==9 then finished=true end end)
        local additional=W.writer();for i=0,15 do additional:byte(s.additional[i])end
        local out={W.snapshot(s),W.hex(additional),s.hitbox_x,s.hitbox_y,s.homing_x,s.homing_y,s.timed_out,
            s.palette_zero[1],s.palette_zero[2],s.palette_zero[3],s.palette_changed,s.circle_color,s.tile_column,s.invincibility,s.background,s.shake_x,s.shake_y,s.slowdown,
            s.bombing_disabled,s.point_times_two,s.score_delta,random.cursor,bullets.clear_time,bullets.zap_frame,W.bullet(bullets.scratch),W.bullets(bullets),W.shape(gathers.scratch),W.gathers(gathers),W.sparks(sparks),sparks.ring_offset,W.explosions(s),#events}
        for _,e in ipairs(events)do for _,n in ipairs(e)do out[#out+1]=n end end
        for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
        c.frame=(c.frame+1)%65536;if finished and op=='S'then break end
    end
end
