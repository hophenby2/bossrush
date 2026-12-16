-- 原版音效56槽/12项队列，以及曲库的PCM循环点；不借用其他作品音效。
local data=dofile('mod/GAME/original/11/audio_data.lua')
local A={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function A.new()
    local a={queue={},by_id={},played=0}
    if lstg and lstg.CreateOriginalSound then a.host=dofile('mod/GAME/original/windows_audio.lua')({})end
    return a
end
function A.queue(a,id,x)
    local record=assert(data.sounds[id],'TH11音效编号不存在：'..tostring(id))
    local entry=a.by_id[id]
    if not entry then
        if #a.queue>=12 then return end
        entry={id=id,pans={},record=record};a.queue[#a.queue+1]=entry;a.by_id[id]=entry
    end
    if #entry.pans<128 then entry.pans[#entry.pans+1]=trunc((x or 0)*1000/192)end
end
function A.pulse(a)
    local entry=a.by_id[49]
    if not entry then if #a.queue>=12 then return end;entry={id=49,pans={},record=assert(data.sounds[49])};a.queue[#a.queue+1]=entry;a.by_id[49]=entry end
    entry.stop=true
end
function A.flush(a)
    for _,entry in ipairs(a.queue)do
        local key='original11_sound_'..entry.id
        if not a.host and not CheckRes('snd',key)then LoadSound(key,entry.record.path)end
        if entry.stop then
            if a.host then a.host.stop(entry.id)else StopSound(key)end
        else
            local pan=0;for _,n in ipairs(entry.pans)do pan=pan+n end
            if #entry.pans>0 then pan=trunc(pan/#entry.pans)end
            -- Windows 直接按百分之一 dB 调声道，移动端沿用宿主归一化声像。
            if a.host then a.host.play(entry.id,entry.record.path,entry.record.volume,pan,0)
            else lstg.PlaySound(key,10^(entry.record.volume/2000),math.max(-1,math.min(1,pan/10000)))end
            a.played=a.played+1
        end
    end
    a.queue,a.by_id={},{}
end
function A.play(a,chapter,boss)
    local row=assert(data.stages[chapter],'TH11舞台曲目归属缺失')
    local track=boss and row.boss_music or row.stage_music;local info=assert(data.music[track]);local key='original11_music_'..track
    if a.music==key then return end
    A.stop(a)
    if not CheckRes('bgm',key)then
        musicList[key]={info.loop_end/info.rate,(info.loop_end-info.loop_start)/info.rate,path=info.path}
        LoadMusic(key,info.path,info.loop_end/info.rate,(info.loop_end-info.loop_start)/info.rate)
    end
    PlayMusic(key);a.music=key
end
function A.stop(a)
    if a.host then a.host.close()end
    if a.music and CheckRes('bgm',a.music)then StopMusic(a.music)end;a.music=nil
end
return A
