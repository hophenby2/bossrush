-- TH11/12/16 共用原始 PCM。不同音效槽即使指向同一个文件也独立停止、调声像或循环。
local bit=require('bit')
return function(host)
    local sounds={}
    function host.play(id,path,db,pan,flags)
        local sound=sounds[id]
        if not sound then
            if WindowsArchive then path=WindowsArchive.resolve(path)end
            sound=lstg.CreateOriginalSound(path);sounds[id]=sound
        end
        lstg.PlayOriginalSound(sound,db,pan,bit.band(flags,1)~=0)
    end
    function host.stop(id)
        if sounds[id]then lstg.StopOriginalSound(sounds[id])end
    end
    function host.is_playing(id)
        return sounds[id]and lstg.IsOriginalSoundPlaying(sounds[id])or false
    end
    function host.pan(id,path,pan)
        if sounds[id]then lstg.PanOriginalSound(sounds[id],pan)end
    end
    function host.close()
        for id,sound in pairs(sounds)do lstg.CloseOriginalSound(sound);sounds[id]=nil end
    end
    return host
end
