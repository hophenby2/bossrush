-- TH04 port64/stage4.cpp：四面两遍地毯亮度过渡与双页脏图块，N0zoM1z0 MIT。
local C={}
function C.new()return{cel=0,level=0,active=true}end
function C.image(level,x)
    assert(level>=0 and level<=2 and x>=0 and x<24,'地毯图块表坐标越界');local base=level==0 and 0 or(level==1 and 34 or 37)
    if x==3 or x==5 then return 48+level*2 end;if x==18 or x==20 then return 49+level*2 end
    if level~=0 and(x==0 or x==23)then return base+2 end;if level~=0 and(x==1 or x==22)then return base+1 end;return base
end
function C.animation(cel,x)
    assert(cel>=0 and cel<8 and x>=0 and x<24,'地毯动画表坐标越界');local edge=x<12 and x or 23-x
    if cel==0 then return 2 end;if cel==7 then return edge==0 and 1 or 0 end;local left=13-cel*2
    if edge<left then if cel==5 and x==2 then return 0 end;return 2 end;return edge<=left+1 and 1 or 0
end
function C.update(s,ring,frame,line)
    local out={invalidate_top=false,invalidate_all=false,dirty={}};for i=0,1199 do out.dirty[i]=0 end;if not s.active then return out end
    assert(s.cel>=0 and s.cel<8 and s.level<=2 and line>=0 and line<400,'地毯回调状态无效');out.invalidate_top=true
    local row=ring[math.floor(line/16)];for x=0,23 do if C.animation(s.cel,x)==2 then row[x]=C.image(s.level,x)end end
    if frame<=1 then
        for y=0,24 do for x=0,23 do ring[y][x]=C.image(0,x)end end;s.level,out.invalidate_all=0,true
    elseif(s.level==0 and frame>=1664)or s.level==1 then
        for x=0,23 do if C.animation(s.cel,x)==1 then
            for y=0,24 do ring[y][x]=C.image(s.level+1,x)end;for y=0,49 do out.dirty[y*24+x]=1 end
        end end
        if frame%4==0 then s.cel=s.cel+1;if s.cel>7 then s.level,s.cel=(s.level+1)%256,0 end end
    elseif s.level==2 then s.active=false end;return out
end
return C
