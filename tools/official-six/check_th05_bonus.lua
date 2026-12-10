local B=dofile('mod/GAME/original/pc98/th05_bonus.lua');local H=dofile('mod/GAME/original/pc98/th05_hud.lua');local S=dofile('mod/GAME/original/pc98/th05_score.lua');local P=dofile('mod/GAME/original/pc98/th05_playperf.lua');local ffi=require('ffi')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local function d(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for i=0,8191 do
    local rank=i%5;local c={stage_id=math.floor(i/5)%7,rank=rank,credit_lives=math.floor(i/35)%8,continues_used=math.floor(i/280)%5,boss_phase_state=math.floor(i/1400)%3,miss_count=i*7%256,bombs_used=i*13%256,bonus_previous_miss_count=(i*7+math.floor(i/7)%2)%256,bonus_previous_bomb_count=(i*13+math.floor(i/11)%2)%256,dream=i*17%256,stage_graze=i*997%65536,lives=math.floor(i/3)%256,stage_point_items=i*23%256,extend_point_items=i*787%65536,extends_gained=i%256,playperf=i*19%256,playperf_min=P.minimum[rank],playperf_max=P.maximum[rank],score_delta=(i*19393939)%4294967296,palette_tone=100}
    local s=S.new();for j=0,8 do s.row[j]=(i+j)%256 end;local h=H.new(s);local events={}
    local out;out=function(kind,v)
        if kind=='hud_points'then H.points_number(h,v.x,v.y,v.points,out)
        elseif kind=='hud_number'then H.number(h,v.x,v.y,v.value,v.attribute,out)
        elseif kind=='palette_show'then events[#events+1]='p'..w(c.palette_tone)
        else events[#events+1]=(kind=='gaiji_string'and'g'or'j')..w(v.x,v.y,v.attribute,#v.bytes)..v.bytes end
    end
    B.tally(c,i%2==1,out)
    local row={};for j=0,8 do row[#row+1]=string.char(s.row[j])end
    local body=string.char(c.bonus_previous_miss_count,c.bonus_previous_bomb_count,c.extends_gained,c.playperf)..w(c.palette_tone)..d(c.score_delta)..table.concat(row)..table.concat(events);io.write(d(#body),body)
end
