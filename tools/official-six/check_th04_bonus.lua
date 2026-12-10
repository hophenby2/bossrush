local B=dofile('mod/GAME/original/pc98/th04_bonus.lua')
local cf={'stage','resource_stage','rank','credit_lives','continues','power','point_items','remaining_lives','misses','bombs_used','defeated_in_time','dream','graze'}
local sf={'score_delta','bombs','performance','minimum','maximum','extends'}
local function hex(bytes)if bytes==''then return '-'end;return(bytes:gsub('.',function(c)return string.format('%02x',c:byte())end))end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local c,s={},{};for i,k in ipairs(cf)do c[k]=t[i+1]end;for i,k in ipairs(sf)do s[k]=t[i+14]end
    local r=B.apply(c,s,t[1]=='A');local out={'S',s.score_delta,s.bombs,s.performance,s.extends,s.palette_tone,r.before_modifiers,r.awarded}
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;local value=table.concat(out,' ')
    for _,e in ipairs(r.events)do value=value..'|'..table.concat({e.kind,e.left,e.row,e.color,e.value,hex(e.bytes)},' ')end;print(value)
end
