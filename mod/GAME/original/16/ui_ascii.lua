-- TH16 AsciiInf：字体映射、标点窄间距、对齐及原始ASCII精灵。
local bit=require('bit')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local P={}
function P.layout(value,font,x,y,sx,sy,align_h,align_v)
    font,sx,sy,align_h,align_v=font or 0,sx or 1,sy or 1,align_h or 1,align_v or 1
    local small=font==2 or font==5;local large=font==3 or font==4
    local advance=f(sx*(font==1 and 6 or small and 7 or large and 12 or 9))
    local line=font==1 and 9 or small and 10 or large and 16 or 14;local px,py=x,y
    if align_h==0 or align_h==2 then
        local factor=align_h==0 and .5 or 1
        if small or large then
            for i=1,#value do local c=value:byte(i);local width=(small and c==46 or large and c==44)and f(sx*4)or advance;px=f(px-f(width*factor))end
        else px=f(px-f(#value*advance*factor))end
    end
    if align_v==0 then py=f(py-line*.5)elseif align_v==2 then py=f(py-line)end
    local rows={}
    for i=1,#value do
        local c=value:byte(i)
        if c==10 then px=x;py=f(py+f(sy*line))
        else
            if c~=32 then
                local sprite
                if font==0 then sprite=c-32
                elseif font==1 then sprite=c+66
                elseif small then
                    advance=f(sx*7)
                    sprite=c>=97 and c<=122 and c+116 or c>=65 and c<=90 and c+148 or({[47]=206,[58]=207,[45]=208,[42]=209,[37]=210,[36]=257,[46]=211,[43]=212})[c]or c+148
                    if c==46 then advance=f(sx*4)end
                elseif large then
                    advance=f(sx*12);py=y;sprite=({[47]=249,[46]=250,[115]=251,[42]=252,[44]=253})[c]or c+191
                    if c==44 then advance=f(sx*4);py=f(y+3)end
                else error('TH16 ASCII字体未接入：'..font)end
                rows[#rows+1]={sprite,px,py}
            end
            px=f(px+advance)
        end
    end
    return rows
end
function P.new(animations,draw)
    local v=VM.new(A.load(animations,'ascii').data,0,animations.services);v.flags_lo=0xa00003;v.flags_hi=0;v.scale={1,1};A.bind(animations,v,0)
    return{animations=animations,draw=assert(draw),vm=v,requests={}}
end
function P.queue(p,value,x,y,font,color,sx,sy,align_h,align_v,group,shadow)
    p.requests[#p.requests+1]={value=tostring(value),x=x,y=y,font=font or 0,color=color or 0xffffffff,sx=sx or 1,sy=sy or sx or 1,align_h=align_h or 1,align_v=align_v or 1,group=group or 0,shadow=shadow}
end
function P.draw(p,group)
    local v=p.vm
    for _,q in ipairs(p.requests)do if q.group==group then
        v.scale={q.sx,q.sy}
        v.flags_hi=bit.bor((q.font==4 or q.font==5 or q.font==0 and q.sx~=1)and 2048 or 0,group==1 and 0x80000 or 0)
        local co=q.color
        for _,row in ipairs(P.layout(q.value,q.font,q.x,q.y,q.sx,q.sy,q.align_h,q.align_v))do
            A.bind(p.animations,v,row[1]);v.pos={row[2],row[3],0}
            if q.shadow then v.color_1={0,0,0,bit.rshift(co,25)};v.pos={f(row[2]+2),f(row[3]+2),0};p.draw(v);v.pos={row[2],row[3],0}end
            v.color_1={bit.band(bit.rshift(co,16),255),bit.band(bit.rshift(co,8),255),bit.band(co,255),bit.rshift(co,24)};p.draw(v)
        end
    end end
end
return P
