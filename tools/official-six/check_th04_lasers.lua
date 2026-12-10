local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local s=L.new();s.player_hit=t[6]%256;local at=7
    local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    for _,b in ipairs({s.scratch,s.beams[0],s.beams[1]})do
        b.flag,b.unused_first,b.x,b.y=byte(),byte(),word(),word();for i=0,3 do b.unused_origin[i]=byte()end
        b.phase_frame,b.line_frames,b.static_frames,b.outline,b.unused_color,b.maximum_radius,b.radius,b.radius_speed=word(),word(),word(),byte(),byte(),word(),word(),word()
    end
    for frame=0,t[2]-1 do
        local events={};local function sound(n)events[#events+1]={kind=0,mode=0,color=n,x=0,y=0,end_x=0,end_y=0,radius=0}end
        local op=t[1]
        if op=='I'then L.initialize(s)elseif op=='P'then L.pull(s,t[3])elseif op=='A'then L.add(s,sound)
        elseif op=='U'or op=='S'then L.update(s,V.wrap(t[4]),V.wrap(t[5]),sound)
        elseif op=='D'then events=L.draws(s)
        elseif op=='L'then if frame==0 then L.initialize(s);L.add(s,sound)else L.update(s,V.wrap(t[4]),V.wrap(t[5]),sound)end
        else error(op)end
        local wire=W.writer();for _,b in ipairs({s.scratch,s.beams[0],s.beams[1]})do
            wire:byte(b.flag);wire:byte(b.unused_first);wire:point(b);for i=0,3 do wire:byte(b.unused_origin[i])end
            wire:word(b.phase_frame);wire:word(b.line_frames);wire:word(b.static_frames);wire:byte(b.outline);wire:byte(b.unused_color);wire:word(b.maximum_radius);wire:word(b.radius);wire:word(b.radius_speed)
        end
        local out={W.hex(wire),s.player_hit,#events};for _,d in ipairs(events)do for _,k in ipairs({'kind','mode','color','x','y','end_x','end_y','radius'})do out[#out+1]=d[k]end end
        for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
    end
end
