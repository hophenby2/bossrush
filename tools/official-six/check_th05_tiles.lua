local T=dofile('mod/GAME/original/pc98/th05_tiles.lua');local ffi=require('ffi')
local function w(...)local t={...};local p=ffi.new('uint16_t[?]',#t);for i,v in ipairs(t)do p[i-1]=v%65536 end;return ffi.string(p,#t*2)end
local function send(s)io.write(ffi.string(ffi.new('uint32_t[1]',#s),4),s)end
local function setup(n)
 local t=T.new();for i=0,1599 do t.dirty[i]=(i*3+n)%17==0 and 3 or 0 end;t.left=n*7%24;t.width,t.height=73,91
 local b={line_on_page={[0]=n*7%400,[1]=n*13%400},ring={}}
 for row=0,24 do b.ring[row]={};for col=0,31 do local id=(row*13+col*3+n)%100;b.ring[row][col]=72+math.floor(id/25)*2+id%25*1280 end end
 return t,{background=b,c={page_back=n%2,scroll_line=n*13%400,scroll_active=n%2,tiles_bb_color=9}}
end
local function state(t)local p=ffi.new('uint8_t[1600]');for i=0,1599 do p[i]=t.dirty[i]end;return w(t.left,t.width,t.height)..ffi.string(p,1600)end
for n=0,8191 do
 local t,q=setup(n);local x=(n*137%8192)-1024;local y=(n*233%8192)-1024;local width=({0,1,2,8,16,32,48,64,96,128})[n%10+1];local height=({0,1,2,8,16,32,48,64,96,128})[math.floor(n/10)%10+1]
 T.invalidate(t,q,x,y,width,height);send(state(t))
end
for n=0,895 do
 local t,q=setup(n);local memory=ffi.new('uint8_t[32768]');for i=0,32767 do memory[i]=(i*29+math.floor(i/80)*17+n*11)%256 end
 local function copy(_,v)for y=0,v.height-1 do local source=(v.source+y*80)%65536;local dest=(v.top+y)*80+v.left/8;local a,b=memory[source],memory[source+1];memory[dest],memory[dest+1]=a,b end end
 if n<64 then T.render_all(t,q,copy)elseif n<384 then T.redraw(t,q,copy)else T.strip(t,q,q.c.scroll_line,n%16+1,copy)end
 send(state(t)..ffi.string(memory,32768))
end
for n=0,255 do
 local t,q=setup(n);local b={};for i=0,2047 do b[#b+1]=string.char(n%4==0 and 255 or n%4==1 and 0 or(i*29+n*11)%256)end;local raw=table.concat(b);local events={}
 T.bb(t,q,raw,n%16,n%2==0,function(_,v)events[#events+1]='t'..w(v.left,v.top)end)
 send(state(t)..table.concat(events))
end
