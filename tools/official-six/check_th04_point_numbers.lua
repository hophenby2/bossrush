local ffi=require('ffi')
local P=dofile('mod/GAME/original/pc98/th04_point_numbers.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q=dofile('tools/official-six/check_th04_yuuka6_wire.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local font=dofile('mod/GAME/original/4/point_font.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=n end;for i=3,10 do t[i]=assert(tonumber(t[i]))end
    local p=Q.reader(t[2]);local s=P.new()
    for i=0,399 do local e=s.entities[i];e.flag,e.age,e.x,e.y,e.previous_y=p:byte(),p:byte(),p:signed(),p:signed(),p:signed();for j=0,3 do e.decimal[j]=p:byte()end;e.width,e.times_two,e.padding=p:word(),p:byte(),p:byte()end
    s.white_cursor,s.yellow_cursor,s.first_yellow=p:byte(),p:byte(),p:word();for i=0,400 do s.alive[i]=p:word()end
    local sentinel={};for i=1,4 do sentinel[i]=p:byte()end
    if t[1]=='I'then P.initialize(s)elseif t[1]=='A'then P.add(s,V.wrap(t[3]),V.wrap(t[4]),t[5]%65536,t[6]~=0,t[7]~=0)elseif t[1]=='U'then P.update(s)elseif t[1]=='R'then P.prepare_render(s,t[8]~=0,t[9]%65536)else error(t[1])end
    local w=W.writer();for i=0,399 do local e=s.entities[i];w:byte(e.flag);w:byte(e.age);w:point(e);w:word(e.previous_y);for j=0,3 do w:byte(e.decimal[j])end;w:word(e.width);w:byte(e.times_two);w:byte(e.padding)end
    w:byte(s.white_cursor);w:byte(s.yellow_cursor);w:word(s.first_yellow);for i=0,400 do w:word(s.alive[i])end;for _,v in ipairs(sentinel)do w:byte(v)end
    local out={W.hex(w),#s.draws};for _,d in ipairs(s.draws)do for _,k in ipairs({'left','top','glyph','color'})do out[#out+1]=d[k]end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;io.write(table.concat(out,' ')..'\n')
    if t[1]=='R'then
        local indexed=ffi.new('uint8_t[?]',640*400);for i=0,640*400-1 do indexed[i]=(i*73+t[10])%16 end
        for _,d in ipairs(s.draws)do P.raster(font,d,function(x,y,color)indexed[y*640+x]=color end)end;io.write(ffi.string(indexed,640*400))
    end
end
