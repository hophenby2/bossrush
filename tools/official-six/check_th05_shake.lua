local S=dofile('mod/GAME/original/pc98/th05_shake.lua');local ffi=require('ffi')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local function d(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local dirs={left=0,right=1,up=2,down=3};local values={-32768,-16,-2,-1,0,1,2,16,32767}
for i=0,8191 do
    local c={shake_x=values[i%9+1],shake_y=values[math.floor(i/9)%9+1],shake_time=({0,1,2,32767,-32768,-1})[math.floor(i/81)%6+1],shake_redraw=math.floor(i/486)%256,scroll_line=({0,1,399,-1})[i%4+1],mod2=i%2,mod4=i%4};local events={}
    S.render(c,function(kind,v)if kind=='tiles_invalidate_all'then events[#events+1]='i'else events[#events+1]='s'..w(dirs[v.direction],v.left,v.top,v.right,v.bottom,v.dots)end end)
    local body=w(c.shake_x,c.shake_y,c.shake_time)..string.char(c.shake_redraw)..table.concat(events);io.write(d(#body),body)
end
