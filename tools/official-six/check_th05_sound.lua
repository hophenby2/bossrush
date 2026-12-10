local ffi=require('ffi');lstg={PC98PmdCreate=function()return 1 end,PC98PmdLoad=function()return true end,PC98PmdClose=function()end,AndroidClock=function()return 0 end};os.getenv=function()return'1'end;EnumRes=function()return{},{}end
local events={};lstg.PC98PmdCommand=function(_,command)events[#events+1]=command;return command end
local A=dofile('mod/GAME/original/pc98/audio.lua');local a=A.new(5)
local function w(n)return ffi.string(ffi.new('uint16_t[1]',n),2)end
for frame=0,32767 do
 events={};if frame%97==0 then a.playing,a.frame=255,0 end
 for i=0,3 do if frame%(i+3)==0 then A.play(a,(frame*7+i*11)%17)end end
 A.update(a);local data=string.char(a.playing,a.frame)..w(#events);for _,v in ipairs(events)do data=data..w(v)end;io.write(w(#data),data)
end
