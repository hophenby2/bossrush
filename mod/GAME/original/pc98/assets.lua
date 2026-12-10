-- 只读取发行包内的离线原始字节；归档编号与文件名必须由调用者明确给出。
local A={}
function A.new(game)
    assert(game==2 or game==4 or game==5,'不支持的PC-98作品')
    local source=dofile('mod/GAME/original/'..game..'/raw_assets.lua');assert(source.format==1,'PC-98原始素材格式无效')
    return{source=source.assets,cache={}}
end
function A.read(a,key)
    if a.cache[key]then return a.cache[key]end
    local hex=assert(a.source[key],'PC-98原始素材未导出：'..key);assert(#hex%2==0,'PC-98素材十六进制长度无效')
    local bytes=hex:gsub('..',function(pair)local value=assert(tonumber(pair,16),'PC-98素材字节无效');return string.char(value)end)
    a.cache[key]=bytes;return bytes
end
return A
