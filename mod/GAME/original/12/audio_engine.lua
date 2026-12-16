-- TH12 DirectSound 的左右独立衰减；两条无空间定位的立体声PCM用引擎批量同时启动。
local bit=require('bit')
local data=dofile('mod/GAME/original/12/audio_data.lua')
local E={}
local function name(id,side)return'original12_sound_'..id..'_'..side end
local function pair(id)
    local row=assert(data.sounds[id]);local sources={}
    for side=1,2 do local key=name(id,side)
        if not CheckRes('snd',key)then LoadSound(key,assert(row.channels[side]))end
        sources[side]=assert(FindResSound,'TH12 音频后端需要资源声音接口')(key):getSource()
    end
    return sources
end
local function mix(id,db,pan)
    pan=math.max(-10000,math.min(10000,pan))
    SetSEVolume(name(id,1),10^((db-math.max(pan,0))/2000))
    SetSEVolume(name(id,2),10^((db+math.min(pan,0))/2000))
end
function E.new()
    local state={volume={},loaded={}}
    local function get(id)local p=pair(id);state.loaded[id]=p;return p end
    local host={
        play=function(id,path,db,pan,flags)
            local p=get(id);state.volume[id]=db
            for _,source in ipairs(p)do source:stop();source:setTime(0);source:setLooping(bit.band(flags,1)~=0)end
            mix(id,db,pan);assert(audio.Source:playBatch(p),'TH12 音效双声道未能同时播放')
        end,
        stop=function(id)if state.loaded[id]then audio.Source:stopBatch(state.loaded[id])end end,
        is_playing=function(id)local p=state.loaded[id];return p and(p[1]:isPlaying()or p[2]:isPlaying())or false end,
        pan=function(id,path,pan)if state.loaded[id]then mix(id,assert(state.volume[id]),pan)end end,
        play_music=function(id,row)
            local key='original12_music_'..id
            if not CheckRes('bgm',key)then
                local finish,length=row.loop_end/row.rate,(row.loop_end-row.loop_start)/row.rate
                musicList[key]={finish,length,path=row.path};LoadMusic(key,row.path,finish,length)
            end
            PlayMusic(key,1)
        end,
        stop_music=function(id)StopMusic('original12_music_'..id)end,
    }
    if lstg and lstg.CreateOriginalSound then return dofile('mod/GAME/original/windows_audio.lua')(host)end
    return host
end
return E
