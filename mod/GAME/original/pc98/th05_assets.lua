-- TH05归档、BFNT/CDG/MPN资源所有权；共用已核对的无状态PC-98格式解码。
local Raw=dofile('mod/GAME/original/pc98/assets.lua');local Sprite=dofile('mod/GAME/original/pc98/th04_sprites.lua');local Cdg=dofile('mod/GAME/original/pc98/th04_cdg.lua');local Tile=dofile('mod/GAME/original/pc98/th04_background.lua');local A={}
function A.new()return{archive=Raw.new(5),slots={},tiny={},tiny_last_color={},next_pattern=0,cdg={},bb={},bb_by_name={},palette={}}end
function A.read(a,name)
    local key='a2/'..name:upper();assert(a.archive.source[key],'TH05第二归档缺少原素材：'..name);return Raw.read(a.archive,key)
end
function A.sprites(a,name)
    local sheet=Sprite.new(A.read(a,name));assert(a.next_pattern+sheet.count<=320,'TH05 super图案槽溢出')
    for i=0,sheet.count-1 do a.slots[a.next_pattern]={sheet=sheet,image=i};a.tiny[a.next_pattern],a.tiny_last_color[a.next_pattern]=false,nil;a.next_pattern=a.next_pattern+1 end
    if sheet.has_palette then for i=0,47 do a.palette[i]=sheet.palette[i]end end;return sheet
end
function A.clean(a,first,last)
    for i=first,last-1 do a.slots[i],a.tiny[i],a.tiny_last_color[i]=nil,nil,nil end
    if a.next_pattern>first then a.next_pattern=first end
end
function A.convert(a,pattern)
    -- master.lib对空槽或超过四种不透明颜色返回InvalidData，原调用者忽略返回值。
    -- Extra仍会尝试转换204..219；实际BB文件只登记至203，不能把该原作行为当成装载异常。
    local slot=a.slots[pattern];if not slot then return false end
    local colors,count,last={},0,nil;local sheet=slot.sheet;local first=slot.image*sheet.width*sheet.height
    for i=first,first+sheet.width*sheet.height-1 do local n=tonumber(sheet.pixels[i]);if n~=0 and not colors[n]then colors[n]=true;count=count+1;last=math.max(last or 0,n);if count>4 then return false end end end
    a.tiny[pattern],a.tiny_last_color[pattern]=true,last;return true
end
function A.picture(a,slot,name,image)local data=Cdg.new(A.read(a,name));assert((image or 0)<data.count);a.cdg[slot]={data=data,image=image or 0};return data end
function A.bitmap(a,name)
    local cached=a.bb_by_name[name];if cached then return cached end
    local raw=A.read(a,name);assert(#raw>=2048,'TH05 BB不足原2048字节读取');local i=#a.bb+1;a.bb[i]=raw:sub(1,2048);a.bb_by_name[name]=i;return i
end
function A.tiles(a,name)
    local tiles=Tile.tiles(A.read(a,name));for i=0,47 do a.palette[i]=tiles.palette[i]end;return tiles
end
function A.gaiji()
    local data=dofile('mod/GAME/original/5/gaiji.lua');assert(data.format==1 and #data.hex==16384);return string.rep('\0',32)..data.hex:gsub('..',function(n)return string.char(tonumber(n,16))end)
end
A.sprite,A.cdg=Sprite,Cdg
return A
