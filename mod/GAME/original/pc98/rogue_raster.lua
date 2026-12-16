-- PC-98词条合成：保留原16色页；只记录弹层覆盖，按最终调色板生成预乘RGBA。
-- 大玉读取项目ball_huge6的原64像素图，保留加算；后画的原对象仍能遮住它。
if PC98RogueRaster then return PC98RogueRaster end
local ffi,bit=require('ffi'),require('bit')
local N=dofile('mod/GAME/original/rogue_affix_bridge.lua')
local P={pages=setmetatable({},{__mode='k'})};local SIZE=32768*8;local giant
local function enabled()
 local a=RogueAffixes
 return not N.suppressed and a and a.enabled()and(a.black_bullets or a.white_bullets or a.giant_bullets)and a
end
function P.clearAll()P.pages=setmetatable({},{__mode='k'})end
function P.begin(page,game,stamp,labels)
 local a=enabled();local c=P.pages[page]
 if not a then if c then P.pages[page]=nil end;return end
 if not c then c={game=game,mask=ffi.new('uint8_t[?]',SIZE),under=ffi.new('uint8_t[?]',SIZE),underfg=ffi.new('uint8_t[?]',SIZE),ink=ffi.new('uint8_t[?]',SIZE),add=ffi.new('uint32_t[?]',SIZE)};P.pages[page]=c end
 if c.stamp~=stamp then ffi.fill(c.mask,SIZE);c.stamp=stamp end
 c.bullet=false;c.skip=false;c.labels=labels
 return c
end
function P.select(page,bullet,skip)
 local c=P.pages[page];if c then c.bullet,c.skip=bullet,skip end
end
function P.write(page,at,color)
 local c=P.pages[page];if not c then return false end
 if c.skip then return true end
 local a=RogueAffixes
 if c.bullet and(a.black_bullets or a.white_bullets)then
  if c.mask[at]==0 then c.under[at]=page[at];c.underfg[at]=c.labels and c.labels[at]or(page[at]==255 and 0 or 1)end
  c.mask[at],c.ink[at],c.add[at]=1,color%16,0
  local s=N.stats[c.game];if s then s.tints=s.tints+1 end
 else c.mask[at]=0 end
 return false
end
function P.clear(page,at,count)
 local c=P.pages[page];if c then ffi.fill(c.mask+at,count)end
end
function P.copy(dst,src,to,from,count)
 local a,b=P.pages[dst],P.pages[src];if not a then return end
 if not b then return P.clear(dst,to,count)end
 for _,key in ipairs({'mask','under','underfg','ink'})do ffi.copy(a[key]+to,b[key]+from,count)end
 ffi.copy(a.add+to,b.add+from,count*4)
end
function P.giant(page,x,y,cancel)
 local a=enabled();local c=P.pages[page]
 if not a or not a.giant_bullets or cancel or not c then return false end
 giant=giant or dofile('mod/GAME/original/pc98/rogue_giant.lua')
 local stats=N.stats[c.game];if stats then stats.giants=stats.giants+1 end
 x,y=math.floor(x)-32,math.floor(y)-32
 for dy,row in ipairs(giant)do local py=(y+dy-1)%400
  for dx,value in pairs(row)do local px=x+dx
   if px>=0 and px<640 then local at=py*640+px
    if c.mask[at]==0 then c.under[at],c.ink[at],c.add[at]=page[at],255,0;c.underfg[at]=c.labels and c.labels[at]or(page[at]==255 and 0 or 1)end
    local old=tonumber(c.add[at]);local r=math.min(255,old%256+value%256)
    local g=math.min(255,math.floor(old/256)%256+math.floor(value/256)%256)
    local b=math.min(255,math.floor(old/65536)%256+math.floor(value/65536)%256)
    c.mask[at],c.add[at]=1,r+g*256+b*65536
   end
  end
 end
 return true
end
function P.covered(page,at)local c=P.pages[page];return c and c.mask[at]~=0 end
function P.resolve(page,at,colors,slice,screenx,screeny)
 local c=P.pages[page];if not c or c.mask[at]==0 then return end
 local outside=screenx and(screenx<32 or screenx>=416 or screeny<16 or screeny>=384)
 if outside and c.ink[at]==255 then return end -- 大玉只覆盖战斗区域，不能盖到原HUD。
 if slice=='background'then local u=colors[tonumber(c.under[at])];return u[1]+u[2]*256+u[3]*65536+4278190080 end
 local transparent=slice=='foreground'and c.underfg[at]==0
 local under=transparent and{0,0,0}or colors[tonumber(c.under[at])];local alpha=transparent and 0 or 255
 local n=outside and 0 or tonumber(c.add[at]);local ink=c.ink[at]<16 and colors[tonumber(c.ink[at])]or{0,0,0}
 local r,g,b=math.min(255,ink[1]+n%256),math.min(255,ink[2]+math.floor(n/256)%256),math.min(255,ink[3]+math.floor(n/65536)%256)
 local a=RogueAffixes
 if a.black_bullets or a.white_bullets then
  local coverage=math.max(r,g,b)/255;local white=a.white_bullets and 255 or 0
  r,g,b=white*coverage+under[1]*(1-coverage),white*coverage+under[2]*(1-coverage),white*coverage+under[3]*(1-coverage)
  alpha=255*coverage+alpha*(1-coverage)
 else r,g,b=math.min(255,under[1]+r),math.min(255,under[2]+g),math.min(255,under[3]+b)end
 return math.floor(r+.5)+math.floor(g+.5)*256+math.floor(b+.5)*65536+math.floor(alpha+.5)*16777216
end
function P.shift(page,line,shift)
 local c=P.pages[page];if not c then return end
 local Shake=dofile('mod/GAME/original/pc98/th04_shake.lua')
 -- Shake只移动400行可见区；掩码页的其余VRAM源区不参与显示。
 for _,key in ipairs({'mask','under','underfg','ink','add'})do local src=c[key];local q=ffi.new(key=='add'and'uint32_t[?]'or'uint8_t[?]',640*400)
  ffi.copy(q,src,640*400*(key=='add'and 4 or 1));Shake.move(q,line,shift);ffi.copy(src,q,640*400*(key=='add'and 4 or 1))
 end
end
function P.egc(page,q)
 local c=P.pages[page];if not c then return end
 local dx=q.direction=='left'and-q.dots or q.direction=='right'and q.dots or 0
 local dy=q.direction=='up'and-q.dots or q.direction=='down'and q.dots or 0
 for _,key in ipairs({'mask','under','underfg','ink','add'})do local src=c[key];local size=key=='add'and 4 or 1
  local copy=ffi.new(size==4 and'uint32_t[?]'or'uint8_t[?]',SIZE);ffi.copy(copy,src,SIZE*size)
  for y=q.top,q.bottom do for x=q.left,q.right do local sx,sy=x-dx,y-dy
   if sx>=q.left and sx<=q.right and sy>=q.top and sy<=q.bottom then src[y*640+x]=copy[sy*640+sx]end
  end end
 end
end
local premul
function P.blend()
 if not enabled()then return ''end
 if lstg.DrawPC98Pixels then return 'pc98:affix:premul'end
 if not premul then
  premul='pc98:affix:premul';local f=ccb.BlendFactor;local op=ccb.BlendOperation.ADD
  local shader=assert(lstg.RenderMode:getByName('mul+alpha')):getProgram()
  assert(lstg.RenderMode:create(premul,op,f.ONE,f.ONE_MINUS_SRC_ALPHA,shader))
  assert(lstg.AndroidSetBlendAlpha)(premul,op,f.ONE,f.ONE_MINUS_SRC_ALPHA)
 end
 return premul
end
PC98RogueRaster=P
return P
