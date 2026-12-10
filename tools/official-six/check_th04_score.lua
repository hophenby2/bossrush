local S=dofile('mod/GAME/original/pc98/th04_score.lua')
local fields={'delta','frame_delta','hiscore_popup_shown','unused','extends','lives','bullet_clear','performance','minimum','maximum','popup_id','popup_callback'}
local s=S.new()
local function hex(bytes)if bytes==''then return '-'end;return(bytes:gsub('.',function(c)return string.format('%02x',c:byte())end))end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local op=t[1]
    if op=='R'then s.delta=(s.delta+t[2])%4294967296;op='U'
    else
        s=S.new();for i,name in ipairs(fields)do s[name]=name=='popup_callback'and t[i+1]~=0 or t[i+1]end
        s.popup_callback=t[13]~=0
        local at=14;for _,name in ipairs({'digits','hiscore','temporary','hud'})do for i=0,7 do s[name][i]=t[at]%256;at=at+1 end end
    end
    local events=op=='U'and S.update(s)or op=='E'and S.extend(s)or S.render(s)
    local out={'S'};for _,name in ipairs(fields)do out[#out+1]=name=='popup_callback'and(s[name]and 1 or 0)or s[name]end
    for _,name in ipairs({'digits','hiscore','temporary','hud'})do for i=0,7 do out[#out+1]=s[name][i]end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end
    local value=table.concat(out,' ')
    for _,e in ipairs(events)do value=value..'|'..table.concat({e.kind,e.left,e.row,e.value,hex(e.bytes)},' ')end;print(value)
end
