-- master.lib grc_clip_polygon_n：先反向上下裁切，再正向左右裁切。
-- 与原激光相同，输入/输出是同一块8顶点区；只返回拥有的顶点前缀。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local P={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function outcode(n,low,high)return n<low and -1 or n>high and 1 or 0 end
local function intersection(current,dx,dy,bound,vertical)
    local numerator=M.word(bound-(vertical and current.y or current.x))*(vertical and dx or dy)
    local denominator=vertical and dy or dx;assert(denominator~=0,'TH05原多边形裁切除零')
    local q=trunc(numerator/denominator);assert(q>=-32768 and q<=32767,'TH05原多边形裁切商溢出')
    return vertical and{x=M.word(current.x+q),y=bound}or{x=bound,y=M.word(current.y+q)}
end
function P.clip(points,rect)
    rect=rect or{left=32,right=415,top=16,bottom=383};local minx,maxx,miny,maxy=32767,-32768,32767,-32768
    for _,p in ipairs(points)do minx,maxx,miny,maxy=math.min(minx,p.x),math.max(maxx,p.x),math.min(miny,p.y),math.max(maxy,p.y)end
    if maxx<rect.left or minx>rect.right or miny>rect.bottom or maxy<rect.top then return{}end
    if minx>=rect.left and maxx<=rect.right and miny>=rect.top and maxy<=rect.bottom then return points end
    local intermediate={};local previous=points[1];local last=outcode(previous.y,rect.top,rect.bottom)
    for i=#points,1,-1 do local current=points[i]
        if current.x~=previous.x or current.y~=previous.y then
            local dx,dy=M.word(previous.x-current.x),M.word(previous.y-current.y);local code=outcode(current.y,rect.top,rect.bottom)
            if code~=last then
                if last~=0 then local bound=last<0 and rect.top or rect.bottom;if bound~=current.y then table.insert(intermediate,1,intersection(current,dx,dy,bound,true))end end
                if code~=0 then local bound=code<0 and rect.top or rect.bottom;if bound~=previous.y then table.insert(intermediate,1,intersection(current,dx,dy,bound,true))end end
            end
            if code==0 then table.insert(intermediate,1,{x=current.x,y=current.y})end;last=code
        end;previous=current
    end
    if #intermediate==0 then return{}end
    local result={};previous=intermediate[#intermediate];last=outcode(previous.x,rect.left,rect.right)
    for _,current in ipairs(intermediate)do
        local dx,dy=M.word(previous.x-current.x),M.word(previous.y-current.y);local code=outcode(current.x,rect.left,rect.right)
        if code~=last then
            if last~=0 then local bound=last<0 and rect.left or rect.right;if bound~=current.x then result[#result+1]=intersection(current,dx,dy,bound,false)end end
            if code~=0 then local bound=code<0 and rect.left or rect.right;if bound~=previous.x then result[#result+1]=intersection(current,dx,dy,bound,false)end end
        end
        if code==0 then result[#result+1]={x=current.x,y=current.y}end;last,previous=code,current
    end
    assert(#result<=8,'TH05激光原8顶点裁切区溢出');return result
end
return P
