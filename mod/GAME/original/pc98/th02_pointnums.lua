-- TH02 pointnum/pointnum.cpp：原20槽、两页顶点、4位数及倍率后缀。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local N={}
function N.new()
    local n={color=0,unused=0,op=0,operand=0,entities={}}
    for i=0,19 do n.entities[i]={flag=0,age=0,left=0,top={[0]=0,[1]=0},points=0}end;return n
end
function N.reset(n,rank)
    for i=0,19 do n.entities[i].flag=0 end;n.color=15
    if rank==0 or rank==1 then n.op,n.operand=12,12 elseif rank>=2 and rank<=4 then n.op,n.operand=10,2^(rank-1)end
end
function N.add(n,left,top,points)
    for i=0,19 do local e=n.entities[i];if e.flag==0 then e.flag,e.age,e.left,e.points=1,0,M.word(left),points%65536;e.top[0],e.top[1]=M.word(top),M.word(top);return end end
end
function N.invalidate(n,c,sink)
    for i=0,19 do local e=n.entities[i]
        if e.flag~=0 then sink('invalidate',{x=e.left,y=e.top[c.page_back],width=64,height=8})
            if e.flag==2 then e.flag=0 else e.top[c.page_back]=e.top[1-c.page_back]end
        end
    end
end
function N.render(n,left,top,points,sink)
    local seen=false
    for _,power in ipairs({1000,100,10,1})do local numeral=M.byte(math.floor(points/power));points=points%power
        if numeral~=0 or seen then seen=true;sink('pointnum',{x=left,y=top,numeral=numeral})end;left=M.word(left+8)
    end
    sink('pointnum',{x=left,y=top,numeral=0});sink('pointnum',{x=M.word(left+8),y=top,numeral=n.op});sink('pointnum',{x=M.word(left+16),y=top,numeral=n.operand})
end
function N.update(n,c,sink)
    sink('grcg',n.color)
    for i=0,19 do local e=n.entities[i]
        if e.flag==1 then
            if e.age>6 then e.top[c.page_back]=M.word(e.top[c.page_back]-1);if e.age>24 then e.flag=2 end end
            if e.flag==1 then e.age=(e.age+1)%256;local top=M.word(e.top[c.page_back]+c.scroll_line);if top>=400 then top=M.word(top-400)end;N.render(n,e.left,top,e.points,sink)end
        end
    end;sink('grcg_off')
end
return N
