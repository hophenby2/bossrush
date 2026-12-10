-- TH02固定依赖master.lib：polar_*_fast、IATAN2及共享BYTE游标随机环。
local tables=dofile('mod/GAME/original/2/motion_tables.lua')
local M={}
function M.word(n)return(n+32768)%65536-32768 end
function M.byte(n)return(n+128)%256-128 end
function M.polar(angle,length)
    angle=angle%256;return M.word(math.floor(tables.sine[angle+65]*length/256)),M.word(math.floor(tables.sine[angle+1]*length/256))
end
function M.angle(x,y,tx,ty)
    x,y=M.word(tx-x),M.word(ty-y);local ax,ay=math.abs(x),math.abs(y)
    if ax==0 and ay==0 then return 0 end
    local angle
    if ax==ay then angle=32
    else
        local major=M.word(ax)<M.word(ay);local numerator,denominator=(major and ax or ay)*256,major and ay or ax
        assert(denominator~=0 and math.floor(numerator/denominator)<=65535,'TH02 IATAN2原16位除法溢出')
        angle=tables.atan[math.floor(numerator/denominator)%256+1];if major then angle=64-angle end
    end
    if x<0 then angle=128-angle end;if y<0 then angle=256-angle end;return angle%256
end
function M.random(bytes,cursor)
    assert(#bytes==256,'TH02随机环必须为256字节');local s={bytes=bytes,cursor=cursor or 0,samples=0}
    assert(s.cursor>=0 and s.cursor<256 and s.cursor%1==0,'TH02随机环游标越界')
    function s:next8()
        local at=self.cursor;self.cursor=(at+1)%256;self.samples=self.samples+1;return self.bytes[at+1]
    end
    function s:next16()
        local at=self.cursor;self.cursor=(at+1)%256;self.samples=self.samples+1
        -- 原ASM先INC randring_p，再读WORD；255号的高字节别名为已回到0的BYTE游标。
        return self.bytes[at+1]+(at==255 and self.cursor or self.bytes[at+2])*256
    end
    return s
end
function M.refill(random,next_irand)
    assert(type(next_irand)=='function','TH02随机环填充需要原IRand提供者')
    for i=1,256 do random.bytes[i]=next_irand()%256 end
end
function M.irand(seed)
    local s={seed=(seed or 1)%4294967296}
    function s:next()
        -- master.lib/random.asm的16位分段乘法，避免Lua双精度的32×32乘积舍入。
        local lo,hi=self.seed%65536,math.floor(self.seed/65536)
        local product=lo*0x4e35+1
        local high=(math.floor(product/65536)+hi*0x4e35+lo*0x015a)%65536
        self.seed=product%65536+high*65536;return high%32768
    end
    return s
end
return M
