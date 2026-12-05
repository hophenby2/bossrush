-- 原生封包索引回归；只在工具建立的独立目录运行。
function GameInit()
    local ok,message=xpcall(function()
        local manager=lstg.FileManager
        local a=assert(lstg.LoadPack('a.dat','9961'))
        assert(a:FileExist('目录/甲.txt') and a:FileExist('目录\\甲.txt'))
        assert(not a:FileExist('目录/不存在.txt'))
        assert(a:FileExist('Case.txt') and not a:FileExist('case.txt'))
        assert(lstg.LoadTextFile('目录/甲.txt')=='中文\000尾')
        assert(lstg.LoadTextFile('empty.txt')=='')
        for i=1,3 do
            local rows=a:ListFiles('目录/')
            assert(#rows==1 and rows[1][1]=='目录/甲.txt')
            assert(lstg.LoadTextFile('shared.txt')=='A')
        end
        assert(lstg.LoadPack('b.dat','9961'))
        assert(lstg.LoadTextFile('shared.txt')=='A')
        assert(lstg.UnloadPack('a.dat'))
        assert(lstg.LoadTextFile('shared.txt')=='B')
        assert(not manager.FileExist('目录/甲.txt',true))
        assert(lstg.UnloadPack('b.dat'))
        assert(lstg.LoadPack('a.dat','wrong'))
        local readOk,value=pcall(lstg.LoadTextFile,'shared.txt')
        assert(not readOk or value==nil)
        assert(lstg.UnloadPack('a.dat'))
        assert(lstg.LoadPack('a.dat','9961'))
        assert(lstg.LoadTextFile('shared.txt')=='A')
        assert(lstg.UnloadPack('a.dat'))
        local plain=assert(lstg.LoadPack('plain.zip'))
        assert(not plain:FileExist('folder/'))
        local rows=plain:ListFiles('')
        local directory=false
        for _,row in ipairs(rows) do if row[1]=='folder/' then directory=row[2] end end
        assert(directory and lstg.LoadTextFile('folder/plain.txt')=='plain')
        assert(lstg.UnloadPack('plain.zip'))
        assert(lstg.LoadPack('empty.zip'))
        assert(#manager.GetArchive('empty.zip'):ListFiles('')==0)
        assert(lstg.UnloadPack('empty.zip'))
    end,debug.traceback)
    local file=assert(io.open('result.json','wb'));file:write(cjson.encode({ok=ok,error=message}));file:close()
end
function FrameFunc() return true end
function RenderFunc() end
function GameExit() end
