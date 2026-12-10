-- TH04 port64/playfield_shake.cpp：EGC先横后纵移动，空出的条带保留原像素，N0zoM1z0 MIT。
local ffi=require('ffi')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local S={}
function S.new()return{x=0,y=0,time=0,redraw=0}end
function S.update(s,mod2,mod4)
    if s.time~=0 then s.x,s.y=mod2==0 and -2 or 2,mod4<=1 and -2 or 2;s.time=V.wrap(s.time-1)end
    local result={x=s.x,y=s.y,invalidate=false}
    if s.x~=0 or s.y~=0 then s.redraw=2 end
    if s.redraw~=0 then s.redraw=(s.redraw-1+128)%256-128;result.invalidate=true;s.x,s.y=0,0 end;return result
end
function S.move(page,line,shift)
    assert(line>=0 and line<400 and math.abs(shift.x)<=384 and math.abs(shift.y)<=400,'震动画面范围无效')
    local bytes=ffi.sizeof(page);assert(bytes==640*400 or bytes==640*400*4,'震动画面像素尺寸无效')
    local function at(x,y)return(y+400-line)%400*640+x end
    for axis=0,1 do local delta=axis==0 and shift.x or shift.y
        if delta~=0 then
            local source=ffi.new(bytes==640*400 and'uint8_t[?]'or'uint32_t[?]',640*400);ffi.copy(source,page,bytes)
            for y=0,399 do for x=32,415 do local sx,sy=x-(axis==0 and delta or 0),y-(axis==1 and delta or 0)
                if sx>=32 and sx<416 and sy>=0 and sy<400 then page[at(x,y)]=source[at(sx,sy)]end
            end end
        end
    end
end
return S
