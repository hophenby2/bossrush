-- master.lib的16位极坐标/IATAN2；三角常量与TH02相同，另由TH05原MAIN直接核对。
-- 不共用TH02的随机环、坐标状态或玩法。
local data=dofile('mod/GAME/original/2/motion_tables.lua');local M={}
function M.word(n)return(n+32768)%65536-32768 end
function M.polar(angle,length)
    angle=angle%256;return M.word(math.floor(data.sine[angle+65]*length/256)),M.word(math.floor(data.sine[angle+1]*length/256))
end
function M.angle(x,y,tx,ty)
    x,y=M.word(tx-x),M.word(ty-y);local ax,ay=math.abs(x),math.abs(y);if ax==0 and ay==0 then return 0 end
    local a;if ax==ay then a=32 else local major=M.word(ax)<M.word(ay);local numerator,denominator=(major and ax or ay)*256,major and ay or ax
        assert(denominator~=0 and math.floor(numerator/denominator)<=65535,'TH05原IATAN2除法溢出');a=data.atan[math.floor(numerator/denominator)%256+1];if major then a=64-a end
    end
    if x<0 then a=128-a end;if y<0 then a=256-a end;return a%256
end
function M.random(bytes,cursor)
    assert(#bytes==256 and(cursor or 0)>=0 and(cursor or 0)<256,'TH05随机环拥有范围无效')
    local r={bytes=bytes,cursor=cursor or 0}
    function r:next16()
        local at=self.cursor;local n=self.bytes[at+1]+(at==255 and self.cursor or self.bytes[at+2])*256
        self.cursor=(at+1)%256;return n
    end
    function r:next8()local n=self.bytes[self.cursor+1];self.cursor=(self.cursor+1)%256;return n end
    return r
end
function M.irand(state)
    local low,high=state.seed%65536,math.floor(state.seed/65536)
    local product=low*0x4e35+1
    high=(math.floor(product/65536)+high*0x4e35+low*0x015a)%65536
    state.seed=high*65536+product%65536;return high%32768
end
function M.refill(random,state)
    for i=256,1,-1 do random.bytes[i]=M.irand(state)%256 end;random.cursor=0
end
return M
