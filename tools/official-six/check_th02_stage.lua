-- 与原C++加载函数核对六关地图、编队、跨关脚本库和已拥有的时间表。
local T=dofile('mod/GAME/original/pc98/th02_stage.lua')
local A=dofile('mod/GAME/original/pc98/assets.lua')
local a=A.new(2)
if arg[1]=='--export'then
    for i=0,5 do local f=assert(io.open(arg[2]..'/stage'..i..'.dt1','wb'));f:write(A.read(a,'a1/STAGE'..i..'.DT1'));f:close()end;return
end
local rank,seed,out=assert(tonumber(arg[1])),assert(tonumber(arg[2])),assert(arg[3])
local s=T.new();local f=assert(io.open(out,'wb'))
local function byte(n)f:write(string.char(n%256))end
local function word(n)n=n%65536;byte(n);byte(math.floor(n/256))end
local function long(n)n=n%4294967296;word(n);word(math.floor(n/65536))end
for stage=0,5 do
    T.load(s,A.read(a,'a1/STAGE'..stage..'.DT1'),rank,function(p)return(p*31+seed)%65536 end,{repair_unowned_lines=stage==3})
    word(s.map_length);word(s.formation_count);word(s.script_count);word(s.source_line_count);word(s.line_count)
    for i=0,s.map_length-1 do byte(s.map[i])end
    for i=0,s.formation_count-1 do local q=s.formations[i]
        for _,n in ipairs({q.unknown_00[1],q.unknown_00[2],q.bullet_x,q.bullet_y,q.patnum,q.cels,q.frames_per_cel,q.kill_patnum_offset_unused})do word(n)end
        byte(q.item);byte(q.unknown_11);long(q.score);word(q.hp);byte(q.player_collision_disabled and 1 or 0);byte(q.unknown_19);word(q.speed)
        word(q.width);word(q.height);word(q.script_index)
        assert(q.script==s.scripts[q.script_index],'TH02脚本引用失去原共享槽别名')
    end
    for slot=0,39 do for ip=0,63 do byte(T.script_byte(s,slot,ip))end end
    for row=0,s.line_count-1 do for col=0,48 do word(s.lines[col][row])end end
end
f:close()
