-- 实际包内七关STD；原装载器的标题/脚本指针与跨关BSS尾部。
local T=dofile('mod/GAME/original/pc98/th05_stage.lua');local A=dofile('mod/GAME/original/pc98/assets.lua');local ffi=require('ffi')
local t=T.new()
if arg[1]=='--export'then for id=0,6 do local f=assert(io.open(string.format('%s/ST%02d.STD',arg[2],id),'wb'));f:write(A.read(t.assets,string.format('a2/ST%02d.STD',id)));f:close()end;return end
for i=0,31 do t.script_offsets[i]=(0x1234+i*901)%65536 end
for test=0,111 do
    local id=test*3%7;local s=T.load(t,id)
    local fields={s.size,s.title_offsets[1],0x5000,s.title_offsets[2],0x5000,s.title_offsets[3],0x5000,s.map_cursor,0,s.speed_cursor,s.initial_speed,s.timeline,0x5000,0x1906,0x2527}
    for i=0,31 do fields[#fields+1]=t.script_offsets[i]end
    local words=ffi.new('uint16_t[?]',#fields);for i,n in ipairs(fields)do words[i-1]=n end
    io.write(ffi.string(words,#fields*2),s.data)
end
