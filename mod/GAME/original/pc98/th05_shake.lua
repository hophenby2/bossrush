-- TH05 playfield/shake.cpp；保留向左重复移位及双页重绘时钟。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local S={}
function S.render(c,out)
    if c.shake_time~=0 then c.shake_x=c.mod2==0 and -2 or 2;c.shake_y=c.mod4<=1 and -2 or 2;c.shake_time=M.word(c.shake_time-1)end
    local function shift(direction,top,bottom,dots)out('egc_shift',{direction=direction,left=32,top=top,right=415,bottom=bottom,dots=dots%65536})end
    if c.shake_x<0 then shift('left',0,399,-c.shake_x);shift('left',0,399,-c.shake_x);c.shake_redraw=2
    elseif c.shake_x>0 then shift('right',0,399,c.shake_x);c.shake_redraw=2 end
    if c.shake_y~=0 then shift(c.shake_y<0 and 'up'or'down',c.scroll_line==0 and 16 or 0,c.scroll_line==0 and 383 or 399,math.abs(c.shake_y));c.shake_redraw=2 end
    if c.shake_redraw~=0 then c.shake_redraw=(c.shake_redraw-1)%256;out('tiles_invalidate_all');c.shake_x,c.shake_y=0,0 end
end
return S
