-- TH12 SoundEffectEnqueue / ProcessSoundQueue；12槽、128声像与原始混音参数。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local data=dofile('mod/GAME/original/12/audio_data.lua')
local A={data=data}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function row(id)return assert(data.sounds[id],'TH12 音效编号不存在：'..tostring(id))end
function A.new(host)
    local a={host=assert(host),memory={},runtime={},played=0}
    for i=0,12*128+23 do a.memory[i]=0 end
    for i=0,11 do a.memory[i]=-1 end
    for i=0,59 do a.runtime[i]={enqueue=-1,was_playing=false}end
    return a
end
local function slot(a,id)
    for i=0,11 do local value=a.memory[i];if value<0 then return i,false elseif value==id then return i,true end end
end
function A.queue(a,id,x)
    -- 原ECL用-1抑制发弹音：队列仍写入空槽并增加计数，消费端遇到负ID即停止。
    -- 保留这一队列行为；不重现原程序对 runtime[-1] 的越界写。
    assert(id>=0 or id==-1,'TH12 音效编号无效：'..tostring(id))
    local definition=id>=0 and row(id);local index,existing=slot(a,id);if not index then return end
    local count=a.memory[12+index];local pan=x and trunc(f(x)*1000/192)or 0
    if existing then
        -- 原代码在 Stop 后又入队会写 pans[-1]，覆盖第12槽计数。
        -- 恢复播放从首个声像开始，避免把原作越界写转成 Lua 崩溃。
        if count<0 then count=0 end
        if count<128 then a.memory[24+index*128+count]=pan;a.memory[12+index]=count+1 end
    else
        a.memory[index]=id;a.memory[24+index*128]=pan;a.memory[12+index]=count+1
        if definition then a.runtime[id].enqueue=definition.enqueue end
    end
end
function A.stop_sound(a,id)
    if id<0 then
        for i=0,59 do local runtime=a.runtime[i]
            runtime.was_playing=assert(a.host.is_playing)(i,row(i).path)
            assert(a.host.stop)(i,row(i).path)
        end
        return
    end
    row(id);local index=slot(a,id);if not index then return end
    a.memory[index]=id;a.memory[12+index]=-1
end
function A.pan(a,id,x)
    local pan=trunc(f(x)*1000/192);assert(a.host.pan,'TH12 循环音效声像未接入')(id,row(id).path,pan)
end
function A.flush(a,enabled,volume)
    if not enabled then return end
    assert(volume>=0 and volume<=100,'TH12 音效音量必须为0..100')
    for index=0,11 do
        local id=a.memory[index];if id<0 then break end
        a.memory[index]=-1;local count=a.memory[12+index];local definition=row(id)
        if count<0 then
            a.runtime[id].was_playing=assert(a.host.is_playing)(id,definition.path)
            assert(a.host.stop)(id,definition.path)
        else
            local pan=0;for i=0,count-1 do pan=bit.tobit(pan+a.memory[24+index*128+i])end
            if count>0 then pan=trunc(pan/count)end
            local level=f(volume/100);local remaining=f(1-level);local gain=f(1-f(remaining*remaining*remaining))
            local db=volume==0 and-10000 or trunc(gain*(definition.volume+5000))-5000
            assert(a.host.play,'TH12 原声音效播放未接入')(id,definition.path,db,pan,definition.flags)
            a.played=a.played+1
        end
        a.memory[12+index]=0
    end
end
function A.play_music(a,chapter,boss)
    local stage=assert(data.stages[chapter],'TH12 舞台音乐归属缺失');local name=boss and stage.boss_music or stage.stage_music
    if a.music==name then return end
    if a.music then assert(a.host.stop_music)(a.music)end
    assert(a.host.play_music)(name,assert(data.music[name]));a.music=name
end
function A.stop(a)
    A.stop_sound(a,-1);if a.music then assert(a.host.stop_music)(a.music);a.music=nil end
    if a.host.close then a.host.close()end
end
return A
