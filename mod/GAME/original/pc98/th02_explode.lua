-- TH02 boss/explode.cpp::sub_FFF8；原收缩点圈/发散精灵、调色板与GDC错位请求。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local X={}
function X.side_columns(c,sink)
    sink('grcg',0)
    assert(c.page_front~=nil,'TH02爆炸边栏缺少原显示页')
    for _,page in ipairs({c.page_front,c.page_back})do
        sink('access_page',page);sink('bytebox',{left=2,top=0,right=3,bottom=399});sink('bytebox',{left=52,top=0,right=53,bottom=399})
    end;sink('grcg_off')
end
local function palette(c,sink)
    local colors={};for i=0,15 do local p=assert(c.palette[i]);colors[i]={r=p.r,g=p.g,b=p.b}end;sink('palette',{tone=c.palette_tone,colors=colors})
end
local function polar(s,x,y,radius,angle)
    local dx=M.polar(angle,radius);local _,dy=M.polar(angle+s.angle_1e510,radius);return M.word(x+dx),M.word(y+dy)
end
function X.render(s,center_x,center_y,frame,c,sink)
    center_x,center_y,frame=M.word(center_x),M.word(center_y),M.word(frame);if frame<0 then return end
    if frame==0 then X.side_columns(c,sink)end
    if frame<32 then
        if frame==1 then sink('sound',18)end;center_x=M.word(center_x+7)
        if frame>=2 then sink('egc_start_noframe');sink('circle_tiles',{x=center_x,y=center_y,radius=M.word(240-(frame-2)*8),width=2});sink('egc_off')end
        if frame<30 then sink('grcg',frame%2*11+4);sink('circle_dots',{x=center_x,y=center_y,radius=M.word(240-frame*8),width=2});sink('grcg_off')end
    else
        frame=M.word(frame-32);if frame>=26 then return end;if frame==0 then sink('sound',14)end
        if frame>=2 then
            local old=M.word(frame-2);local radius=M.word(old*16);sink('egc_start_noframe')
            for i=0,255,4 do local x,y=polar(s,center_x,center_y,radius,(i+old)%256)
                if x>=16 and x<416 and y>0 and y<384 then sink('invalidate',{x=x,y=y,width=16,height=16})end
            end;sink('tiles_render');sink('egc_off')
        end
        c.slowdown=1;if frame>=24 then return end
        local pattern=math.floor(frame/6)+88;local radius=M.word(frame*16)
        for i=0,255,4 do local x,y=polar(s,center_x,center_y,radius,(i+frame)%256);local top=M.word(y+c.scroll_line);if top>=400 then top=M.word(top-400)end
            if x>16 and x<416 and y>0 and y<384 then sink('draw16',{x=x,y=top,patnum=pattern})end
        end
        c.slowdown=2
        if frame<=8 then c.palette_tone=frame%2*70+100;palette(c,sink)end
        if frame<=20 then local i=frame%2;sink('graph_scroll',{lines=400-c.scroll_line,address1=c.scroll_line*40+i,address2=i});c.slowdown=3 end
    end
end
return X
