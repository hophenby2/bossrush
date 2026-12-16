-- PC-98三作的26K原音源；PMD中断、FM/SSG与PCM由原生共同驱动执行。
if PC98NativeAudio then return PC98NativeAudio end
local Raw=dofile('mod/GAME/original/pc98/assets.lua');local A={owners={}}
local function clock()return (lstg.PC98Clock or lstg.AndroidClock)()end
local priority_common={0,0,32,16,2,18,18,64,16,17,2,18,32,32,32,32,0}
local duration_common={0,0,36,16,4,16,8,48,80,17,4,11,80,80,80,32,0}
local priority2={0,0,32,9,2,16,5,6,48,8,9,5,16,10,17,12,32,32,16}
local duration2={0,0,36,16,4,16,8,10,48,80,24,17,11,4,80,16,48,74,32}
for i=20,33 do priority2[i],duration2[i]=0,0 end
local function checked(value,err)assert(value~=nil,err);return value end
local function read(a,name)
    -- MUSIC.DAT保存独立的原曲。MAIN归档内ST04.M有52处字节差异，会跳出原曲缓冲区。
    name=name:upper();local prefixes=a.game==5 and{'a3/','a2/','a1/'}or{'a1/','a2/'}
    for _,prefix in ipairs(prefixes)do if a.assets.source[prefix..name]then return Raw.read(a.assets,prefix..name),prefix..name end end
    error('TH'..a.game..'缺少26K音源文件：'..name)
end
function A.command(a,command)return checked(lstg.PC98PmdCommand(a.handle,command))end
function A.load(a,name,operation)
    name=name:upper():gsub('%.[^.]+$','');local effects=operation==0xb00;local bytes,key=read(a,name..(effects and'.EFC'or a.game==4 and'.M26'or'.M'))
    checked(lstg.PC98PmdLoad(a.handle,bytes,effects));a.loads[#a.loads+1]={key=key,size=#bytes};a.last=clock()
end
function A.new(game)
    assert(lstg.PC98PmdCreate,'当前原生程序未包含PC-98 PMD驱动，请通过正式管线重建')
    local headless=os.getenv('BOSSRUSH_MAC_HEADLESS')=='1';local realtime=not headless or os.getenv('BOSSRUSH_PC98_AUDIO_REALTIME')=='1'
    local a={game=game,assets=Raw.new(game),playing=255,frame=0,loads={},last=clock(),realtime=realtime,requests=0,started=0,
        priority=game==2 and priority2 or priority_common,duration=game==2 and duration2 or duration_common}
    a.handle=checked(lstg.PC98PmdCreate(realtime));A.owners[a]=true
    A.load(a,game==2 and'HUUMA'or'MIKO',0xb00)
    -- 原生PCM拥有本场背景音乐，停掉前一菜单/作品的音乐资源。
    local _,music=EnumRes('bgm');for _,key in pairs(music)do StopMusic(key)end
    return a
end
function A.play(a,id)
    id=id%65536;assert(a.priority[id+1]~=nil,'原作音效优先级索引越界：'..id)
    if a.playing==255 then a.playing=id
    elseif a.priority[a.playing+1]<=a.priority[id+1]then a.playing,a.frame=id,0 end
end
function A.update(a)
    if a.playing==255 then return end
    if a.frame==0 then A.command(a,0xc00+a.playing);a.started=a.started+1 end
    a.frame=(a.frame+1)%256;if a.duration[a.playing+1]<a.frame then a.playing,a.frame=255,0 end
end
function A.event(a,event)
    a.requests=a.requests+1;local kind,value=event.kind,event.value
    if a.game==2 then
        if kind=='music_command'then return A.command(a,value.command*256+value.argument)
        elseif kind=='music_load'then return A.load(a,value.filename,value.mode)
        elseif kind=='sound_force'then return A.command(a,0xc00+value)
        elseif kind=='sound_reset'then a.playing,a.frame=255,0;return
        elseif kind=='sound_update'then return A.update(a)
        elseif kind=='sound'then return A.play(a,value)end
    elseif a.game==4 then
        if kind=='load'then return A.load(a,event.name,value)
        elseif kind=='command'then return A.command(a,value)
        elseif kind=='force'then return A.command(a,0xc00+value)
        elseif kind=='update'then return A.update(a)
        elseif kind=='play'then return A.play(a,value)end
    else
        if kind=='sound_load'then return A.load(a,value.name,value.operation)
        elseif kind=='kaja_interrupt'then return A.command(a,value)
        elseif kind=='sound_update'then return A.update(a)
        elseif kind=='sound'then return A.play(a,value)end
    end
    error('TH'..a.game..'未知原声音请求：'..kind)
end
function A.frame(now)
    for a in pairs(A.owners)do
        if a.realtime then
            local ns=math.max(0,math.floor((now-a.last)*1000000000));a.last=now
            -- PMD时间线完整补进；错过的音频区间不突发占满设备缓冲，实时播放最新100ms。
            while ns>0 do local amount=math.min(ns,100000000);checked(lstg.PC98PmdAdvance(a.handle,amount,false,ns<=100000000));ns=ns-amount end
        else a.last=now end
    end
end
function A.stats(a)return checked(lstg.PC98PmdStats(a.handle))end
function A.reset_clock(a)if a then a.last=clock()end end
function A.stop(a)if not a or not A.owners[a]then return end;A.owners[a]=nil;lstg.PC98PmdClose(a.handle);a.handle=nil end
PC98NativeAudio=A
return A
