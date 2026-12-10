local R=dofile('mod/GAME/original/pc98/th05_raster.lua');local A=dofile('mod/GAME/original/pc98/th05_assets.lua');local ffi,bit=require('ffi'),require('bit');local a=A.new();local r=R.new({options={},assets=a});r.access=0;local world={draw_foreground=true}
local count=0
for row in io.lines(arg[1])do
 local v={};for s in row:gmatch('%S+')do v[#v+1]=s end;local op,name,image,left,top,convert,plane=tonumber(v[1]),v[2],tonumber(v[3]),tonumber(v[4]),tonumber(v[5]),tonumber(v[6]),tonumber(v[7]);local sheet=A.sprite.new(A.read(a,name))
 a.slots[0]={sheet=sheet,image=image};a.tiny[0],a.tiny_last_color[0]=false,nil;if convert~=0 then A.convert(a,0)end
 for byte=0,32767 do for x=0,7 do local n=0;for p=0,3 do if bit.band((byte*29+p*37+count*11)%256,bit.rshift(128,x))~=0 then n=n+2^p end end;r.pages[0][byte*8+x]=n end end
 r.mode=op>=5 and op<=7 and 192 or 0;r.color=9;for p=0,3 do r.tiles[p]=(count*13+p*53)%256 end
 local q={left=left,top=top,pattern=0,large=op==2,white=op==3,put_plane=plane}
 R.request(r,world,({'sprite','roll_sprite','boss_sprite','boss_sprite','plane_sprite','tiny16','tiny32','mono16','gate_sprite'})[op+1],q)
 local planes=ffi.new('uint8_t[?]',32768*4)
 for byte=0,32767 do for x=0,7 do local n=tonumber(r.pages[0][byte*8+x]);for p=0,3 do if bit.band(n,2^p)~=0 then local at=p*32768+byte;planes[at]=bit.bor(planes[at],bit.rshift(128,x))end end end end
 io.write(ffi.string(planes,32768*4),string.char(r.mode,r.tiles[0],r.tiles[1],r.tiles[2],r.tiles[3]));count=count+1
end
