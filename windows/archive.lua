-- DAT使用Sub原生ZIP解密；这里只让Lua标准文件入口能够读取包内脚本和文本。
local rawOpen,rawLines,rawType,rawLoadfile=io.open,io.lines,io.type,loadfile
local M={}
local canonical,directories={},{}
local function normalize(path) return path:gsub('\\','/'):gsub('/+','/'):gsub('^%./',''):gsub('/$','') end
for _,path in ipairs(lstg.DoFile('windows/file_index.lua')) do
    canonical[normalize(path):lower()]=path
    local parent=path:match('^(.*)/')
    while parent do directories[parent:lower()]=parent;parent=parent:match('^(.*)/') end
end
local function resolve(path)
    if type(path)~='string' then return path end
    local key=normalize(path):lower()
    return canonical[key] or directories[key] or path
end
M.resolve=resolve
-- 保持Windows散装目录原有的大小写与路径分隔符口径，不让封包改变原脚本行为。
for _,name in ipairs({'DoFile','LoadTextFile','FindFiles'}) do
    local native=lstg[name]
    if native then lstg[name]=function(path,...) return native(resolve(path),...) end end
end
for _,name in ipairs({'LoadTexture','LoadSound','LoadMusic','LoadFont','LoadTTF','LoadPS','LoadFX','LoadModel'}) do
    local native=lstg[name]
    if native then lstg[name]=function(resource,path,...) return native(resource,resolve(path),...) end end
end
for _,name in ipairs({'EnumFiles','EnumFilesEx','FileExistEx','DirectoryExist'}) do
    local native=lstg.FileManager[name]
    if native then lstg.FileManager[name]=function(path,...) return native(resolve(path),...) end end
end
local fileExist=lstg.FileManager.FileExist
lstg.FileManager.FileExist=function(path,all)
    if all==nil then all=true end
    return fileExist(resolve(path),all)
end
local MemoryFile={}
MemoryFile.__index=MemoryFile
function MemoryFile:close() assert(not self.closed,'文件已关闭');self.closed=true;self.data=nil;return true end
function MemoryFile:flush() assert(not self.closed,'文件已关闭');return true end
function MemoryFile:seek(whence,offset)
    assert(not self.closed,'文件已关闭')
    local bases={set=0,cur=self.position,['end']=#self.data}
    local position=assert(bases[whence or 'cur'],'无效的文件定位方式')+(offset or 0)
    if position<0 then return nil,'文件偏移不能小于零' end
    self.position=position;return position
end
function MemoryFile:read(...)
    assert(not self.closed,'文件已关闭')
    local formats,values={...},{}
    if #formats==0 then formats[1]='*l' end
    for i,format in ipairs(formats) do
        local start,value=self.position+1
        if format=='*a' then value=self.data:sub(start);self.position=#self.data
        elseif start>#self.data then value=nil
        elseif type(format)=='number' then
            assert(format>=0,'读取长度不能小于零')
            value=self.data:sub(start,self.position+format);self.position=self.position+#value
        elseif format=='*l' then
            local ending=self.data:find('\n',start,true)
            value=self.data:sub(start,ending and ending-1 or #self.data):gsub('\r$','')
            self.position=ending or #self.data
        elseif format=='*n' then
            local remaining=self.data:sub(start)
            local token=remaining:match('^%s*([+-]?%d*%.?%d+[eE][+-]?%d+)') or remaining:match('^%s*([+-]?%d*%.?%d+)')
            if token then
                local ending=remaining:find(token,1,true)+#token-1
                self.position=self.position+ending;value=tonumber(token)
            end
        else error('不支持的资源读取格式：'..tostring(format)) end
        values[i]=value
        if value==nil then return unpack(values,1,i) end
    end
    return unpack(values,1,#formats)
end
function MemoryFile:lines(...)
    local formats={...}
    return function() return self:read(unpack(formats)) end
end
function MemoryFile:write() return nil,'DAT资源文件只读' end
function io.open(path,mode)
    mode=mode or 'r'
    local file,message,code=rawOpen(path,mode)
    if file or mode:find('[wa+]') or not lstg.FileManager.FileExist(path,true) then return file,message,code end
    return setmetatable({data=lstg.LoadTextFile(path),position=0},MemoryFile)
end
function io.type(file)
    if getmetatable(file)==MemoryFile then return file.closed and 'closed file' or 'file' end
    return rawType(file)
end
function io.lines(path,...)
    if path==nil then return rawLines() end
    local file=assert(io.open(path,'r'));local formats={...}
    return function()
        local value=file:read(unpack(formats))
        if value==nil then file:close() end
        return value
    end
end
function loadfile(path)
    if path==nil or not lstg.FileManager.FileExist(path,true) then return rawLoadfile(path) end
    return loadstring(lstg.LoadTextFile(path):gsub('^\239\187\191',''),'@'..path)
end
dofile=lstg.DoFile
table.insert(package.loaders,2,function(name)
    local path=name:gsub('%.','/')
    for template in package.path:gmatch('[^;]+') do
        local candidate=resolve((template:gsub('%?',path)))
        if lstg.FileManager.FileExist(candidate,true) then return assert(loadfile(candidate)) end
    end
    return '\n\tDAT内没有模块：'..name
end)
M.codeHash=lstg.LoadTextFile('windows/resume-version.txt')
assert(#M.codeHash==64 and not M.codeHash:find('[^0-9a-f]'),'DAT源码指纹无效')
WindowsArchive=M
if lstg.FileManager.FileExist('windows/asset_aliases.lua',true) then lstg.DoFile('windows/assets.lua') end
if lstg.FileManager.FileExist('windows/asset_atlases.lua',true) then lstg.DoFile('windows/atlas_textures.lua') end
return M
