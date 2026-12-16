-- TH16 SoundManager 45E150/45E1F0/45E2A0/45E330/45E8D0：12槽、60次声像请求。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local data=dofile('mod/GAME/original/16/audio_data.lua')
local A={data=data}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function row(id)return assert(data.sounds[id],'TH16音效编号不存在：'..tostring(id))end
local function slot(a,id)
    for n=0,11 do if a.ids[n]<0 then return n,false elseif a.ids[n]==id then return n,true end end
end
function A.new(host)
    local a={host=assert(host),ids={},counts={},pans={},runtime={},played=0}
    for n=0,11 do a.ids[n],a.counts[n],a.pans[n]=-1,0,{};for j=0,127 do a.pans[n][j]=0 end end
    for n=0,77 do a.runtime[n]={enqueue=-1,was_playing=false}end;return a
end
function A.queue(a,id,x)
    assert(id==-1 or id>=0 and id<78,'TH16音效编号越界')
    local n,existing=slot(a,id);if not n then return end
    local pan=x~=nil and trunc(f(f(f(x)*1000)/192))or 0
    if existing then
        local count=a.counts[n];if count>=0 and count<60 then a.pans[n][count]=pan;a.counts[n]=count+1 end
    else
        a.ids[n],a.pans[n][0],a.counts[n]=id,pan,1
        -- -1是ECL的无发弹音哨兵；消费端在此停止，不重现原作runtime[-1]越界写。
        if id>=0 then a.runtime[id].enqueue=row(id).enqueue end
    end
end
function A.stop_sound(a,id)
    if id<0 then
        for n=0,77 do local r=a.runtime[n];r.was_playing=assert(a.host.is_playing)(n,row(n).path)and true or false;assert(a.host.stop)(n,row(n).path)end
    else
        row(id);local n=slot(a,id);if n then a.ids[n],a.counts[n]=id,-1 end
    end
end
function A.pan(a,id,pan)assert(a.host.pan)(id,row(id).path,pan)end
function A.flush(a,enabled,volume)
    if not enabled then return end;assert(volume>=0 and volume<=100,'TH16音效音量越界')
    for n=0,11 do
        local id=a.ids[n];if id<0 then break end;a.ids[n]=-1
        local count=a.counts[n];local definition=row(id)
        if count<0 then
            a.runtime[id].was_playing=assert(a.host.is_playing)(id,definition.path)and true or false;assert(a.host.stop)(id,definition.path)
        else
            local pan=0;for j=0,count-1 do pan=bit.tobit(pan+a.pans[n][j])end;if count>0 then pan=trunc(pan/count)end
            local x=f(1-f(volume/100));local u=f(1-f(f(x*x)*x));local db=volume==0 and-10000 or trunc(f(f(definition.volume+5000)*u))-5000
            assert(a.host.play)(id,definition.path,db,pan,definition.flags);a.played=a.played+1
        end
        a.counts[n]=0
    end
end
function A.play_music(a,chapter,boss)
    local stage=assert(data.stages[chapter]);local name=boss and stage.boss_music or stage.stage_music
    if name==a.music then return end
    if a.music then assert(a.host.stop_music)(a.music)end
    assert(a.host.play_music)(name,assert(data.music[name]));a.music=name
end
function A.stop(a)
    A.stop_sound(a,-1);if a.music then assert(a.host.stop_music)(a.music);a.music=nil end
    if a.host.close then a.host.close()end
end
return A
