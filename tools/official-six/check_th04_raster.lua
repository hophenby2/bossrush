local ffi=require('ffi')
local S=dofile('mod/GAME/original/pc98/th04_sprites.lua')
local G=dofile('mod/GAME/original/pc98/th04_grcg.lua')
local A=dofile('mod/GAME/original/pc98/assets.lua')
local a=A.new(4);local sheets={}
for _,name in ipairs({'MIKO32.BFT','ST04.BB1','ST04.BB2'})do sheets[#sheets+1]=S.new(A.read(a,'a1/'..name))end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local page=ffi.new('uint8_t[?]',640*400);local seed=t[#t];for i=0,640*400-1 do page[i]=(i*73+seed)%16 end
    local function read(x,y)return tonumber(page[y*640+x])end
    local function write(x,y,color)page[y*640+x]=color end
    local function put(x,y)write(x,y,11)end
    if t[1]=='S'then
        local owner=t[2]==0 and S.reimu or(t[2]==1 and S.marisa or S.yuuka);owner(sheets[t[3]+1],t[4],t[5],t[6],t[7],read,write)
    elseif t[1]=='D'then G.disc(t[2],t[3],t[4],put)
    elseif t[1]=='R'then G.rectangle(t[2],t[3],t[4],t[5],put)
    elseif t[1]=='V'then G.vertical(t[2],t[3],t[4],put)
    else error(t[1])end
    io.write(ffi.string(page,640*400))
end
