local P=dofile('mod/GAME/original/pc98/th05_pellets.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function pack(rows)local data={};for _,e in ipairs(rows)do data[#data+1]=w(e.left,e.top)end;return table.concat(data)end
for case=0,3711 do
    local count=case<3200 and 1 or(case-3200)%181;local list={}
    for i=0,count-1 do list[i+1]={left=case<3200 and case%8+math.floor(case*23/8)%50*8 or(i*43+case*7)%392+16,top=case<3200 and math.floor(case/8)%400 or(case*71+i*17)%400}end
    local events={};local function out(kind,v)events[#events+1]=w(v.offset,v.size,v.value)end
    P.top(list,out);local first=pack(list);P.bottom(list,out);local data=first..pack(list)..table.concat(events);io.write(u32(#data),data)
end
