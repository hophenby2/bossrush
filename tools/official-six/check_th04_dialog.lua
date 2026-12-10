local D=dofile('mod/GAME/original/pc98/th04_dialog.lua')
if arg[1]=='--gates'then
    for speed=0,255 do for page=0,2 do print(speed..' '..page..' '..(D.stage_gate(speed,page)and 1 or 0))end end
elseif arg[1]=='--trace'then
    local f=assert(io.open(arg[2],'rb'));local s=D.new(f:read('*a'));f:close()
    local function sink(e)
        local name=e.name==''and'-'or(e.name:gsub('.',function(c)return string.format('%02x',c:byte())end))
        print(table.concat({e.kind,e.a,e.b,e.c,e.d,name},' '))
    end
    for scene=1,tonumber(arg[4])do
        D.begin(s);local frame=0
        while s.status~='stopped'and frame<100000 do
            frame=frame+1;local held=s.status=='release'and 0 or(s.status=='press'and 1 or tonumber(arg[3]));D.advance(s,held,sink)
        end
        assert(s.status=='stopped','TH04对话未结束');print(table.concat({'END',s.offset,s.x,s.y,s.side,s.number_default},' '))
    end
else error('TH04对话检查参数错误')end
