local D=dofile('mod/GAME/original/pc98/th05_dialog.lua');local ffi=require('ffi')
local function w(...)local t={...};local p=ffi.new('uint16_t[?]',#t);for i,v in ipairs(t)do p[i-1]=v%65536 end;return ffi.string(p,#t*2)end
local function n(s)return s:lower()end
local file=assert(io.open(arg[1],'rb'))
while true do
 local head=file:read(8);if not head then break end;local h=ffi.new('uint16_t[4]');ffi.copy(h,head,8);local stage,char,held,length=tonumber(h[0]),tonumber(h[1]),tonumber(h[2]),tonumber(h[3]);local raw=assert(file:read(length))
 local d=D.new();d.bytes,d.keys=raw,held;local c={stage_id=stage,character=char};local events={}
 local function out(k,v)
  if k=='sjis_char'then events[#events+1]='c'..w(v.x,v.y,v.character,v.attribute)
  elseif k=='gaiji_char'then events[#events+1]='g'..w(v.x,v.y,v.glyph,v.attribute)
  elseif k=='sjis_string'then local s=v.bytes:match('^[^%z]*');events[#events+1]='j'..w(v.x,v.y,v.attribute,#s)..s
  elseif k=='text_boxfill'then events[#events+1]='b'..w(v.left,v.top,v.right,v.bottom,v.attribute)
  elseif k=='clean_sprites'then events[#events+1]='x'..w(v.first,v.last)
  elseif k=='load_bfnt'then local s=n(v);events[#events+1]='f'..w(#s)..s
  elseif k=='convert_tiny'then events[#events+1]='t'..w(v)
  elseif k=='sound_load'then local s=n(v.name);events[#events+1]='m'..w(v.operation,#s)..s
  elseif k=='kaja_interrupt'then events[#events+1]='k'..w(v)
  elseif k=='palette_white_out'or k=='palette_white_in'then events[#events+1]=(k=='palette_white_out'and'o'or'i')..w(v)
  elseif k=='dialog_sprite'then events[#events+1]='s'..w(v.left,v.top,v.pattern)
  elseif k=='dialog_face_load'then events[#events+1]='l'..w(v.side,v.face)
  elseif k=='dialog_face_unput'then events[#events+1]='u'..w(v.left,v.top)
  elseif k=='dialog_face_put'then events[#events+1]='p'..w(v.left,v.top)
  elseif k=='dialog_face_free'then events[#events+1]='z'
  else error(k)end
 end
 while d.offset<#d.bytes do
  events={};local co=coroutine.create(function()D.run(d,c,out)end)
  while true do local ok,v=coroutine.resume(co);assert(ok,debug.traceback(co,v));if coroutine.status(co)=='dead'then break end
   if v.kind=='delay'then events[#events+1]='d'..w(v.frames)elseif v.kind=='release'then events[#events+1]='w'..w(0)else assert(v.kind=='press')end
  end
  local data=w(d.offset,d.x,d.y,d.side)..table.concat(events);io.write(ffi.string(ffi.new('uint32_t[1]',#data),4),data)
 end
end
file:close()
