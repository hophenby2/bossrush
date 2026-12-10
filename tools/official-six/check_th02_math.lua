local M=dofile('mod/GAME/original/pc98/th02_math.lua')
local input=assert(io.open(arg[1],'rb'));local output=assert(io.open(arg[2],'wb'))
local function word(n)n=n%65536;output:write(string.char(n%256,math.floor(n/256)))end
for line in input:lines()do
    local kind,a,b=line:match('^(%a+) (%-?%d+) (%-?%d+)$');a,b=tonumber(a),tonumber(b)
    if kind=='angle'then local ok,n=pcall(M.angle,0,0,a,b);output:write(string.char(ok and 1 or 0,ok and n or 0))
    elseif kind=='polar'then local x,y=M.polar(a,b);word(x);word(y)
    elseif kind=='random'then local bytes={};for i=0,255 do bytes[i+1]=(i*31+a)%256 end;local r=M.random(bytes,b)
        for i=1,512 do if i%3==0 then word(r:next8())else word(r:next16())end;output:write(string.char(r.cursor))end
    elseif kind=='irand'then local s=M.irand(a);for _=1,b do word(s:next());word(s.seed);word(math.floor(s.seed/65536))end
    else error('未知数学检查请求')end
end
input:close();output:close()
