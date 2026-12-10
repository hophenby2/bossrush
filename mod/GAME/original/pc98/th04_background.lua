-- TH04 port64/stage_background.cpp：25×24图块环、STD速度流与原始滚动显示边界，N0zoM1z0 MIT。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local T={}
local function byte(s,at)return assert(s:byte(at+1),'TH04背景数据被截断')end
local function word(s,at)return byte(s,at)+byte(s,at+1)*256 end
local function trunc(n)local q=n<0 and math.ceil(n)or math.floor(n);return q==0 and 0 or q end
function T.image_from_vram(offset)
    assert(offset>=72,'TH04地图图块地址无效');local n=offset-72
    assert(n%2==0 and n%1280<=6 and math.floor(n/1280)<25,'TH04地图图块地址无效');return math.floor(n%1280/2)*25+math.floor(n/1280)
end
function T.tiles(raw)
    assert(#raw>=54 and raw:sub(1,4)=='MPTN','TH04 MPN头无效');local count=byte(raw,4)+1;assert(#raw>=54+count*128,'TH04 MPN平面被截断')
    local t={count=count,pixels=ffi.new('uint8_t[?]',count*256),palette={}}
    for i=0,47 do t.palette[i]=byte(raw,6+i)end
    for image=0,count-1 do for y=0,15 do for x=0,15 do
        local color=0;for plane=0,3 do color=color+bit.band(bit.rshift(byte(raw,54+image*128+plane*32+y*2+math.floor(x/8)),7-x%8),1)*2^plane end;t.pixels[image*256+y*16+x]=color
    end end end;return t
end
function T.tile_pixel(t,image,x,y)
    assert(image>=0 and image<t.count and x>=0 and x<16 and y>=0 and y<16,'TH04 MPN像素越界');return tonumber(t.pixels[image*256+y*16+x])
end
function T.new(map,standard)
    local size=word(map,0);assert(size~=0 and size%320==0 and size/320<=32 and #map>=8+size,'TH04 MAP范围无效')
    local s={sections={},order={},speeds={},ring={},draw_ring={},draw_ring_valid=false,draw_copy_top=0,draw_copy_height=0,required_image_count=0,section_cursor=4,speed_cursor=4,row_in_section=0,scroll_line=0,display_line=0,ring_row_previous=0,fraction=0,speed=0,previous_advance=0,last_delta=0,streams_released=false}
    for section=0,size/320-1 do local rows={};s.sections[section]=rows;for row=0,4 do local q={};rows[row]=q;for col=0,23 do
        local image=T.image_from_vram(word(map,8+section*320+row*64+col*2));q[col]=image;s.required_image_count=math.max(s.required_image_count,image+1)
    end end end
    local extent=word(standard,0);assert(extent>=2 and #standard>=2+extent,'TH04 STD范围无效');local count=byte(standard,2);local at=3+count
    assert(count>=5 and at<2+extent,'TH04 STD地图顺序无效');local speeds=byte(standard,at)
    assert(speeds>=count+1 and at+1+speeds<=2+extent,'TH04 STD速度流无效')
    for i=0,count-1 do local section=byte(standard,3+i);assert(s.sections[section],'TH04 STD引用缺失地图段');s.order[i]=section end
    for i=0,speeds-1 do s.speeds[i]=byte(standard,at+1+i)end;assert(s.speeds[count]==0,'TH04 STD缺少滚动终止符');s.speed=speeds
    for section=0,4 do for row=0,4 do T.refill(s,(4-section)*5+row,s.order[section],row)end end;return s
end
function T.refill(s,ring_row,section,row)
    local q={};for col=0,23 do q[col]=assert(s.sections[section][row][col])end;s.ring[ring_row]=q
end
function T.update(s,scroll_active)
    assert(not s.streams_released,'TH04已释放地图/STD流仍被更新');if scroll_active==nil then scroll_active=true end
    s.draw_copy_height=0;local previous_delta=s.last_delta
    if s.previous_advance~=0 and scroll_active then s.display_line=s.scroll_line end
    s.fraction=(s.fraction+s.speed)%256;local advance=0
    if s.fraction>=16 then advance=math.floor(s.fraction/16);s.scroll_line=(s.scroll_line+400-advance)%400;s.fraction=s.fraction%16 end
    s.last_delta=advance*16;if(advance==0 and s.previous_advance==0)or s.speed==0 then return end
    local row=math.floor(s.scroll_line/16)
    if row~=s.ring_row_previous then
        s.ring_row_previous=row
        if s.row_in_section==0 then
            s.row_in_section,s.section_cursor,s.speed_cursor=4,s.section_cursor+1,s.speed_cursor+1;s.speed=assert(s.speeds[s.speed_cursor],'TH04 STD速度游标越界')
            if s.speed==0 then s.scroll_line,s.previous_advance=0,0;return end
        else s.row_in_section=s.row_in_section-1 end
        T.refill(s,row,assert(s.order[s.section_cursor],'TH04 STD地图游标越界'),s.row_in_section)
    end
    s.previous_advance=advance%256
    if scroll_active and s.speed~=0 then s.draw_copy_top,s.draw_copy_height=s.scroll_line,math.floor((previous_delta+s.last_delta)/16)end
end
function T.set_display_line(s,line)assert(line>=0 and line<400,'TH04显示滚动行越界');s.display_line=line end
function T.release_finished_streams(s)
    assert(s.speed==0 and not s.streams_released,'TH04地图/STD释放边界无效');s.sections,s.order,s.speeds,s.streams_released={},{},{},true
end
function T.image_at(s,x,y)
    assert(x>=0 and x<384 and y>=0 and y<400,'TH04背景坐标越界');return s.ring[math.floor((y+s.display_line)%400/16)][math.floor(x/16)]
end
function T.set_tile(s,x,y,image)
    local col=trunc(math.floor(x/16)/16);local top=math.floor(V.wrap(y+256)/16)+s.scroll_line
    if top<0 then top=top+400 elseif top>=400 then top=top-400 end;local row=trunc(top/16)
    assert(row>=0 and row<25 and col>=0 and col<24,'TH04地图图块写入越界');s.ring[row][col]=image;s.required_image_count=math.max(s.required_image_count,image+1)
end
function T.set_tile_vram(s,x,y,offset)T.set_tile(s,x,y,T.image_from_vram(offset))end
function T.begin_frame(s)
    for row=0,24 do local q={};s.draw_ring[row]=q;for col=0,23 do q[col]=s.ring[row][col]end end;s.draw_ring_valid,s.draw_copy_height=true,0
end
function T.draw_image_at(s,x,y)
    assert(x>=0 and x<384 and y>=0 and y<400,'TH04背景绘制坐标越界');local physical=(y+s.display_line)%400
    local copied=(physical+400-s.draw_copy_top)%400<s.draw_copy_height;local ring=s.draw_ring_valid and not copied and s.draw_ring or s.ring
    return ring[math.floor(physical/16)][math.floor(x/16)]
end
return T
