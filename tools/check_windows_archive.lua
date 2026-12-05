-- DAT文本适配只影响只读资源；测试不访问玩家数据。
local realLoadfile,realOpen,realType=loadfile,io.open,io.type
local resources={['windows/resume-version.txt']=string.rep('a',64),
    ['windows/file_index.lua']="return {'virtual/text.txt','virtual/value.lua','virtual/numbers','virtual/bad.lua','virtual/module.lua'}",
    ['virtual/module.lua']='return {answer=42}',
    ['virtual/text.txt']='第一行\r\n第二行\n', ['virtual/value.lua']='local a,b=...;return a+b,42',
    ['virtual/numbers']=' 12.5 -3e2 tail',['virtual/bad.lua']='local ='}
lstg={FileManager={FileExist=function(path,all) return all==true and resources[path]~=nil end},
    LoadTextFile=function(path) return assert(resources[path],path) end}
lstg.DoFile=function(path) return assert(loadstring(resources[path]))() end
assert(realLoadfile('windows/archive.lua'))()
assert(lstg.FileManager.FileExist('virtual/text.txt') and not lstg.FileManager.FileExist('virtual/text.txt',false))
assert(lstg.FileManager.FileExist('VIRTUAL\\TEXT.TXT'))
local f=assert(io.open('virtual/text.txt','rb'))
assert(io.type(f)=='file' and f:read()=='第一行' and f:read('*l')=='第二行' and f:read('*l')==nil)
assert(f:seek('set',0)==0 and f:read('*a')==resources['virtual/text.txt'])
assert(f:seek('set',0)==0 and f:read(6)=='第一')
assert(f:close() and io.type(f)=='closed file' and not pcall(function() f:read() end))
local rows={};for row in io.lines('virtual/text.txt') do rows[#rows+1]=row end
assert(table.concat(rows,'|')=='第一行|第二行')
local numbers=assert(io.open('virtual/numbers'))
assert(numbers:read('*n')==12.5 and numbers:read('*n')==-300);numbers:close()
local chunk=assert(loadfile('virtual/value.lua'));local a,b=chunk(3,4);assert(a==7 and b==42)
chunk=assert(loadfile('VIRTUAL\\VALUE.LUA'));a,b=chunk(3,4);assert(a==7 and b==42)
assert(require('VIRTUAL.MODULE').answer==42)
assert(not loadfile('virtual/bad.lua'))
local path=os.tmpname();local raw=assert(io.open(path,'wb'));assert(realType(raw)=='file');raw:write('用户文件仍走标准IO');raw:close()
raw=assert(io.open(path,'rb'));assert(realType(raw)=='file' and raw:read('*a')=='用户文件仍走标准IO');raw:close();os.remove(path)
assert(WindowsArchive.codeHash==string.rep('a',64))
print('DAT脚本返回值、文本换行/读取/定位、文件关闭与标准文件IO隔离通过')
