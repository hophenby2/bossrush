-- 独立 core.lua，加载六作的正式 Lua、WAV、原始 PC-98 归档和字模。
for k,v in pairs(lstg)do _G[k]=v end
local base='mod/GAME/original/'
local done=false
local function result(ok,message)
    local f=assert(io.open('six-result.txt','wb'))
    f:write(ok and 'OK' or tostring(message));f:close();done=true
end
local function sounds()
    for _,g in ipairs({11,12,16})do
        local path=base..g..'/'
        local a=dofile(path..'audio.lua')
        local sound
        if g==11 then sound=a.new()else sound=a.new(dofile(path..'audio_engine.lua').new())end
        local n=({[11]=56,[12]=60,[16]=78})[g]
        for i=0,n-1 do
            a.queue(sound,i,-192);a.queue(sound,i,96);a.flush(sound,true,100)
            sound.host.pan(i,nil,900);sound.host.stop(i)
            assert(not sound.host.is_playing(i))
        end
        assert(sound.played==n)
        a.stop(sound)
    end
end
local function primitives()
    local b=dofile(base..'16/render_state.lua')
    local c={};b.windows(c)
    local color=Color(255,255,255,255)
    local quad={{0,480,0,0,0,color},{640,480,0,16,0,color},{0,0,0,0,16,color},{640,0,0,16,16,color}}
    for mode=0,9 do
        c.sampler('white',mode%2==0,mode%3,(mode+1)%3)
        c.depth=mode%3
        c.draw_native('white',c.blend(mode,mode%2==0 and {1,100,32,64,96,255} or nil),'strip',quad)
    end
    c.depth=0
    for _,kind in ipairs({'fan','line','border'})do
        local rows={}
        for i=1,8 do rows[i]=quad[(i-1)%4+1]end
        c.draw_native('white',c.blend(0),kind,rows)
    end
    assert(not pcall(UploadPC98Pixels,nil,2,2,'short'))
    local image=UploadPC98Pixels(nil,1,1,string.char(64,0,0,0))
    DrawPC98Pixels(image,320,240,1,true);ClosePC98Pixels(image);ClosePC98Pixels(image)
    assert(not pcall(DrawPC98Pixels,image,320,240,1,false))
end
-- 与 pc98_pmd_replay 对同一装载和 INT60 轨迹的独立重放结果对应。
local function compare_pcm(game)
    local raw=dofile(base..'pc98/assets.lua')
    local assets=raw.new(game)
    local function read(name)
        for _,prefix in ipairs(game==5 and {'a3/','a2/','a1/'} or {'a1/','a2/'})do
            if assets.source[prefix..name]then return raw.read(assets,prefix..name)end
        end
        error(name)
    end
    local s=assert(PC98PmdCreate(false))
    assert(PC98PmdLoad(s,read(game==2 and 'HUUMA.EFC' or 'MIKO.EFC'),true))
    assert(PC98PmdLoad(s,read(({[2]='BOSS1.M',[4]='ST00.M26',[5]='ST00.M'})[game]),false))
    assert(PC98PmdCommand(s,0));assert(PC98PmdCommand(s,0xc03))
    for i=1,120 do assert(PC98PmdAdvance(s,17723227))end
    local expected={[2]='bdd44edfdf4d30db',[4]='20556763bf1b2da1',[5]='9e73fe6b1948726f'}
    local stats=PC98PmdStats(s);PC98PmdClose(s)
    assert(stats.samples==102085 and stats.pcm_hash==expected[game],stats.pcm_hash)
end
local function pc98()
    for _,game in ipairs({2,4,5})do
        compare_pcm(game)
        local engine=dofile(base..'pc98/th0'..game..'_engine.lua')
        local e=engine.new({stage=0,rank=3,character=0,shot_type=0,seed=12345,power=80,
            lives=3,bombs=3,start_lives=3,start_bombs=3,repair_unowned_lines=true,repair_bombs_last_frame=true},{})
        local a=PC98NativeAudio
        a.load(e.audio,game==2 and 'BOSS1' or 'ST00',0x600);a.command(e.audio,0)
        a.command(e.audio,0xc03)
        for i=1,2 do
            for j=1,60 do engine.refresh(e,0,false)end
            a.frame(e.audio.last+0.05)
            for _,slice in ipairs({'background','foreground'})do
                local first,second=engine.draw(e,slice)
                assert(#(second or first)==640*400*4)
            end
        end
        local stats=a.stats(e.audio)
        assert(stats.samples>4000 and stats.nonzero>0 and stats.interrupts>0)
        local handle=e.audio.handle
        engine.stop(e);assert(not next(a.owners));assert(not PC98PmdStats(handle))
    end
end
local function stages16()
    local engine=dofile(base..'16/engine.lua')
    for chapter=1,7 do
        local e=engine.new(chapter,{difficulty=chapter==7 and 4 or 3,season=0,character=0},{event=function()end})
        engine.start(e,'main')
        for frame=1,180 do
            engine.step(e,{})
            if frame==1 or frame%30==0 then engine.render(e)end
        end
        assert(e.draws==7 and e.submissions>0 and e.render_target==nil)
        engine.stop(e)
    end
end
function GameInit()
    local ok,err=xpcall(function()
        assert(ChangeVideoMode(640,480,true,false))
        SetResourceStatus('global');SetBGMVolume(0);SetSEVolume(0)
        LoadTexture('white','Resources/th43/effect/white.png')
        LoadImage('white','white',0,0,16,16)
        screen={width=640,height=480,scale=1,dx=0,dy=0}
        lstg.world={};stage={current_stage={}};musicList={}
        function EnumRes(kind)assert(kind=='bgm');return lstg.EnumRes(4)end
        function CheckRes(kind,key)return lstg.CheckRes(({tex=1,bgm=4})[kind],key)end
        function WorldToScreen(x,y)return x+320,240-y end
        function SetViewMode(mode)
            if mode=='world'then
                SetOrtho(-192,192,-224,224);SetViewport(128,512,16,464);SetScissorRect(128,512,16,464)
            else
                SetOrtho(0,640,0,480);SetViewport(0,640,0,480);SetScissorRect(0,640,0,480)
            end
        end
        sounds()
    end,debug.traceback)
    if not ok then result(false,err)end
end
function FrameFunc()return done end
function RenderFunc()
    if done then return end
    BeginScene()
    local ok,err=xpcall(function()
        SetOrtho(0,640,0,480);SetViewport(0,640,0,480)
        primitives();stages16();pc98()
        function SetViewMode()
            SetOrtho(-192,192,-240,240);SetViewport(128,512,0,480);SetScissorRect(128,512,0,480)
        end
        dofile('ssg.lua')(lstg.LoadTextFile,true)
    end,debug.traceback)
    EndScene()
    result(ok,err)
end
function GameExit()end
function FocusLoseFunc()end
function FocusGainFunc()end
