-- master.lib共享Pi图像；按N0zoM1z0 TH04 port64/pi_image.cpp改写，保留MIT许可。
local ffi=require('ffi');local P={}
function P.decode(raw)
    local at,pending,remaining=1,0,0
    local function byte()local n=assert(raw:byte(at),'Pi数据被截断');at=at+1;return n end
    local function bits(n)local v=0;for i=1,n do if remaining==0 then pending,remaining=byte(),8 end;v=v*2+math.floor(pending/128);pending,remaining=pending*2%256,remaining-1 end;return v end
    local function be16()local h=byte();return h*256+byte()end
    assert(byte()==80 and byte()==105,'Pi文件标识无效');repeat until byte()==26;repeat until byte()==0
    local mode=byte();assert(byte()==0 and byte()==0 and byte()==4,'Pi图像不是四平面');for i=1,4 do byte()end;local extension=be16();for i=1,extension do byte()end
    local width,height=be16(),be16();assert(width>=3 and height>0 and width%2==0 and width*(height+2)<=2097088,'Pi图像尺寸无效');assert(mode<128,'Pi缺少嵌入调色板')
    local palette={};for i=0,47 do palette[i]=byte()end
    local colors={};for c=0,15 do local q={};colors[c]=q;for i=0,15 do q[i]=(c+i+1)%16 end end
    local function color(context)
        local base,size
        if bits(1)==1 then base,size=0,1 elseif bits(1)==0 then base,size=2,1 elseif bits(1)==1 then base,size=8,3 else base,size=4,2 end
        local index=15-base-bits(size);local q=colors[context];local value=q[index];for i=index,14 do q[i]=q[i+1]end;q[15]=value;return value
    end
    local first=color(0);local second=color(first);local total=width*(height+2)/2;local image=ffi.new('uint8_t[?]',total);ffi.fill(image,total,first*16+second);local cursor,previous=width,-1
    while cursor<total do
        local position=bits(2);if position==3 then position=position+bits(1)end
        if position==previous then
            repeat local high=color(tonumber(image[cursor-1])%16);local low=color(high);assert(cursor<total,'Pi字面像素越过图像');image[cursor]=high*16+low;cursor=cursor+1 until bits(1)==0;previous=-1
        else
            local count_bits=0;while bits(1)==1 do count_bits=count_bits+1;assert(count_bits<=19,'Pi重复长度过大')end;local length=2^count_bits+bits(count_bits);assert(length<=total-cursor,'Pi重复段越过图像')
            if position==0 then
                local last=tonumber(image[cursor-1]);local before=tonumber(image[cursor-2]);local same=math.floor(last/16)==last%16
                for i=0,length-1 do image[cursor]=same and last or i%2==0 and before or last;cursor=cursor+1 end
            elseif position==1 or position==2 then
                local distance=position==1 and width/2 or width;assert(distance>0 and cursor>=distance,'Pi复制越过图像起点');for i=1,length do image[cursor]=image[cursor-distance];cursor=cursor+1 end
            else
                local pixels=position==3 and width-1 or width+1;local distance=math.floor((pixels+1)/2);assert(cursor>=distance,'Pi斜向复制越过图像起点')
                for i=1,length do image[cursor]=(tonumber(image[cursor-distance])*16+math.floor(tonumber(image[cursor-distance+1])/16))%256;cursor=cursor+1 end
            end;previous=position
        end
    end
    local packed=ffi.new('uint8_t[?]',width*height/2);ffi.copy(packed,image+width,width*height/2)
    return{width=width,height=height,palette=palette,pixels=packed,consumed=at-1}
end
return P
