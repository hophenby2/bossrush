local T=dofile('mod/GAME/original/pc98/th02_tiles.lua');local bit=require('bit');local count=tonumber(arg[1])or 12288;local m=T.new();local render=arg[2]=='render'
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
io.stdout:setvbuf('line')
for f=0,count-1 do
    for i=0,1250 do m.bytes[i]=(i*17+f*31)%256 end
    local c={tile_mode=f%3,scroll_line=f*13%400};local x=f*29%560-64;local y=f*37%464-48;local width=({1,8,16,32,48,64,96,384})[math.floor(f/3)%8+1];local height=({1,8,16,32,48,64,96,368})[math.floor(f/24)%8+1]
    T.invalidate(m,c,x,y,width,height);local request_hash,requests=2166136261,0
    if render then c.tiles_all=m.bytes[T.offsets.all]==1;T.render(m,c,function(k,q)local row
        if k=='grcg'then row={1,q}elseif k=='grcg_off'then row={2}elseif k=='tile_copy'then row={3,(q.y*80+q.x/8)%65536,q.image}elseif k=='tile_clear'then row={4,(q.y*80+q.x/8)%65536}else error(k)end
        for i=1,4 do request_hash=word(request_hash,row[i]or 0)end;requests=requests+1
    end)end;local hash=2166136261;for i=0,1250 do hash=update(hash,m.bytes[i])end;if render then print(f,hash,request_hash,requests)else print(f,hash)end
end
